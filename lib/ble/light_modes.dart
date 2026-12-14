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
  strobe,
  custom,
  music,
  // Efectos antes nativos (A4): ahora los corre este motor con
  // presets, porque las tramas A4 envenenaban la sesión en vivo.
  party,
  therapy,
  candle,
  twoColor,
  // ADAPTER (UI actual): "Rotaciones" corre el personalizado
  // estable (_tickCustom) sobre la secuencia elegida.
  rotations,
}

/// Nombre visible de cada efecto para el registro.
String lightModeName(LightMode mode) => switch (mode) {
      LightMode.party => 'Party',
      LightMode.therapy => 'Therapy',
      LightMode.candle => 'Candle',
      LightMode.twoColor => 'Two Color',
      LightMode.rainbow => 'Rainbow',
      _ => mode.name,
    };

/// Motor de shows y efectos de luz: manda colores con un Timer de
/// 100 ms; cada color pasa por setRgb, que lo mapea al preset A5
/// más cercano (variante 02, la única probada en vivo). Para el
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

  // ADAPTER (UI actual): selectores de secuencia (hasta 4,
  // null = apagada) y de dos colores. Al arrancar se vuelcan
  // a [colors], que es lo que lee el motor estable.
  List<Color?> _sequenceColors = [Colors.green, Colors.blue, null, null];
  List<Color?> get sequenceColors => _sequenceColors;
  set sequenceColors(List<Color?> value) {
    _sequenceColors = value;
    // Si el show corre, aplicar el cambio en vivo (antes solo
    // se volcaba al arrancar y tocar selectores no hacía nada).
    if (activeMode == LightMode.gradient ||
        activeMode == LightMode.rotations ||
        activeMode == LightMode.custom) {
      final picked = value.whereType<Color>().toList();
      if (picked.length >= 2) colors = picked;
    }
  }

  List<Color> _twoColors = [Colors.red, Colors.blue];
  List<Color> get twoColors => _twoColors;
  set twoColors(List<Color> value) {
    _twoColors = value;
    if (activeMode == LightMode.twoColor && value.length >= 2) {
      colors = List.of(value);
    }
  }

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
  final math.Random _random = math.Random();
  int _effectPreset = 1; // preset actual del efecto en curso
  int _effectStep = 0; // paso/dirección del efecto en curso
  int _effectWait = 0; // ticks a esperar (Candle irregular)
  int _effectDir = 1; // dirección del vaivén (Therapy)

  static const _tick = Duration(milliseconds: 100);

  /// Arranca un modo. Para el show anterior si había uno.
  Future<void> start(LightMode mode, {Color? color}) async {
    // ADAPTER: volcar selectores de la UI a [colors] estable.
    if (mode == LightMode.twoColor) {
      colors = List.of(twoColors);
    } else if (mode == LightMode.gradient ||
        mode == LightMode.rotations ||
        mode == LightMode.custom) {
      final picked = sequenceColors.whereType<Color>().toList();
      if (picked.length >= 2) colors = picked;
    }
    await stop();
    // Therapy arranca siempre suave: 0.5x por defecto
    // (el slider puede subirlo ya corriendo).
    if (mode == LightMode.therapy) speed = 0.5;
    activeMode = mode;
    if (color != null) baseColor = color;
    _phase = 0;
    _customIndex = 0;
    _dwellTick = 0;
    _strobeOn = false;
    _effectPreset = NachimbongBle.nearestPreset(
        baseColor.red, baseColor.green, baseColor.blue);
    _effectStep = 0;
    _effectWait = 0;
    _effectDir = 1;
    _breathStep = -1;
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
      case LightMode.rotations: // ADAPTER: = personalizado estable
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
      case LightMode.rotations: // ADAPTER: = personalizado estable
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

  /// Degradado: funde entre colors[0] y colors[1] con onda triangular.
  /// Periodo base 4 s a 1x.
  void _tickGradient() {
    if (colors.length < 2) return;
    // Recorre TODOS los colores elegidos abajo, en orden,
    // fundiendo de uno al siguiente y del último al primero.
    // (Antes solo fundía colors[0]<->colors[1] e ignoraba el
    // resto de selectores.)
    _phase += 0.1 * speed / 4.0; // 0.1 s por tick, 4 s por tramo
    if (_phase >= colors.length) _phase -= colors.length;
    final i = _phase.floor() % colors.length;
    final t = _phase - _phase.floor();
    final from = colors[i];
    final to = colors[(i + 1) % colors.length];
    final c = Color.lerp(from, to, t) ?? from;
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

  /// Candle: vela naranja con parpadeo irregular. Base preset 3
  /// (la clase naranja real; el 2 prende verde), con caídas
  /// cortas a rojo (preset 1) y apagones breves al azar, como
  /// una llama. Nada de fundido suave: eso es el degradado.
  void _tickCandle() {
    if (_effectWait > 0) {
      _effectWait--;
      return;
    }
    final roll = _random.nextInt(10); // parpadeo bien visible
    if (roll <= 1) {
      // Apagón corto e irregular (200-500 ms).
      _effectWait = ((_random.nextInt(4) + 2) / speed).round().clamp(1, 8);
      _effectPreset = 0;
      _sendOff();
    } else if (roll <= 4) {
      // Caída a rojo un instante (300-600 ms).
      _effectWait = ((_random.nextInt(4) + 3) / speed).round().clamp(1, 10);
      _effectPreset = 1;
      _sendPreset(1);
    } else {
      // Naranja sostenido, tramo irregular corto (0.3-0.8 s).
      _effectWait = ((_random.nextInt(6) + 3) / speed).round().clamp(2, 16);
      _effectPreset = 3;
      _sendPreset(3);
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

  /// Manda un preset de la tabla real vía setRgb (mapea a sí
  /// mismo) para reusar coalescencia y registro.
  void _sendPreset(int preset) {
    final argb = NachimbongBle.presets[preset].argb;
    _sendRgb(Color(argb));
  }

  /// Respiración: pulso suave de ~2 s sobre el color base,
  /// manejado por la app con presets y apagados. El A3 de
  /// brillo nunca tuvo efecto visible en este firmware, así
  /// que ya no se manda: la intensidad se simula con tres
  /// pasos (color base, preset vecino como transición y
  /// apagado breve) siguiendo una onda seno.
  int _breathStep = -1;
  void _tickBreathing() {
    _phase += 2 * math.pi * 0.1 / 2.0 * speed; // ciclo ~2 s a 1x
    final wave = math.sin(_phase); // -1..1
    final step = wave > 0.35 ? 2 : (wave > -0.35 ? 1 : 0);
    if (step == _breathStep) return;
    _breathStep = step;
    final base = NachimbongBle.nearestPreset(
        baseColor.red, baseColor.green, baseColor.blue);
    switch (step) {
      case 2:
        _sendPreset(base);
        break;
      case 1:
        // Transición: preset vecino (tono más tenue) o el base
        // si el vecino cae fuera de la tabla útil.
        _sendPreset(base > 1 ? base - 1 : base);
        break;
      default:
        _sendOff();
    }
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

  double _ema = -50; // promedio lento (fondo) de amplitud (dBFS)
  double _emaFast = -50; // promedio rápido (ataque)
  double _prevFast = -50;
  double _hue = 0;
  DateTime _lastBeat = DateTime.fromMillisecondsSinceEpoch(0);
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
    _emaFast = -50;
    _prevFast = -50;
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

    // Detección de golpe por ataque (onset), no solo volumen:
    // promedio rápido contra fondo lento + derivada positiva.
    // Un golpe de bajo sube el nivel de golpe en <100 ms; una
    // voz o un fundido suben lento y no disparan. La API de
    // amplitud no da espectro, así que el ataque rápido es el
    // mejor proxy del golpe sin capturar PCM crudo.
    _prevFast = _emaFast;
    _emaFast = _emaFast * 0.45 + current * 0.55;
    _ema = _ema * 0.94 + current * 0.06;
    final attack = _emaFast - _prevFast; // dB por muestra (100 ms)
    final overFloor = _emaFast - _ema;
    final now = DateTime.now();
    final isBeat = attack > 2.2 &&
        overFloor > 4.5 &&
        current > -42 &&
        now.difference(_lastBeat).inMilliseconds > 220;
    if (isBeat) {
      _lastBeat = now;
      _hue = (_hue + _beatHueStep) % 360;
      final c = HSVColor.fromAHSV(1.0, _hue, 0.9, 1.0).toColor();
      _sendRgb(c);
    }

    // Sin A3 de brillo: nunca tuvo efecto visible en vivo y
    // solo competía con los colores de los golpes.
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

  @override
  void dispose() {
    _ampSub?.cancel();
    _recorder.dispose();
    super.dispose();
  }
}
