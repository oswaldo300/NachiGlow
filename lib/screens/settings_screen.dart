import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_settings.dart';
import '../l10n.dart';
import '../ble/nachimbong_ble.dart';
import '../widgets/nachimbong_spinner.dart';

/// Configuraciones: tema de la app, reporte de errores con el
/// registro BLE, diagnóstico y ajustes genéricos.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.ble,
  });

  final AppSettings settings;
  final NachimbongBle ble;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _languageLoading = false;
  Color? _revealColor;
  int _revealSeq = 0;
  Offset? _revealCenter;
  final GlobalKey _stackKey = GlobalKey();

  AppSettings get settings => widget.settings;
  NachimbongBle get ble => widget.ble;

  String get _logText => ble.log.join('\n');

  /// Últimas líneas del registro, truncadas a un tamaño
  /// seguro para URL/correo. El registro completo se copia
  /// al portapapeles para pegarlo si hace falta.
  String get _logExcerpt {
    final lines = ble.log;
    final tail = lines.length <= 50 ? lines : lines.sublist(lines.length - 50);
    var text = tail.join('\n');
    if (text.length > 3500) text = text.substring(text.length - 3500);
    return text;
  }

  Future<void> _reportByEmail(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _logText));
    final url = Uri(
      scheme: 'mailto',
      // Correo de Oswaldo para reportes.
      path: 'oswaldomoreno300@protonmail.com',
      queryParameters: {
        'subject': tr('reportSubject'),
        'body': '${tr('reportBody')}$_logExcerpt',
      },
    );
    final ok = await launchUrl(url);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? tr('reportCopied') : tr('reportMailFail')),
        ),
      );
    }
  }

  Future<void> _copyLog(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _logText));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('logCopied'))),
      );
    }
  }

  Future<void> _exportBackup() async {
    final json = await settings.exportBackup();
    await Share.shareXFiles(
      [
        XFile.fromData(
          Uint8List.fromList(utf8.encode(json)),
          name: 'nachiglow-backup.json',
          mimeType: 'application/json',
        ),
      ],
      subject: 'NachiGlow backup',
    );
  }

  Future<void> _importBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    final bytes = result?.files.single.bytes;
    if (bytes == null) return;
    final ok = await settings.importBackup(utf8.decode(bytes));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(ok ? tr('backupImported') : tr('backupImportFail'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        key: _stackKey,
        children: [
          Positioned(
            top: -160,
            left: -80,
            right: -80,
            height: 380,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    kCrimson.withOpacity(0.20),
                    const Color(0xFF2A050B).withOpacity(0.10),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
          SafeArea(
            child: ListenableBuilder(
              listenable: settings,
              // Al cambiar idioma, el contenido cruza con un
              // fundido + leve desplazamiento en vez de saltar.
              builder: (context, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.015),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: ListView(
                  key: ValueKey(settings.language),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon:
                              const Icon(Icons.arrow_back, color: Colors.white),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        Text(
                          tr('settings'),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: Icon(Icons.help_outline, color: kCrimsonLight),
                          tooltip: tr('help'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const _HelpScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _SettingsTitle(tr('language')),
                    const SizedBox(height: 10),
                    _SettingsCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final lang in AppLanguage.values)
                                AnimatedScale(
                                  scale: settings.language == lang ? 1.06 : 1.0,
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  child: ChoiceChip(
                                    label:
                                        Text('${lang.flag} ${lang.nativeName}'),
                                    selected: settings.language == lang,
                                    onSelected: (_) async {
                                      if (settings.language == lang) return;
                                      setState(() => _languageLoading = true);
                                      settings.setLanguage(lang);
                                      await Future<void>.delayed(
                                          const Duration(milliseconds: 450));
                                      if (mounted) {
                                        setState(
                                            () => _languageLoading = false);
                                      }
                                    },
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            tr('languageHint'),
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    _SettingsTitle(tr('theme')),
                    const SizedBox(height: 10),
                    _SettingsCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final accent in AppAccent.values)
                                Listener(
                                  onPointerDown: (event) {
                                    final box = _stackKey.currentContext
                                        ?.findRenderObject() as RenderBox?;
                                    if (box != null) {
                                      _revealCenter =
                                          box.globalToLocal(event.position);
                                    }
                                  },
                                  child: ChoiceChip(
                                  label: Text(accent == AppAccent.materialYou
                                      ? accent.label
                                      : tr(
                                          'accent${accent.name[0].toUpperCase()}${accent.name.substring(1)}')),
                                  selected: settings.accent == accent,
                                  avatar: accent == AppAccent.materialYou
                                      ? const Icon(Icons.palette_outlined,
                                          size: 18)
                                      : CircleAvatar(
                                          radius: 9,
                                          backgroundColor: accent.seed,
                                        ),
                                  onSelected: (_) async {
                                    if (!MediaQuery.disableAnimationsOf(
                                        context)) {
                                      setState(() {
                                        _revealColor = accent.seed;
                                        _revealSeq++;
                                      });
                                    }
                                    await settings.setAccent(accent);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            accent == AppAccent.materialYou &&
                                                    !settings
                                                        .materialYouAvailable
                                                ? tr('materialYouUnavailable')
                                                : tr('themeApplied').replaceAll(
                                                    '{name}',
                                                    accent ==
                                                            AppAccent
                                                                .materialYou
                                                        ? accent.label
                                                        : tr(
                                                            'accent${accent.name[0].toUpperCase()}${accent.name.substring(1)}')),
                                          ),
                                          duration: const Duration(seconds: 2),
                                        ),
                                      );
                                    }
                                  },
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            tr('themeHint'),
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    _SettingsCard(
                      padding: EdgeInsets.zero,
                      child: SwitchListTile(
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                        secondary: const Icon(Icons.music_note_outlined),
                        title: Text(tr('connSound')),
                        subtitle: Text(tr('connSoundHint')),
                        value: settings.connectionSound,
                        onChanged: settings.setConnectionSound,
                      ),
                    ),
                    const SizedBox(height: 26),
                    _SettingsTitle(tr('errorsDiag')),
                    const SizedBox(height: 10),
                    _SettingsCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _SettingsTile(
                            icon: Icons.mail_outline,
                            title: tr('sendReport'),
                            subtitle: tr('describeProblem'),
                            onTap: () => _reportByEmail(context),
                          ),
                          const _SettingsDivider(),
                          _SettingsTile(
                            icon: Icons.copy_outlined,
                            title: tr('copyLog'),
                            subtitle: '${ble.log.length} líneas',
                            onTap: () => _copyLog(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    _SettingsTitle(tr('backup')),
                    const SizedBox(height: 10),
                    _SettingsCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _SettingsTile(
                            icon: Icons.upload_outlined,
                            title: tr('exportBackup'),
                            subtitle: tr('exportHint'),
                            onTap: _exportBackup,
                          ),
                          const _SettingsDivider(),
                          _SettingsTile(
                            icon: Icons.download_outlined,
                            title: tr('importBackup'),
                            subtitle: tr('importHint'),
                            onTap: _importBackup,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    _SettingsTitle(tr('about')),
                    const SizedBox(height: 10),
                    _SettingsCard(
                      padding: EdgeInsets.zero,
                      child: _SettingsTile(
                        icon: Icons.lightbulb_outline,
                        title: 'NachiGlow',
                        subtitle: tr('aboutText'),
                      ),
                    ),
                    const SizedBox(height: 52),
                    const _Dedication(),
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
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  onEnd: () {
                    if (mounted) setState(() => _revealColor = null);
                  },
                  builder: (context, t, _) {
                    final size = MediaQuery.sizeOf(context);
                    final maxR = math.sqrt(
                        size.width * size.width + size.height * size.height);
                    return CustomPaint(
                      painter: _ThemeRevealPainter(
                        color: _revealColor!,
                        center: _revealCenter ??
                            Offset(size.width / 2, size.height * 0.35),
                        radius: maxR * t,
                        opacity: 0.30 * (1 - t),
                      ),
                    );
                  },
                ),
              ),
            ),
          if (_languageLoading)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withOpacity(0.45),
                child: const Center(child: NachimbongSpinner(size: 52)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tarjeta oscura premium consistente con el resto de la app.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withOpacity(0.06),
            const Color(0xFF1A0308).withOpacity(0.55),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kCrimson.withOpacity(0.22)),
      ),
      child: child,
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [kCrimsonLight, kCrimson, kCrimsonDeep],
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: kCrimson.withOpacity(0.40),
                blurRadius: 12,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 21),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white54)),
        trailing: onTap == null
            ? null
            : const Icon(Icons.chevron_right, color: Colors.white38),
        onTap: onTap,
      ),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(
      height: 1,
      indent: 78,
      endIndent: 18,
      color: Colors.white10,
    );
  }
}

