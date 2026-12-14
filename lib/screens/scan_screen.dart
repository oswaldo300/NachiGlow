import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../app_settings.dart';
import '../ble/nachimbong_ble.dart';
import '../ble/saved_devices.dart';
import '../widgets/connecting_lightstick.dart';
import '../widgets/lightstick_render.dart';
import 'settings_screen.dart';

/// Pantalla principal: banner, pasarela V1/V2, escaneo y conexión.
///
/// Al tocar la tarjeta V1 empieza la búsqueda en esta misma pantalla.
/// La V2 se muestra como "Próximamente...".
class ScanScreen extends StatefulWidget {
  const ScanScreen({
    super.key,
    required this.settings,
    required this.ble,
    required this.savedDevices,
    required this.permissionsOk,
    required this.onRequestPermissions,
  });

  final AppSettings settings;
  final NachimbongBle ble;
  final SavedDevicesStore savedDevices;
  final bool permissionsOk;
  final VoidCallback onRequestPermissions;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final PageController _pageController = PageController(viewportFraction: 0.86);
  final ScrollController _logScrollController = ScrollController();
  int _page = 0;
  bool _showLog = false;
  int _lastLogLength = 0;

  NachimbongBle get ble => widget.ble;

  @override
  void initState() {
    super.initState();
    widget.savedDevices.addListener(_onSavedChanged);
    // En V1 la búsqueda arranca sola al entrar, sin tocar nada.
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoScan());
  }

  @override
  void didUpdateWidget(ScanScreen old) {
    super.didUpdateWidget(old);
    if (widget.permissionsOk && !old.permissionsOk) _autoScan();
  }

  void _autoScan() {
    if (!mounted || _page != 0 || !widget.permissionsOk) return;
    final busy = ble.state == NachimbongState.scanning ||
        ble.state == NachimbongState.connecting ||
        ble.state == NachimbongState.handshaking ||
        ble.state == NachimbongState.verifyingColor ||
        ble.state == NachimbongState.connected;
    if (!busy) ble.startScan();
  }

  void _onSavedChanged() {
    if (mounted) setState(() {});
  }


  @override
  void dispose() {
    widget.savedDevices.removeListener(_onSavedChanged);
    _pageController.dispose();
    _logScrollController.dispose();
    super.dispose();
  }

  /// Baja el registro hasta la última línea cuando llegan mensajes
  /// nuevos o al abrirlo, para que siempre se vea lo más reciente.
  void _scrollLogToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logScrollController.hasClients) {
        _logScrollController
            .jumpTo(_logScrollController.position.maxScrollExtent);
      }
    });
  }

  void _onTapV1() {
    final busy = ble.state == NachimbongState.connecting ||
        ble.state == NachimbongState.handshaking ||
        ble.state == NachimbongState.verifyingColor ||
        ble.state == NachimbongState.scanning;
    if (busy) return;
    if (!widget.permissionsOk) {
      widget.onRequestPermissions();
      return;
    }
    ble.startScan();
  }

  void _onTapV2() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('El soporte para la V2 llegará pronto...'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _renameSaved(SavedLightstick saved) async {
    final controller = TextEditingController(text: saved.customName);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A0308),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Renombrar lightstick'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nombre',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await widget.savedDevices.rename(saved.mac, name);
  }

  Future<void> _forgetSaved(SavedLightstick saved) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A0308),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Olvidar lightstick'),
        content: Text(
          '"${saved.customName}" dejará de aparecer en Mis lightsticks. '
          'Podrás encontrarlo de nuevo con el escaneo normal.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Olvidar'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await widget.savedDevices.forget(saved.mac);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Se olvidó "${saved.customName}"')),
      );
    }
  }

  /// Envuelve cada tarjeta de la pasarela con un efecto suave de
  /// escala y opacidad según qué tan lejos esté del centro.
  Widget _carouselCard(int index, Widget child) {
    return AnimatedBuilder(
      animation: _pageController,
      builder: (context, child) {
        var page = _page.toDouble();
        if (_pageController.hasClients && _pageController.page != null) {
          page = _pageController.page!;
        }
        final delta = (page - index).abs().clamp(0.0, 1.0);
        return Opacity(
          opacity: 1 - 0.35 * delta,
          child: Transform.scale(
            scale: 1 - 0.06 * delta,
            child: child,
          ),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isScanning = ble.state == NachimbongState.scanning;
    final isBusy = ble.state == NachimbongState.connecting ||
        ble.state == NachimbongState.handshaking ||
        ble.state == NachimbongState.verifyingColor;

    // Alto de la pasarela según la pantalla, para que banner +
    // tarjetas + estado + lista + registro nunca desborden.
    final carouselHeight =
        (MediaQuery.sizeOf(context).height * 0.38).clamp(260, 330).toDouble();
    // Alto cómodo para leer el registro completo sin que lo tape nada.
    final logHeight =
        (MediaQuery.sizeOf(context).height * 0.30).clamp(200, 280).toDouble();

    if (_showLog && ble.log.length != _lastLogLength) {
      _lastLogLength = ble.log.length;
      _scrollLogToBottom();
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Resplandor carmesí ambiental sobre el negro OLED.
          Positioned(
            top: -180,
            left: -80,
            right: -80,
            height: 420,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFDC143C).withOpacity(0.20),
                    const Color(0xFF2A050B).withOpacity(0.10),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
          SafeArea(
            // Todo el cuerpo desplaza: en pantallas bajas se hace scroll
            // en lugar de marcar overflow.
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Banner(
                    state: ble.state,
                    onMenu: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SettingsScreen(
                          settings: widget.settings,
                          ble: ble,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: carouselHeight,
                    child: PageView(
                      controller: _pageController,
                      physics: const BouncingScrollPhysics(),
                      onPageChanged: (i) {
                        setState(() => _page = i);
                        if (i == 0) _autoScan();
                      },
                      children: [
                        _carouselCard(
                          0,
                          _LightstickCard(
                            versionLabel: 'V1',
                            version: 1,
                            state: ble.state,
                            footer: isScanning
                                ? 'Buscando...'
                                : '',
                            footerIcon: Icons.bluetooth_searching,
                            highlighted: true,
                            onTap: _onTapV1,
                          ),
                        ),
                        _carouselCard(
                          1,
                          _LightstickCard(
                            versionLabel: 'V2',
                            version: 2,
                            state: NachimbongState.disconnected,
                            footer: 'Próximamente...',
                            footerIcon: Icons.hourglass_empty,
                            highlighted: false,
                            onTap: _onTapV2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 2; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: _page == i ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _page == i
                                ? const Color(0xFFDC143C)
                                : Colors.white24,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  // En V2 no se muestra nada de la V1: ni estado,
                  // ni guardados, ni resultados, ni conexión en
                  // proceso de ese lado.
                  if (_page == 0) ...[
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!widget.permissionsOk)
                          FilledButton.icon(
                            onPressed: widget.onRequestPermissions,
                            icon: const Icon(Icons.bluetooth),
                            label: const Text('Dar permisos de Bluetooth'),
                          ),
                        if (isScanning || isBusy) ...[
                          const LinearProgressIndicator(
                            color: Color(0xFFDC143C),
                            backgroundColor: Colors.white12,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            switch (ble.state) {
                              NachimbongState.scanning =>
                                'Buscando "Stray Kids Light Stick"... '
                                    'prende el lightstick y acércalo.',
                              NachimbongState.connecting => 'Conectando...',
                              NachimbongState.handshaking =>
                                'Emparejando con el lightstick...',
                              NachimbongState.verifyingColor =>
                                'Verificación de color en curso...',
                              _ => '',
                            },
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                        if (ble.state == NachimbongState.verifyingColor) ...[
                          const SizedBox(height: 14),
                          const Text(
                            '¿De qué color prendió el lightstick? Toca ese color',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              for (final choice in ble.verificationOptions)
                                GestureDetector(
                                  onTap: () =>
                                      ble.submitColorChoice(choice.preset),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 64,
                                        height: 64,
                                        decoration: BoxDecoration(
                                          color: Color(choice.argb),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color: Colors.white38, width: 2),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Color(choice.argb)
                                                  .withOpacity(0.6),
                                              blurRadius: 18,
                                              spreadRadius: 2,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(choice.name),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (ble.state == NachimbongState.error &&
                            ble.error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            ble.error!,
                            style: const TextStyle(color: Color(0xFFFF5C73)),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.savedDevices.devices.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        'MIS LIGHTSTICKS',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2.2,
                          color: Colors.white54,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final saved in widget.savedDevices.devices)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _SavedDeviceCard(
                          saved: saved,
                          enabled: !isBusy,
                          onTap: isBusy
                              ? null
                              : () {
                                  if (!widget.permissionsOk) {
                                    widget.onRequestPermissions();
                                    return;
                                  }
                                  ble.connectByMac(saved.mac);
                                },
                          onRename: () => _renameSaved(saved),
                          onForceVerification: isBusy
                              ? null
                              : () {
                                  ble.forceColorVerificationNextConnect();
                                  ble.connectByMac(saved.mac);
                                },
                          onForget: () => _forgetSaved(saved),
                        ),
                      ),
                  ],
                  const SizedBox(height: 14),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      'DISPOSITIVOS ENCONTRADOS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2.2,
                        color: Colors.white54,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (ble.scanResults.isEmpty)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 22),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.bluetooth_searching,
                              size: 30, color: Colors.white38),
                          SizedBox(height: 10),
                          Text(
                            'Nada por aquí todavía. Prende tu lightstick '
                            'y acércalo: la búsqueda ya está corriendo.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white54),
                          ),
                        ],
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: ble.scanResults.length,
                      itemBuilder: (context, i) {
                        final result = ble.scanResults[i];
                        return _DeviceTile(
                          result: result,
                          saved: widget.savedDevices
                              .byMac(result.device.remoteId.str),
                          enabled: !isBusy,
                          // Sin onTap mientras conecta: un segundo toque
                          // lanzaba otro flujo de conexión en paralelo.
                          onTap:
                              isBusy ? null : () => ble.connect(result.device),
                        );
                      },
                    ),
                  TextButton.icon(
                    onPressed: () {
                      setState(() => _showLog = !_showLog);
                      if (_showLog) _scrollLogToBottom();
                    },
                    icon:
                        Icon(_showLog ? Icons.expand_less : Icons.expand_more),
                    label: Text(
                        _showLog ? 'Ocultar registro' : 'Ver registro BLE'),
                  ),
                  if (_showLog) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.copy, size: 20),
                            tooltip: 'Copiar registro BLE',
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: ble.log.join('\n')),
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
                            onPressed: ble.clearLog,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: logHeight,
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            const Color(0xFF1A0308).withOpacity(0.70),
                            Colors.white.withOpacity(0.03),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: const Color(0xFFDC143C).withOpacity(0.22),
                        ),
                      ),
                      child: ble.log.isEmpty
                          ? const Text('Sin mensajes todavía.',
                              style: TextStyle(color: Colors.white54))
                          : ListView.builder(
                              controller: _logScrollController,
                              itemCount: ble.log.length,
                              itemBuilder: (context, i) => SelectableText(
                                ble.log[i],
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Encabezado héroe: logo de letras sobre degradado carmesí
/// profundo y negro, nombre de la app y píldora de estado.
class _Banner extends StatelessWidget {
  const _Banner({required this.state, required this.onMenu});

  final NachimbongState state;
  final VoidCallback onMenu;

  String get _statusText => switch (state) {
        NachimbongState.scanning => 'Buscando tu lightstick',
        NachimbongState.connecting => 'Conectando',
        NachimbongState.handshaking => 'Emparejando',
        NachimbongState.verifyingColor => 'Verificando color',
        NachimbongState.connected => 'Conectado',
        NachimbongState.error => 'Algo salió mal',
        NachimbongState.disconnected => 'Listo para conectar',
      };

  bool get _busy =>
      state == NachimbongState.scanning ||
      state == NachimbongState.connecting ||
      state == NachimbongState.handshaking ||
      state == NachimbongState.verifyingColor;

  @override
  Widget build(BuildContext context) {
    // Banner real de punta a punta: sin márgenes laterales,
    // solo esquinas inferiores redondeadas.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 10, 20, 20),
      decoration: BoxDecoration(
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(32)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2A050B), Color(0xFF1A0308), Colors.black],
        ),
        border: Border.all(
          color: const Color(0xFFDC143C).withOpacity(0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFDC143C).withOpacity(0.28),
            blurRadius: 36,
            spreadRadius: 1,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.menu, color: Colors.white),
                tooltip: 'Configuraciones',
                onPressed: onMenu,
              ),
            ],
          ),
          // Logo de letras en blanco sobre el fondo oscuro. Si el
          // archivo blanco aún no está en el proyecto, se muestra el
          // logo original dentro de una pastilla blanca.
          Image.asset(
            'assets/images/stray_kids_logo_white.png',
            height: 76,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Image.asset(
                  'assets/images/stray_kids_logo.png',
                  height: 44,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return const Text(
                      'STRAY KIDS',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 3,
                        color: Color(0xFF8B0A24),
                      ),
                    );
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          const Text(
            'NachiGlow',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.6,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Controla tu lightstick por Bluetooth',
            style: TextStyle(fontSize: 13.5, color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PulsingDot(active: _busy),
                const SizedBox(width: 8),
                Text(
                  _statusText,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Punto de estado que pulsa mientras la app está ocupada
/// (buscando, conectando o emparejando).
class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.active});

  final bool active;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_PulsingDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!widget.active && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 1;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = widget.active ? 0.35 + 0.65 * _pulse.value : 1.0;
        return Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: const Color(0xFFDC143C).withOpacity(t),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFDC143C).withOpacity(0.6 * t),
                blurRadius: 10,
                spreadRadius: 1,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Tarjeta de la pasarela con la foto real del lightstick.
class _LightstickCard extends StatelessWidget {
  const _LightstickCard({
    required this.versionLabel,
    required this.version,
    required this.state,
    required this.footer,
    required this.footerIcon,
    required this.highlighted,
    required this.onTap,
  });

  final String versionLabel;
  final int version;
  final NachimbongState state;
  final String footer;
  final IconData footerIcon;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(28),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withOpacity(0.07),
                  const Color(0xFF1A0308).withOpacity(0.55),
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: highlighted
                    ? const Color(0xFFDC143C).withOpacity(0.65)
                    : Colors.white10,
                width: highlighted ? 1.6 : 1,
              ),
              boxShadow: highlighted
                  ? [
                      BoxShadow(
                        color: const Color(0xFFDC143C).withOpacity(0.18),
                        blurRadius: 24,
                        spreadRadius: 1,
                      ),
                    ]
                  : const [],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    // Render dibujado sobre negro, sin fotos de
                    // tienda con fondo blanco. En V1 se anima
                    // según el estado real de conexión.
                    child: version == 1
                        ? ConnectingLightstick(state: state, version: 1)
                        : const LightstickRender(version: 2, lit: false),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        gradient: highlighted
                            ? const LinearGradient(
                                colors: [
                                  Color(0xFFFF5C73),
                                  Color(0xFFDC143C),
                                  Color(0xFF8B0A24),
                                ],
                              )
                            : null,
                        color: highlighted ? null : Colors.white12,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: highlighted
                            ? [
                                BoxShadow(
                                  color:
                                      const Color(0xFFDC143C).withOpacity(0.45),
                                  blurRadius: 14,
                                  spreadRadius: 1,
                                ),
                              ]
                            : const [],
                      ),
                      child: Text(
                        versionLabel,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Icon(
                      footerIcon,
                      size: 19,
                      color: highlighted
                          ? const Color(0xFFFF5C73)
                          : Colors.white54,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        footer,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight:
                              highlighted ? FontWeight.w600 : FontWeight.normal,
                          color: highlighted ? Colors.white : Colors.white60,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.result,
    required this.saved,
    required this.enabled,
    required this.onTap,
  });

  final ScanResult result;

  /// Si este MAC ya está guardado, se muestra su nombre
  /// personalizado en vez del nombre crudo del Bluetooth.
  final SavedLightstick? saved;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            const Color(0xFF2A050B).withOpacity(0.65),
            Colors.white.withOpacity(0.04),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFDC143C).withOpacity(0.30),
        ),
      ),
      // Material propio transparente: sin esto, el DecoratedBox de
      // cristal tapa el fondo y el splash del ListTile y Flutter
      // lanza la excepción "ListTile background color or ink
      // splashes may be invisible" en cada reconstrucción.
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFF5C73),
                  Color(0xFFDC143C),
                  Color(0xFF8B0A24)
                ],
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFDC143C).withOpacity(0.45),
                  blurRadius: 14,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: const Icon(Icons.bluetooth, color: Colors.white),
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  saved?.customName ??
                      (result.device.platformName.isEmpty
                          ? '(sin nombre)'
                          : result.device.platformName),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (saved != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC143C).withOpacity(0.18),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFFDC143C).withOpacity(0.55),
                    ),
                  ),
                  child: const Text(
                    'Guardado',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFF5C73),
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(
            '${result.device.remoteId} · ${result.rssi} dBm',
            style: const TextStyle(color: Colors.white54),
          ),
          trailing: const Icon(Icons.chevron_right, color: Colors.white54),
          enabled: enabled,
          onTap: onTap,
        ),
      ),
    );
  }
}

