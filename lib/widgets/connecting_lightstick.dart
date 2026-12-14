import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ble/nachimbong_ble.dart';
import 'connect_jingle.dart';
import 'lightstick_render.dart';

/// Animación de conexión estilo Wii MotionPlus / AirTag: el
/// lightstick se balancea despacio de un lado a otro como
/// buscando; conforme avanza la conexión el balanceo se va
/// cerrando hasta quedar vertical, vibra y suena el jingle.
///
/// Suave a propósito: un solo balanceo senoidal lento
/// (periodo 3.2 s) pivoteando desde la base del mango, y la
/// amplitud se interpola entre estados en vez de saltar.
/// Sin rebote vertical ni escala: eso lo hacía tembloroso.
class ConnectingLightstick extends StatefulWidget {
  const ConnectingLightstick({
    super.key,
    required this.state,
    this.version = 1,
    this.soundEnabled = true,
  });

  final NachimbongState state;
  final int version;

  /// Campanita de aceptación al llegar a conectado (solo en la
  /// transición a control, no en cada intento de reconexión).
  final bool soundEnabled;

  @override
  State<ConnectingLightstick> createState() => _ConnectingLightstickState();
}

class _ConnectingLightstickState extends State<ConnectingLightstick>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..repeat();

  @override
  void didUpdateWidget(ConnectingLightstick old) {
    super.didUpdateWidget(old);
    if (widget.state == NachimbongState.connected &&
        old.state != NachimbongState.connected) {
      HapticFeedback.mediumImpact();
      if (widget.soundEnabled) ConnectJingle.play();
    }
  }

  Timer? _haptics;

  @override
  void initState() {
    super.initState();
    // Toquecitos hápticos al ritmo del balanceo mientras
    // conecta, como el Wii MotionPlus buscando señal.
    _haptics = Timer.periodic(const Duration(milliseconds: 800), (_) {
      if (widget.state != NachimbongState.connected) {
        HapticFeedback.selectionClick();
      }
    });
  }

  @override
  void dispose() {
    _haptics?.cancel();
    _anim.dispose();
    super.dispose();
  }

  /// Amplitud de inclinación (radianes) según el estado:
  /// buscando balanceo amplio, y se cierra al conectar.
  double get _amplitude => switch (widget.state) {
        NachimbongState.scanning => 0.30,
        NachimbongState.connecting => 0.17,
        NachimbongState.handshaking => 0.09,
        NachimbongState.verifyingColor => 0.035,
        NachimbongState.connected => 0.0,
        _ => 0.05,
      };

  @override
  Widget build(BuildContext context) {
    // La amplitud se anima entre estados (900 ms, easeOut)
    // para que el centrado se sienta continuo, no un salto.
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: _amplitude),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, amp, child) {
        return AnimatedBuilder(
          animation: _anim,
          builder: (context, child) {
            final tilt = amp * math.sin(_anim.value * 2 * math.pi);
            return Transform.rotate(
              angle: tilt,
              // Pivote en la base del mango, como sostenerlo
              // de abajo y mecerlo.
              alignment: const Alignment(0, 0.92),
              child: child,
            );
          },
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
