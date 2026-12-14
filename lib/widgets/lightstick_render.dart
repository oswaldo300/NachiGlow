import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_settings.dart';

/// Render dibujado del lightstick (sin fotos de tienda con
/// fondo blanco): orbe luminoso con estrella brújula, anillo
/// carmesí y mango oscuro, sobre fondo negro tipo render de
/// producto. [version] 1 = orbe redondo clásico; 2 = cúpula
/// con anillo más grueso y mango más corto.
class LightstickRender extends StatelessWidget {
  const LightstickRender({
    super.key,
    required this.version,
    this.glowColor = kCrimson,
    this.lit = true,
  });

  final int version;
  final Color glowColor;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _LightstickPainter(
        version: version,
        glowColor: glowColor,
        lit: lit,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _LightstickPainter extends CustomPainter {
  _LightstickPainter({
    required this.version,
    required this.glowColor,
    required this.lit,
  });

  final int version;
  final Color glowColor;
  final bool lit;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final orbR = math.min(w, h) * (version == 2 ? 0.34 : 0.32);
    final orbC = Offset(cx, h * 0.36);

    // Fondo oscuro con resplandor carmesí ambiental.
    final bg = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.25),
        radius: 1.1,
        colors: [
          kCrimsonDeep.withOpacity(0.55),
          const Color(0xFF14030A),
          Colors.black,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bg);

    // Resplandor del orbe.
    if (lit) {
      final glow = Paint()
        ..color = glowColor.withOpacity(0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 42);
      canvas.drawCircle(orbC, orbR * 1.25, glow);
    }

    // Mango: trapecio oscuro con acento carmesí.
    final handleTop = orbC.dy + orbR * 0.82;
    final handleBottom = h * 0.96;
    final handleW = orbR * (version == 2 ? 0.52 : 0.44);
    final handle = Path()
      ..moveTo(cx - handleW / 2, handleTop)
      ..lineTo(cx + handleW / 2, handleTop)
      ..lineTo(cx + handleW * 0.38, handleBottom)
      ..lineTo(cx - handleW * 0.38, handleBottom)
      ..close();
    canvas.drawPath(
      handle,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF0A0A0A), Color(0xFF2B2B30), Color(0xFF0A0A0A)],
        ).createShader(Rect.fromLTRB(
            cx - handleW / 2, handleTop, cx + handleW / 2, handleBottom)),
    );
    // Franja carmesí y botón del mango.
    canvas.drawRect(
      Rect.fromLTRB(cx - handleW / 2, handleTop + 6,
          cx + handleW / 2, handleTop + 14),
      Paint()..color = kCrimson,
    );
    canvas.drawCircle(
      Offset(cx, handleTop + (handleBottom - handleTop) * 0.38),
      handleW * 0.16,
      Paint()..color = lit ? kCrimsonLight : Colors.white24,
    );

    // Orbe: esfera con degradado radial y brillo.
    final orbPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.45),
        radius: 1.15,
        colors: lit
            ? [
                Colors.white,
                Color.lerp(glowColor, Colors.white, 0.45)!,
                glowColor,
                Color.lerp(glowColor, Colors.black, 0.55)!,
              ]
            : const [
                Color(0xFF3A3A40),
                Color(0xFF1C1C20),
                Color(0xFF0C0C0E),
              ],
        stops: lit ? const [0.0, 0.35, 0.75, 1.0] : null,
      ).createShader(Rect.fromCircle(center: orbC, radius: orbR));
    canvas.drawCircle(orbC, orbR, orbPaint);

    // Anillo carmesí del orbe (más grueso en V2).
    canvas.drawCircle(
      orbC,
      orbR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = version == 2 ? orbR * 0.10 : orbR * 0.05
        ..color = kCrimson.withOpacity(lit ? 0.95 : 0.5),
    );

    // Estrella brújula de 4 puntas dentro del orbe.
    final star = Path();
    for (var i = 0; i < 8; i++) {
      final angle = -math.pi / 2 + i * math.pi / 4;
      final r = i.isEven ? orbR * 0.62 : orbR * 0.16;
      final point = Offset(
        orbC.dx + r * math.cos(angle),
        orbC.dy + r * math.sin(angle),
      );
      if (i == 0) {
        star.moveTo(point.dx, point.dy);
      } else {
        star.lineTo(point.dx, point.dy);
      }
    }
    star.close();
    canvas.drawPath(
      star,
      Paint()..color = Colors.white.withOpacity(lit ? 0.92 : 0.35),
    );
    canvas.drawCircle(
      orbC,
      orbR * 0.10,
      Paint()..color = lit ? kCrimson : Colors.white38,
    );

    // Brillo especular.
    canvas.drawCircle(
      Offset(orbC.dx - orbR * 0.38, orbC.dy - orbR * 0.45),
      orbR * 0.16,
      Paint()
        ..color = Colors.white.withOpacity(0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  @override
  bool shouldRepaint(_LightstickPainter old) =>
      old.version != version || old.glowColor != glowColor || old.lit != lit;
}
