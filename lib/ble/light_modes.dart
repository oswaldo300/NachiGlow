import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import 'nachimbong_ble.dart';

/// Modos de luz estilo teclado gamer para el Nachimbong V1.
enum LightMode {
  fixed,
  gradient,
  rainbow,
  breathing,
  strobe, // Flash en la UI
  rotations,
  custom,
  music,
  // Efectos antes nativos (A4): ahora los corre este motor con
  // presets, porque las tramas A4 envenenaban la sesión en vivo.
  party,
  therapy,
  candle,
  twoColor,
}

/// Nombre visible de cada efecto para el registro.
String lightModeName(LightMode mode) => switch (mode) {
      LightMode.party => 'Party',
      LightMode.therapy => 'Therapy',
      LightMode.candle => 'Candle',
      LightMode.twoColor => 'Two Color',
      LightMode.rainbow => 'Rainbow',
      LightMode.rotations => 'Rotaciones',
      LightMode.breathing => 'Respiración',
      LightMode.strobe => 'Flash',
      LightMode.gradient => 'Degradado',
      LightMode.fixed => 'Fijo',
      LightMode.custom => 'Personalizado',
      LightMode.music => 'Música',
      _ => mode.name,
    };

/// Motor de shows y efectos de luz: manda colores con un Timer de
/// 100 ms; cada color pasa por setRgb, que lo mapea al preset A5
/// real alcanzable más cercano (solo hay 4: rojo, naranja,
/// verde y azul, vía A5 variante 02). Para el
/// timer si cambia el modo, se apaga la luz o se desconecta.
class LightShowEngine extends ChangeNotifier {
  LightShowEngine(this.ble) : music = MusicReactive(ble);

  final NachimbongBle ble;
  final MusicReactive music;

  LightMode? activeMode;
  bool get isRunning => _timer != null || music.isListening;

  /// Velocidad del show: 0.5x a 3x.
  double speed = 1.0;

  /// Colores para degradado (2) y personalizado (2-4).
  List<Color> colors = [Colors.red, Colors.blue];

  /// Sin uso: no hay fundido posible, todo es salto entre
  /// los 4 colores reales. Se conserva por compatibilidad.
  bool fade = false;

  /// Color base para respiración y estrobo.
  Color baseColor = Colors.red;

  Timer? _timer;
  bool _writing = false;

  // Estado interno de los shows.
  double _phase = 0; // 0..1 (degradado) o radianes (respiración)
  int _customIndex = 0;
  int _dwellTick = 0;
  bool _strobeOn = false;
  int _lastBrightness = -1;
  final math.Random _random = math.Random();
  int _effectPreset = 1; // preset actual del efecto en curso
  int _effectStep = 0; // paso/dirección del efecto en curso
  int _effectWait = 0; // ticks a esperar (Candle irregular)
  int _effectDir = 1; // dirección del vaivén (Therapy)

  static const _tick = Duration(milliseconds: 100);

  /// Arranca un modo. Para el show anterior si había uno.
  Future<void> start(LightMode mode, {Color? color}) async {
    await stop();
    activeMode = mode;
    if (color != null) baseColor = color;
    _phase = 0;
    _customIndex = 0;
    _dwellTick = 0;
    _strobeOn = false;
    _lastBrightness = -1;
    _effectPreset = NachimbongBle.nearestPreset(
        baseColor.red, baseColor.green, baseColor.blue);
    _effectStep = 0;
    _effectWait = 0;
    _effectDir = 1;
    _dwellTick = 0;

    switch (mode) {
      case LightMode.fixed:
        // Un solo color, sin timer.
        await _sendRgb(baseColor);
        notifyListeners();
        return;
      case LightMode.music:
        try {
          ble.setShowActive(true);
          await music.start();
        } catch (e) {
          activeMode = null;
          notifyListeners();
          rethrow;
        }
        notifyListeners();
        return;
      case LightMode.gradient:
      case LightMode.rainbow:
      case LightMode.breathing:
      case LightMode.strobe:
      case LightMode.rotations:
      case LightMode.custom:
      case LightMode.party:
      case LightMode.therapy:
      case LightMode.candle:
      case LightMode.twoColor:
        break;
    }

    ble.setShowActive(true);
    ble.logEffect('Efecto ${lightModeName(mode)} iniciado '
        '(motor de presets, sin A4).');
    if (mode == LightMode.gradient ||
        mode == LightMode.twoColor ||
        mode == LightMode.custom) {
      final names = colors
          .map((c) =>
              NachimbongBle.nearestRealColor(c.red, c.green, c.blue).name)
          .join(' + ');
      ble.logEffect('Colores del efecto: $names');
    }
    _timer = Timer.periodic(_tick, (_) => _onTick());
    notifyListeners();
  }