/// Tarjeta de un lightstick guardado: nombre personalizado, MAC,
/// última conexión y menú (renombrar, forzar verificación, olvidar).
/// Tocarla conecta directo por MAC, sin esperar al escaneo.
class _SavedDeviceCard extends StatelessWidget {
  const _SavedDeviceCard({
    required this.saved,
    required this.enabled,
    required this.onTap,
    required this.onRename,
    required this.onForceVerification,
    required this.onForget,
  });

  final SavedLightstick saved;
  final bool enabled;
  final VoidCallback? onTap;
  final VoidCallback onRename;
  final VoidCallback? onForceVerification;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            const Color(0xFFDC143C).withOpacity(0.16),
            const Color(0xFF2A050B).withOpacity(0.65),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFDC143C).withOpacity(0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFDC143C).withOpacity(0.16),
            blurRadius: 20,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFF5C73),
                  Color(0xFFDC143C),
                  Color(0xFF8B0A24),
                ],
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFDC143C).withOpacity(0.45),
                  blurRadius: 14,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: const Icon(Icons.bluetooth_connected, color: Colors.white),
          ),
          title: Text(
            saved.customName,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          subtitle: Text(
            '${saved.mac} · Última conexión ${saved.lastConnectedRelative}',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          trailing: PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white70),
            color: const Color(0xFF1A0308),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (value) {
              switch (value) {
                case 'rename':
                  onRename();
                case 'verify':
                  onForceVerification?.call();
                case 'forget':
                  onForget();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'rename',
                child: ListTile(
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Renombrar'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'verify',
                child: ListTile(
                  leading: Icon(Icons.palette_outlined),
                  title: Text('Forzar verificación de color'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'forget',
                child: ListTile(
                  leading: Icon(Icons.delete_outline),
                  title: Text('Olvidar'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          enabled: enabled,
          onTap: onTap,
        ),
      ),
    );
  }
}
