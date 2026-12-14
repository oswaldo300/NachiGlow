import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app_settings.dart';
import '../l10n.dart';
import '../ble/light_modes.dart';
import '../ble/nachimbong_ble.dart';
import '../widgets/connecting_lightstick.dart';

/// Carmesí del logo de NachiGlow, el acento de toda la app.
Color get _red => kCrimson;
Color get _redDeep => kCrimsonDeep;
Color get _redLight => kCrimsonLight;

/// Pantalla de control del Nachimbong V1 ya conectado.
///
/// Diseño premium sobre negro OLED puro: tarjetas de cristal,
/// orbe luminoso con el color actual y acentos carmesí.
class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key, required this.ble, required this.settings});

  final NachimbongBle ble;
  final AppSettings settings;

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  // Color inicial: el último que aplicó el servicio, para que la
  // pantalla y el stick coincidan al entrar o reconectar.
  // Solo hay 4 colores reales alcanzables (rojo, naranja,
  // verde, azul): el color inicial se ajusta al más cercano.
  late Color _color = Color(NachimbongBle.nearestRealColor(
          ble.lastRgb[0], ble.lastRgb[1], ble.lastRgb[2])
      .argb);
  bool _isOn = true;
  String? _busyAction;
  // Preset seleccionado inicial: el que el servicio ya aplicó
  // (p. ej. el color de la verificación), para que el aro no
  // amanezca en rojo cuando el stick prendió azul.
  late int? _selectedPreset = ble.lastPreset == 0 ||
          NachimbongBle.realColors.any((c) => c.preset == ble.lastPreset)
      ? ble.lastPreset
      : null;

  /// Dúo activo del aro (dos colores vecinos en el borde).
  (ColorChoice, ColorChoice)? _duo;

  late final LightShowEngine _engine;
  double _speed = 1.0;
  bool _fade = false;

  /// Secuencia del degradado: 4 posiciones, null = apagada.
  /// Tocar un círculo cicla rojo/naranja/verde/azul/apagado.
  final List<Color?> _sequenceColors = [
    Color(NachimbongBle.realColors[2].argb), // verde
    Color(NachimbongBle.realColors[3].argb), // azul
    null,
    null,
  ];

  /// Exactamente 2 colores para Two Color.
  final List<Color> _twoColors = [
    Color(NachimbongBle.realColors[0].argb), // rojo
    Color(NachimbongBle.realColors[3].argb), // azul
  ];

  /// Mientras el dedo arrastra la rueda, la página no
  /// desplaza: la rueda absorbe el gesto completo.
  bool _ringDragging = false;

  /// Expansión radial del color recién elegido por la pantalla.
  Color? _revealColor;
  int _revealSeq = 0;

  void _expandColor(Color c) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    setState(() {
      _revealColor = c;
      _revealSeq++;
    });
  }

  bool _celebrating = true;
  bool _reordering = false;
  Timer? _sleepTimer;
  int? _sleepSeconds;

  NachimbongBle get ble => widget.ble;

  Future<void> _run(String label, Future<void> Function() action) async {
    if (_busyAction != null) return;
    setState(() => _busyAction = label);
    try {
      await action();
    } catch (e) {
      ble.logEffect('Error en $label: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('statusError'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  @override
  void initState() {
    super.initState();
    _engine = LightShowEngine(ble);
    _engine.addListener(_onEngineChange);
    ble.addListener(_onBleChange);
    Future.delayed(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _celebrating = false);
    });
    // El motor de shows NO arranca solo: el modo por defecto es
    // color fijo y el timer solo corre si el usuario elige un show.
    // El encendido tras el handshake ya lo hizo el servicio BLE y
    // aquí no se manda ningún comando extra. La batería llega del
    // servicio estándar 180f/2a19; si falla, la UI muestra "—".
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _engine.removeListener(_onEngineChange);
    ble.removeListener(_onBleChange);
    _engine.dispose();
    super.dispose();
  }

  void _onBleChange() {
    if (!mounted) return;
    // Sincronizar con el color que el servicio reaplicó tras
    // reconectar, sin mandar ningún comando nuevo.
    if (!_engine.isRunning &&
        (ble.lastPreset == 0 ||
            NachimbongBle.realColors.any((c) => c.preset == ble.lastPreset)) &&
        _selectedPreset != ble.lastPreset) {
      _selectedPreset = ble.lastPreset;
      _color = Color(NachimbongBle.nearestRealColor(
              ble.lastRgb[0], ble.lastRgb[1], ble.lastRgb[2])
          .argb);
    }
    setState(() {});
  }

  void _onEngineChange() {
    if (mounted) setState(() {});
  }

  Future<void> _togglePower() async {
    await _run('encendido', () async {
      if (_isOn) {
        await _engine.stop();
        await ble.powerOff();
        setState(() => _isOn = false);
      } else {
        // powerOn reaplica último preset + brillo + último RGB:
        // nunca blanco total salvo que ese sea el color elegido.
        await ble.powerOn();
        setState(() => _isOn = true);
      }
    });
  }

  Future<void> _startShow(LightMode mode) async {
    if (mode == LightMode.music) {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('micPermission'))),
          );
        }
        return;
      }
    }
    await _run('show', () async {
      if (_engine.activeMode == mode) {
        // Tocar el efecto activo lo para y regresa al color fijo.
        await _engine.stop(restoreFixed: true);
        return;
      }
      if (mode == LightMode.therapy) _speed = 0.5;
      _engine.speed = _speed;
      _engine.fade = _fade;
      _engine.sequenceColors = List.of(_sequenceColors);
      _engine.twoColors = List.of(_twoColors);
      await _engine.start(mode, color: _color);
      if (mounted) setState(() => _isOn = true);
    });
  }

  String _sleepLabel(int seconds) => seconds < 60
      ? tr('secondsShort').replaceAll('{n}', '$seconds')
      : tr('minutesShort')
          .replaceAll('{n}', '${(seconds / 60).ceil()}');

  Future<void> _customSleepTimer() async {
    final minCtl = TextEditingController();
    final secCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('sleepTimer')),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: minCtl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('sleepMinutesField')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: secCtl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('sleepSecondsField')),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final total = (int.tryParse(minCtl.text.trim()) ?? 0) * 60 +
        (int.tryParse(secCtl.text.trim()) ?? 0);
    if (total > 0) _setSleepTimer(total);
  }

  Future<void> _editBatteryExpected() async {
    final ctl = TextEditingController(
        text: ble.assumedBatteryHours
            .toStringAsFixed(ble.assumedBatteryHours % 1 == 0 ? 0 : 1));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('batteryExpectedTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('batteryExpectedHint')),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final hours = double.tryParse(ctl.text.trim().replaceAll(',', '.'));
    if (hours != null && hours > 0) {
      await ble.setAssumedBatteryHours(hours);
      if (mounted) setState(() {});
    }
  }

  void _setSleepTimer(int? seconds) {
    _sleepTimer?.cancel();
    setState(() => _sleepSeconds = seconds);
    if (seconds == null) return;
    _sleepTimer = Timer(Duration(seconds: seconds), () async {
      if (!mounted) return;
      await _engine.stop();
      try {
        await ble.powerOff();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _isOn = false;
          _sleepSeconds = null;
        });
      }
    });
  }

  static const _modeMeta = <String, (LightMode, String, IconData, String)>{
    'strobe': (LightMode.strobe, 'flash', Icons.flash_on, 'flashDesc'),
    'breathing': (LightMode.breathing, 'breathing', Icons.air, 'breathingDesc'),
    'party': (LightMode.party, 'party', Icons.celebration, 'partyDesc'),
    'rainbow': (LightMode.rainbow, 'rainbow', Icons.waves, 'rainbowDesc'),
    'rotations': (
      LightMode.rotations,
      'rotations',
      Icons.rotate_right,
      'rotationsDesc'
    ),
    'gradient': (
      LightMode.gradient,
      'gradient',
      Icons.blur_linear,
      'gradientDesc'
    ),
    'therapy': (LightMode.therapy, 'therapy', Icons.spa, 'therapyDesc'),
    'candle': (
      LightMode.candle,
      'candle',
      Icons.local_fire_department,
      'candleDesc'
    ),
    'twoColor': (
      LightMode.twoColor,
      'twoColor',
      Icons.gradient,
      'twoColorDesc'
    ),
    'music': (LightMode.music, 'music', Icons.music_note, 'musicDesc'),
  };

  @override
  Widget build(BuildContext context) {
    final showMode = _engine.activeMode;
    final showRunning = _engine.isRunning;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.55),
                radius: 1.25,
                colors: [
                  (_isOn ? _color : Colors.black).withOpacity(0.16),
                  Colors.black,
                ],
              ),
            ),
            child: SafeArea(
              child: SingleChildScrollView(
                physics:
                    _ringDragging ? const NeverScrollableScrollPhysics() : null,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(
                      ble: ble,
                      onDisconnect: () async {
                        await _engine.stop();
                        await ble.disconnect();
                      },
                    ),
                    if (ble.resetHint != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _red.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _red.withOpacity(0.45)),
                        ),
                        child: Text(
                          ble.resetHint!,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                    const SizedBox(height: 26),
                    // Orbe luminoso: refleja color y encendido, toca para
                    // prender o apagar.
                    Center(
                        child: _HeroOrb(
                            color: _color,
                            isOn: _isOn,
                            onTap: _busyAction != null ? null : _togglePower)),
                    const SizedBox(height: 14),
                    Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Text(
                          _isOn ? tr('on') : tr('off'),
                          key: ValueKey(_isOn),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 2.4,
                            color: _isOn ? Colors.white : Colors.white38,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    _SectionTitle(tr('color')),
                    const SizedBox(height: 4),
                    Text(
                      tr('colorsAvail'),
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    _GlassCard(
                      child: Column(
                        children: [
                          _ColorRing(
                            onDragChanged: (dragging) {
                              if (_ringDragging != dragging) {
                                setState(() => _ringDragging = dragging);
                              }
                            },
                            selected: _selectedPreset,
                            duo: _duo,
                            onPick: (choice) {
                              // Sin guarda de "ocupado": un toque de
                              // color nunca se pierde; la UI se mueve
                              // al instante y la cola BLE serializa.
                              final c = Color(choice.argb);
                              setState(() {
                                _color = c;
                                _isOn = true;
                                _selectedPreset = choice.preset;
                                _duo = null;
                              });
                              _expandColor(c);
                              () async {
                                await _engine.stop();
                                await ble.setPreset(choice.preset,
                                    rgb: [c.red, c.green, c.blue]);
                              }();
                            },
                            onDuo: (a, b) {
                              if (_busyAction != null) return;
                              _run('duo', () async {
                                // Dúo = alternancia estricta de esos
                                // 2 colores (motor twoColor), NO
                                // degradado: el fundido mezclaba
                                // presets intermedios y salían
                                // todos los colores.
                                _engine.twoColors = [
                                  Color(a.argb),
                                  Color(b.argb),
                                ];
                                setState(() {
                                  _duo = (a, b);
                                  _selectedPreset = null;
                                  _isOn = true;
                                });
                                await _engine.start(LightMode.twoColor);
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    _SectionTitle(tr('modes')),
                    const SizedBox(height: 10),
                    _GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var mi = 0;
                              mi < widget.settings.modeOrder.length;
                              mi++)
                            Builder(builder: (context) {
                              final key = widget.settings.modeOrder[mi];
                              final meta = _modeMeta[key]!;
                              return GestureDetector(
                                onLongPress: () =>
                                    setState(() => _reordering = true),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _EffectRow(
                                        pill: _Pill(
                                          label: tr(meta.$2),
                                          icon: meta.$3,
                                          selected: showMode == meta.$1,
                                          onTap:
                                              _busyAction != null || _reordering
                                                  ? null
                                                  : () => _startShow(meta.$1),
                                        ),
                                        description: tr(meta.$4),
                                        last: mi ==
                                            widget.settings.modeOrder.length -
                                                1,
                                      ),
                                    ),
                                    if (_reordering) ...[
                                      IconButton(
                                        icon: const Icon(Icons.arrow_upward,
                                            size: 18),
                                        onPressed: mi == 0
                                            ? null
                                            : () {
                                                final order = List.of(
                                                    widget.settings.modeOrder);
                                                final tmp = order[mi - 1];
                                                order[mi - 1] = order[mi];
                                                order[mi] = tmp;
                                                widget.settings
                                                    .setModeOrder(order);
                                                setState(() {});
                                              },
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.arrow_downward,
                                            size: 18),
                                        onPressed: mi ==
                                                widget.settings.modeOrder
                                                        .length -
                                                    1
                                            ? null
                                            : () {
                                                final order = List.of(
                                                    widget.settings.modeOrder);
                                                final tmp = order[mi + 1];
                                                order[mi + 1] = order[mi];
                                                order[mi] = tmp;
                                                widget.settings
                                                    .setModeOrder(order);
                                                setState(() {});
                                              },
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  tr('reorderHint'),
                                  style: const TextStyle(
                                      color: Colors.white38, fontSize: 11.5),
                                ),
                              ),
                              if (_reordering)
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _reordering = false),
                                  child: Text(tr('reorderDone')),
                                ),
                            ],
                          ),
                          // Selectores solo en efectos multicolor.
                          if (showMode == LightMode.gradient ||
                              showMode == LightMode.rotations) ...[
                            const SizedBox(height: 18),
                            Text(
                              tr('sequencePick'),
                              style: TextStyle(
                                  color: Colors.white54, fontSize: 13),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                for (var i = 0; i < 4; i++)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: _SequenceDot(
                                      color: _sequenceColors[i],
                                      onTap: () {
                                        setState(() {
                                          _sequenceColors[i] =
                                              _nextSequenceColor(
                                                  _sequenceColors[i]);
                                          _engine.sequenceColors =
                                              List.of(_sequenceColors);
                                        });
                                        final c = _sequenceColors[i];
                                        ble.logEffect('Secuencia ${i + 1}: '
                                            '${c == null ? 'apagada' : NachimbongBle.nearestRealColor(c.red, c.green, c.blue).name}');
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          if (showMode == LightMode.twoColor) ...[
                            const SizedBox(height: 16),
                            Text(
                              tr('twoColorPick'),
                              style: TextStyle(
                                  color: Colors.white54, fontSize: 13),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                for (var i = 0; i < 2; i++)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: _GlossyDot(
                                      color: _twoColors[i],
                                      size: 46,
                                      selected: true,
                                      onTap: () {
                                        final current =
                                            NachimbongBle.nearestRealColor(
                                                _twoColors[i].red,
                                                _twoColors[i].green,
                                                _twoColors[i].blue);
                                        final idx = NachimbongBle.realColors
                                            .indexOf(current);
                                        final next = NachimbongBle.realColors[
                                            (idx + 1) %
                                                NachimbongBle
                                                    .realColors.length];
                                        setState(() {
                                          _twoColors[i] = Color(next.argb);
                                          _engine.twoColors =
                                              List.of(_twoColors);
                                        });
                                        ble.logEffect(
                                            '${tr('twoColor')} ${i + 1}: ${next.name}');
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          if (showMode != null) ...[
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Text(tr('speed')),
                                Expanded(
                                  child: _RedSlider(
                                    value: _speed,
                                    min: 0.5,
                                    max: 3.0,
                                    divisions: 5,
                                    label: '${_speed.toStringAsFixed(1)}x',
                                    onChanged: (v) {
                                      setState(() => _speed = v);
                                      _engine.speed = v;
                                    },
                                  ),
                                ),
                                SizedBox(
                                  width: 42,
                                  child: Text(
                                    '${_speed.toStringAsFixed(1)}x',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (showMode == LightMode.music) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: _red.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(18),
                                border:
                                    Border.all(color: _red.withOpacity(0.35)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: _red,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _engine.music.isListening
                                              ? tr('musicListening')
                                              : tr('micOff'),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  ListenableBuilder(
                                    listenable: _engine.music,
                                    builder: (context, _) => ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        value: _engine.music.level,
                                        minHeight: 8,
                                        color: _red,
                                        backgroundColor: Colors.white12,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    tr('musicHint'),
                                    style: TextStyle(
                                        color: Colors.white54, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (showRunning) ...[
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _run('parar', () => _engine.stop()),
                              icon: const Icon(Icons.stop),
                              label: Text(tr('stopShow')),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _redLight,
                                side: BorderSide(color: _red.withOpacity(0.6)),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const SizedBox(height: 22),
                    _GlassCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.bedtime_outlined,
                                  color: Colors.white70),
                              const SizedBox(width: 12),
                              Text(
                                tr('sleepTimer'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tr('sleepTimerHint'),
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              ChoiceChip(
                                label: Text(tr('sleepOff')),
                                selected: _sleepSeconds == null,
                                onSelected: (_) => _setSleepTimer(null),
                              ),
                              for (final m in [10, 30, 60])
                                ChoiceChip(
                                  label: Text(tr('minutesShort')
                                      .replaceAll('{n}', '$m')),
                                  selected: _sleepSeconds == m * 60,
                                  onSelected: (_) => _setSleepTimer(m * 60),
                                ),
                              ChoiceChip(
                                label: Text(_sleepSeconds != null &&
                                        ![600, 1800, 3600]
                                            .contains(_sleepSeconds)
                                    ? _sleepLabel(_sleepSeconds!)
                                    : tr('sleepCustom')),
                                selected: _sleepSeconds != null &&
                                    ![600, 1800, 3600].contains(_sleepSeconds),
                                onSelected: (_) => _customSleepTimer(),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    _GlassCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                ble.batteryEstimateLow
                                    ? Icons.battery_alert
                                    : Icons.battery_std,
                                color: ble.batteryEstimateLow
                                    ? Colors.orangeAccent
                                    : Colors.white70,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  '${tr('battery')}: '
                                  '${ble.batteryEstimatePercent}% · '
                                  '${(ble.batteryUsageSeconds / 60).round()} '
                                  '${tr('batteryUsageMinutes')}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                              TextButton(
                                onPressed: () => ble.resetBatteryEstimate(),
                                child: Text(tr('batteryNewBatteries')),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          GestureDetector(
                            onLongPress: _editBatteryExpected,
                            child: Text(
                              tr('batteryNote').replaceAll(
                                  '{h}',
                                  ble.assumedBatteryHours.toStringAsFixed(
                                      ble.assumedBatteryHours % 1 == 0
                                          ? 0
                                          : 1)),
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 12),
                            ),
                          ),
                          if (ble.batteryEstimateLow) ...[
                            const SizedBox(height: 6),
                            Text(
                              tr('batteryLowWarning'),
                              style: const TextStyle(
                                  color: Colors.orangeAccent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_revealColor != null)
            Positioned.fill(
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(_revealSeq),
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOutCubic,
                  onEnd: () {
                    if (mounted) setState(() => _revealColor = null);
                  },
                  builder: (context, t, _) {
                    final size = MediaQuery.sizeOf(context);
                    final maxR = math.sqrt(
                        size.width * size.width + size.height * size.height);
                    return CustomPaint(
                      painter: _ColorRevealPainter(
                        color: _revealColor!,
                        center: Offset(size.width / 2, size.height * 0.28),
                        radius: maxR * t,
                        opacity: 0.32 * (1 - t),
                      ),
                    );
                  },
                ),
              ),
            ),
          if (_celebrating)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withOpacity(0.82),
                  child: Center(
                    child: SizedBox(
                      height: 340,
                      child: ConnectingLightstick(
                        state: NachimbongState.connected,
                        soundEnabled: false,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Encabezado: nombre, estado de conexión y desconectar.
class _Header extends StatelessWidget {
  const _Header({required this.ble, required this.onDisconnect});

  final NachimbongBle ble;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'NachiGlow',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bluetooth_connected, size: 15, color: _redLight),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        ble.device?.platformName ?? 'Stray Kids Light Stick',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12.5, color: Colors.white70),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white10),
          ),
          child: IconButton(
            icon: const Icon(Icons.bluetooth_disabled),
            tooltip: tr('disconnect'),
            onPressed: onDisconnect,
          ),
        ),
      ],
    );
  }
}

/// Círculo del color elegido expandiéndose por la pantalla
/// y desvaneciéndose al asentarse el tinte de fondo.
class _ColorRevealPainter extends CustomPainter {
  const _ColorRevealPainter({
    required this.color,
    required this.center,
    required this.radius,
    required this.opacity,
  });

  final Color color;
  final Offset center;
  final double radius;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = color.withOpacity(opacity.clamp(0.0, 1.0)),
    );
  }

  @override
  bool shouldRepaint(_ColorRevealPainter old) =>
      old.radius != radius || old.color != color || old.opacity != opacity;
}

/// Orbe luminoso con el color actual; tocarlo prende o apaga.
class _HeroOrb extends StatelessWidget {
  const _HeroOrb(
      {required this.color, required this.isOn, required this.onTap});

  final Color color;
  final bool isOn;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        width: 152,
        height: 152,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-0.35, -0.4),
            radius: 1.15,
            colors: isOn
                ? [
                    Color.lerp(color, Colors.white, 0.55)!,
                    color,
                    Color.lerp(color, Colors.black, 0.45)!,
                  ]
                : const [
                    Color(0xFF2A2A2A),
                    Color(0xFF161616),
                    Color(0xFF0A0A0A),
                  ],
          ),
          border: Border.all(
            color: isOn ? color.withOpacity(0.7) : Colors.white12,
          ),
          boxShadow: isOn
              ? [
                  BoxShadow(
                    color: color.withOpacity(0.55),
                    blurRadius: 48,
                    spreadRadius: 6,
                  ),
                ]
              : const [],
        ),
        child: Icon(
          Icons.power_settings_new,
          size: 52,
          color: isOn ? Colors.white : Colors.white38,
        ),
      ),
    );
  }
}

/// Tarjeta de cristal sobre el negro OLED.
class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child, this.padding});

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
      ),
      child: child,
    );
  }
}

/// Título de sección en versalitas con espaciado amplio.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 2.2,
        color: Colors.white54,
      ),
    );
  }
}

