import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// Estado de la conexión con el lightstick.
enum NachimbongState {
  disconnected,
  scanning,
  connecting,
  handshaking,
  connected,
  error,
}

/// Servicio BLE para el Nachimbong V1 (Stray Kids Light Stick).
///
/// Protocolo mapeado del APK oficial 1.0.8 (com.xlab.straykids, COCOAENT).
/// NO es Nordic UART: el V1 usa su propio servicio BLE y tramas
/// `FF <opcode> <len> <payload...> FF`.
class NachimbongBle extends ChangeNotifier {
  // --- UUIDs del protocolo V1 ---
  static const String deviceName = 'Stray Kids Light Stick';
  static final Guid serviceUuid =
      Guid('87011111-ffcc-2222-0000-000000008888');
  static final Guid rxUuid =
      Guid('000092a4-0000-1000-8000-00805f9b34fb'); // escribir (app -> stick)
  static final Guid txUuid =
      Guid('000092a5-0000-1000-8000-00805f9b34fb'); // notificar (stick -> app)

  // --- Modos de efecto (comando A4) ---
  static const int modeParty = 1;
  static const int modeTherapy = 2;
  static const int modeCandle = 4;
  static const int modeTwoColor = 5;
  static const int modeRainbow = 6;

  NachimbongState _state = NachimbongState.disconnected;
  NachimbongState get state => _state;

  String? _error;
  String? get error => _error;

  BluetoothDevice? _device;
  BluetoothDevice? get device => _device;

  BluetoothCharacteristic? _rxChar;
  BluetoothCharacteristic? _txChar;

  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<BluetoothConnectionState>? _connSub;

  List<ScanResult> _scanResults = [];
  List<ScanResult> get scanResults => List.unmodifiable(_scanResults);

  int? _batteryLevel;
  int? get batteryLevel => _batteryLevel;

  final List<String> _log = [];
  List<String> get log => List.unmodifiable(_log);

  Completer<bool>? _handshakeCompleter;

  // ---------------- Escaneo ----------------

  Future<void> startScan() async {
    _setState(NachimbongState.scanning);
    _scanResults = [];
    notifyListeners();
    _logLine('Buscando "$deviceName"...');

    _scanSub?.cancel();
    _scanSub = FlutterBluePlus.scanResults.listen((results) {
      // Quedarse solo con el lightstick por nombre exacto.
      _scanResults = results
          .where((r) => r.device.platformName == deviceName)
          .toList();
      notifyListeners();
    });

    await FlutterBluePlus.startScan(
      timeout: const Duration(seconds: 12),
      withNames: [deviceName],
    );
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    await _scanSub?.cancel();
    _scanSub = null;
    if (_state == NachimbongState.scanning) {
      _setState(NachimbongState.disconnected);
    }
  }

  // ---------------- Conexión + handshake ----------------