  /// Para el show actual (timer y/o micrófono). Cancela el timer
  /// por completo: ningún tick queda vivo tras parar, cambiar de
  /// modo o salir de la pantalla.
  /// [restoreFixed]: al parar un efecto desde la UI, regresar al
  /// preset fijo actual y dejar que el keep-alive retome. No se
  /// usa al apagar/desconectar/cambiar de color a mano.
  Future<void> stop({bool restoreFixed = false}) async {
    _timer?.cancel();
    _timer = null;
    if (music.isListening) await music.stop();
    ble.setShowActive(false);
    if (activeMode != null) {
      ble.logEffect('Efecto ${lightModeName(activeMode!)} detenido.');
      activeMode = null;
      notifyListeners();
      if (restoreFixed && ble.state == NachimbongState.connected) {
        try {
          await ble.powerOn();
        } catch (_) {}
      }
    }
  }

  void _onTick() {
    if (activeMode == null || activeMode == LightMode.fixed) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (ble.state != NachimbongState.connected) {
      stop();
      return;
    }
    switch (activeMode) {
      case LightMode.gradient:
        _tickGradient();
        break;
      case LightMode.rainbow:
        _tickRainbow();
        break;
      case LightMode.breathing:
        _tickBreathing();
        break;
      case LightMode.strobe:
        _tickStrobe();
        break;
      case LightMode.rotations:
        _tickRotations();
        break;
      case LightMode.custom:
        _tickCustom();
        break;
      case LightMode.party:
        _tickParty();
        break;
      case LightMode.therapy:
        _tickTherapy();
        break;
      case LightMode.candle:
        _tickCandle();
        break;
      case LightMode.twoColor:
        _tickTwoColor();
        break;
      default:
        break;
    }
  }

  /// Degradado: alterna SOLO entre los 2 colores elegidos, con
  /// salto directo. No hay fundido posible: el firmware solo
  /// salta entre los 4 colores reales y los pasos intermedios
  /// se veían como colores extra. Cada color elegido se mapea
  /// al real más cercano (setRgb). Periodo base ~0.8 s por
  /// color a 1x, más rápido que Two Color.
  void _tickGradient() {
    if (colors.length < 2) return;
    final every = (8 / speed).round().clamp(2, 40);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    _customIndex = (_customIndex + 1) % 2;
    _sendRgb(colors[_customIndex]);
  }

  /// Rotaciones: gira por los 4 colores reales en orden
  /// (rojo, naranja, verde, azul), un paso cada ~0.6 s a 1x.
  void _tickRotations() {
    final every = (6 / speed).round().clamp(2, 30);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    _effectStep = (_effectStep + 1) % NachimbongBle.realColors.length;
    _sendRealColor(_effectStep);
  }

  /// Arcoíris: recorre los 4 colores reales en orden, un paso
  /// cada ~1 s a 1x (la velocidad acorta o alarga el paso).
  /// No hay espectro completo: el firmware solo da 4 colores.
  void _tickRainbow() {
    final every = (10 / speed).round().clamp(2, 40);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    _effectStep = (_effectStep + 1) % NachimbongBle.realColors.length;
    _sendRealColor(_effectStep);
  }

  /// Party: colores reales al azar, rápido pero sin pasar de
  /// ~3 cambios por segundo a ninguna velocidad.
  void _tickParty() {
    final every = (3 / speed).round().clamp(2, 6);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    var next = _effectStep;
    while (next == _effectStep) {
      next = _random.nextInt(NachimbongBle.realColors.length);
    }
    _effectStep = next;
    _sendRealColor(next);
  }