/// Pastilla seleccionable con indicador rojo animado.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(colors: [_redLight, _red, _redDeep])
              : null,
          color: selected ? null : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? _red.withOpacity(0.8) : Colors.white12,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: _red.withOpacity(0.45),
                    blurRadius: 18,
                    spreadRadius: 1,
                  ),
                ]
              : const [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 17, color: selected ? Colors.white : Colors.white70),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila de efecto: pastilla + explicación breve al lado.
class _EffectRow extends StatelessWidget {
  const _EffectRow({
    required this.pill,
    required this.description,
    this.last = false,
  });

  final Widget pill;
  final String description;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        children: [
          SizedBox(
            width: 132,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(fit: BoxFit.scaleDown, child: pill),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              description,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Círculo de color con brillo y anillo de selección animado.
class _GlossyDot extends StatelessWidget {
  const _GlossyDot({
    required this.color,
    required this.selected,
    required this.onTap,
    this.size = 38,
  });

  final Color color;
  final bool selected;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutBack,
        scale: selected ? 1.14 : 1.0,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.4, -0.45),
              radius: 1.1,
              colors: [
                Color.lerp(color, Colors.white, 0.5)!,
                color,
                Color.lerp(color, Colors.black, 0.3)!,
              ],
            ),
            border: Border.all(
              color: selected ? Colors.white : Colors.white24,
              width: selected ? 2.4 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: color.withOpacity(0.6),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ]
                : const [],
          ),
        ),
      ),
    );
  }
}

