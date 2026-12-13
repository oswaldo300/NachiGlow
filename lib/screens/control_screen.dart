import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../ble/light_modes.dart';
import '../ble/nachimbong_ble.dart';

/// Pantalla de control del Nachimbong V1 ya conectado.
class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key, required this.ble});

  final NachimbongBle ble;

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  Color _color = Colors.red;
  double _brightness = 10;
  bool _isOn = true;
  bool _showLog = false;
  String? _busyAction;
  Timer? _colorDebounce;

  late final LightShowEngine _engine;
  double _speed = 1.0;
  bool _fade = true;

  /// 4 colores para los shows (degradado usa los 2 primeros,
  /// personalizado usa los 4). Tocar un círculo lo pinta con el color
  /// actual de la rueda.
  final List<Color> _showColors = [
    Colors.red,
    Colors.blue,
    Colors.green,
    const Color(0xFFFF00FF),
  ];

  NachimbongBle get ble => widget.ble;

  Future<void> _run(String label, Future<void> Function() action) async {
    setState(() => _busyAction = label);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error en $label: $e')),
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
    // Al entrar: prender el lightstick y aplicar el color actual,
    // para que nunca quede oscuro tras el handshake.
    Future.microtask(() async {
      try {
        await ble.powerOn();
        await ble.setRgb(_color.red, _color.green, _color.blue);
        if (mounted) setState(() => _isOn = true);
      } catch (_) {}
      ble.requestBattery().catchError((_) {});
    });
  }

  @override
  void dispose() {
    _colorDebounce?.cancel();
    _engine.removeListener(_onEngineChange);
    ble.removeListener(_onBleChange);
    _engine.dispose();
    super.dispose();
  }

  void _onBleChange() {
    if (mounted) setState(() {});
  }

  void _onEngineChange() {
    if (mounted) setState(() {});
  }

  Future<void> _startShow(LightMode mode) async {
    if (mode == LightMode.music) {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('El modo música necesita permiso de micrófono.'),
            ),
          );
        }
        return;
      }
    }
    await _run('show', () async {
      _engine.speed = _speed;
      _engine.fade = _fade;
      _engine.colors = List.of(_showColors);
      await _engine.start(mode, color: _color);
      if (mounted) setState(() => _isOn = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final showMode = _engine.activeMode;
    final showRunning = _engine.isRunning;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(
                color: Color(0xFFE53935),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lightbulb, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 8),
            const Text('NachiGlow'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.bluetooth_disabled),
            tooltip: 'Desconectar',
            onPressed: () async {
              await _engine.stop();
              await ble.disconnect();
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusChip(ble: ble),
            const SizedBox(height: 20),
            // Botón grande de encendido con el color actual.
            Center(
              child: GestureDetector(
                onTap: _busyAction != null
                    ? null
                    : () => _run('encendido', () async {
                          if (_isOn) {
                            await _engine.stop();
                            await ble.powerOff();
                            setState(() => _isOn = false);
                          } else {
                            await ble.powerOn();
                            setState(() => _isOn = true);
                          }
                        }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isOn ? _color : Colors.grey.shade800,
                    boxShadow: _isOn
                        ? [
                            BoxShadow(
                              color: _color.withOpacity(0.5),
                              blurRadius: 32,
                              spreadRadius: 4,
                            ),
                          ]
                        : [],
                  ),
                  child: Icon(
                    _isOn ? Icons.lightbulb : Icons.lightbulb_outline,
                    size: 48,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                _isOn ? 'Encendido' : 'Apagado',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 24),
            // Rueda de color.
            const Text(
              'Color',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ColorPicker(
              pickerColor: _color,
              onColorChanged: (c) {
                setState(() {
                  _color = c;
                  _isOn = true;
                });
                // Enviar en vivo, con una pequeña espera para no
                // saturar el Bluetooth mientras se arrastra.
                _colorDebounce?.cancel();
                _colorDebounce =
                    Timer(const Duration(milliseconds: 120), () {
                  ble
                      .setRgb(c.red, c.green, c.blue)
                      .catchError((_) {});
                });
              },
              enableAlpha: false,
              labelTypes: const [],
              paletteType: PaletteType.hueWheel,
              hexInputController: null,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busyAction != null
                  ? null
                  : () => _run('color', () async {
                        await ble.setRgb(_color.red, _color.green, _color.blue);
                      }),
              child: const Text('Aplicar color'),
            ),
            const SizedBox(height: 20),
            // Colores preset.
            const Text(
              'Colores preset',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: List.generate(28, (i) {
                final hue = (i * 360 / 28) % 360;
                final c = HSVColor.fromAHSV(1, hue, 0.9, 0.95).toColor();
                return GestureDetector(
                  onTap: _busyAction != null
                      ? null
                      : () => _run('color preset', () async {
                            await ble.setPreset(i);
                            setState(() {
                              _color = c;
                              _isOn = true;
                            });
                          }),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 20),
            // Brillo.
            const Text(
              'Brillo',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Row(
              children: [
                const Icon(Icons.brightness_low, size: 20),
                Expanded(
                  child: Slider(
                    value: _brightness,
                    min: 0,
                    max: 10,
                    divisions: 10,
                    label: '${_brightness.toInt()}',
                    onChanged: (v) => setState(() => _brightness = v),
                    onChangeEnd: (_) => _run(
                        'brillo', () => ble.setBrightness(_brightness.toInt())),
                  ),
                ),
                const Icon(Icons.brightness_high, size: 20),
                const SizedBox(width: 8),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${_brightness.toInt()}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Modos de efecto del lightstick (comando A4 nativo).
            const Text(
              'Modos de efecto',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ModeChip(
                  label: 'Party',
                  icon: Icons.celebration,
                  busy: _busyAction != null,
                  onTap: () => _run('modo', () async {
                    await ble.setMode(NachimbongBle.modeParty);
                    setState(() => _isOn = true);
                  }),
                ),
                _ModeChip(
                  label: 'Therapy',
                  icon: Icons.spa,
                  busy: _busyAction != null,
                  onTap: () => _run(
                      'modo', () => ble.setMode(NachimbongBle.modeTherapy)),
                ),
                _ModeChip(
                  label: 'Candle',
                  icon: Icons.local_fire_department,
                  busy: _busyAction != null,
                  onTap: () =>
                      _run('modo', () => ble.setMode(NachimbongBle.modeCandle)),
                ),
                _ModeChip(
                  label: 'Two Color',
                  icon: Icons.gradient,
                  busy: _busyAction != null,
                  onTap: () => _run(
                      'modo', () => ble.setMode(NachimbongBle.modeTwoColor)),
                ),
                _ModeChip(
                  label: 'Rainbow',
                  icon: Icons.looks,
                  busy: _busyAction != null,
                  onTap: () => _run(
                      'modo', () => ble.setMode(NachimbongBle.modeRainbow)),
                ),
              ],
            ),
            const SizedBox(height: 24),
            // -------- Modos de luz (shows personalizados) --------
            const Text(
              'Modos de luz',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Shows como los teclados gamer: elige un modo y la app manda '
              'los colores sola.',
              style: TextStyle(color: Colors.white60, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ShowChip(
                  label: 'Fijo',
                  icon: Icons.circle,
                  selected: showMode == LightMode.fixed,
                  onTap: () => _startShow(LightMode.fixed),
                ),
                _ShowChip(
                  label: 'Degradado',
                  icon: Icons.blur_linear,
                  selected: showMode == LightMode.gradient,
                  onTap: () => _startShow(LightMode.gradient),
                ),
                _ShowChip(
                  label: 'Arcoíris',
                  icon: Icons.looks,
                  selected: showMode == LightMode.rainbow,
                  onTap: () => _startShow(LightMode.rainbow),
                ),
                _ShowChip(
                  label: 'Respiración',
                  icon: Icons.air,
                  selected: showMode == LightMode.breathing,
                  onTap: () => _startShow(LightMode.breathing),
                ),
                _ShowChip(
                  label: 'Estrobo',
                  icon: Icons.flash_on,
                  selected: showMode == LightMode.strobe,
                  onTap: () => _startShow(LightMode.strobe),
                ),
                _ShowChip(
                  label: 'Personalizado',
                  icon: Icons.palette,
                  selected: showMode == LightMode.custom,
                  onTap: () => _startShow(LightMode.custom),
                ),
                _ShowChip(
                  label: 'Música',
                  icon: Icons.music_note,
                  selected: showMode == LightMode.music,
                  onTap: () => _startShow(LightMode.music),
                ),
              ],
            ),
            // Colores del show (degradado: 2, personalizado: 4).
            if (showMode == LightMode.gradient ||
                showMode == LightMode.custom) ...[
              const SizedBox(height: 16),
              Text(
                showMode == LightMode.gradient
                    ? 'Colores del degradado (toca uno para pintarlo con el color de la rueda)'
                    : 'Colores del show (toca uno para pintarlo con el color de la rueda)',
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0;
                      i < (showMode == LightMode.gradient ? 2 : 4);
                      i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _showColors[i] = _color;
                            if (showMode == LightMode.gradient ||
                                showMode == LightMode.custom) {
                              _engine.colors = List.of(_showColors);
                            }
                          });
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: _showColors[i],
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            // Fundido o salto (solo personalizado).
            if (showMode == LightMode.custom) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('Fundido'),
                  Switch(
                    value: _fade,
                    onChanged: (v) {
                      setState(() => _fade = v);
                      _engine.fade = v;
                    },
                  ),
                  const Text('Salto', style: TextStyle(color: Colors.white60)),
                ],
              ),
            ],
            // Velocidad (todos los shows animados menos fijo).
            if (showMode != null && showMode != LightMode.fixed) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('Velocidad'),
                  Expanded(
                    child: Slider(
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
                    width: 40,
                    child: Text(
                      '${_speed.toStringAsFixed(1)}x',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
            // Indicador de música escuchando.
            if (showMode == LightMode.music) ...[
              const SizedBox(height: 8),
              Card(
                color: const Color(0xFF2A1215),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE53935),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _engine.music.isListening
                                ? 'Escuchando... la luz baila con la música'
                                : 'El micrófono está apagado',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ListenableBuilder(
                        listenable: _engine.music,
                        builder: (context, _) => LinearProgressIndicator(
                          value: _engine.music.level,
                          color: const Color(0xFFE53935),
                          backgroundColor: Colors.white12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'El micrófono capta la música del altavoz y el '
                        'sonido del concierto. Cada golpe cambia de color '
                        'y el brillo sigue el volumen.',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            // Parar show.
            if (showRunning) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _run('parar', () => _engine.stop()),
                icon: const Icon(Icons.stop),
                label: const Text('Parar show'),
              ),
            ],
            const SizedBox(height: 20),
            // Batería.
            Card(
              child: ListTile(
                leading: const Icon(Icons.battery_std),
                title: Text(ble.batteryLevel == null
                    ? 'Batería: —'
                    : 'Batería: ${ble.batteryLevel}%'),
                trailing: IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Actualizar',
                  onPressed: _busyAction != null
                      ? null
                      : () => _run('batería', () => ble.requestBattery()),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => setState(() => _showLog = !_showLog),
              icon: Icon(_showLog ? Icons.expand_less : Icons.expand_more),
              label: Text(_showLog ? 'Ocultar registro' : 'Ver registro BLE'),
            ),
            if (_showLog) _LogCard(log: ble.log, onClear: ble.clearLog),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.ble});

  final NachimbongBle ble;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Chip(
        avatar: const Icon(Icons.bluetooth_connected,
            size: 18, color: Colors.green),
        label: Text(ble.device?.platformName ?? 'Stray Kids Light Stick'),
        backgroundColor: Colors.green.withOpacity(0.15),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.icon,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: busy ? null : onTap,
      icon: Icon(icon),
      label: Text(label),
    );
  }
}

class _ShowChip extends StatelessWidget {
  const _ShowChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 6),
          Text(label),
        ],
      ),
      selected: selected,
      selectedColor: const Color(0xFFE53935),
      onSelected: (_) => onTap(),
    );
  }
}

class _LogCard extends StatelessWidget {
  const _LogCard({required this.log, required this.onClear});

  final List<String> log;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  icon: const Icon(Icons.copy, size: 20),
                  tooltip: 'Copiar registro BLE',
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: log.join('\n')),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Registro BLE copiado'),
                        ),
                      );
                    }
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  tooltip: 'Borrar registro',
                  onPressed: onClear,
                ),
              ],
            ),
            SizedBox(
              height: 220,
              child: log.isEmpty
                  ? const Text('Sin mensajes todavía.')
                  : ListView.builder(
                      itemCount: log.length,
                      itemBuilder: (context, i) => SelectableText(
                        log[i],
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