  Future<void> connect(BluetoothDevice device) async {
    await stopScan();
    _device = device;
    _setState(NachimbongState.connecting);
    _error = null;
    _logLine('Conectando a ${device.platformName} (${device.remoteId})...');

    try {
      _connSub?.cancel();
      _connSub = device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected &&
            _state != NachimbongState.disconnected) {
          _logLine('Desconectado.');
          _setState(NachimbongState.disconnected);
        }
      });

      await device.connect(timeout: const Duration(seconds: 15));
      _logLine('Conectado. Descubriendo servicios...');
      final services = await device.discoverServices();

      BluetoothService? targetService;
      for (final s in services) {
        if (s.uuid == serviceUuid) targetService = s;
      }
      if (targetService == null) {
        throw Exception(
            'No se encontró el servicio $serviceUuid. ¿Es un V1?');
      }

      for (final c in targetService.characteristics) {
        if (c.uuid == rxUuid) _rxChar = c;
        if (c.uuid == txUuid) _txChar = c;
      }
      if (_rxChar == null || _txChar == null) {
        throw Exception('No se encontraron las características 92a4/92a5.');
      }

      // Habilitar notificaciones en TX (92a5).
      await _txChar!.setNotifyValue(true);
      _notifySub?.cancel();
      _notifySub = _txChar!.onValueReceived.listen(_onNotification);
      _logLine('Notificaciones activadas en 92a5.');

      await _doHandshake();

      _setState(NachimbongState.connected);
      _logLine('¡Emparejado! Listo para controlar.');
    } catch (e) {
      _error = e.toString();
      _logLine('Error: $e');
      await _cleanupConnection();
      _setState(NachimbongState.error);
    }
  }

  /// Handshake AD PIN: la app pide un PIN, el stick responde con 2 bytes
  /// aleatorios y la app se los devuelve como eco. Sin esto no hay control.
  Future<void> _doHandshake() async {
    _setState(NachimbongState.handshaking);
    _logLine('→ B7: pedir versión de firmware');
    await _write([0xFF, 0xB7, 0x00, 0xFF]);
    await Future.delayed(const Duration(milliseconds: 500));

    _handshakeCompleter = Completer<bool>();
    _logLine('→ AD: registrar PIN');
    await _write([0xFF, 0xAD, 0x03, 0x01, 0x00, 0x00, 0xFF]);

    final ok = await _handshakeCompleter!.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => false,
    );
    if (!ok) {
      throw Exception('Handshake AD falló o tardó demasiado.');
    }
  }

  Future<void> disconnect() async {
    await _cleanupConnection();
    _setState(NachimbongState.disconnected);
  }

  Future<void> _cleanupConnection() async {
    await _notifySub?.cancel();
    await _connSub?.cancel();
    _notifySub = null;
    _connSub = null;
    try {
      await _device?.disconnect();
    } catch (_) {}
    _device = null;
    _rxChar = null;
    _txChar = null;
    _batteryLevel = null;
  }

  // ---------------- Respuestas del stick ----------------

  void _onNotification(List<int> data) {
    _logLine('← RX: ${_hex(data)}');
    if (data.length < 2) return;
    final opcode = data[1];

    if (opcode == 0xAD) {
      // Respuesta AD: [FF, AD, len, resultado, paso, pin1, pin2, FF]
      if (data.length >= 7) {
        final resultado = data[3];
        final paso = data[4];
        final pin1 = data[5];
        final pin2 = data[6];
        if (resultado == 1 && paso == 1) {
          _logLine('PIN recibido: $pin1 $pin2. Confirmando...');
          _write([0xFF, 0xAD, 0x03, 0x02, pin1, pin2, 0xFF]);
        } else if (resultado == 1 && paso == 2) {
          _logLine('Handshake AD completo.');
          _handshakeCompleter?.complete(true);
        } else {
          _logLine('Handshake AD rechazado (resultado=$resultado).');
          _handshakeCompleter?.complete(false);
        }
      }
    } else if (opcode == 0xB2) {
      // Batería: byte[3] = carga restante.
      if (data.length >= 4) {
        _batteryLevel = data[3];
        _logLine('Batería: $_batteryLevel%');
        notifyListeners();
      }
    } else if (opcode == 0xB7 || opcode == 0xB4) {
      _logLine('Versión firmware: $data');
    }
  }

  // ---------------- Comandos de control ----------------

  /// Enciende el LED (color 0) y pone brillo al máximo, como la app oficial.
  Future<void> powerOn() async {
    await _write([0xFF, 0xA5, 0x02, 0x00, 0x01, 0xFF]);
    await _write([0xFF, 0xA3, 0x01, 0x0A, 0xFF]);
  }

  /// Apaga el LED.
  Future<void> powerOff() async {
    await _write([0xFF, 0xA2, 0xFF]);
  }

  /// Color RGB directo (0-255 por canal). El más útil.
  Future<void> setRgb(int r, int g, int b) async {
    await _write([0xFF, 0xA9, 0x03, r & 0xFF, g & 0xFF, b & 0xFF, 0xFF]);
  }

  /// Color preset del slider (índice 0-27).
  Future<void> setPreset(int index) async {
    await _write([0xFF, 0xA5, 0x02, index & 0xFF, 0x01, 0xFF]);
  }

  /// Brillo 0-10 (10 = máximo).
  Future<void> setBrightness(int level) async {
    final l = level.clamp(0, 10);
    await _write([0xFF, 0xA3, 0x01, l, 0xFF]);
  }

  /// Modo de efecto: 1 Party, 2 Therapy, 4 Candle, 5 Two Color, 6 Rainbow.
  Future<void> setMode(int mode) async {
    await _write([0xFF, 0xA4, 0x01, mode & 0xFF, 0xFF]);
  }

  /// Pide el nivel de batería (responde por notificación B2).
  Future<void> requestBattery() async {
    await _write([0xFF, 0xB2, 0x00, 0xFF]);
  }

  /// Reinicia el lightstick.
  Future<void> reset() async {
    await _write([0xFF, 0xB3, 0x00, 0xFF]);
  }

  // ---------------- Utilidades ----------------

  Future<void> _write(List<int> bytes) async {
    if (_rxChar == null) throw StateError('No conectado al lightstick.');
    final props = _rxChar!.properties;
    if (props.write) {
      await _rxChar!.write(bytes, withoutResponse: false);
    } else {
      await _rxChar!.write(bytes, withoutResponse: true);
    }
    _logLine('→ TX: ${_hex(bytes)}');
  }

  String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ').toUpperCase();

  void _logLine(String line) {
    final now = DateTime.now();
    final t =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    _log.add('[$t] $line');
    if (_log.length > 200) _log.removeRange(0, _log.length - 200);
    notifyListeners();
  }

  void _setState(NachimbongState s) {
    _state = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    _notifySub?.cancel();
    _connSub?.cancel();
    super.dispose();
  }
}