/// Slider con el carmesí de NachiGlow.
class _RedSlider extends StatelessWidget {
  const _RedSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.label,
  });

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: _red,
        inactiveTrackColor: Colors.white12,
        thumbColor: _redLight,
        overlayColor: _red.withOpacity(0.18),
        valueIndicatorColor: _redDeep,
        trackHeight: 5,
      ),
      child: Slider(
        value: value,
        min: min,
        max: max,
        divisions: divisions,
        label: label,
        onChanged: onChanged,
      ),
    );
  }
}

/// Siguiente estado de una posición de secuencia: cicla los
/// 4 colores reales y luego apagado (null).
Color? _nextSequenceColor(Color? current) {
  if (current == null) return Color(NachimbongBle.realColors[0].argb);
  final real =
      NachimbongBle.nearestRealColor(current.red, current.green, current.blue);
  final idx = NachimbongBle.realColors.indexOf(real);
  if (idx >= NachimbongBle.realColors.length - 1) return null;
  return Color(NachimbongBle.realColors[idx + 1].argb);
}

class _SequenceDot extends StatelessWidget {
  const _SequenceDot({required this.color, required this.onTap});

  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = color;
    if (c == null) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withOpacity(0.03),
            border: Border.all(color: Colors.white24),
          ),
          child: const Icon(Icons.power_settings_new,
              size: 18, color: Colors.white38),
        ),
      );
    }
    return _GlossyDot(color: c, size: 46, selected: true, onTap: onTap);
  }
}

