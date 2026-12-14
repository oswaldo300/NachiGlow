import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'saved_devices.dart';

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
/// 1. Conectar GATT, descubrir servicios, activar notificaciones en
///    ambas características (92a4 y 92a5), esperar unos segundos,
///    leer TX una vez y calentar con B4 (versión de firmware).
/// 2. Enviar B7: el lightstick responde con el PIN que tiene guardado
///    en los bytes [10] y [11] de la trama.
/// 3. Si el PIN no es (0, 0), confirmar directo con AD paso 2 usando
///    ese PIN.
/// 4. Si el PIN es (0, 0), verificación de color: el lightstick prende
///    de un color (A5 con último byte 02) y el usuario toca en pantalla
///    el color que vio. Si acierta, se registra un PIN nuevo con AD
///    paso 1 y se confirma con AD paso 2.
class NachimbongBle extends ChangeNotifier {
  NachimbongBle({SavedDevicesStore? savedDevices})
      : _savedDevices = savedDevices;

  /// Almacén de lightsticks guardados, para recordar el PIN por
  /// MAC y reconectar sin verificación de color.
  final SavedDevicesStore? _savedDevices;

  /// PIN del último handshake exitoso, para guardarlo junto al
  /// lightstick cuando el usuario lo nombra por primera vez.
  int? _lastPin1;
  int? _lastPin2;
  int? get lastPin1 => _lastPin1;
  int? get lastPin2 => _lastPin2;

  // --- UUIDs del protocolo V1 ---
  static const String deviceName = 'Stray Kids Light Stick';
  static final Guid serviceUuid = Guid('87011111-ffcc-2222-0000-000000008888');
  static final Guid rxUuid =
      Guid('000092a4-0000-1000-8000-00805f9b34fb'); // escribir (app -> stick)
  static final Guid txUuid =
      Guid('000092a5-0000-1000-8000-00805f9b34fb'); // notificar (stick -> app)

  // Modos nativos A4: en vivo envenenaron la sesión (las
  // escrituras A5 siguientes quedaron SIN ACK), así que los
  // efectos conectados los corre el motor de shows con presets
  // A5 variante 02. Las A4 solo se usan en modo autónomo
  // (startAutonomousMode): mandar el efecto y desconectar.

  /// Tabla real de presets 0-27 del comando A5.
  ///
  /// Extraída de la app oficial: el slider de color de MainActivity
  /// (SeekBar max=27) se pinta con el drawable bar_color.png, una
  /// barra de 28 segmentos; cada argb es el píxel central de su
  /// segmento. Verificado en vivo: 10 prende verde y 20 azul.
  /// Antes la UI adivinaba los colores por tono HSV y salían
  /// corridos (el "rojo" de pantalla prendía azul).
  static const List<ColorChoice> presets = [
    ColorChoice(0, 0xFFFFFFFF, 'Blanco'),
    ColorChoice(1, 0xFFFF1E00, 'Rojo'),
    ColorChoice(2, 0xFFFF5B00, 'Naranja'),
    ColorChoice(3, 0xFFFF8B00, 'Ámbar'),
    ColorChoice(4, 0xFFFFC800, 'Amarillo dorado'),
    ColorChoice(5, 0xFFFFF800, 'Amarillo'),
    ColorChoice(6, 0xFFE0FF00, 'Lima'),
    ColorChoice(7, 0xFFA8FF00, 'Verde lima'),
    ColorChoice(8, 0xFF7DFF00, 'Verde claro'),
    ColorChoice(9, 0xFF3FFF00, 'Verde neón'),
    ColorChoice(10, 0xFF00FF00, 'Verde'),
    ColorChoice(11, 0xFF00FF30, 'Verde esmeralda'),
    ColorChoice(12, 0xFF00FF73, 'Verde menta'),
    ColorChoice(13, 0xFF00FFA3, 'Turquesa verdoso'),
    ColorChoice(14, 0xFF00FFE0, 'Turquesa'),
    ColorChoice(15, 0xFF00FFFF, 'Cian'),
    ColorChoice(16, 0xFF00C9FF, 'Celeste'),
    ColorChoice(17, 0xFF0092FF, 'Azul cielo'),
    ColorChoice(18, 0xFF0062FF, 'Azul'),
    ColorChoice(19, 0xFF004FFF, 'Azul intenso'),
    ColorChoice(20, 0xFF0000FF, 'Azul puro'),
    ColorChoice(21, 0xFF4400FF, 'Violeta'),
    ColorChoice(22, 0xFF6F00FF, 'Morado'),
    ColorChoice(23, 0xFFA700FF, 'Púrpura'),
    ColorChoice(24, 0xFFE600FF, 'Magenta'),
    ColorChoice(25, 0xFFFF00F3, 'Fucsia'),
    ColorChoice(26, 0xFFFF00B7, 'Rosa mexicano'),
    ColorChoice(27, 0xFFFF0086, 'Rosa'),
  ];

  /// Colores de la verificación: subconjunto de [presets] con el
  /// color real de cada índice (el 3 es ámbar, no amarillo).
  static const List<ColorChoice> colorChoices = [
    ColorChoice(1, 0xFFFF1E00, 'Rojo'),
    ColorChoice(3, 0xFFFF8B00, 'Ámbar'),
    ColorChoice(10, 0xFF00FF00, 'Verde'),
    ColorChoice(20, 0xFF0000FF, 'Azul puro'),
  ];

  // ADAPTER (UI actual, no envía nada): colores reales que la
  // pantalla de control pinta en el aro y mapeo RGB->color real.
  // No participa en el camino de envío estable.
  // Naranja = preset 3, NO el 2: en vivo (14 dic, pilas buenas)
  // el preset 2 prende VERDE. Las clases reales son preset % 4
  // (1 rojo, 2 verde, 3 naranja, 0 azul): el 2 cae en la clase
  // del verde (10 % 4 = 2) y el 3 en la naranja.
  static const List<ColorChoice> realColors = [
    ColorChoice(1, 0xFFD90429, 'Rojo'),
    ColorChoice(3, 0xFFFF5B00, 'Naranja'),
    ColorChoice(10, 0xFF00FF00, 'Verde'),
    ColorChoice(20, 0xFF0000FF, 'Azul'),
  ];

