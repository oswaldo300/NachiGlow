import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../l10n.dart';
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
  // A5 variante 01. Las A4 solo se usan en modo autónomo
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
    ColorChoice(1, 0xFFD90429, 'Rojo'),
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
    ColorChoice(1, 0xFFD90429, 'Rojo'),
    ColorChoice(3, 0xFFFF8B00, 'Ámbar'),
    ColorChoice(10, 0xFF00FF00, 'Verde'),
    ColorChoice(20, 0xFF0000FF, 'Azul puro'),
  ];

  /// Colores REALES alcanzables, comprobados en vivo el 14 dic
  /// 2026 dictando preset por preset: con A5 variante 02 (la
  /// única vía que prende/cambia) el color depende solo de
  /// preset % 4 -> 0 azul, 1 rojo, 2 verde, 3 naranja. La
  /// variante 01 no enciende ni recolorea y el A9 directo no
  /// recolorea y bloquea el LED, así que NO hay morado, rosa,
  /// amarillo ni blanco alcanzables. Cada entrada usa un preset
  /// representativo de su clase y se pinta con el color que de
  /// verdad prende.
  static const List<ColorChoice> realColors = [
    ColorChoice(1, 0xFFD90429, 'Rojo'),
    ColorChoice(3, 0xFFFF6D00, 'Naranja'),
    ColorChoice(10, 0xFF00FF00, 'Verde'),
    ColorChoice(20, 0xFF0000FF, 'Azul'),
  ];

  /// Paleta ESTABLE para shows/efectos: en vivo (14 dic 2026)
  /// solo la familia azul/verde aguanta; rojo/naranja/ámbar
  /// confirman (ACK) y el stick se cae ~1 s después y queda
  /// bloqueado. Cada entrada es clase azul (preset % 4 == 0)
  /// o verde (% 4 == 2), las dos clases estables.
  static const List<ColorChoice> stableShowColors = [
    ColorChoice(10, 0xFF00FF00, 'Verde'),
    ColorChoice(14, 0xFF00FFE0, 'Turquesa'),
    ColorChoice(16, 0xFF00C9FF, 'Celeste'),
    ColorChoice(20, 0xFF0000FF, 'Azul'),
  ];

  /// Color estable de show más cercano a un RGB pedido. Un
  /// color cálido pedido en un efecto se mapea al frío más
  /// cercano: nunca sale un preset cálido desde un show.
  static ColorChoice nearestStableShowColor(int r, int g, int b) {
    var best = stableShowColors.first;
    var bestDistance = double.infinity;
    for (final c in stableShowColors) {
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

  /// Color real alcanzable más cercano a un RGB pedido.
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

  /// Mapa GATT completo de la última conexión, para re-loguearlo
  /// en el diagnóstico (el registro tiene tope de 200 líneas).
  List<String> _gattMap = [];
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

  int? _batteryLevel;
  int? get batteryLevel => _batteryLevel;

  final List<String> _log = [];
  List<String> get log => List.unmodifiable(_log);

  /// Opciones a mostrar mientras state == verifyingColor.
  List<ColorChoice> _verificationOptions = [];
  List<ColorChoice> get verificationOptions =>
      List.unmodifiable(_verificationOptions);

  Completer<List<int>>? _b4Completer;
  final Map<int, Completer<List<int>>> _diagWaiters = {};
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

  /// true cuando el LED ya prendió con A5 variante 02 en esta
  /// conexión: a partir de ahí el color se manda solo por A9 RGB
  /// directo, sin repetir el 02 (que colapsa a preset % 4).
  bool _ledLit = false;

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

  void setShowActive(bool active) => _showActive = active;

  /// Registro visible desde el motor de efectos.
  void logEffect(String message) => _logLine(message);

  /// true mientras corre el ciclo de reconexión automática.
  bool _reconnecting = false;

  /// La UI distingue reconexión (se perdió ya conectado) de la
  /// conexión inicial: el overlay dice "Reconectando..." y
  /// muestra el aviso de reinicio por baterías.
  bool get isReconnecting => _reconnecting;

  /// Intento actual del ciclo de reconexión (1-6) y su tope.
  int _reconnectAttempt = 0;
  int get reconnectAttempt => _reconnectAttempt;
  static const int reconnectMaxAttempts = 6;

  /// true cuando el ciclo de reconexión agotó sus intentos:
  /// la UI deja de girar, muestra el aviso de reinicio en
  /// grande y un botón de reintento manual. Nunca se queda
  /// reintentando en bucle infinito.
  bool _reconnectExhausted = false;
  bool get reconnectExhausted => _reconnectExhausted;

  /// Reintento manual tras agotar la reconexión automática
  /// (p. ej. después de quitar y poner las baterías).
  Future<void> retryReconnect() async {
    final device = _device;
    if (device == null || _connecting) return;
    _reconnectExhausted = false;
    _intentionalDisconnect = false;
    _logLine('Reintento manual de reconexión pedido por el usuario.');
    notifyListeners();
    await _scheduleReconnect();
  }

  /// Guardia de vuelo único: una sola conexión a la vez. Sin esto,
  /// tocar el dispositivo dos veces lanzaba dos flujos de conexión
  /// concurrentes (discoverServices y setNotifyValue repetidos en el
  /// log) que se pisaban entre sí.
  bool _connecting = false;

  /// Cola de escrituras con prioridad: todas las tramas salen en
  /// serie, nunca dos writeCharacteristic al mismo tiempo. Los
  /// comandos del usuario van antes que el heartbeat, y el
  /// heartbeat se descarta si ya hay algo en vuelo o en cola.
  final List<_QueuedWrite> _writeQueue = [];
  bool _writePumping = false;

  /// Presets cálidos: en vivo (12:34-12:39, 14 dic 2026) el
  /// stick confirma el color (ACK) y se cae 1-3 s después si
  /// llega otra trama encima. Tras un cálido se guarda un
  /// periodo de silencio de 1.5 s sin ninguna trama, ni
  /// heartbeat, para que asiente el color.
  static const Set<int> warmPresets = {1, 2, 3, 4, 5, 25, 26, 27};
  DateTime _quietUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// Aviso amable tras un SIN ACK: parar de mandar y pedir
  /// reinicio físico. La UI lo muestra; se limpia al conectar
  /// o al siguiente ACK.
  String? _resetHint;
  String? get resetHint => _resetHint;

  /// Espera de RX para el efecto nativo A4 (diagnóstico).
  Completer<List<int>>? _a4Waiter;

  /// Último preset usado (por defecto rojo, preset 1; el 0 es
  /// blanco). El encendido lo reaplica en vez de dejar blanco total.
  int _lastPreset = 1;

  /// Último brillo elegido en la UI (0-10). El A3 oficial se
  /// manda igual (doBrightness), pero en vivo el firmware lo
  /// ignora, así que el brillo real se aplica por software:
  /// escalar el RGB del A9 por nivel/10.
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
      _reconnectExhausted = false;
      _reconnectAttempt = 0;
      _error = null;
      // Hasta 3 intentos: en vivo (14 dic 2026) el stick
      // rechazaba la conexión al instante con android-code 133
      // una y otra vez (~1 s entre intentos). Entre intentos:
      // cerrar el GATT, limpiar su caché, esperar 2-3 s y
      // confirmar por escaneo que sigue anunciándose antes de
      // reintentar. El código crudo solo va al registro; el
      // usuario ve un mensaje claro en su idioma.
      Object? lastError;
      for (var attempt = 1; attempt <= 3; attempt++) {
        try {
          await _connectAndHandshake(device);
          lastError = null;
          break;
        } catch (e) {
          lastError = e;
          _logLine('Intento $attempt de conexión falló: $e');
          if (!_isConnectPhaseError(e) || attempt == 3) break;
          await _resetGatt(device);
          final wait = Duration(seconds: attempt + 1); // 2 s, 3 s
          _logLine('Esperando ${wait.inSeconds} s antes de '
              'reintentar (intento ${attempt + 1} de 3)...');
          _setState(NachimbongState.connecting);
          await Future.delayed(wait);
          final seen = await _scanForMac(device.remoteId.str);
          if (!seen) {
            _logLine('El lightstick no se anunció en el escaneo; '
                'no se quema otro intento.');
            break;
          }
        }
      }
      if (lastError != null) {
        // Nunca mostrar la excepción cruda (FlutterBluePlusException
        // | connect | android-code: 133...) al usuario.
        _error = tr('connectFailed');
        _logLine('Error: $_error (detalle: $lastError)');
        _intentionalDisconnect = true;
        await _cleanupConnection();
        _setState(NachimbongState.error);
      }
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

  /// true si el fallo fue de la fase de conexión GATT (133,
  /// timeout, desconexión inmediata): esos se reintentan solos.
  /// Fallos de verificación de color o handshake no se repiten
  /// sin que el usuario lo pida.
  bool _isConnectPhaseError(Object e) {
    final text = e.toString();
    return text.contains('133') ||
        text.contains('ANDROID_SPECIFIC_ERROR') ||
        text.contains('timed out') ||
        text.contains('disconnected');
  }

  /// Cierra cualquier GATT a medias y limpia su caché (Android):
  /// conectar encima de una conexión fantasma es la causa típica
  /// del android-code 133.
  Future<void> _resetGatt(BluetoothDevice device) async {
    try {
      await device.disconnect();
    } catch (_) {}
    try {
      await device.clearGattCache();
      _logLine('Caché GATT limpiada.');
    } catch (e) {
      _logLine('No se pudo limpiar la caché GATT: $e');
    }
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
    // Si quedó una conexión GATT vieja a medias (sesión anterior,
    // intento fallido), cerrarla antes de conectar: conectar encima
    // es la causa típica del android-code 133.
    if (device.isConnected) {
      _logLine('Cerrando conexión GATT anterior antes de conectar...');
      try {
        await device.disconnect();
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 500));
    }
    await device.connect(timeout: const Duration(seconds: 15), mtu: null);
    _logLine('Conectado. Descubriendo servicios...');

    // Sin pedir prioridad de conexión alta: la app oficial no la
    // pide y el intervalo corto puede saturar al firmware.

    await _logBondState(device);
    final services = await device.discoverServices();
    _gattMap = [];
    for (final s in services) {
      _gattMap.add('Servicio ${s.uuid}');
      for (final c in s.characteristics) {
        final p = c.properties;
        _gattMap.add('  Caract. ${c.uuid} '
            'read=${p.read} write=${p.write} '
            'writeNoResp=${p.writeWithoutResponse} notify=${p.notify}');
      }
    }
    // Mapa GATT guardado sin loguearlo línea por línea al conectar:
    // cada _logLine reconstruye la UI y el registro tiene tope de
    // 200 líneas. El mapa completo solo se loguea al tocar el
    // botón de diagnóstico.
    _logLine('Servicios descubiertos: ${services.length} '
        '(mapa GATT guardado para el diagnóstico).');

    BluetoothService? targetService;
    for (final s in services) {
      if (s.uuid == serviceUuid) targetService = s;
    }
    if (targetService == null) {
      throw Exception('No se encontró el servicio del lightstick. ¿Es un V1?');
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
      final acked = await powerOn();
      if (!acked) {
        // Primer A5 tras el handshake sin ACK: la sesión no quedó
        // autorizada para color (en vivo, 14 dic 2026, confirmar
        // un PIN recordado con el stick en PIN 0 0 daba
        // resultado=1 pero el A5 quedaba SIN ACK y la conexión se
        // caía a los ~7 s en bucle). No declarar éxito ni repetir
        // con el mismo PIN: invalidarlo y forzar verificación de
        // color completa en el siguiente intento.
        _logLine('Primer A5 tras el handshake SIN ACK: la sesión no '
            'quedó autorizada. Se conserva el PIN recordado; el '
            'siguiente intento pedirá verificación de color.');
        _forceColorVerification = true;
        throw Exception('El lightstick no aceptó el primer color '
            'tras el handshake. Se invalidó el PIN recordado; '
            'reconecta para hacer la verificación de color.');
      }
      if (_reconnecting) {
        _logLine('Estado restaurado: preset $_lastPreset '
            '(${presets[_lastPreset].name}) reaplicado tras reconectar.');
      }
    }
    // Batería por el servicio estándar 180f/2a19 (lectura +
    // notificaciones). Sin tramas B2: nunca respondieron en vivo.
    await _initBattery();

    _resetHint = null;
    _setState(NachimbongState.connected);
    _logLine('¡Emparejado! Listo para controlar.');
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
      _logLine('Batería (180f): $_batteryLevel%');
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
  /// LED encendido en preset/rueda/show (todo pasa por A5 variante 01);
  /// apagado no se toca nada y con el motor de efectos activo
  /// tampoco (él ya manda la actividad que lo mantiene vivo).
  void _startKeepAlive() {
    _presetKeepAliveTimer?.cancel();
    _presetKeepAliveTimer =
        Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_state != NachimbongState.connected) return;
      if (!_ledOn || !_fixedPresetMode || _showActive) return;
      if (DateTime.now().isBefore(_quietUntil)) return;
      try {
        // Sin log por latido: solo se registra si falla, para no
        // llenar el registro (tope 200 líneas) de heartbeats.
        // El latido reaplica el preset con variante 02, la única
        // vía que prende/cambia color en vivo. El A9 directo se
        // probó el 14 dic 2026 y dejó el LED sin responder a
        // colores posteriores: fuera del camino normal.
        final acked = await _sendPresetFrame(_lastPreset,
            variant: 0x02, quiet: true, heartbeat: true);
        if (!acked) {
          _logLine('Heartbeat: preset SIN ACK; '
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
    _reconnectExhausted = false;
    _reconnectAttempt = 0;
    notifyListeners();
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
      if (_intentionalDisconnect) break;
      _reconnectAttempt = attempt;
      notifyListeners();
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
        _reconnectAttempt = 0;
        _reconnectExhausted = false;
        _logLine('Reconexión exitosa.');
        notifyListeners();
        return;
      } catch (e) {
        _logLine('Intento $attempt de reconexión falló: '
            '${e.toString().replaceFirst('Exception: ', '')}');
        // Cerrar cualquier GATT a medias y limpiar su caché
        // antes del siguiente intento, para que no queme el
        // intento con error 133.
        await _resetGatt(device);
      }
    }
    _reconnecting = false;
    if (!_intentionalDisconnect) {
      // Tope alcanzado: parar aquí. La UI muestra el aviso de
      // reinicio (quitar baterías) y botón de reintento manual.
      _reconnectExhausted = true;
      _error = tr('stuckRedHint');
      _logLine('Reconexión agotada tras ${waits.length} intentos; '
          'se espera reintento manual.');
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
    _logLine('Handshake B7: respuesta ${_hex(b7)}');
    _logLine('PIN guardado en el lightstick: $pin1 $pin2');

    // La verificación forzada se consume aquí: corre la de color
    // aunque ya haya PIN, y no se repite en conexiones siguientes.
    final forceVerification = _forceColorVerification;
    _forceColorVerification = false;
    if (forceVerification) {
      _logLine('Verificación de color forzada: se ignora el PIN guardado.');
    }

    // Condición exacta de la app oficial (ConnectActivity, casos
    // B7): PIN guardado en la app vs PIN que reporta el stick.
    // - Ambos 0 0 (case1): verificación de color + registro.
    // - Iguales y no-cero (case2): confirmar directo (Lv4).
    // - Stick 0 0 y app con PIN (case3): la oficial borra el PIN
    //   de la app y va a verificación de color (Lv2). Confirmar
    //   ese PIN viejo NO autoriza la sesión: en vivo (14 dic
    //   2026) el AD paso 2 daba resultado=1 pero el primer A5
    //   quedaba SIN ACK y la conexión se caía en bucle.
    // - Stick con PIN y app sin PIN o distinto (case4/case5): la
    //   oficial falla; aquí se hace verificación completa para
    //   re-registrar en vez de dejar al usuario atorado.
    final stored = await _storedPinForCurrentDevice();
    final stickHasPin = pin1 != 0 || pin2 != 0;
    if (!forceVerification &&
        stickHasPin &&
        stored != null &&
        stored.$1 == pin1 &&
        stored.$2 == pin2) {
      await Future.delayed(const Duration(seconds: 1));
      _logLine('→ AD: confirmar PIN guardado (coincide con el stick)');
      await _sendAdAndWaitPaso([0xFF, 0xAD, 0x03, 0x02, pin1, pin2, 0xFF], 2);
      _logLine('Handshake AD completo.');
      await _rememberPin(pin1, pin2);
      return;
    }
    if (!stickHasPin && stored != null) {
      _logLine('El stick reporta PIN 0 0 pero la app recordaba '
          '${stored.$1} ${stored.$2}: se conserva el PIN '
          'recordado (la verificación re-registra el mismo) y '
          'se hace verificación de color (caso oficial).');
    } else if (stickHasPin && !forceVerification) {
      _logLine(stored == null
          ? 'El stick tiene PIN pero la app no lo conoce: '
              'verificación de color y registro nuevo.'
          : 'El PIN del stick no coincide con el recordado: '
              'verificación de color y registro nuevo.');
    }

    // Verificación de color + registro AD, como la app oficial:
    // un solo color preview y 4 opciones en pantalla para elegir.
    // Robustez (14 dic 2026): los previews cálidos (rojo 1,
    // ámbar 3) quedaron SIN ACK y tumbaron la conexión, mientras
    // los fríos (azul 20, verde 10) sí respondieron. Por eso los
    // candidatos van fríos primero y, si un preview no recibe
    // ACK, se reintenta con el siguiente color en vez de cancelar
    // la verificación al primer fallo.
    final cold = colorChoices
        .where((c) => c.preset == 20 || c.preset == 10)
        .toList()
      ..shuffle();
    final warm = colorChoices
        .where((c) => c.preset == 1 || c.preset == 3)
        .toList()
      ..shuffle();
    final candidates = [...cold, ...warm];
    _verificationOptions = [];
    _colorCompleter = Completer<int>();
    _setState(NachimbongState.verifyingColor);
    _logLine('Verificación de color: el lightstick va a prender de un '
        'color, toca ese color en pantalla.');
    ColorChoice? target;
    for (var i = 0; i < candidates.length; i++) {
      final candidate = candidates[i];
      if (_colorCompleter!.isCompleted) break;
      _logLine('Verificación: intento ${i + 1} de '
          '${candidates.length}, preview preset ${candidate.preset} '
          '(${candidate.name})...');
      bool acked;
      try {
        // Preview de verificación: variante 02, como la oficial.
        acked = await _sendPresetFrame(candidate.preset, variant: 0x02);
      } catch (e) {
        acked = false;
        _logLine('Verificación: preview preset ${candidate.preset} '
            'falló ($e).');
      }
      if (acked) {
        target = candidate;
        _logLine('Verificación: preview preset ${candidate.preset} '
            '(${candidate.name}) con ACK; ese color se muestra en '
            'pantalla para elegir.');
        break;
      }
      _logLine('Verificación: preview preset ${candidate.preset} '
          '(${candidate.name}) SIN ACK; '
          '${i + 1 < candidates.length ? 'reintentando con otro color...' : 'sin más colores por probar.'}');
      if (_device == null) {
        _logLine('Verificación: la conexión se perdió durante el '
            'preview; no se puede reintentar en esta sesión.');
        break;
      }
    }
    if (target == null) {
      _colorCompleter = null;
      _verificationOptions = [];
      throw Exception('Verificación de color sin respuesta: ningún '
          'preview recibió ACK. Acerca el lightstick, revisa sus '
          'baterías e inténtalo de nuevo.');
    }
    _lastPreset = target.preset;
    _lastRgb = [
      (target.argb >> 16) & 0xFF,
      (target.argb >> 8) & 0xFF,
      target.argb & 0xFF,
    ];
    _verificationOptions = List.of(colorChoices);
    notifyListeners();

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
      throw Exception('Color incorrecto. Inténtalo de nuevo.');
    }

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

  /// PIN recordado en la app para el MAC actual, si existe.
  Future<(int, int)?> _storedPinForCurrentDevice() async {
    final store = _savedDevices;
    final mac = connectedMac;
    if (store == null || mac == null) return null;
    if (!store.loaded) await store.load();
    final saved = store.byMac(mac);
    if (saved == null || !saved.hasPin) return null;
    return (saved.pin1!, saved.pin2!);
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
        'tenga baterías y que no esté vinculado en los ajustes de '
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
    _logLine('Handshake AD: enviando paso $paso, trama ${_hex(frame)}');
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
              'con el lightstick cerca.');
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
              'con el lightstick cerca.');
        }
      }
      final resultado = frame.length > 3 ? frame[3] : 0;
      final framePaso = frame.length > 4 ? frame[4] : 0;
      _logLine('Handshake AD: respuesta ${_hex(frame)} '
          '(resultado=$resultado, paso=$framePaso, '
          'pin=${frame.length > 5 ? frame[5] : '-'} '
          '${frame.length > 6 ? frame[6] : '-'})');
      if (resultado != 1) {
        throw Exception('El lightstick rechazó el emparejamiento '
            '(resultado $resultado). Quítale las baterías y vuelve a ponérselas para reiniciarlo e inténtalo '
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

  /// Efecto nativo A4 (1 Party, 2 Therapy, 4 Candle,
  /// 5 Two Color, 6 Rainbow), tal como la app oficial:
  /// doParty/doTherapy/... mandan SOLO la trama A4 con la
  /// conexión viva, sin encender antes ni desconectar
  /// después (MainActivity descompilado). Nuestra versión
  /// anterior encendía con preset variante 02, esperaba y
  /// desconectaba: en vivo el efecto nunca cargaba y solo
  /// se perdía la conexión. Además el heartbeat de preset
  /// podía pisar el A4 antes de soltar. Ahora: se apaga el
  /// heartbeat, se manda el A4 solo y la sesión sigue
  /// viva; elegir un color después regresa al control
  /// normal. Experimental: en este stick el A4 puede no
  /// cargar el efecto, y así se dice en la UI.
  Future<void> startAutonomousMode(int mode, String name) async {
    if (_state != NachimbongState.connected) {
      throw StateError('No conectado al lightstick.');
    }
    _logLine('→ Efecto nativo A4 (experimental): $name '
        '(FF A4 01 $mode FF), secuencia oficial sin '
        'desconectar. Heartbeat apagado para no pisarlo.');
    _fixedPresetMode = false;
    _stopKeepAlive();
    await waitForWriteQueueIdle();
    _a4Waiter = Completer<List<int>>();
    final acked = await _write([0xFF, 0xA4, 0x01, mode & 0xFF, 0xFF]);
    final rx = await _a4Waiter!.future.timeout(
      const Duration(seconds: 2),
      onTimeout: () => <int>[],
    );
    _a4Waiter = null;
    _logLine(rx.isEmpty
        ? 'Efecto nativo: sin RX A4 en 2 s (la oficial tampoco '
            'espera respuesta: doParty/doTherapy/doCandle/'
            'doTwoColor/doRainbow mandan solo FF A4 01 <modo> FF, '
            'sin precursor).'
        : 'Efecto nativo: RX A4 ${_hex(rx)}.');
    if (!acked) {
      _logLine('Efecto nativo: el A4 quedó SIN ACK; la '
          'sesión sigue viva, elige un color para seguir.');
      throw Exception('El lightstick no confirmó el efecto '
          'nativo; sigues conectado.');
    }
    _ledOn = true;
    _logLine('Efecto nativo: A4 confirmado (ACK). Sigues '
        'conectado; si el efecto no se ve en el lightstick, '
        'este firmware no lo carga y no es la conexión.');
    notifyListeners();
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
  /// reconectar; solo lo limita el tope de 200 líneas.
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
    _stopKeepAlive();
    _cancelPendingRgb();
    // Tramas de la sesión anterior no deben salir en la
    // siguiente conexión.
    for (final queued in _writeQueue) {
      if (!queued.completer.isCompleted) queued.completer.complete(false);
    }
    _writeQueue.clear();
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
    _ledLit = false;
    _verificationOptions = [];
  }

  // ---------------- Respuestas del stick ----------------

  void _onNotification(List<int> data, String source) {
    _logLine('← RX [$source]: ${_hex(data)}');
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
      } else {
        // Llegó sin nadie esperando: guardarla para que
        // _waitAdPaso la consuma en vez de perderla.
        _bufferedAdFrame = data;
      }
    } else if (opcode == 0xC3 ||
        opcode == 0xC6 ||
        opcode == 0xC8 ||
        opcode == 0xCA) {
      final waiter = _diagWaiters.remove(opcode);
      if (waiter != null && !waiter.isCompleted) waiter.complete(data);
      final payload = data.length > 3 ? data.sublist(3) : <int>[];
      final allZero = payload.every((b) => b == 0);
      _logLine('Diagnóstico RX '
          '${opcode.toRadixString(16).toUpperCase()}: '
          '${_hex(data)} (${allZero ? 'payload en ceros, sin datos '
              'de concierto' : 'payload con datos'})');
    } else if (opcode == 0xA4) {
      final waiter = _a4Waiter;
      if (waiter != null && !waiter.isCompleted) waiter.complete(data);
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
  Future<bool> powerOn({int? preset}) async {
    var p = preset ?? _lastPreset;
    if (p == 0) p = 20; // blanco bloquea en vivo; azul es estable
    _lastPreset = p;
    _cancelPendingRgb();
    // Solo A5, sin A3 ni A9 después. Último byte del A5: la app
    // oficial usa 01 en doLedOn/doColor (color fijo) y 02 solo en
    // el preview de verificación. Probado en vivo el 14 dic 2026:
    // con variante 02 el color real depende solo de preset % 4
    // (0 azul, 1 rojo, 2 verde, 3 naranja), por eso la rueda y
    // los presets salían opuestos. Color fijo va con variante 01.
    _ledOn = true;
    _fixedPresetMode = true;
    _currentPresetSent = p;
    // Vía de color (probado 14 dic 2026): la variante 01 sola no
    // enciende y tras el 02 no recolorea (queda preset % 4). La
    // oficial usa A5 variante 01 en su slider y reserva el A9
    // RGB directo (doRGB) para control remoto de concierto. Aquí
    // el 02 solo prende el LED y el color exacto va por A9.
    if (preset != null) {
      final argb = presets[p].argb;
      _lastRgb = [(argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF];
    }
    _ledLit = true;
    _logLine('→ Encender LED (preset $p: A5 variante 02)');
    return _sendPresetFrame(p, variant: 0x02);
  }

  /// Apaga el LED con la trama oficial FF A2 00 FF
  /// (requestLedOff de ConnectActivity), la que sí apaga en
  /// vivo. La FF A2 FF anterior no apagaba: el botón de
  /// apagado parecía no hacer nada (14 dic 2026). El
  /// heartbeat se calla solo porque _ledOn queda en false;
  /// el timer sigue vivo para cuando se vuelva a encender.
  Future<bool> powerOff() async {
    _ledOn = false;
    _ledLit = false;
    _fixedPresetMode = false;
    _currentPresetSent = null;
    _cancelPendingRgb();
    _logLine('→ Apagar LED (FF A2 00 FF)');
    final acked = await _write([0xFF, 0xA2, 0x00, 0xFF]);
    _logLine(acked
        ? 'Apagado confirmado (ACK).'
        : 'Apagado SIN ACK: puede seguir encendido.');
    return acked;
  }

  /// Preset para el motor de shows: encola la trama A5 variante
  /// 02 y regresa de inmediato, sin esperar el ACK de GATT. En
  /// vivo (14 dic 2026) Flash/Respiración/Candle se quedaban
  /// fijos: el motor esperaba cada escritura (hasta 2 s sin ACK
  /// en presets cálidos) y su timer se congelaba con la guarda
  /// anti-solape, así que el toggle encendido/apagado nunca
  /// avanzaba a tiempo. La cola de escrituras ya serializa.
  void showPreset(int preset) {
    _cancelPendingRgb();
    _ledOn = true;
    _fixedPresetMode = true;
    _currentPresetSent = preset;
    _lastPreset = preset;
    _ledLit = true;
    _logLine('Show → preset $preset (${presets[preset].name}) '
        'vía A5 variante 02');
    _sendPresetFrame(preset, variant: 0x02, quiet: true, coalesce: true)
        .catchError((Object e) {
      _logLine('Show: escritura de preset falló: $e');
      return false;
    });
  }

  /// Apagado para el parpadeo de los shows (Flash, Respiración,
  /// Candle): trama FF A2 00 FF, la misma requestLedOff de la
  /// app oficial en ConnectActivity, que en vivo sí apagó el
  /// LED tras la verificación. La FF A2 FF de doLedOff no
  /// apagaba en el parpadeo: el color se quedaba fijo. Regresa
  /// de inmediato, sin esperar ACK, igual que showPreset.
  void showLedOff() {
    _cancelPendingRgb();
    _ledLit = false;
    _currentPresetSent = null;
    _logLine('Show → apagar LED (FF A2 00 FF)');
    _write([0xFF, 0xA2, 0x00, 0xFF]).catchError((Object e) {
      _logLine('Show: apagado falló: $e');
      return false;
    });
  }

  /// Color pedido por la rueda o un show (0-255 por canal).
  ///
  /// Vía principal: A9 RGB directo con el color exacto (doRGB de
  /// la oficial), tras prender el LED con A5 variante 02 una vez
  /// por encendido. Antes el A9 se probó sin el LED prendido por
  /// el 02 y no tuvo efecto; esta es la combinación por probar.
  /// Coalescencia: máximo 4 tramas por segundo, solo el color
  /// más reciente, para no inundar el enlace.
  Future<void> setRgb(int r, int g, int b) {
    _ledOn = true;
    _fixedPresetMode = true;
    final realNow = nearestRealColor(r, g, b);
    if (_ledLit &&
        _pendingColor == null &&
        _currentPresetSent == realNow.preset) {
      return Future<void>.value();
    }
    // Solo hay 4 colores reales: todo pedido se mapea al
    // alcanzable más cercano y se guarda ese, para que la UI,
    // los shows y el heartbeat hablen del mismo color.
    final real = nearestRealColor(r, g, b);
    _lastRgb = [
      (real.argb >> 16) & 0xFF,
      (real.argb >> 8) & 0xFF,
      real.argb & 0xFF,
    ];
    final preset = real.preset;
    _lastPreset = preset;
    _pendingColor = (preset: preset, r: r & 0xFF, g: g & 0xFF, b: b & 0xFF);
    final completer = _pendingColorCompleter ??= Completer<void>();
    _scheduleColorFlush();
    return completer.future;
  }

  /// Preset de la tabla real más cercano a un RGB, por distancia
  /// ponderada (el ojo pesa más el verde que el rojo y el azul).
  static int nearestPreset(int r, int g, int b) {
    var best = 10;
    var bestDistance = double.infinity;
    for (final preset in presets) {
      if (preset.preset == 0) continue; // blanco bloquea en vivo
      final dr = r - ((preset.argb >> 16) & 0xFF);
      final dg = g - ((preset.argb >> 8) & 0xFF);
      final db = b - (preset.argb & 0xFF);
      final distance = 0.30 * dr * dr + 0.59 * dg * dg + 0.11 * db * db;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = preset.preset;
      }
    }
    return best;
  }

  void _scheduleColorFlush() {
    if (_colorFlushTimer != null) return;
    final sinceLast = DateTime.now().difference(_lastColorSentAt);
    final pendingPreset = _pendingColor?.preset;
    final minGap = Duration(
        milliseconds:
            pendingPreset != null && warmPresets.contains(pendingPreset)
                ? 500
                : 250);
    final wait = sinceLast >= minGap ? Duration.zero : minGap - sinceLast;
    _colorFlushTimer = Timer(wait, () async {
      _colorFlushTimer = null;
      final pending = _pendingColor;
      final completer = _pendingColorCompleter;
      _pendingColor = null;
      _pendingColorCompleter = null;
      if (pending == null) {
        completer?.complete();
        return;
      }
      _lastColorSentAt = DateTime.now();
      _currentPresetSent = pending.preset;
      _logLine('→ RGB (${pending.r}, ${pending.g}, ${pending.b}) '
          '→ preset ${pending.preset} vía A5 variante 02');
      // No esperar a que la escritura termine para liberar a la
      // rueda/el show: en vivo una escritura sin ack de GATT
      // atoraba la cola segundos y los TX salían tarde en ráfaga.
      // La trama queda encolada en serie y el completer se libera
      // ya; un fallo de escritura solo se registra.
      _sendPresetFrame(pending.preset,
              variant: 0x02, quiet: true, coalesce: true)
          .catchError((Object e) {
        _logLine('Escritura de color falló: $e');
        return false;
      });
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
    if (index == 0) {
      _logLine('Blanco (preset 0) no disponible: en vivo '
          'bloquea el lightstick.');
      return;
    }
    _cancelPendingRgb();
    _lastPreset = index;
    if (rgb != null && rgb.length == 3) {
      _lastRgb = [rgb[0] & 0xFF, rgb[1] & 0xFF, rgb[2] & 0xFF];
    }
    _ledOn = true;
    _fixedPresetMode = true;
    _currentPresetSent = index;
    if (rgb == null) {
      final argb = presets[index].argb;
      _lastRgb = [(argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF];
    }
    _ledLit = true;
    _logLine('→ Color preset $index (${presets[index].name}) vía A5 '
        'variante 02');
    await _sendPresetFrame(index, variant: 0x02, coalesce: true);
  }

  /// Brillo 0-10, experimental: manda solo el A3 oficial
  /// (FF A3 01 nivel FF). En vivo el firmware parece ignorarlo
  /// y el brillo por software vía A9 se quitó el 14 dic 2026
  /// porque el A9 dejó el LED sin responder a colores.
  Future<void> setBrightness(int level) async {
    _lastBrightness = level.clamp(0, 10);
    _logLine('→ Brillo $_lastBrightness (A3, experimental)');
    await _write([0xFF, 0xA3, 0x01, _lastBrightness, 0xFF]);
  }

  /// Diagnóstico de solo lectura del controlData de asiento
  /// (concierto): pide C3 (asiento), C6, C8 y CA (interactive
  /// data) con las tramas exactas de la app oficial
  /// (PlaceResultActivity: FF C3 00 FF, FF C6 00 FF,
  /// FF C8 00 FF, FF CA 00 FF). No escribe ningún dato: solo
  /// lee, para saber si el stick guarda datos de concierto o
  /// ceros. Las respuestas RX quedan completas en el registro.
  Future<List<({String code, bool responded, String detail})>>
      runSeatDiagnostic() async {
    if (_state != NachimbongState.connected) {
      throw StateError('No conectado al lightstick.');
    }
    _logLine('Diagnóstico: mapa GATT completo '
        '(${_gattMap.length} líneas):');
    for (final line in _gattMap) {
      _logLine(line);
    }
    final hasNordicUart =
        _gattMap.any((l) => l.toLowerCase().contains('6e400001'));
    _logLine(hasNordicUart
        ? 'Diagnóstico: SÍ hay servicio Nordic UART 6E400001.'
        : 'Diagnóstico: no hay servicio Nordic UART 6E400001 '
            '(tipo Candybong) en este lightstick.');
    // Solo lecturas documentadas en la app oficial descompilada
    // (PlaceResultActivity: FF C3 00 FF, FF C6 00 FF,
    // FF C8 00 FF, FF CA 00 FF). C5/C7/C9 son ESCRITURAS de
    // datos de control de concierto: no se prueban, podrían
    // dejar el stick en un estado de concierto.
    _logLine('Diagnóstico: probando comandos de concierto de '
        'solo lectura C3/C6/C8/CA...');
    final results = <({String code, bool responded, String detail})>[];
    for (final opcode in [0xC3, 0xC6, 0xC8, 0xCA]) {
      final code = opcode.toRadixString(16).toUpperCase();
      final waiter = Completer<List<int>>();
      _diagWaiters[opcode] = waiter;
      _logLine('Diagnóstico → TX FF $code 00 FF');
      final acked = await _write([0xFF, opcode, 0x00, 0xFF]);
      _logLine('Diagnóstico $code: escritura '
          '${acked ? 'con ACK' : 'SIN ACK'}, esperando RX 2 s...');
      final frame = await waiter.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () => <int>[],
      );
      _diagWaiters.remove(opcode);
      if (frame.isEmpty) {
        _logLine('Diagnóstico $code: SIN RESPUESTA (timeout 2 s).');
        results.add((code: code, responded: false, detail: 'timeout'));
      } else {
        final payload = frame.length > 3 ? frame.sublist(3) : <int>[];
        final allZero = payload.every((b) => b == 0);
        _logLine('Diagnóstico $code: RESPONDIÓ ${_hex(frame)} '
            '(${allZero ? 'payload en ceros' : 'payload con datos'}).');
        results.add((
          code: code,
          responded: true,
          detail: allZero ? 'zeros' : _hex(frame),
        ));
      }
    }
    final answered = results.where((r) => r.responded).length;
    _logLine('Diagnóstico: terminó. Respondieron $answered de '
        '${results.length} comandos de concierto.');
    return results;
  }

  /// Reinicia el lightstick.
  Future<void> reset() async {
    await _write([0xFF, 0xB3, 0x00, 0xFF]);
  }

  // ---------------- Utilidades ----------------

  /// Encola la trama con prioridad. El ACK de GATT es solo
  /// diagnóstico: si no llega en 2 s se reporta SIN ACK a quien
  /// llamó, pero la cola NO sigue hasta que la escritura real
  /// termina o falla. Antes el timeout abandonaba el future y
  /// la siguiente escritura entraba con el GATT ocupado
  /// (ERROR_GATT_WRITE_REQUEST_BUSY 201 en vivo, 14 dic 2026),
  /// y el heartbeat encolado pisaba el color que el usuario
  /// acababa de pedir: azul -> rojo quedaba SIN ACK y la
  /// conexión moría. Ahora: usuario primero, heartbeat
  /// descartable, y colores A5 en cola se coalescen al último.
  /// Espera a que la cola de escrituras quede vacía y sin
  /// trama en vuelo (cambio de efecto, A4): nada se solapa.
  Future<void> waitForWriteQueueIdle() async {
    final deadline = DateTime.now().add(const Duration(seconds: 4));
    while ((_writePumping || _writeQueue.isNotEmpty) &&
        DateTime.now().isBefore(deadline)) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
    _logLine('Cola BLE drenada: sin tramas en vuelo.');
  }

  Future<bool> _write(List<int> bytes,
      {bool heartbeat = false, bool coalesceColor = false, int? preset}) {
    if (heartbeat && (_writePumping || _writeQueue.isNotEmpty)) {
      // Latido descartado: ya hay actividad, no hace falta.
      return Future<bool>.value(true);
    }
    if (coalesceColor) {
      // Solo importa el último color pedido: los A5 de color que
      // aún esperan en cola ya no salen.
      for (final queued in _writeQueue.where((q) => q.coalesceColor)) {
        if (!queued.completer.isCompleted) queued.completer.complete(false);
      }
      _writeQueue.removeWhere((q) => q.coalesceColor);
    }
    final item = _QueuedWrite(bytes,
        heartbeat: heartbeat, coalesceColor: coalesceColor, preset: preset);
    if (heartbeat) {
      _writeQueue.add(item);
    } else {
      // Antes que cualquier heartbeat encolado, detrás de los
      // demás comandos del usuario/control ya en espera.
      final firstHeartbeat = _writeQueue.indexWhere((q) => q.heartbeat);
      if (firstHeartbeat < 0) {
        _writeQueue.add(item);
      } else {
        _writeQueue.insert(firstHeartbeat, item);
      }
    }
    _pumpWrites();
    return item.completer.future;
  }

  Future<void> _pumpWrites() async {
    if (_writePumping) return;
    _writePumping = true;
    try {
      while (_writeQueue.isNotEmpty) {
        // Silencio tras preset cálido: ninguna trama (ni
        // heartbeat) sale hasta que asiente el color.
        final quietLeft = _quietUntil.difference(DateTime.now());
        if (quietLeft > Duration.zero) {
          _logLine('Silencio cálido: esperando '
              '${quietLeft.inMilliseconds} ms antes de la '
              'siguiente trama.');
          await Future.delayed(quietLeft);
        }
        final item = _writeQueue.removeAt(0);
        final watch = Stopwatch()..start();
        // La escritura real nunca se abandona: aunque el ACK
        // tarde más de 2 s, ninguna otra trama entra hasta que
        // esta termina o la conexión se cae y la hace fallar.
        final raw = _writeRaw(item.bytes);
        bool acked;
        try {
          await raw.timeout(const Duration(seconds: 2));
          acked = true;
          _logLine('→ TX: ${_hex(item.bytes)} '
              '(con respuesta, ${watch.elapsedMilliseconds} ms)');
        } on TimeoutException {
          acked = false;
          _logLine('→ TX: ${_hex(item.bytes)} (con respuesta, '
              'SIN ACK en 2000 ms; esperando a que el GATT '
              'libere antes de la siguiente trama)');
          if (!item.completer.isCompleted) item.completer.complete(false);
          // SIN ACK: parar de mandar. Se descartan colores y
          // heartbeats en cola (nada de tormenta de reintentos)
          // y la UI pide reinicio físico.
          _resetHint = tr('connectFailed');
          notifyListeners();
          for (final queued
              in _writeQueue.where((q) => q.coalesceColor || q.heartbeat)) {
            if (!queued.completer.isCompleted) {
              queued.completer.complete(false);
            }
          }
          _writeQueue.removeWhere((q) => q.coalesceColor || q.heartbeat);
          try {
            await raw;
          } catch (_) {
            // La caída de conexión libera el GATT; el error ya
            // se reportó como SIN ACK a quien llamó.
          }
          continue;
        } catch (e) {
          if (!item.completer.isCompleted) {
            item.completer.completeError(e);
          }
          continue;
        }
        if (!item.completer.isCompleted) item.completer.complete(acked);
        if (acked && _resetHint != null) {
          _resetHint = null;
          notifyListeners();
        }
        if (item.preset != null && warmPresets.contains(item.preset)) {
          _quietUntil = DateTime.now().add(const Duration(milliseconds: 1500));
          _logLine('Preset cálido ${item.preset} confirmado: '
              'silencio de 1.5 s sin tramas (ni heartbeat).');
        }
        await Future.delayed(const Duration(milliseconds: 100));
      }
    } finally {
      _writePumping = false;
    }
  }

  Future<void> _writeRaw(List<int> bytes) async {
    if (_rxChar == null) throw StateError('No conectado al lightstick.');
    final props = _rxChar!.properties;
    // Escritura CON respuesta, como la app oficial:
    // writeRXCharacteristic nunca cambia el tipo de escritura, así
    // que Android usa WRITE_TYPE_DEFAULT (con confirmación GATT).
    final bool withoutResponse;
    if (props.write) {
      withoutResponse = false;
    } else if (props.writeWithoutResponse) {
      withoutResponse = true;
    } else {
      throw StateError('La característica 92a4 no permite escribir.');
    }
    await _rxChar!.write(bytes, withoutResponse: withoutResponse);
  }

  /// Manda un preset A5 y registra el conteo ACK/SIN ACK de ese
  /// preset en la sesión. Variante 01 = color fijo (oficial);
  /// variante 02 = solo preview de verificación, colapsa el
  /// color a preset % 4 (probado en vivo el 14 dic 2026).
  ///
  /// [hybrid] (cambios explícitos de color y encendido): manda
  /// primero variante 02, que sí prende el LED, e inmediatamente
  /// variante 01 con el mismo preset, para que el 01 recolore
  /// sobre el LED ya encendido. Motivo: el 14 dic 2026 la
  /// variante 01 sola, tras la verificación, no encendió nada
  /// aunque todas las escrituras tuvieron ACK. El heartbeat NO
  /// usa híbrido (repite solo 01) para no parpadear cada 4 s.
  Future<bool> _sendPresetFrame(int preset,
      {int variant = 0x01,
      bool quiet = false,
      bool hybrid = false,
      bool heartbeat = false,
      bool coalesce = false}) async {
    // Blanco (preset 0) confirmado en vivo el 14 dic 2026: no
    // prende blanco, mezcla/bloquea el stick. Nunca se manda.
    if (preset == 0) {
      _logLine('Preset 0 (blanco) no se manda: en vivo bloquea '
          'el lightstick.');
      return false;
    }
    if (hybrid && variant == 0x01) {
      _logLine('→ A5 preset $preset variante 02+01');
      await _write([0xFF, 0xA5, 0x02, preset & 0xFF, 0x02, 0xFF]);
    }
    final acked = await _write([0xFF, 0xA5, 0x02, preset & 0xFF, variant, 0xFF],
        heartbeat: heartbeat, coalesceColor: coalesce, preset: preset);
    if (!acked) {
      _resetHint = tr('connectFailed');
      notifyListeners();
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
    if (_log.length > 200) _log.removeRange(0, _log.length - 200);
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

/// Una trama en espera en la cola de escrituras BLE.
class _QueuedWrite {
  _QueuedWrite(this.bytes,
      {this.heartbeat = false, this.coalesceColor = false, this.preset});

  final List<int> bytes;

  /// Latido de keep-alive: prioridad baja y descartable.
  final bool heartbeat;

  /// Color A5 del usuario/show: si llega otro color antes de
  /// que salga, este se descarta y solo sale el último.
  final bool coalesceColor;

  /// Preset A5 de la trama, para el silencio tras cálidos.
  final int? preset;

  final Completer<bool> completer = Completer<bool>();
}
