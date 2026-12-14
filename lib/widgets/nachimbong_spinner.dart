import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Indicador de carga de la app: el Nachimbong en chiquito
/// girando, como la pantalla de carga del inicio pero en
/// miniatura. Reemplaza los circulitos genéricos.
class NachimbongSpinner extends StatefulWidget {
  const NachimbongSpinner({super.key, this.size = 36});

  final double size;

  @override
  State<NachimbongSpinner> createState() => _NachimbongSpinnerState();
}

class _NachimbongSpinnerState extends State<NachimbongSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _spin,
        builder: (context, child) => Transform.rotate(
          angle: reduceMotion ? -0.3 : _spin.value * 2 * math.pi,
          child: child,
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: ClipOval(
            child: Padding(
              padding: EdgeInsets.all(widget.size * 0.06),
              child: Image.asset(
                'assets/images/nachimbong_sticker.png',
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