class _SettingsTitle extends StatelessWidget {
  const _SettingsTitle(this.text);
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

/// Dedicatoria al fondo de Configuraciones, con corazón que
/// late y resplandor carmesí.
class _Dedication extends StatefulWidget {
  const _Dedication();

  @override
  State<_Dedication> createState() => _DedicationState();
}

class _DedicationState extends State<_Dedication>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _beat,
      builder: (context, _) {
        final t = _beat.value;
        // Doble latido: dos pulsos por ciclo.
        final pulse = math.max(
          math.exp(-math.pow((t - 0.12) * 9, 2)),
          0.7 * math.exp(-math.pow((t - 0.34) * 9, 2)),
        );
        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    kCrimson.withOpacity(0.35 + 0.3 * pulse),
                    Colors.transparent,
                  ],
                ),
              ),
              child: GestureDetector(
                onTap: () => _rainHearts(context),
                child: Transform.scale(
                  scale: 1 + 0.16 * pulse,
                  child: Icon(
                    Icons.favorite,
                    size: 40,
                    color: kCrimsonLight,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              tr('dedicationTitle'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr('dedicationBody'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60, height: 1.45),
            ),
          ],
        );
      },
    );
  }
}

/// Lluvia de corazones de arriba a abajo de toda la pantalla
/// al tocar el corazón de la dedicatoria. No bloquea toques
/// y se retira sola al terminar (~3 s).
void _rainHearts(BuildContext context) {
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _HeartRain(onDone: () => entry.remove()),
  );
  overlay.insert(entry);
}