/// Aro de colores con SOLO los 4 colores reales alcanzables
/// (rojo, naranja, verde, azul). Tocar un segmento manda ese
/// color; arrastrar mueve el indicador como un deslizador
/// circular y al soltar aplica: si queda justo en el borde
/// entre dos colores, se activa el modo dúo alternando esos
/// dos vecinos (4 dúos posibles).
class _ColorRing extends StatefulWidget {
  const _ColorRing({
    required this.onDragChanged,
    required this.selected,
    required this.duo,
    required this.onPick,
    required this.onDuo,
  });

  final ValueChanged<bool> onDragChanged;
  final int? selected;
  final (ColorChoice, ColorChoice)? duo;
  final void Function(ColorChoice choice) onPick;
  final void Function(ColorChoice a, ColorChoice b) onDuo;

  @override
  State<_ColorRing> createState() => _ColorRingState();
}

class _ColorRingState extends State<_ColorRing> {
  static const double _size = 230;

  /// Ángulo del indicador (0 = arriba, horario). Null = sin
  /// arrastre; se deriva de la selección/dúo.
  double? _dragAngle;

  double get _angle {
    if (_dragAngle != null) return _dragAngle!;
    final choices = NachimbongBle.realColors;
    final duo = widget.duo;
    if (duo != null) {
      final i = choices.indexOf(duo.$1);
      return (i + 1) * math.pi / 2;
    }
    for (var i = 0; i < choices.length; i++) {
      if (choices[i].preset == widget.selected) {
        return (i + 0.5) * math.pi / 2;
      }
    }
    return math.pi / 4;
  }