  /// Therapy: cambio lento entre los colores reales, un paso
  /// cada ~2.5 s a 1x. Sin transiciones suaves posibles: el
  /// firmware solo salta entre los 4 colores.
  void _tickTherapy() {
    final every = (25 / speed).round().clamp(8, 100);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    _effectStep = (_effectStep + 1) % NachimbongBle.realColors.length;
    _sendRealColor(_effectStep);
  }

  /// Candle: parpadeo cálido app-driven, solo naranja con
  /// apagones cortos e irregulares, como una vela. Antes
  /// alternaba presets 2/3/4, que en real son verde, naranja
  /// y azul: por eso parecía Party. El A4 nativo 4 queda solo
  /// en modo autónomo, etiquetado como efecto del firmware.
  void _tickCandle() {
    if (_effectWait > 0) {
      _effectWait--;
      return;
    }
    _strobeOn = !_strobeOn;
    if (_strobeOn) {
      // Encendido 600-1100 ms a 1x.
      _effectWait = ((_random.nextInt(6) + 6) / speed).round().clamp(3, 24);
      _sendRealColor(1); // naranja
    } else {
      // Apagado 400-700 ms a 1x: antes era 100-200 ms y en
      // vivo (log 14 dic 02:13) el parpadeo no se veía, el
      // color parecía fijo. Cada toggle queda en el BLE log
      // (Show → preset / Show → apagar) para verificar que
      // el A2 realmente apaga.
      _effectWait = ((_random.nextInt(4) + 4) / speed).round().clamp(3, 16);
      _sendOff();
    }
  }

  /// Two Color: alterna los dos colores elegidos en la UI
  /// (colors[0] y colors[1]) cada ~1.5 s a 1x.
  void _tickTwoColor() {
    if (colors.length < 2) return;
    final every = (15 / speed).round().clamp(3, 60);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    _customIndex = (_customIndex + 1) % 2;
    _sendRgb(colors[_customIndex]);
  }

  /// Manda el color real [index] de NachimbongBle.realColors.
  void _sendRealColor(int index) {
    final c = NachimbongBle.realColors[index];
    _sendRgb(Color(c.argb));
  }

  /// Manda un preset directo, sin coalescencia de setRgb:
  /// para Flash, donde el apagado cancelaba el color en espera.
  void _sendPresetDirect(int preset) {
    ble.showPreset(preset);
  }

  /// Respiración (Dimming): pulso lento del color base,
  /// encendido y apagado como una respiración. No hay
  /// intensidad intermedia alcanzable (el A3 se ignora y el
  /// color solo salta entre 4), así que el pulso es on/off.
  /// Ciclo base ~4 s a 1x; x3 lo acelera de verdad.
  void _tickBreathing() {
    _phase += (2 * math.pi / 40) * speed; // 40 ticks = 4 s a 1x
    final on = math.sin(_phase) > 0;
    if (on == _strobeOn) return;
    _strobeOn = on;
    if (on) {
      _sendRgb(baseColor);
    } else {
      _sendOff();
    }
  }

  /// Flash: destellos del color base, encendido/apagado.
  /// Antes se quedaba fijo: alternaba cada 200 ms pero el
  /// color pasaba por la coalescencia de setRgb (250 ms) y el
  /// apagado cancelaba el color pendiente antes de salir.
  /// Ahora el encendido va directo por setPreset, el periodo
  /// es 500 ms a 1x y ningún toggle se pierde mientras una
  /// escritura sigue en curso.
  void _tickStrobe() {
    final every = (5 / speed).round().clamp(2, 20);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    _strobeOn = !_strobeOn;
    if (_strobeOn) {
      final real = NachimbongBle.nearestRealColor(
          baseColor.red, baseColor.green, baseColor.blue);
      _sendPresetDirect(real.preset);
    } else {
      _sendOff();
    }
  }

  /// Personalizado: recorre colors (2-4) con salto directo,
  /// sin fundido (no es posible con los 4 colores reales).
  /// Dwell base 1.5 s por color a 1x.
  void _tickCustom() {
    if (colors.length < 2) return;
    final ticksPerColor = (15 / speed).round().clamp(3, 60);
    _dwellTick++;
    if (_dwellTick == 1) {
      _sendRgb(colors[_customIndex % colors.length]);
    }
    if (_dwellTick >= ticksPerColor) {
      _dwellTick = 0;
      _customIndex = (_customIndex + 1) % colors.length;
    }
  }

