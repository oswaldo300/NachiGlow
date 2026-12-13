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
}

/// Motor de shows de luz: manda comandos RGB (A9) y de brillo (A3) con un
/// Timer de 100 ms. Nunca manda más de ~10 comandos por segundo para no
/// saturar el BLE, y para el timer si cambia el modo, se apaga la luz o
/// se desconecta el lightstick.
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
  double _hue = 0;
  int _customIndex = 0;
  int _dwellTick = 0;
  bool _strobeOn = false;
  int _lastBrightness = -1;

  static const _tick = Duration(milliseconds: 100);

  /// Arranca un modo. Para el show anterior si había uno.
  Future<void> start(LightMode mode, {Color? color}) async {
    await stop();
    activeMode = mode;
    if (color != null) baseColor = color;
    _phase = 0;
    _hue = 0;
    _customIndex = 0;
    _dwellTick = 0;
    _strobeOn = false;
    _lastBrightness = -1;

    switch (mode) {
      case LightMode.fixed:
        // Un solo color, sin timer.
        await _sendRgb(baseColor);
        notifyListeners();
        return;
      case LightMode.music:
        try {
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
      case LightMode.custom:
        break;
    }

    _timer = Timer.periodic(_tick, (_) => _onTick());
    notifyListeners();
  }

  /// Para el show actual (timer y/o micrófono). Cancela el timer
  /// por completo: ningún tick queda vivo tras parar, cambiar de
  /// modo o salir de la pantalla.
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    if (music.isListening) await music.stop();
    if (activeMode != null) {
      activeMode = null;
      notifyListeners();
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
      case LightMode.custom:
        _tickCustom();
        break;
      default:
        break;
    }
  }

  /// Degradado: funde entre colors[0] y colors[1] con onda triangular.
  /// Periodo base 4 s a 1x.
  void _tickGradient() {
    if (colors.length < 2) return;
    _phase += 0.1 * speed / 4.0; // 0.1 s por tick
    if (_phase >= 1) _phase -= 1;
    final t = _phase < 0.5 ? _phase * 2 : 2 - _phase * 2;
    final c = Color.lerp(colors[0], colors[1], t) ?? colors[0];
    _sendRgb(c);
  }

  /// Arcoíris: el tono gira 0-360 continuamente.
  void _tickRainbow() {
    _hue = (_hue + 3.0 * speed) % 360;
    final c = HSVColor.fromAHSV(1.0, _hue, 0.9, 1.0).toColor();
    _sendRgb(c);
  }

  /// Respiración: el brillo sube y baja (comando A3).
  void _tickBreathing() {
    _phase += 0.25 * speed; // radianes por tick
    final level = (5 + 5 * math.sin(_phase)).round().clamp(0, 10);
    if (level != _lastBrightness) {
      _lastBrightness = level;
      _sendBrightness(level);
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