  void _updateAngle(Offset local) {
    final center = const Offset(_size / 2, _size / 2);
    final v = local - center;
    if (v.distance < _size * 0.20) return;
    var angle = math.atan2(v.dx, -v.dy);
    if (angle < 0) angle += 2 * math.pi;
    setState(() => _dragAngle = angle);
  }

  void _commit() {
    final angle = _angle;
    final choices = NachimbongBle.realColors;
    // Distancia al borde más cercano (múltiplos de 90°).
    final quarter = math.pi / 2;
    final nearestBorder = (angle / quarter).round() * quarter;
    var diff = (angle - nearestBorder).abs();
    if (diff > math.pi) diff = 2 * math.pi - diff;
    const duoTolerance = 0.13; // ~7.5°
    if (diff <= duoTolerance) {
      final borderIndex = (angle / quarter).round() % 4;
      final a = choices[(borderIndex + 3) % 4];
      final b = choices[borderIndex % 4];
      widget.onDuo(a, b);
    } else {
      final index = (angle / (2 * math.pi) * choices.length).floor() % 4;
      widget.onPick(choices[index]);
    }
    setState(() => _dragAngle = null);
  }

  @override
  Widget build(BuildContext context) {
    final choices = NachimbongBle.realColors;
    ColorChoice? current;
    for (final c in choices) {
      if (c.preset == widget.selected) current = c;
    }
    final duo = widget.duo;
    String colorName(ColorChoice c) => switch (c.preset) {
          1 => tr('colorRed'),
          3 => tr('colorYellow'),
          10 => tr('colorGreen'),
          _ => tr('colorBlue'),
        };
    final label = duo != null
        ? '${colorName(duo.$1)} + ${colorName(duo.$2)}'
        : (current == null ? tr('swipeTap') : colorName(current));
    // Listener (no GestureDetector): el arrastre continuo no
    // compite en la arena de gestos con el scroll de la
    // pantalla, así el indicador sigue el dedo en tiempo
    // real alrededor de todo el aro.
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (d) {
        final center = const Offset(_size / 2, _size / 2);
        if ((d.localPosition - center).distance < _size * 0.20) {
          // Centro sin acción: el blanco (preset 0) en vivo
          // mezcla/bloquea el stick (14 dic 2026), se quitó.
          return;
        }
        widget.onDragChanged(true);
        _updateAngle(d.localPosition);
      },
      onPointerMove: (d) => _updateAngle(d.localPosition),
      onPointerUp: (_) {
        widget.onDragChanged(false);
        _commit();
      },
      onPointerCancel: (_) {
        widget.onDragChanged(false);
        _commit();
      },
      child: SizedBox(
        width: _size,
        height: _size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Ángulo directo, sin tween: la bolita sigue el dedo
            // 1:1. El tween anterior peleaba con el arrastre y
            // daba la vuelta larga al cruzar el borde superior.
            CustomPaint(
              size: const Size(_size, _size),
              painter: _ColorRingPainter(
                selected: widget.selected,
                angle: _angle,
                duo: duo != null,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Icon(
                    duo != null ? Icons.swap_horiz : Icons.lightbulb_outline,
                    key: ValueKey(label),
                    size: 30,
                    color: duo != null
                        ? Colors.white
                        : (current == null
                            ? Colors.white54
                            : Color(current.argb)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (duo != null)
                  Text(
                    tr('duoMode'),
                    style: TextStyle(fontSize: 11, color: Colors.white54),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorRingPainter extends CustomPainter {
  const _ColorRingPainter({
    required this.selected,
    required this.angle,
    required this.duo,
  });

  final int? selected;
  final double angle;
  final bool duo;

  @override
  void paint(Canvas canvas, Size size) {
    final choices = NachimbongBle.realColors;
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.16;
    final radius = size.width / 2 - stroke / 2 - 6;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final colors = [for (final c in choices) Color(c.argb)];

    // Segmentos sólidos por cuadrante, sin degradado entre
    // colores: el degradado azul->rojo se veía morado. Cada
    // segmento es el color real que manda el lightstick,
    // con una rendija oscura entre vecinos.
    final sweep = 2 * math.pi / choices.length;
    for (var i = 0; i < choices.length; i++) {
      final segPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt
        ..color = colors[i];
      canvas.drawArc(
        rect,
        -math.pi / 2 + i * sweep + 0.035,
        sweep - 0.07,
        false,
        segPaint,
      );
      // Resplandor del segmento.
      final segGlow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 12
        ..color = colors[i].withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
      canvas.drawArc(
        rect,
        -math.pi / 2 + i * sweep + 0.035,
        sweep - 0.07,
        false,
        segGlow,
      );
    }

    // Brillo superior: arco blanco translúcido para volumen.
    final glossPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 0.45
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withOpacity(0.18);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius + stroke * 0.22),
      -math.pi * 0.85,
      math.pi * 0.7,
      false,
      glossPaint,
    );

    // Segmento seleccionado: arco más grueso y luminoso sobre
    // su cuadrante, con borde blanco fino.
    for (var i = 0; i < choices.length; i++) {
      if (choices[i].preset != selected) continue;
      final selPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 10
        ..strokeCap = StrokeCap.round
        ..color = colors[i];
      canvas.drawArc(
        rect,
        -math.pi / 2 + i * sweep + 0.05,
        sweep - 0.10,
        false,
        selPaint,
      );
      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withOpacity(0.85);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius + (stroke + 10) / 2),
        -math.pi / 2 + i * sweep + 0.05,
        sweep - 0.10,
        false,
        borderPaint,
      );
    }

    // Indicador deslizable sobre el aro.
    final thumbCenter = Offset(
      center.dx + radius * math.sin(angle),
      center.dy - radius * math.cos(angle),
    );
    canvas.drawCircle(
      thumbCenter,
      stroke * 0.42,
      Paint()
        ..color = Colors.white
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawCircle(
      thumbCenter,
      stroke * 0.30,
      Paint()..color = duo ? _red : Colors.white,
    );
    canvas.drawCircle(
      thumbCenter,
      stroke * 0.42,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white.withOpacity(0.9),
    );

    // Centro oscuro limpio con borde sutil.
    final innerRadius = radius - stroke / 2 - 10;
    final centerPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = const Color(0xFF0D0D10);
    canvas.drawCircle(center, innerRadius, centerPaint);
    final centerBorder = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withOpacity(0.10);
    canvas.drawCircle(center, innerRadius, centerBorder);
  }

  @override
  bool shouldRepaint(_ColorRingPainter oldDelegate) =>
      oldDelegate.selected != selected ||
      oldDelegate.angle != angle ||
      oldDelegate.duo != duo;
}
