import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ble/nachimbong_ble.dart';
import 'connect_jingle.dart';
import 'lightstick_render.dart';

/// Animación de conexión estilo Wii MotionPlus / AirTag: el
/// lightstick gira e inclina hacia varios lados como
/// buscando; conforme avanza la conexión se va centrando, y
/// al conectar queda vertical, vibra y suena el jingle.
/// Refleja estados reales del BLE:
/// - scanning: balanceo amplio, como mirando a los lados
/// - connecting/handshaking: balanceo corto, centrándose
/// - verifyingColor: casi vertical, pulso suave
/// - connected: vertical + haptic + sonido (una vez)
/// - disconnected/error: quieto, ligeramente inclinado
class ConnectingLightstick extends StatefulWidget {
  const ConnectingLightstick({
    super.key,
    required this.state,
    this.version = 1,
  });

  final NachimbongState state;
  final int version;

  @override
  State<ConnectingLightstick> createState() => _ConnectingLightstickState();
}

class _ConnectingLightstickState extends State<ConnectingLightstick>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void didUpdateWidget(ConnectingLightstick old) {
    super.didUpdateWidget(old);
    if (widget.state == NachimbongState.connected &&
        old.state != NachimbongState.connected) {
      HapticFeedback.mediumImpact();
      ConnectJingle.play();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  /// Amplitud de inclinación (radianes) según el estado.
  double get _amplitude => switch (widget.state) {
        NachimbongState.scanning => 0.55,
        NachimbongState.connecting => 0.28,
        NachimbongState.handshaking => 0.16,
        NachimbongState.verifyingColor => 0.07,
        NachimbongState.connected => 0.0,
        _ => 0.12,
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) {
        final t = _anim.value * 2 * math.pi;
        final amp = _amplitude;
        // Balanceo principal + cabeceo secundario desfasado,
        // como si buscara señal mirando a los lados.
        final tilt = amp * math.sin(t);
        final sway = amp * 0.35 * math.sin(t * 0.5 + 1.2);
        final bob = amp * 14 * math.sin(t * 2);
        final scale = 1 + amp * 0.05 * math.sin(t * 2 + 0.6);
        return Transform(
          alignment: const Alignment(0, 0.55),
          transform: Matrix4.identity()
            ..translate(sway * 40, bob)
            ..rotateZ(tilt)
            ..scale(scale, scale),
          child: child,
        );
      },
      child: LightstickRender(
        version: widget.version,
        lit: widget.state != NachimbongState.disconnected &&
            widget.state != NachimbongState.error,
      ),
    );
  }
}
