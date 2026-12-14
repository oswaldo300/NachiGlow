import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_settings.dart';
import '../ble/nachimbong_ble.dart';

/// Configuraciones: tema de la app, reporte de errores con el
/// registro BLE, diagnóstico y ajustes genéricos.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.ble,
  });

  final AppSettings settings;
  final NachimbongBle ble;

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

  Future<void> _reportOnGitHub(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _logText));
    final body = Uri.encodeComponent(
      'Describe el problema:\n\n\n---\n'
      'Últimas líneas del registro BLE '
      '(el registro completo quedó copiado en tu portapapeles, '
      'pégalo aquí si te lo piden):\n```\n$_logExcerpt\n```',
    );
    final url = Uri.parse(
      'https://github.com/oswaldo300/NachiGlow/issues/new'
      '?title=${Uri.encodeComponent('Reporte desde la app')}&body=$body',
    );
    final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok
              ? 'Registro completo copiado; el ticket lleva las últimas líneas'
              : 'No se pudo abrir GitHub; registro copiado'),
        ),
      );
    }
  }

  Future<void> _reportByEmail(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _logText));
    final url = Uri(
      scheme: 'mailto',
      // Correo real de Oswaldo, dueño del proyecto.
      path: 'carrillomorenooswaldo@gmail.com',
      queryParameters: {
        'subject': 'NachiGlow: reporte de error',
        'body': 'Describe el problema:\n\n\n---\n'
            'Últimas líneas del registro BLE '
            '(el completo quedó copiado en tu portapapeles):\n'
            '$_logExcerpt',
      },
    );
    final ok = await launchUrl(url);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok
              ? 'Registro completo copiado por si lo necesitas pegar'
              : 'No se pudo abrir el correo; registro copiado'),
        ),
      );
    }
  }

  Future<void> _copyLog(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _logText));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registro BLE copiado')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Configuraciones'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
          children: [
            const _SettingsTitle('Tema de la app'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final accent in AppAccent.values)
                  ChoiceChip(
                    label: Text(accent.label),
                    selected: settings.accent == accent,
                    avatar: accent == AppAccent.materialYou
                        ? const Icon(Icons.palette_outlined, size: 18)
                        : CircleAvatar(
                            radius: 9,
                            backgroundColor: accent.seed,
                          ),
                    onSelected: (_) async {
                      await settings.setAccent(accent);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              accent == AppAccent.materialYou &&
                                      !settings.materialYouAvailable
                                  ? 'Material You no está disponible en este '
                                      'teléfono; se usa el carmesí'
                                  : 'Tema ${accent.label} aplicado',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'El tema se aplica al instante, sin reiniciar. '
              'Material You usa los colores de tu teléfono; '
              'el carmesí es el tono del Nachimbong.',
              style: TextStyle(color: Colors.white54, fontSize: 12.5),
            ),
            const SizedBox(height: 28),
            const _SettingsTitle('Errores y diagnóstico'),
            const SizedBox(height: 6),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bug_report_outlined),
              title: const Text('Reportar un error en GitHub'),
              subtitle: const Text(
                  'Abre un ticket con las últimas líneas del registro'),
              onTap: () => _reportOnGitHub(context),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.mail_outline),
              title: const Text('Enviar reporte por correo'),
              subtitle:
                  const Text('Con el registro BLE en el mensaje'),
              onTap: () => _reportByEmail(context),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Copiar registro BLE'),
              subtitle: Text('${ble.log.length} líneas'),
              onTap: () => _copyLog(context),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Compartir datos de uso y diagnóstico'),
              subtitle: const Text(
                  'Ayuda a mejorar la app cuando se despliegue. '
                  'Nunca se envía nada sin tu permiso.'),
              value: settings.shareDiagnostics,
              onChanged: settings.setShareDiagnostics,
            ),
            const SizedBox(height: 28),
            const _SettingsTitle('Acerca de'),
            const SizedBox(height: 6),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.lightbulb_outline),
              title: Text('NachiGlow'),
              subtitle: Text(
                  'Control por Bluetooth para el Nachimbong V1. '
                  'Proyecto abierto, sin afiliación oficial.'),
            ),
            const SizedBox(height: 48),
            const _Dedication(),
          ],
        ),
      ),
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
              child: Transform.scale(
                scale: 1 + 0.16 * pulse,
                child: Icon(
                  Icons.favorite,
                  size: 40,
                  color: kCrimsonLight,
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Para Steph',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Porque tu luz es la que mejor brilla de todas. '
              'Esta app existe para que nunca deje de brillar.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60, height: 1.45),
            ),
          ],
        );
      },
    );
  }
}
