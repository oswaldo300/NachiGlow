import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_settings.dart';
import 'lightstick_images.dart';

/// Foto real del Nachimbong sin fondo (PNG transparente),
/// flotando sobre negro con resplandor del acento, estilo
/// app de audífonos. [version] 1 o 2.
final Uint8List _v1Bytes = base64Decode(nachimbongV1PngBase64);
final Uint8List _v2Bytes = base64Decode(nachimbongV2PngBase64);

class LightstickRender extends StatelessWidget {
  const LightstickRender({
    super.key,
    required this.version,
    this.lit = true,
  });

  final int version;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.3),
          radius: 1.1,
          colors: [
            Color.lerp(kCrimson, Colors.black, lit ? 0.78 : 0.9)!,
            const Color(0xFF0B0B0E),
            Colors.black,
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Image.memory(
          version == 2 ? _v2Bytes : _v1Bytes,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          // Apagado: foto atenuada, sin resplandor.
          opacity: AlwaysStoppedAnimation(lit ? 1.0 : 0.55),
        ),
      ),
    );
  }
}
