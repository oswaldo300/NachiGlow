import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// Estado de la conexión con el lightstick.
enum NachimbongState {
  disconnected,
  scanning,
  connecting,
  handshaking,
  verifyingColor,
  connected,
  error,
}

/// Una opción de color para la verificación al conectar.
///
/// [preset] es el índice de color del comando A5 (0-27), [argb] es el
/// color aproximado para pintarlo en pantalla y [name] su nombre.
class ColorChoice {
  const ColorChoice(this.preset, this.argb, this.name);

  final int preset;
  final int argb;
  final String name;
}

/// Servicio BLE para el Nachimbong V1 (Stray Kids Light Stick).
///
/// Protocolo mapeado del APK oficial 1.0.8 (com.xlab.straykids, COCOAENT).
/// NO es Nordic UART: el V1 usa su propio servicio BLE y tramas
/// `FF <opcode> <len> <payload...> FF`.
///
/// Flujo de conexión (igual que la app oficial):
/// 1. Conectar GATT, descubrir servicios, activar notificaciones en TX.
/// 2. Enviar B7: el lightstick responde con el PIN que tiene guardado
///    en los bytes [10] y [11] de la trama.
/// 3. Si el PIN no es (0, 0), confirmar directo con AD paso 2 usando
///    ese PIN.
/// 4. Si el PIN es (0, 0), verificación de color: el lightstick prende
///    de un color (A5 con último byte 02) y el usuario toca en pantalla
///    el color que vio. Si acierta, se registra un PIN nuevo con AD
///    paso 1 y se confirma con AD paso 2.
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

  /// Colores de la verificación (preset A5 + color en pantalla).
  static const List<ColorChoice> colorChoices = [
    ColorChoice(1, 0xFFFF0000, 'Rojo'),
    ColorChoice(3, 0xFFFFFF00, 'Amarillo'),
    ColorChoice(10, 0xFF00FF00, 'Verde'),
    ColorChoice(20, 0xFF0000FF, 'Azul'),
  ];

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

  /// Opciones a mostrar mientras state == verifyingColor.
  List<ColorChoice> _verificationOptions = [];
  List<ColorChoice> get verificationOptions =>
      List.unmodifiable(_verificationOptions);

  Completer<List<int>>? _b7Completer;
  Completer<List<int>>? _adCompleter;
  Completer<int>? _colorCompleter;

  bool _intentionalDisconnect = false;

  // ---------------- Escaneo ----------------

  Future<void> startScan() async {
    _setState(NachimbongState.scanning);
    _scanResults = [];
    _error = null;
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

    // Al terminar el escaneo, volver a disconnected si nadie conectó.
    Future.delayed(const Duration(seconds: 13), () {
      if (_state == NachimbongState.scanning) {
        _logLine('Escaneo terminado.');
        _setState(NachimbongState.disconnected);
      }
    });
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
    _intentionalDisconnect = false;
    _setState(NachimbongState.connecting);
    _error = null;
    _logLine('Conectando a ${device.platformName} (${device.remoteId})...');

    try {
      _connSub?.cancel();
      _connSub = device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected &&
            !_intentionalDisconnect &&
            _state != NachimbongState.disconnected &&
            _state != NachimbongState.error) {
          _logLine('El lightstick se desconectó.');
          _failPending();
          _setState(NachimbongState.disconnected);
        }
      });

      await device.connect(timeout: const Duration(seconds: 15));
      _logLine('Conectado. Descubriendo servicios...');
      final services = await device.discoverServices();
      for (final s in services) {
        _logLine('Servicio ${s.uuid}');
        for (final c in s.characteristics) {
          final p = c.properties;
          _logLine('  Caract. ${c.uuid} '
              'read=${p.read} write=${p.write} '
              'writeNoResp=${p.writeWithoutResponse} notify=${p.notify}');
        }
      }

      BluetoothService? targetService;
      for (final s in services) {
        if (s.uuid == serviceUuid) targetService = s;
      }
      if (targetService == null) {
        throw Exception(
            'No se encontró el servicio del lightstick. ¿Es un V1 prendido?');
      }

      _rxChar = null;
      _txChar = null;
      for (final c in targetService.characteristics) {
        if (c.uuid == rxUuid) _rxChar = c;
        if (c.uuid == txUuid) _txChar = c;
      }
      if (_rxChar == null || _txChar == null) {
        throw Exception('No se encontraron las características 92a4/92a5.');
      }

      // Suscribirse ANTES de activar notificaciones para no perder tramas.
      _notifySub?.cancel();
      _notifySub = _txChar!.onValueReceived.listen(_onNotification);
      await _txChar!.setNotifyValue(true);
      _logLine('Notificaciones activadas en 92a5.');

      await _doHandshake();

      _setState(NachimbongState.connected);
      _logLine('¡Emparejado! Listo para controlar.');
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      _logLine('Error: $_error');
      _intentionalDisconnect = true;
      await _cleanupConnection();
      _setState(NachimbongState.error);
    }
  }

  /// Handshake completo: B7 para leer el PIN guardado y, según el caso,
  /// confirmación directa o verificación de color + registro AD.
  Future<void> _doHandshake() async {
    _setState(NachimbongState.handshaking);
    await Future.delayed(const Duration(seconds: 1));

    final b7 = await _requestB7();
    final pin1 = b7.length > 10 ? b7[10] : 0;
    final pin2 = b7.length > 11 ? b7[11] : 0;
    _logLine('PIN guardado en el lightstick: $pin1 $pin2');

    if (pin1 != 0 || pin2 != 0) {
      // Ya tiene PIN: confirmar directo con el PIN leído del B7.
      await Future.delayed(const Duration(seconds: 1));
      _logLine('→ AD: confirmar PIN guardado');
      await _write([0xFF, 0xAD, 0x03, 0x02, pin1, pin2, 0xFF]);
      await _waitAdPaso(2);
      _logLine('Handshake AD completo.');
      return;
    }

    // Sin PIN: verificación de color, como la app oficial.
    final target = colorChoices[Random().nextInt(colorChoices.length)];
    _verificationOptions = List.of(colorChoices);
    _colorCompleter = Completer<int>();
    _setState(NachimbongState.verifyingColor);
    _logLine('Verificación de color: el lightstick va a prender de un '
        'color, toca ese color en pantalla.');
    await _write([0xFF, 0xA5, 0x02, target.preset, 0x02, 0xFF]);

    final chosen = await _colorCompleter!.future.timeout(
      const Duration(seconds: 120),
      onTimeout: () => -1,
    );
    _colorCompleter = null;
    _verificationOptions = [];

    // Apagar el LED de verificación pase lo que pase.
    try {
      await _write([0xFF, 0xA2, 0x00, 0xFF]);
    } catch (_) {}

    if (chosen == -1) {
      throw Exception('Verificación de color cancelada o sin respuesta.');
    }
    if (chosen != target.preset) {
      throw Exception(
          'Color incorrecto. Prende el lightstick e inténtalo de nuevo.');
    }

    _setState(NachimbongState.handshaking);
    _logLine('Color correcto. Registrando PIN nuevo...');
    await Future.delayed(const Duration(seconds: 2));
    _logLine('→ AD: registrar PIN');
    await _write([0xFF, 0xAD, 0x03, 0x01, 0x00, 0x00, 0xFF]);
    final reg = await _waitAdPaso(1);
    final newPin1 = reg.length > 5 ? reg[5] : 0;
    final newPin2 = reg.length > 6 ? reg[6] : 0;
    _logLine('PIN nuevo recibido: $newPin1 $newPin2');

    await Future.delayed(const Duration(seconds: 1));
    _logLine('→ AD: confirmar PIN nuevo');
    await _write([0xFF, 0xAD, 0x03, 0x02, newPin1, newPin2, 0xFF]);
    await _waitAdPaso(2);
    _logLine('Handshake AD completo.');
  }

  /// Envía B7 y espera la respuesta; reintenta una vez.
  Future<List<int>> _requestB7() async {
    for (var attempt = 1; attempt <= 2; attempt++) {
      _b7Completer = Completer<List<int>>();
      _logLine('→ B7: pedir versión y PIN guardado (intento $attempt)');
      await _write([0xFF, 0xB7, 0x00, 0xFF]);
      final frame = await _b7Completer!.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => <int>[],
      );
      _b7Completer = null;
      if (frame.isNotEmpty) return frame;
      _logLine('Sin respuesta al B7.');
    }
    throw Exception('El lightstick no respondió. Acércalo, revisa que '
        'esté prendido y que no esté vinculado en los ajustes de '
        'Bluetooth de Android.');
  }

  /// Espera una respuesta AD con el paso indicado.
  ///
  /// Trama AD: [FF, AD, len, resultado, paso, pin1, pin2, FF].
  /// resultado 1 = ok; 0, 2 o 3 = rechazo del lightstick.
  Future<List<int>> _waitAdPaso(int paso) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (true) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw Exception('El handshake tardó demasiado. Inténtalo de nuevo '
            'con el lightstick cerca y prendido.');
      }
      _adCompleter = Completer<List<int>>();
      final frame = await _adCompleter!.future.timeout(
        remaining,
        onTimeout: () => <int>[],
      );
      _adCompleter = null;
      if (frame.isEmpty) {
        throw Exception('El handshake tardó demasiado. Inténtalo de nuevo '
            'con el lightstick cerca y prendido.');
      }
      final resultado = frame.length > 3 ? frame[3] : 0;
      final framePaso = frame.length > 4 ? frame[4] : 0;
      if (resultado != 1) {
        throw Exception('El lightstick rechazó el emparejamiento '
            '(resultado $resultado). Apágalo, préndelo e inténtalo '
            'de nuevo.');
      }
      if (framePaso == paso) return frame;
      _logLine('Respuesta AD paso $framePaso, esperando paso $paso...');
    }
  }

  /// La pantalla llama esto cuando el usuario toca un color de la
  /// verificación.
  void submitColorChoice(int preset) {
    final completer = _colorCompleter;
    if (completer != null && !completer.isCompleted) {
      _logLine('Color elegido en pantalla: preset $preset');
      completer.complete(preset);
    }
  }

  Future<void> disconnect() async {
    _intentionalDisconnect = true;
    await _cleanupConnection();
    _setState(NachimbongState.disconnected);
  }

  /// Completa los futuros pendientes con valores centinela para que
  /// nadie se quede esperando tras una desconexión.
  void _failPending() {
    final b7 = _b7Completer;
    if (b7 != null && !b7.isCompleted) b7.complete(<int>[]);
    final ad = _adCompleter;
    if (ad != null && !ad.isCompleted) ad.complete(<int>[]);
    final color = _colorCompleter;
    if (color != null && !color.isCompleted) color.complete(-1);
  }

  Future<void> _cleanupConnection() async {
    _failPending();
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
    _verificationOptions = [];
  }

  // ---------------- Respuestas del stick ----------------

  void _onNotification(List<int> data) {
    _logLine('← RX: ${_hex(data)}');
    if (data.length < 2) return;
    final opcode = data[1];

    if (opcode == 0xB7) {
      final completer = _b7Completer;
      if (completer != null && !completer.isCompleted) {
        completer.complete(data);
      }
    } else if (opcode == 0xAD) {
      final completer = _adCompleter;
      if (completer != null && !completer.isCompleted) {
        completer.complete(data);
      }
    } else if (opcode == 0xB2) {
      // Batería: byte[3] = carga restante.
      if (data.length >= 4) {
        _batteryLevel = data[3];
        _logLine('Batería: $_batteryLevel%');
        notifyListeners();
      }
    } else if (opcode == 0xB4) {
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
    } else if (props.writeWithoutResponse) {
      await _rxChar!.write(bytes, withoutResponse: true);
    } else {
      throw StateError('La característica 92a4 no permite escribir.');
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
