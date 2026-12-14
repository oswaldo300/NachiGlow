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
    // Sin recuadro ni fondo: solo la foto flotando sobre el
    // negro de la pantalla, estilo app de audífonos, con un
    // resplandor suave detrás del orbe.
    return Stack(
      alignment: Alignment.center,
      children: [
        if (lit)
          Container(
            width: 190,
            height: 190,
            margin: const EdgeInsets.only(bottom: 150),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: kCrimson.withOpacity(0.28),
                  blurRadius: 70,
                  spreadRadius: 18,
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Image.memory(
            version == 2 ? _v2Bytes : _v1Bytes,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            // Apagado: foto atenuada, sin resplandor.
            opacity: AlwaysStoppedAnimation(lit ? 1.0 : 0.55),
          ),
        ),
      ],
    );
  }
}
