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
/// más cercano (variante 01 de color fijo). Para el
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

  /// En modo personalizado: true = fundido, false = salto.
  bool fade = true;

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

  /// Degradado: funde SOLO entre colors[0] y colors[1], ida y
  /// vuelta, por el camino corto de tono (HSV). Antes el lerp RGB
  /// rojo->azul pasaba por morados y la cuantización a presets
  /// dejaba ver como 4 colores; con A9 directo el fundido es
  /// continuo entre los 2 elegidos. Periodo base 4 s a 1x.
  void _tickGradient() {
    if (colors.length < 2) return;
    _phase += 0.1 * speed / 4.0; // 0.1 s por tick
    if (_phase >= 1) _phase -= 1;
    final t = _phase < 0.5 ? _phase * 2 : 2 - _phase * 2;
    final a = HSVColor.fromColor(colors[0]);
    final b = HSVColor.fromColor(colors[1]);
    var dh = b.hue - a.hue;
    if (dh > 180) dh -= 360;
    if (dh < -180) dh += 360;
    final c = HSVColor.fromAHSV(
      1.0,
      (a.hue + dh * t) % 360,
      a.saturation + (b.saturation - a.saturation) * t,
      a.value + (b.value - a.value) * t,
    ).toColor();
    _sendRgb(c);
  }

  /// Rotaciones: el tono gira continuo por todo el círculo,
  /// una vuelta cada ~12 s a 1x (la velocidad la acorta).
  void _tickRotations() {
    _phase = (_phase + 3.0 * speed) % 360; // grados por tick
    final c = HSVColor.fromAHSV(1.0, _phase, 0.95, 1.0).toColor();
    _sendRgb(c);
  }

  /// Arcoíris: recorre los presets 1..27 en orden, un paso cada
  /// ~0.5 s a 1x (la velocidad acorta o alarga el paso).
  void _tickRainbow() {
    final every = (5 / speed).round().clamp(2, 20);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    _effectPreset = _effectPreset >= 27 ? 1 : _effectPreset + 1;
    _sendPreset(_effectPreset);
  }

  /// Party: presets saturados al azar, rápido pero sin pasar de
  /// 5 destellos por segundo a ninguna velocidad.
  void _tickParty() {
    final every = (2 / speed).round().clamp(2, 4);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    var next = _effectPreset;
    while (next == _effectPreset) {
      next = 1 + _random.nextInt(27); // 1..27, sin blanco
    }
    _effectPreset = next;
    _sendPreset(next);
  }

  /// Therapy: respiración lenta entre pasos de preset de la misma
  /// familia de tono que el color base (±3 presets, ida y vuelta,
  /// un paso por segundo a 1x).
  void _tickTherapy() {
    final every = (10 / speed).round().clamp(4, 40);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    final base = NachimbongBle.nearestPreset(
        baseColor.red, baseColor.green, baseColor.blue);
    _effectStep += _effectDir;
    if (_effectStep >= 3) {
      _effectStep = 3;
      _effectDir = -1;
    } else if (_effectStep <= -3) {
      _effectStep = -3;
      _effectDir = 1;
    }
    _effectPreset = (base + _effectStep).clamp(1, 27);
    _sendPreset(_effectPreset);
  }

  /// Candle: parpadeo cálido irregular entre los presets 2, 3 y 4
  /// (naranja, ámbar, amarillo dorado), con esperas al azar.
  void _tickCandle() {
    if (_effectWait > 0) {
      _effectWait--;
      return;
    }
    _effectWait = ((_random.nextInt(5) + 2) / speed).round().clamp(1, 12);
    const warm = [2, 3, 4];
    var next = _effectPreset;
    while (next == _effectPreset) {
      next = warm[_random.nextInt(warm.length)];
    }
    _effectPreset = next;
    _sendPreset(next);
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

  /// Manda un preset de la tabla real vía setRgb (mapea a sí
  /// mismo) para reusar coalescencia y registro.
  void _sendPreset(int preset) {
    final argb = NachimbongBle.presets[preset].argb;
    _sendRgb(Color(argb));
  }

  /// Respiración (Dimming): el color base sube y baja de
  /// intensidad escalando su RGB (mapea a presets variante 02). Antes solo
  /// mandaba A3 de brillo, que el firmware ignora, y por eso
  /// nunca cambiaba ni a x3. Ciclo base ~4 s a 1x; la velocidad
  /// multiplica el avance de fase en cada tick.
  void _tickBreathing() {
    _phase += (2 * math.pi / 40) * speed; // 40 ticks = 4 s a 1x
    final scale = 0.15 + 0.85 * (0.5 + 0.5 * math.sin(_phase));
    final c = Color.fromARGB(
      255,
      (baseColor.red * scale).round().clamp(0, 255),
      (baseColor.green * scale).round().clamp(0, 255),
      (baseColor.blue * scale).round().clamp(0, 255),
    );
    _sendRgb(c);
  }

  /// Estrobo: alterna color y apagado. Máx 5 destellos/s (10 cmd/s).
  void _tickStrobe() {
    final every = (2 / speed).round().clamp(1, 4);
    _dwellTick++;
    if (_dwellTick < every) return;
    _dwellTick = 0;
    _strobeOn = !_strobeOn;
    if (_strobeOn) {
      _sendRgb(baseColor);
    } else {
      _sendOff();
    }
  }

  /// Personalizado: recorre colors (2-4). Con fundido interpola entre
  /// colores; con salto cambia de golpe. Dwell base 1.5 s por color a 1x.
  void _tickCustom() {
    if (colors.length < 2) return;
    final ticksPerColor = (15 / speed).round().clamp(3, 60);
    _dwellTick++;
    final from = colors[_customIndex % colors.length];
    final to = colors[(_customIndex + 1) % colors.length];
    if (fade) {
      final t = (_dwellTick / ticksPerColor).clamp(0.0, 1.0);
      final c = Color.lerp(from, to, t) ?? from;
      _sendRgb(c);
    } else if (_dwellTick == 1) {
      _sendRgb(from);
    }
    if (_dwellTick >= ticksPerColor) {
      _dwellTick = 0;
      _customIndex = (_customIndex + 1) % colors.length;
    }
  }

  // ---------------- Escrituras BLE (con guarda anti-solape) ----------------

  Future<void> _sendRgb(Color c) async {
    if (_writing) return;
    _writing = true;
    try {
      await ble.setRgb(c.red, c.green, c.blue);
    } catch (_) {
      // Si falla (p. ej. desconexión), el tick siguiente para el motor.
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

  Future<void> _sendOff() async {
    if (_writing) return;
    _writing = true;
    try {
      await ble.powerOff();
    } catch (_) {
    } finally {
      _writing = false;
    }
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