  // ---------------- Escrituras BLE (con guarda anti-solape) ----------------

  void _sendRgb(Color c) {
    // Directo al preset real, sin coalescencia de setRgb ni
    // espera de ACK: la coalescencia cancelaba colores del
    // show y la espera congelaba el timer (14 dic 2026).
    final real =
        NachimbongBle.nearestRealColor(c.red, c.green, c.blue);
    ble.showPreset(real.preset);
  }

  Future<void> _sendBrightness(int level) async {
    if (_writing) return;
    _writing = true;
    try {
      await ble.setBrightness(level);
    } catch (_) {
    } finally {
      _writing = false;
    }
  }

  void _sendOff() {
    // FF A2 00 FF vía showLedOff: la FF A2 FF de powerOff no
    // apagaba en el parpadeo y el color se quedaba fijo.
    ble.showLedOff();
  }

  @override
  void dispose() {
    _timer?.cancel();
    music.dispose();
    super.dispose();
  }
}

/// Modo Música: escucha por el micrófono del teléfono y reacciona a los
/// golpes de la música.
///
/// El micrófono capta la música que sale del altavoz del teléfono y el
/// sonido ambiente de un concierto. La captura directa del audio interno
/// no está disponible para apps normales en Android, así que este modo
/// usa el micrófono (permiso RECORD_AUDIO).
class MusicReactive extends ChangeNotifier {
  MusicReactive(this.ble);

  final NachimbongBle ble;
  final AudioRecorder _recorder = AudioRecorder();

  StreamSubscription<Amplitude>? _ampSub;
  bool isListening = false;

  /// Nivel de volumen normalizado 0..1, para mostrarlo en la UI.
  double level = 0;

  double _ema = -50; // promedio móvil de la amplitud (dBFS)
  double _hue = 0;
  DateTime _lastBeat = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastBrightness = -1;
  bool _writing = false;

  /// Paleta de golpes: el tono avanza 137.5° (ángulo dorado) por golpe.
  static const double _beatHueStep = 137.5;

  Future<void> start() async {
    if (isListening) return;
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      throw Exception('Permiso de micrófono denegado.');
    }
    final path = '${Directory.systemTemp.path}/nachimbong_music.wav';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.wav),
      path: path,
    );
    _ema = -50;
    _lastBrightness = -1;
    isListening = true;
    notifyListeners();
    _ampSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 100))
        .listen(_onAmplitude);
  }

  Future<void> stop() async {
    await _ampSub?.cancel();
    _ampSub = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    isListening = false;
    level = 0;
    notifyListeners();
  }

  void _onAmplitude(Amplitude amp) {
    if (!isListening) return;
    final current = amp.current;
    level = ((current + 60) / 60).clamp(0.0, 1.0);
    notifyListeners();

    // Promedio móvil del volumen.
    _ema = _ema * 0.9 + current * 0.1;

    // Golpe: la amplitud sube de golpe sobre el promedio.
    final now = DateTime.now();
    final isBeat =
        current > _ema + 7 && now.difference(_lastBeat).inMilliseconds > 180;
    if (isBeat) {
      _lastBeat = now;
      _hue = (_hue + _beatHueStep) % 360;
      final c = HSVColor.fromAHSV(1.0, _hue, 0.9, 1.0).toColor();
      _sendRgb(c);
    }

    // El brillo sigue el volumen.
    final brightness = ((current + 55) / 50 * 10).round().clamp(2, 10);
    if (brightness != _lastBrightness) {
      _lastBrightness = brightness;
      _sendBrightness(brightness);
    }
  }

  Future<void> _sendRgb(Color c) async {
    if (_writing) return;
    _writing = true;
    try {
      await ble.setRgb(c.red, c.green, c.blue);
    } catch (_) {
    } finally {
      _writing = false;
    }
  }

  Future<void> _sendBrightness(int level) async {
    if (_writing) return;
    _writing = true;
    try {
      await ble.setBrightness(level);
    } catch (_) {
    } finally {
      _writing = false;
    }
  }

  @override
  void dispose() {
    _ampSub?.cancel();
    _recorder.dispose();
    super.dispose();
  }
}