  static ColorChoice nearestRealColor(int r, int g, int b) {
    var best = realColors.first;
    var bestDistance = double.infinity;
    for (final c in realColors) {
      final dr = r - ((c.argb >> 16) & 0xFF);
      final dg = g - ((c.argb >> 8) & 0xFF);
      final db = b - (c.argb & 0xFF);
      final distance = 0.30 * dr * dr + 0.59 * dg * dg + 0.11 * db * db;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = c;
      }
    }
    return best;
  }

  NachimbongState _state = NachimbongState.disconnected;
  NachimbongState get state => _state;

  String? _error;
  String? get error => _error;

  BluetoothDevice? _device;
  BluetoothDevice? get device => _device;

  BluetoothCharacteristic? _rxChar;
  BluetoothCharacteristic? _txChar;

  /// Característica estándar de batería (180f/2a19), si el stick
  /// la expone. El comando propietario B2 nunca respondió en vivo.
  BluetoothCharacteristic? _batteryChar;
  StreamSubscription<List<int>>? _batterySub;

  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<List<int>>? _rxNotifySub;
  StreamSubscription<List<int>>? _txNotifySub;
  StreamSubscription<BluetoothConnectionState>? _connSub;

  List<ScanResult> _scanResults = [];
  List<ScanResult> get scanResults => List.unmodifiable(_scanResults);

  /// Valor crudo 180f/2a19: en vivo siempre reporta 100% aun con
  /// pilas muertas, así que solo queda en el registro BLE como no
  /// confiable. La UI muestra la estimación por tiempo de uso.
  int? _batteryLevel;
  int? get batteryLevel => _batteryLevel;

  /// Autonomía supuesta de un juego de pilas (3xAAA) con el LED
  /// encendido: 6 horas. Es una estimación, no una medición.
  static const int assumedBatterySeconds = 6 * 60 * 60;

  /// Segundos acumulados conectado con LED encendido, persistidos
  /// por MAC en SharedPreferences.
  int _batteryUsageSeconds = 0;
  String? _batteryUsageMac;
  Timer? _batteryUsageTimer;

  int get batteryUsageSeconds => _batteryUsageSeconds;
  double get batteryUsageHours => _batteryUsageSeconds / 3600.0;

  /// Porcentaje estimado según tiempo de uso acumulado.
  int get batteryEstimatePercent =>
      (100 * (1 - _batteryUsageSeconds / assumedBatterySeconds))
          .round()
          .clamp(0, 100);

  bool get batteryEstimateLow => batteryEstimatePercent < 20;

  String _batteryUsageKey(String mac) => 'battery_usage_seconds_$mac';

  Future<void> _loadBatteryUsage() async {
    final mac = connectedMac;
    if (mac == null) return;
    _batteryUsageMac = mac;
    try {
      final prefs = await SharedPreferences.getInstance();
      _batteryUsageSeconds = prefs.getInt(_batteryUsageKey(mac)) ?? 0;
    } catch (_) {
      _batteryUsageSeconds = 0;
    }
    _logLine('Batería estimada: $batteryEstimatePercent% '
        '(${batteryUsageHours.toStringAsFixed(1)} h de uso acumulado, '
        'suponiendo ~6 h por juego de pilas).');
    notifyListeners();
  }

  Future<void> _persistBatteryUsage() async {
    final mac = _batteryUsageMac;
    if (mac == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_batteryUsageKey(mac), _batteryUsageSeconds);
    } catch (_) {}
  }

  /// Cuenta tiempo solo conectado y con LED encendido.
  void _startBatteryUsageTracking() {
    _batteryUsageTimer?.cancel();
    _batteryUsageTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_state != NachimbongState.connected || !_ledOn) return;
      _batteryUsageSeconds += 30;
      _persistBatteryUsage();
      notifyListeners();
    });
  }

  void _stopBatteryUsageTracking() {
    _batteryUsageTimer?.cancel();
    _batteryUsageTimer = null;
    _persistBatteryUsage();
  }

  /// Pilas nuevas: reinicia el contador de uso de este lightstick.
  Future<void> resetBatteryEstimate() async {
    _batteryUsageSeconds = 0;
    await _persistBatteryUsage();
    _logLine('Batería estimada reiniciada (pilas nuevas).');
    notifyListeners();
  }

  final List<String> _log = [];
  List<String> get log => List.unmodifiable(_log);

  /// Opciones a mostrar mientras state == verifyingColor.
  List<ColorChoice> _verificationOptions = [];
  List<ColorChoice> get verificationOptions =>
      List.unmodifiable(_verificationOptions);

  Completer<List<int>>? _b4Completer;
  Completer<List<int>>? _b7Completer;
  Completer<List<int>>? _adCompleter;
  Completer<int>? _colorCompleter;

  /// Última trama AD recibida sin nadie esperándola. El stick
  /// responde casi al instante; si la respuesta llega antes de que
  /// la espera esté armada, se guarda aquí y _waitAdPaso la consume
  /// en vez de quedarse esperando hasta el timeout.
  List<int>? _bufferedAdFrame;

  bool _intentionalDisconnect = false;

  /// Si está activo, el próximo handshake pide verificación de
  /// color aunque el stick ya tenga PIN guardado. Lo consume el
  /// handshake al arrancar (se apaga solo).
  bool _forceColorVerification = false;

  /// MAC del dispositivo actual, para lightsticks guardados.
  String? get connectedMac => _device?.remoteId.str;

  /// Fuerza la verificación de color en la próxima conexión.
  void forceColorVerificationNextConnect() {
    _forceColorVerification = true;
    _logLine('Verificación de color forzada para la próxima conexión.');
  }

  /// Reaplica el preset actual cada 5 s: en vivo el stick se cae
  /// ~11-12 s después de entrar a controles (desconexión iniciada
  /// por él, código 0), así que el keep-alive va muy por debajo de
  /// ese plazo. La variante A5 02 es además la de verificación
  /// (preview) y podría apagarse sola tras un tiempo.
  Timer? _presetKeepAliveTimer;

  /// LED encendido según el último comando de control.
  bool _ledOn = false;

  /// true cuando el color actual es un preset fijo (no RGB, no
  /// show, no modo de efecto): solo ahí reaplica el keep-alive.
  bool _fixedPresetMode = false;

  /// true mientras el motor de shows/efectos manda colores: el
  /// keep-alive se calla para no pelear con el motor (sus envíos
  /// ya son la actividad que mantiene vivo al stick).
  bool _showActive = false;

  /// Diagnóstico por preset: en vivo los presets cálidos (1 Rojo,
  /// 5 Amarillo, 25 Fucsia; todos R=255) quedan SIN ACK y el stick
  /// se desconecta, mientras los fríos (10, 16, 20; R=0) responden
  /// bien. Conteo ACK/SIN ACK por preset en esta sesión de la app.
  final Map<int, ({int ack, int sinAck})> _presetAckCounts = {};

  int _a5RxCount = 0; // respuestas RX A5 vistas (auditoría color fijo)
  void setShowActive(bool active) => _showActive = active;

  /// Registro visible desde el motor de efectos.
  void logEffect(String message) => _logLine(message);

  /// true mientras corre el ciclo de reconexión automática.
  bool _reconnecting = false;

  // ADAPTER (UI actual): la pantalla distingue "Reconectando"
  // de "Conectando", muestra intento n/6, aviso de reinicio y
  // botón manual al agotar intentos. Solo expone estado del
  // ciclo estable; no cambia tiempos ni tramas.
  bool get isReconnecting => _reconnecting;
  int _reconnectAttempt = 0;
  int get reconnectAttempt => _reconnectAttempt;
  static const int reconnectMaxAttempts = 6;
  bool _reconnectExhausted = false;
  bool get reconnectExhausted => _reconnectExhausted;

  /// ADAPTER: reintento manual = volver a correr el ciclo
  /// estable de reconexión tal cual.
  Future<void> retryReconnect() async {
    if (_device == null || _connecting) return;
    _reconnectExhausted = false;
    _intentionalDisconnect = false;
    _logLine('Reintento manual de reconexión pedido por el usuario.');
    notifyListeners();
    await _scheduleReconnect();
  }

  /// ADAPTER: el aviso de reinicio lo pinta la UI durante la
  /// reconexión; el núcleo estable no produce este aviso.
  String? get resetHint => null;

  /// Guardia de vuelo único: una sola conexión a la vez. Sin esto,
  /// tocar el dispositivo dos veces lanzaba dos flujos de conexión
  /// concurrentes (discoverServices y setNotifyValue repetidos en el
  /// log) que se pisaban entre sí.
  bool _connecting = false;

  /// Cola de escrituras: todas las tramas salen en serie, nunca dos
  /// writeCharacteristic al mismo tiempo.
  Future<void> _writeChain = Future<void>.value();

  /// Último preset usado (por defecto rojo, preset 1; el 0 es
  /// blanco). El encendido lo reaplica en vez de dejar blanco total.
  int _lastPreset = 20;

  /// Color de la última verificación exitosa: es el color con
  /// el que se entra al conectar, como antes.
  int? _verificationPreset;

  /// Último brillo elegido en la UI (0-10). NO se manda: el A3
  /// nunca tuvo RX ni efecto visible en vivo y es sospechoso de
  /// las caídas ~11-12 s tras entrar a controles. Se guarda solo
  /// para cuando se confirme un comando de brillo que funcione.
  int _lastBrightness = 10;

  /// Último color RGB aplicado, para reaplicarlo tras encender.
  List<int> _lastRgb = const [0xE0, 0x11, 0x3A];

  /// Último preset y RGB conocidos; viven en el servicio para que
  /// sobrevivan entre pantallas y reconexiones.
  int get lastPreset => _lastPreset;
  List<int> get lastRgb => List.unmodifiable(_lastRgb);

  /// Coalescencia de color: la rueda y los shows pueden pedir
  /// decenas de colores por segundo; solo sale el preset más
  /// reciente, máximo 4 tramas A5 por segundo, para no inundar el
  /// enlace (la inundación de A9 precedía a las desconexiones).
  ({int preset, int r, int g, int b})? _pendingColor;
  Completer<void>? _pendingColorCompleter;
  Timer? _colorFlushTimer;
  DateTime _lastColorSentAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Último preset que de verdad salió por A5 (encendido, preset,
  /// rueda o show). La rueda solo manda cuando el preset más
  /// cercano cambia respecto a este. null = el stick no está en un
  /// preset conocido (apagado o modo de efecto).
  int? _currentPresetSent;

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
      _scanResults =
          results.where((r) => r.device.platformName == deviceName).toList();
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
    // Vuelo único: si ya hay una conexión en curso o establecida,
    // ignorar toques extra en vez de lanzar otro flujo en paralelo.
    if (_connecting ||
        _state == NachimbongState.connecting ||
        _state == NachimbongState.handshaking ||
        _state == NachimbongState.verifyingColor ||
        _state == NachimbongState.connected) {
      _logLine('Ya hay una conexión en curso; toque ignorado.');
      return;
    }
    _connecting = true;
    try {
      await stopScan();
      _device = device;
      _intentionalDisconnect = false;
      _reconnecting = false;
      _error = null;
      await _connectAndHandshake(device);
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      _logLine('Error: $_error');
      _intentionalDisconnect = true;
      await _cleanupConnection();
      _setState(NachimbongState.error);
    } finally {
      _connecting = false;
    }
  }

  /// Conexión rápida a un lightstick guardado, directo por su MAC
  /// sin esperar al escaneo. Pasa por la misma guardia de vuelo
  /// único y el mismo handshake que la conexión normal.
  Future<void> connectByMac(String mac) {
    return connect(BluetoothDevice.fromId(mac));
  }

  /// Conexión GATT completa + handshake + encendido. Se usa tanto en
  /// la conexión inicial como en cada intento de reconexión.
  Future<void> _connectAndHandshake(BluetoothDevice device) async {
    _setState(NachimbongState.connecting);
    _logLine('Conectando a ${device.platformName} (${device.remoteId})...');

    _connSub?.cancel();
    _connSub = device.connectionState.listen((s) {
      if (s != BluetoothConnectionState.disconnected) return;
      if (_intentionalDisconnect || _reconnecting) return;
      if (_state == NachimbongState.connected) {
        // Caída inesperada ya conectado: reconectar solo.
        final reason = device.disconnectReason;
        _logLine('Se perdió la conexión con el lightstick.'
            '${reason == null ? '' : ' Motivo: código ${reason.code}'
                '${reason.description == null ? '' : ' (${reason.description})'}'}');
        _failPending();
        _scheduleReconnect();
      } else if (_state != NachimbongState.disconnected &&
          _state != NachimbongState.error) {
        _logLine('El lightstick se desconectó.');
        _failPending();
        _setState(NachimbongState.disconnected);
      }
    });

    // Sin pedir MTU grande: la app oficial nunca lo pide y el
    // firmware del V1 espera el MTU por defecto (23). Pasar
    // mtu: null evita la negociación a 512 de flutter_blue_plus.
    await device.connect(timeout: const Duration(seconds: 15), mtu: null);
    _logLine('Conectado. Descubriendo servicios...');

    // Sin pedir prioridad de conexión alta: la app oficial no la
    // pide y el intervalo corto puede saturar al firmware.

    await _logBondState(device);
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

    _batteryChar = null;
    for (final service in services) {
      if (!service.uuid.str.toLowerCase().contains('180f')) continue;
      for (final c in service.characteristics) {
        if (c.uuid.str.toLowerCase().contains('2a19')) _batteryChar = c;
      }
    }

    // Notificaciones en AMBAS características, como hace la app
    // oficial al escribir: no sabemos por cuál responde el stick.
    await _enableNotifications(_rxChar!, isRx: true);
    await _enableNotifications(_txChar!, isRx: false);

    // La app oficial espera unos segundos tras activar
    // notificaciones antes de mandar comandos.
    _logLine('Esperando a que el lightstick esté listo...');
    await Future.delayed(const Duration(milliseconds: 2500));

    // Lectura inicial de TX: despierta el canal de respuestas.
    try {
      final value = await _txChar!.read();
      _logLine('Lectura inicial 92a5: ${_hex(value)}');
    } catch (e) {
      _logLine('Lectura inicial 92a5 falló: $e');
    }

    await _warmupB4();
    await _doHandshake();

    // La verificación de color apaga el LED (A2) antes del registro
    // AD y nadie lo volvía a prender: el stick quedaba oscuro y el
    // RGB directo no lo volvía a prender. Prenderlo aquí, siempre.
    // Darle un respiro al stick tras el AD antes del primer comando
    // de control: mandar todo pegado hacía que ignorara el encendido
    // y quedara apagado tras el destello azul de conexión.
    // Las notificaciones de 92a4 y 92a5 quedan ACTIVAS toda la
    // conexión: en vivo todas las respuestas (B4, B7, AD, A5, A2)
    // llegaron por 92a4, y al apagar su CCCD dejaron de llegar
    // (incluida la batería B2). La app oficial solo activa el CCCD
    // de 92a5, pero la evidencia en vivo manda sobre la oficial.
    _logLine('Notificaciones 92a4 y 92a5 activas toda la conexión.');

    _logLine('Handshake listo. Prendiendo el lightstick...');
    await Future.delayed(const Duration(seconds: 1));
    if (_reconnecting && !_ledOn) {
      // Reconexión con el LED apagado por el usuario: no prenderlo.
      _logLine('Estado restaurado: LED apagado, como estaba.');
    } else {
      // powerOn reaplica el último preset del usuario: tras una
      // caída el stick vuelve a blanco, y esto lo regresa solo a
      // su color sin que toque nada.
      // Nunca reaplicar rojo/naranja/ámbar al conectar o
      // reconectar: en vivo dejan el stick bloqueado en ese
      // color y sin poder reconectar. Se entra con el color
      // de verificación; el usuario elige otro ya conectado.
      var restorePreset = _lastPreset;
      if (restorePreset == 1 || restorePreset == 2 || restorePreset == 3) {
        // Se entra con el color de verificación, como antes;
        // azul solo si nunca hubo verificación en esta sesión.
        restorePreset = _verificationPreset ?? 20;
        _logLine('Estado restaurado: el último preset era cálido '
            'y no se reaplica al conectar para no bloquear el '
            'stick; se entra con el color de verificación '
            '($restorePreset, ${presets[restorePreset].name}).');
      }
      await powerOn(preset: restorePreset);
      if (_reconnecting) {
        _logLine('Estado restaurado: preset $_lastPreset '
            '(${presets[_lastPreset].name}) reaplicado tras reconectar.');
      }
    }
    // Batería por el servicio estándar 180f/2a19 (lectura +
    // notificaciones). Sin tramas B2: nunca respondieron en vivo.
    await _initBattery();

    _setState(NachimbongState.connected);
    _logLine('¡Emparejado! Listo para controlar.');
    await _loadBatteryUsage();
    _startBatteryUsageTracking();
    _startKeepAlive();
  }

  /// Lee el nivel de batería del servicio estándar (180f/2a19) y
  /// se suscribe a sus notificaciones. Si no existe o la lectura
  /// falla, la UI muestra "Batería: —" y queda en el registro.
  Future<void> _initBattery() async {
    final char = _batteryChar;
    if (char == null) {
      _logLine('Batería: el lightstick no expone 180f/2a19.');
      return;
    }
    void apply(List<int> value) {
      if (value.isEmpty) return;
      _batteryLevel = value.first.clamp(0, 100);
      _logLine('Batería (180f, no confiable): $_batteryLevel%');
      notifyListeners();
    }

    try {
      await _batterySub?.cancel();
      _batterySub = char.onValueReceived.listen(apply);
      if (char.properties.notify) await char.setNotifyValue(true);
      apply(await char.read());
    } catch (e) {
      _logLine('Batería: no se pudo leer 180f/2a19 ($e).');
    }
  }

  /// Heartbeat cada 4 s reaplicando el preset actual. (El sondeo
  /// de batería B2 se quitó: nunca respondió en vivo. El A3 de
  /// brillo también: sin RX ni efecto, y sospechoso de las
  /// caídas.) En vivo el stick se desconecta solo ~11-12 s tras
  /// entrar a controles; reaplicar el preset cada 4 s mantiene
  /// actividad de control muy por debajo de ese plazo. Aplica con
  /// LED encendido en preset/rueda/show (todo pasa por A5 02);
  /// apagado no se toca nada y con el motor de efectos activo
  /// tampoco (él ya manda la actividad que lo mantiene vivo).
  void _startKeepAlive() {
    _presetKeepAliveTimer?.cancel();
    _presetKeepAliveTimer =
        Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_state != NachimbongState.connected) return;
      if (!_ledOn || !_fixedPresetMode || _showActive) return;
      final preset = _currentPresetSent ?? _lastPreset;
      try {
        _logLine('Heartbeat: reaplicando preset $preset '
            '(${presets[preset].name}).');
        final acked = await _sendPresetFrame(preset, quiet: true);
        if (!acked) {
          _logLine('Heartbeat: preset $preset SIN ACK; '
              'la conexión puede estar cayéndose.');
        }
      } catch (e) {
        _logLine('Keep-alive de preset falló: $e');
      }
    });
  }

  /// Reconexión automática tras una caída inesperada, con backoff
  /// 1/2/4/8/15/30 s (6 intentos): la conexión de este modelo se
  /// cae fácil incluso en la app oficial, así que se asume la
  /// caída y se recupera solo. En vivo, tras caerse el stick
  /// dejaba de anunciarse y conectar directo fallaba con
  /// android-code 133; por eso cada intento escanea 4 s buscando
  /// el MAC antes de conectar. La desconexión manual o autónoma
  /// nunca llega aquí.
  Future<void> _scheduleReconnect() async {
    // La reconexión comparte la guardia de vuelo único con la
    // conexión manual: nunca corren dos flujos a la vez.
    if (_reconnecting || _connecting) return;
    _connecting = true;
    try {
      await _reconnectLoop();
    } finally {
      _connecting = false;
    }
  }

  Future<void> _reconnectLoop() async {
    final device = _device;
    if (device == null) return;
    _reconnecting = true;
    _reconnectExhausted = false; // ADAPTER: estado UI
    _stopKeepAlive();
    const waits = [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
      Duration(seconds: 30),
    ];
    for (var attempt = 1; attempt <= waits.length; attempt++) {
      _reconnectAttempt = attempt; // ADAPTER: estado UI
      if (_intentionalDisconnect) break;
      _logLine('Desconexión detectada. Reintentando conexión en '
          '${waits[attempt - 1].inSeconds} s '
          '(intento $attempt de ${waits.length})...');
      _setState(NachimbongState.connecting);
      await Future.delayed(waits[attempt - 1]);
      if (_intentionalDisconnect) break;

      // Escaneo breve: si el stick no se anuncia, conectar directo
      // solo quema el intento con error 133.
      final seen = await _scanForMac(device.remoteId.str);
      if (_intentionalDisconnect) break;
      if (!seen) {
        _logLine('El lightstick no se anunció en el escaneo '
            '(intento $attempt).');
        continue;
      }
      _logLine('Lightstick visible de nuevo; reconectando...');
      try {
        // Limpiar suscripciones viejas sin perder el dispositivo ni
        // el registro.
        await _rxNotifySub?.cancel();
        await _txNotifySub?.cancel();
        _rxNotifySub = null;
        _txNotifySub = null;
        _rxChar = null;
        _txChar = null;
        await _connectAndHandshake(device);
        _reconnecting = false;
        _reconnectAttempt = 0; // ADAPTER: estado UI
        _logLine('Reconexión exitosa.');
        return;
      } catch (e) {
        _logLine('Intento $attempt de reconexión falló: '
            '${e.toString().replaceFirst('Exception: ', '')}');
      }
    }
    _reconnecting = false;
    _reconnectAttempt = 0; // ADAPTER: estado UI
    if (!_intentionalDisconnect) {
      _reconnectExhausted = true; // ADAPTER: estado UI
      _error = 'Se perdió la conexión y no se pudo reconectar. '
          'Revisa que el interruptor físico del lightstick esté '
          'prendido y que las baterías tengan carga, acércalo y '
          'búscalo de nuevo.';
      _logLine('Error: $_error');
      await _cleanupConnection();
      _setState(NachimbongState.error);
    }
  }

  /// Escanea 4 s buscando un MAC concreto. true si se anunció.
  /// Si el escaneo mismo falla, devuelve true para intentar la
  /// conexión igual en vez de bloquear la reconexión.
  Future<bool> _scanForMac(String mac) async {
    _logLine('Buscando el lightstick antes de reconectar...');
    var seen = false;
    StreamSubscription<List<ScanResult>>? sub;
    try {
      sub = FlutterBluePlus.scanResults.listen((results) {
        for (final r in results) {
          if (r.device.remoteId.str.toUpperCase() == mac.toUpperCase()) {
            seen = true;
          }
        }
      });
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 4),
        withNames: [deviceName],
      );
      // startScan con timeout regresa al arrancar; esperar la
      // ventana completa de escaneo.
      await Future.delayed(const Duration(seconds: 4));
    } catch (e) {
      _logLine('Escaneo previo a reconexión falló: $e');
      return true;
    } finally {
      await sub?.cancel();
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
    }
    return seen;
  }

  void _stopKeepAlive() {
    _presetKeepAliveTimer?.cancel();
    _presetKeepAliveTimer = null;
  }

  /// Registra el estado de vínculo (bond) sin crear ninguno: la app
  /// oficial trabaja sin bonding y lo quita activamente.
  Future<void> _logBondState(BluetoothDevice device) async {
    try {
      final bond =
          await device.bondState.first.timeout(const Duration(seconds: 2));
      _logLine('Estado de vínculo (bond): $bond');
    } catch (e) {
      _logLine('No se pudo leer el estado de vínculo: $e');
    }
  }

  /// Se suscribe a una característica y activa sus notificaciones si
  /// las soporta. Suscribirse ANTES de activar para no perder tramas.
  Future<void> _enableNotifications(
    BluetoothCharacteristic char, {
    required bool isRx,
  }) async {
    final label = _shortUuid(char.uuid);
    final sub = char.onValueReceived.listen(
      (data) => _onNotification(data, label),
    );
    if (isRx) {
      await _rxNotifySub?.cancel();
      _rxNotifySub = sub;
    } else {
      await _txNotifySub?.cancel();
      _txNotifySub = sub;
    }

    final props = char.properties;
    if (!props.notify && !props.indicate) {
      _logLine('La característica $label no soporta notificaciones.');
      return;
    }
    try {
      await char.setNotifyValue(true);
      _logLine('Notificaciones activadas en $label.');
    } catch (e) {
      _logLine('No se pudieron activar notificaciones en $label: $e');
    }
  }

  /// Calentamiento B4: la app oficial recibe la versión de firmware
  /// antes de pedir el B7. Si no responde, se sigue igual con el B7.
  Future<void> _warmupB4() async {
    _b4Completer = Completer<List<int>>();
    _logLine('→ B4: pedir versión de firmware');
    try {
      await _write([0xFF, 0xB4, 0x00, 0xFF]);
    } catch (e) {
      _logLine('No se pudo enviar el B4: $e');
      _b4Completer = null;
      return;
    }
    final frame = await _b4Completer!.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => <int>[],
    );
    _b4Completer = null;
    if (frame.isEmpty) {
      _logLine('Sin respuesta al B4; sigo con el B7.');
    } else {
      _logLine('Respuesta B4 recibida; sigo con el B7.');
    }
  }

  /// Handshake completo: B7 para leer el PIN guardado y, según el caso,
  /// confirmación directa o verificación de color + registro AD.
  Future<void> _doHandshake() async {
    _bufferedAdFrame = null;
    _setState(NachimbongState.handshaking);
    await Future.delayed(const Duration(seconds: 1));

    final b7 = await _requestB7();
    final pin1 = b7.length > 10 ? b7[10] : 0;
    final pin2 = b7.length > 11 ? b7[11] : 0;
    _logLine('PIN guardado en el lightstick: $pin1 $pin2');

    // La verificación forzada se consume aquí: corre la de color
    // aunque ya haya PIN, y no se repite en conexiones siguientes.
    final forceVerification = _forceColorVerification;
    _forceColorVerification = false;
    if (forceVerification) {
      _logLine('Verificación de color forzada: se ignora el PIN guardado.');
    }

    if (!forceVerification && (pin1 != 0 || pin2 != 0)) {
      // Ya tiene PIN: confirmar directo con el PIN leído del B7.
      await Future.delayed(const Duration(seconds: 1));
      _logLine('→ AD: confirmar PIN guardado');
      await _sendAdAndWaitPaso([0xFF, 0xAD, 0x03, 0x02, pin1, pin2, 0xFF], 2);
      _logLine('Handshake AD completo.');
      await _rememberPin(pin1, pin2);
      return;
    }

    // PIN 0 0: NUNCA confirmar un PIN recordado en la app.
    // En vivo eso dejaba la sesión sin autorizar: entraba sin
    // pedir colores, se caía a reconectar y el stick quedaba
    // bloqueado en rojo. Flujo oficial: verificación de color
    // completa y registro AD nuevo, siempre.
    if (pin1 == 0 && pin2 == 0) {
      _logLine('El stick reporta PIN 0 0: verificación de color '
          'completa, sin confirmar PIN recordado.');
    }

    // Sin PIN: verificación de color, como la app oficial.
    // Preview solo con colores fríos (verde/azul): el rojo y el
    // ámbar han bloqueado el stick en vivo, ni en verificación.
    final coldChoices =
        colorChoices.where((c) => c.preset == 10 || c.preset == 20).toList();
    // Alternar: nunca repetir el color de la verificación
    // anterior (en vivo salía siempre azul); entre verde y azul
    // se elige al azar excluyendo el último usado.
    final options =
        coldChoices.where((c) => c.preset != _verificationPreset).toList();
    final pool = options.isEmpty ? coldChoices : options;
    final target = pool[Random().nextInt(pool.length)];
    _logLine('Verificación: color elegido ${target.name} '
        '(preset ${target.preset}).');
    _lastPreset = target.preset;
    _lastRgb = [
      (target.argb >> 16) & 0xFF,
      (target.argb >> 8) & 0xFF,
      target.argb & 0xFF,
    ];
    _verificationOptions = List.of(colorChoices);
    _colorCompleter = Completer<int>();
    _setState(NachimbongState.verifyingColor);
    _logLine('Verificación de color: el lightstick va a prender de un '
        'color, toca ese color en pantalla.');
    await _sendPresetFrame(target.preset);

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

    _verificationPreset = target.preset;
    _setState(NachimbongState.handshaking);
    _logLine('Color correcto. Registrando PIN nuevo...');
    await Future.delayed(const Duration(seconds: 2));
    _logLine('→ AD: registrar PIN');
    final reg =
        await _sendAdAndWaitPaso([0xFF, 0xAD, 0x03, 0x01, 0x00, 0x00, 0xFF], 1);
    final newPin1 = reg.length > 5 ? reg[5] : 0;
    final newPin2 = reg.length > 6 ? reg[6] : 0;
    _logLine('PIN nuevo recibido: $newPin1 $newPin2');

    await Future.delayed(const Duration(seconds: 1));
    _logLine('→ AD: confirmar PIN nuevo');
    await _sendAdAndWaitPaso(
        [0xFF, 0xAD, 0x03, 0x02, newPin1, newPin2, 0xFF], 2);
    _logLine('Handshake AD completo.');
    await _rememberPin(newPin1, newPin2);
  }

  /// Guarda el PIN del handshake exitoso: en memoria para el
  /// diálogo de guardar y en el almacén si ya estaba guardado.
  Future<void> _rememberPin(int pin1, int pin2) async {
    _lastPin1 = pin1;
    _lastPin2 = pin2;
    final store = _savedDevices;
    final mac = connectedMac;
    if (store == null || mac == null) return;
    try {
      if (!store.loaded) await store.load();
      await store.savePin(mac, pin1, pin2);
    } catch (e) {
      _logLine('No se pudo recordar el PIN: $e');
    }
  }

  /// Envía B7 y espera la respuesta; hasta 3 intentos, con 3 s
  /// de pausa entre cada uno.
  Future<List<int>> _requestB7() async {
    for (var attempt = 1; attempt <= 3; attempt++) {
      if (attempt > 1) {
        await Future.delayed(const Duration(seconds: 3));
      }
      _b7Completer = Completer<List<int>>();
      _logLine('→ B7: pedir versión y PIN guardado (intento $attempt)');
      await _write([0xFF, 0xB7, 0x00, 0xFF]);
      final frame = await _b7Completer!.future.timeout(
        const Duration(seconds: 6),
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

  /// Envía una trama AD y espera la respuesta con el paso indicado.
  ///
  /// El completer se arma ANTES de escribir, igual que en
  /// _requestB7: el stick responde casi al instante y, si la espera
  /// se crea después de escribir, la respuesta llega sin nadie
  /// esperándola, se pierde y el handshake "tarda demasiado" aunque
  /// en realidad salió bien.
  Future<List<int>> _sendAdAndWaitPaso(List<int> frame, int paso,
      {Duration timeout = const Duration(seconds: 10)}) async {
    _bufferedAdFrame = null;
    _adCompleter = Completer<List<int>>();
    try {
      await _write(frame);
    } catch (_) {
      _adCompleter = null;
      rethrow;
    }
    return _waitAdPaso(paso, timeout: timeout);
  }

  /// Espera una respuesta AD con el paso indicado. La espera debe
  /// venir armada desde _sendAdAndWaitPaso; si la respuesta llegó
  /// antes de armarla, se consume la trama guardada en
  /// _bufferedAdFrame.
  ///
  /// Trama AD de respuesta: [FF, AD, len, resultado, paso, pin1,
  /// pin2, checksum]. Ojo: el último byte es un checksum, NO 0xFF
  /// (en vivo se vio B0; igual B4 termina en 46 y B7 en A9), así
  /// que nunca se valida ese byte. resultado 1 = ok; 0, 2 o 3 =
  /// rechazo del lightstick.
  Future<List<int>> _waitAdPaso(int paso,
      {Duration timeout = const Duration(seconds: 10)}) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      List<int> frame;
      final buffered = _bufferedAdFrame;
      if (buffered != null) {
        _bufferedAdFrame = null;
        frame = buffered;
      } else {
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) {
          throw Exception('El handshake tardó demasiado. Inténtalo de nuevo '
              'con el lightstick cerca y prendido.');
        }
        // Reusar la espera armada antes de escribir; solo crear una
        // nueva al seguir esperando tras una respuesta de otro paso.
        _adCompleter ??= Completer<List<int>>();
        frame = await _adCompleter!.future.timeout(
          remaining,
          onTimeout: () => <int>[],
        );
        _adCompleter = null;
        if (frame.isEmpty) {
          throw Exception('El handshake tardó demasiado. Inténtalo de nuevo '
              'con el lightstick cerca y prendido.');
        }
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

  /// Modo nativo autónomo A4: manda el efecto de fábrica
  /// (1 Party, 2 Therapy, 4 Candle, 5 Two Color, 6 Rainbow) y
  /// desconecta a propósito, dejando el efecto corriendo en el
  /// firmware del lightstick sin depender de la conexión.
  /// Experimental: en pruebas anteriores las A4 envenenaron la
  /// sesión (el stick dejó de responder a comandos siguientes),
  /// pero aquí ya no se manda nada después, que es justo el uso
  /// que falta probar. No dispara auto-reconexión.
  Future<void> startAutonomousMode(int mode, String name) async {
    if (_state != NachimbongState.connected) {
      throw StateError('No conectado al lightstick.');
    }
    _logLine('→ Modo autónomo A4: $name (FF A4 01 $mode FF). '
        'Desconectando a propósito; el efecto queda corriendo '
        'en el lightstick.');
    await _write([0xFF, 0xA4, 0x01, mode & 0xFF, 0xFF]);
    // Darle un respiro para que arranque el efecto antes de soltar.
    await Future.delayed(const Duration(milliseconds: 800));
    _intentionalDisconnect = true;
    _reconnecting = false;
    _stopKeepAlive();
    await _cleanupConnection();
    _setState(NachimbongState.disconnected);
    _logLine('Desconectado a propósito (modo autónomo $name). '
        'Sin auto-reconexión.');
  }

  Future<void> disconnect() async {
    // Manual: nunca dispara la reconexión automática.
    _intentionalDisconnect = true;
    _reconnecting = false;
    _stopKeepAlive();
    await _cleanupConnection();
    _setState(NachimbongState.disconnected);
  }

  /// Borra el registro solo cuando el usuario lo pide con el botón.
  /// El registro NO se limpia solo al escanear, desconectar ni
  /// reconectar; solo lo limita el tope de 2000 líneas.
  void clearLog() {
    _log.clear();
    notifyListeners();
  }

  /// Completa los futuros pendientes con valores centinela para que
  /// nadie se quede esperando tras una desconexión.
  void _failPending() {
    final b4 = _b4Completer;
    if (b4 != null && !b4.isCompleted) b4.complete(<int>[]);
    final b7 = _b7Completer;
    if (b7 != null && !b7.isCompleted) b7.complete(<int>[]);
    final ad = _adCompleter;
    if (ad != null && !ad.isCompleted) ad.complete(<int>[]);
    final color = _colorCompleter;
    if (color != null && !color.isCompleted) color.complete(-1);
  }

  Future<void> _cleanupConnection() async {
    _stopBatteryUsageTracking();
    _stopKeepAlive();
    _cancelPendingRgb();
    _bufferedAdFrame = null;
    _failPending();
    await _rxNotifySub?.cancel();
    await _txNotifySub?.cancel();
    await _connSub?.cancel();
    await _batterySub?.cancel();
    _rxNotifySub = null;
    _txNotifySub = null;
    _connSub = null;
    _batterySub = null;
    _batteryChar = null;
    try {
      await _device?.disconnect();
    } catch (_) {}
    _device = null;
    _rxChar = null;
    _txChar = null;
    _batteryLevel = null;
    _currentPresetSent = null;
    _verificationOptions = [];
  }

  // ---------------- Respuestas del stick ----------------

  void _onNotification(List<int> data, String source) {
    _logLine('← RX [$source]: ${_hex(data)}');
    if (data.length < 2) return;
    final opcode = data[1];
    if (opcode == 0xA5) _a5RxCount++;

    if (opcode == 0xB7) {
      final completer = _b7Completer;
      if (completer != null && !completer.isCompleted) {
        completer.complete(data);
      }
    } else if (opcode == 0xAD) {
      final completer = _adCompleter;
      if (completer != null && !completer.isCompleted) {
        completer.complete(data);
      } else {
        // Llegó sin nadie esperando: guardarla para que
        // _waitAdPaso la consuma en vez de perderla.
        _bufferedAdFrame = data;
      }
    } else if (opcode == 0xB4) {
      _logLine('Versión firmware: $data');
      final completer = _b4Completer;
      if (completer != null && !completer.isCompleted) {
        completer.complete(data);
      }
    }
  }

  // ---------------- Comandos de control ----------------

  /// Enciende el LED reaplicando el último preset (o el indicado).
  /// Sin A3 de brillo: nunca respondió ni tuvo efecto en vivo.
  /// El preset 0 de la app oficial es blanco total, por eso aquí se
  /// usa el último color en vez del 0: encender nunca debe dejar el
  /// stick en blanco salvo que el usuario haya elegido blanco.
  Future<void> powerOn({int? preset}) async {
    var p = preset ?? _lastPreset;
    if (p == 2) p = 3; // el 2 prende verde; naranja real = 3
    _lastPreset = p;
    _cancelPendingRgb();
    // Solo A5, sin A3 ni A9 después. OJO con el último byte del
    // A5: la app oficial usa 01 en doLedOn/doColor y 02 solo en el
    // preview de verificación, pero en vivo la variante 01 NUNCA
    // prendió un color y la 02 sí (azul de verificación, con RX
    // FF A5 03 01 02 ...). Este firmware responde a la 02: se usa
    // esa para preset y encendido.
    _ledOn = true;
    _fixedPresetMode = true;
    _currentPresetSent = p;
    _logLine('→ Encender LED (preset $p, variante 02)');
    await _sendPresetFrame(p);
  }

  /// Apaga el LED.
  Future<void> powerOff() async {
    _ledOn = false;
    _fixedPresetMode = false;
    _currentPresetSent = null;
    _cancelPendingRgb();
    _logLine('→ Apagar LED');
    await _write([0xFF, 0xA2, 0x00, 0xFF]); // trama oficial completa
  }

  /// Color pedido por la rueda o un show (0-255 por canal).
  ///
  /// El RGB directo A9 nunca tuvo efecto en este firmware (ni RX ni
  /// cambio de color, con o sin A3 después), así que el color se
  /// mapea al preset A5 más cercano de la tabla real y se manda la
  /// variante 02, la única probada en vivo. Solo sale trama cuando
  /// el preset más cercano cambia, máximo 4 por segundo con
  /// coalescencia: arrastrar la rueda o correr un show ya no
  /// inunda el enlace.
  Future<void> setRgb(int r, int g, int b) {
    _ledOn = true;
    _fixedPresetMode = true;
    _lastRgb = [r & 0xFF, g & 0xFF, b & 0xFF];
    final preset = nearestPreset(r, g, b);
    _lastPreset = preset;
    if (preset == _currentPresetSent && _pendingColor == null) {
      // El stick ya está en ese preset: nada que mandar.
      return Future<void>.value();
    }
    _pendingColor = (preset: preset, r: r & 0xFF, g: g & 0xFF, b: b & 0xFF);
    final completer = _pendingColorCompleter ??= Completer<void>();
    _scheduleColorFlush();
    return completer.future;
  }

  /// Preset de la tabla real más cercano a un RGB, por distancia
  /// ponderada (el ojo pesa más el verde que el rojo y el azul).
  static int nearestPreset(int r, int g, int b) {
    var best = 0;
    var bestDistance = double.infinity;
    for (final preset in presets) {
      final dr = r - ((preset.argb >> 16) & 0xFF);
      final dg = g - ((preset.argb >> 8) & 0xFF);
      final db = b - (preset.argb & 0xFF);
      final distance = 0.30 * dr * dr + 0.59 * dg * dg + 0.11 * db * db;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = preset.preset;
      }
    }
    // El preset 2 (naranja en la tabla oficial) prende verde en
    // este firmware (clase preset % 4 = 2, la del verde); el
    // naranja real es la clase 3. Todo RGB que caiga en el 2
    // (rueda, degradado, dos colores, música, terapia) sale
    // como preset 3 para que se vea naranja.
    return best == 2 ? 3 : best;
  }

  void _scheduleColorFlush() {
    if (_colorFlushTimer != null) return;
    final sinceLast = DateTime.now().difference(_lastColorSentAt);
    const minGap = Duration(milliseconds: 250);
    final wait = sinceLast >= minGap ? Duration.zero : minGap - sinceLast;
    _colorFlushTimer = Timer(wait, () async {
      _colorFlushTimer = null;
      final pending = _pendingColor;
      final completer = _pendingColorCompleter;
      _pendingColor = null;
      _pendingColorCompleter = null;
      if (pending == null || pending.preset == _currentPresetSent) {
        completer?.complete();
        return;
      }
      _lastColorSentAt = DateTime.now();
      _currentPresetSent = pending.preset;
      _logLine('→ RGB (${pending.r}, ${pending.g}, ${pending.b}) '
          '→ preset ${pending.preset} '
          '(${presets[pending.preset].name}, variante 02)');
      // Esperar a que la escritura termine antes de liberar al
      // show: liberar antes apilaba tramas en la cadena de
      // escritura sin límite (Party/Gradient en vivo: pasos
      // encolados tras un SIN ACK de 2 s y ráfaga de fallos al
      // desconectar). El slot pendiente es único: un paso nuevo
      // reemplaza al que espera, nunca se apila. En show el
      // timeout es 500 ms para que la cola nunca se bloquee 2 s.
      try {
        await _sendPresetFrame(pending.preset,
            timeout: _showActive
                ? const Duration(milliseconds: 500)
                : const Duration(seconds: 2));
      } catch (e) {
        if (_state == NachimbongState.connected) {
          _logLine('Escritura de color falló: $e');
        }
      }
      completer?.complete();
      // Si mientras salía llegó otro color, programar su salida.
      if (_pendingColor != null) _scheduleColorFlush();
    });
  }

  /// Descarta el color pendiente: un comando más nuevo (encender,
  /// apagar, preset, modo) manda sobre el color en espera.
  void _cancelPendingRgb() {
    _colorFlushTimer?.cancel();
    _colorFlushTimer = null;
    _pendingColor = null;
    final completer = _pendingColorCompleter;
    _pendingColorCompleter = null;
    if (completer != null && !completer.isCompleted) completer.complete();
  }

  /// Color preset del slider (índice 0-27). [rgb] es el color
  /// aproximado en pantalla, para reaplicarlo al encender.
  Future<void> setPreset(int index, {List<int>? rgb}) async {
    // Preset 2 prende verde en vivo; naranja real = preset 3.
    if (index == 2) index = 3;
    _cancelPendingRgb();
    _lastPreset = index;
    if (rgb != null && rgb.length == 3) {
      _lastRgb = [rgb[0] & 0xFF, rgb[1] & 0xFF, rgb[2] & 0xFF];
    }
    _ledOn = true;
    _fixedPresetMode = true;
    _currentPresetSent = index;
    // Variante 02: la única que ha prendido color en vivo (ver
    // powerOn). La oficial usa 01 en doColor; aquí no funcionó.
    _logLine('→ Color preset $index (variante 02)');
    await _sendPresetFrame(index, auditRx: true);
  }

  /// Brillo 0-10 (comando A3 oficial FF A3 01 <nivel> FF).
  /// Respiración y Música lo usan; sin línea de registro por
  /// nivel para no inundar el log (la TX sí queda registrada).
  Future<void> setBrightness(int level) async {
    _lastBrightness = level.clamp(0, 10);
    await _write([0xFF, 0xA3, 0x01, _lastBrightness, 0xFF],
        timeout: const Duration(milliseconds: 500));
  }

  /// Reinicia el lightstick.
  Future<void> reset() async {
    await _write([0xFF, 0xB3, 0x00, 0xFF]);
  }

  // ---------------- Utilidades ----------------

  /// Encola la trama: todas las escrituras salen en serie con una
  /// pausa de 100 ms entre cada una, nunca en paralelo. La pausa
  /// era de 40 ms; se subió porque las caídas llegaban segundos
  /// después de ráfagas de comandos.
  /// true si la escritura recibió ACK de GATT; false si quedó
  /// SIN ACK (timeout de 2 s).
  Future<bool> _write(List<int> bytes,
      {Duration timeout = const Duration(seconds: 2)}) {
    final task = _writeChain.then((_) async {
      final acked = await _writeNow(bytes, timeout: timeout);
      await Future.delayed(const Duration(milliseconds: 100));
      return acked;
    });
    // La cadena sigue aunque esta escritura falle; el error sí llega
    // a quien llamó a _write.
    _writeChain = task.then<void>((_) {}, onError: (_) {});
    return task;
  }

  Future<bool> _writeNow(List<int> bytes,
      {Duration timeout = const Duration(seconds: 2)}) async {
    // Enlace caído: descartar en silencio. Las tramas de show que
    // quedaban en la cadena tras desconectar salían como ráfaga
    // de 'device is not connected' en el registro.
    if (_state == NachimbongState.disconnected ||
        _state == NachimbongState.error ||
        _state == NachimbongState.scanning) {
      return false;
    }
    if (_rxChar == null) throw StateError('No conectado al lightstick.');
    final props = _rxChar!.properties;
    // Escritura CON respuesta, como la app oficial:
    // writeRXCharacteristic nunca cambia el tipo de escritura, así
    // que Android usa WRITE_TYPE_DEFAULT (con confirmación GATT).
    // Preferir sin respuesta hacía que el stick ignorara los
    // comandos de control. Cada trama TX queda en el registro con
    // su duración: en vivo una escritura sin ack atoró la cola
    // segundos (mapeos registrados a las :51, TX hasta las :55),
    // así que hay timeout de 2 s y la cola sigue aunque una
    // escritura se quede colgada.
    final bool withoutResponse;
    final String kind;
    if (props.write) {
      withoutResponse = false;
      kind = 'con respuesta';
    } else if (props.writeWithoutResponse) {
      withoutResponse = true;
      kind = 'sin respuesta, único tipo';
    } else {
      throw StateError('La característica 92a4 no permite escribir.');
    }
    final watch = Stopwatch()..start();
    try {
      await _rxChar!
          .write(bytes, withoutResponse: withoutResponse)
          .timeout(timeout);
      _logLine('→ TX: ${_hex(bytes)} ($kind, ${watch.elapsedMilliseconds} ms)');
      return true;
    } on TimeoutException {
      _logLine('→ TX: ${_hex(bytes)} ($kind, SIN ACK en '
          '${timeout.inMilliseconds} ms; la cola sigue)');
      return false;
    }
  }

  /// Manda un preset A5 y registra el conteo ACK/SIN ACK de ese
  /// preset en la sesión.
  Future<bool> _sendPresetFrame(int preset,
      {int variant = 0x02,
      bool quiet = false,
      bool auditRx = false,
      Duration timeout = const Duration(seconds: 2)}) async {
    final rxBefore = _a5RxCount;
    final acked = await _write([0xFF, 0xA5, 0x02, preset & 0xFF, variant, 0xFF],
        timeout: timeout);
    if (auditRx) {
      // Color fijo desde el aro: dar 400 ms a la respuesta RX A5
      // y registrar si llegó (rojo/naranja en vivo: ACK de GATT
      // sin RX y sin cambio visible; esto lo deja en el log).
      await Future.delayed(const Duration(milliseconds: 400));
      _logLine('Preset $preset: RX A5 '
          '${_a5RxCount > rxBefore ? 'SÍ llegó' : 'NO llegó'} '
          'tras el envío (ACK GATT: ${acked ? 'sí' : 'no'}).');
    }
    final counts = _presetAckCounts[preset] ?? (ack: 0, sinAck: 0);
    _presetAckCounts[preset] = acked
        ? (ack: counts.ack + 1, sinAck: counts.sinAck)
        : (ack: counts.ack, sinAck: counts.sinAck + 1);
    final updated = _presetAckCounts[preset]!;
    if (!quiet) {
      _logLine('Preset $preset (${presets[preset].name}): '
          '${acked ? 'ACK' : 'SIN ACK'} · sesión ACK ${updated.ack}, '
          'SIN ACK ${updated.sinAck}');
    }
    return acked;
  }

  /// UUID corto para el registro: 000092a4-... -> 92a4.
  String _shortUuid(Guid uuid) {
    final text = uuid.toString();
    return text.length >= 8 ? text.substring(4, 8) : text;
  }

  String _hex(List<int> bytes) => bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join(' ')
      .toUpperCase();

  void _logLine(String line) {
    final now = DateTime.now();
    final t =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    _log.add('[$t] $line');
    if (_log.length > 2000) _log.removeRange(0, _log.length - 2000);
    notifyListeners();
  }

  void _setState(NachimbongState s) {
    _state = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _stopKeepAlive();
    _cancelPendingRgb();
    _scanSub?.cancel();
    _rxNotifySub?.cancel();
    _txNotifySub?.cancel();
    _connSub?.cancel();
    super.dispose();
  }
}