class _HeartRain extends StatefulWidget {
  const _HeartRain({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_HeartRain> createState() => _HeartRainState();
}

class _HeartRainState extends State<_HeartRain>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..forward().whenComplete(widget.onDone);

  final _random = math.Random();
  late final List<_FallingHeart> _hearts = List.generate(
    30,
    (_) => _FallingHeart(
      x: _random.nextDouble(),
      delay: _random.nextDouble() * 0.45,
      speed: 0.75 + _random.nextDouble() * 0.5,
      size: 16 + _random.nextDouble() * 26,
      sway: 14 + _random.nextDouble() * 30,
      phase: _random.nextDouble() * math.pi * 2,
      opacity: 0.55 + _random.nextDouble() * 0.45,
    ),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          return Stack(
            children: [
              for (final heart in _hearts) _heartAt(heart, t, size),
            ],
          );
        },
      ),
    );
  }

  Widget _heartAt(_FallingHeart heart, double t, Size size) {
    final progress = ((t - heart.delay) / (1 - heart.delay)).clamp(0.0, 1.0);
    if (progress <= 0) return const SizedBox.shrink();
    final fall = Curves.easeIn.transform(progress) * heart.speed;
    final y = -50 + fall * (size.height + 100);
    final x = heart.x * size.width +
        math.sin(progress * math.pi * 4 + heart.phase) * heart.sway;
    final fade = progress < 0.85 ? 1.0 : 1.0 - (progress - 0.85) / 0.15;
    return Positioned(
      left: x,
      top: y,
      child: Opacity(
        opacity: (heart.opacity * fade).clamp(0.0, 1.0),
        child: Icon(
          Icons.favorite,
          size: heart.size,
          color: kCrimsonLight,
        ),
      ),
    );
  }
}

class _FallingHeart {
  const _FallingHeart({
    required this.x,
    required this.delay,
    required this.speed,
    required this.size,
    required this.sway,
    required this.phase,
    required this.opacity,
  });

  final double x;
  final double delay;
  final double speed;
  final double size;
  final double sway;
  final double phase;
  final double opacity;
}

/// Expansión radial del color de tema recién elegido,
/// igual que la del aro de colores en control.
class _ThemeRevealPainter extends CustomPainter {
  const _ThemeRevealPainter({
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
  bool shouldRepaint(_ThemeRevealPainter old) =>
      old.radius != radius || old.color != color || old.opacity != opacity;
}

/// Ayuda / preguntas frecuentes: conexión paso a paso,
/// errores comunes y avisos importantes.
class _HelpScreen extends StatelessWidget {
  const _HelpScreen();

  @override
  Widget build(BuildContext context) {
    final sections = <(String, String)>[
      (tr('helpConnectTitle'), tr('helpConnectBody')),
      (tr('helpPairTitle'), tr('helpPairBody')),
      (tr('helpBatteriesTitle'), tr('helpBatteriesBody')),
      (tr('helpStuckTitle'), tr('helpStuckBody')),
      (tr('helpColorsTitle'), tr('helpColorsBody')),
      (tr('helpErrorsTitle'), tr('helpErrorsBody')),
    ];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(tr('help')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
        children: [
          for (final section in sections) ...[
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: kCrimson.withOpacity(0.22)),
              ),
              child: ExpansionTile(
                iconColor: kCrimsonLight,
                collapsedIconColor: Colors.white54,
                title: Text(
                  section.$1,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        section.$2,
                        style:
                            const TextStyle(color: Colors.white70, height: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
