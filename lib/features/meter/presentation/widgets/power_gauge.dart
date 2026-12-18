import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// A 240° arc gauge. [fraction] in [0, 1]; [ghost] (optional) marks the
/// clear-sky value so the gap to it reads as "lost to cloud/shade".
class PowerGauge extends StatelessWidget {
  const PowerGauge({
    super.key,
    required this.fraction,
    this.ghost,
    required this.child,
    this.size = 240,
  });
  final double fraction;
  final double? ghost;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size * 0.82,
      child: CustomPaint(
        painter: _GaugePainter(
          fraction: fraction.clamp(0.0, 1.0),
          ghost: ghost?.clamp(0.0, 1.0),
          track: context.palette.gaugeTrack,
          fill: cs.primary,
          ghostColor: cs.primary.withValues(alpha: 0.28),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpace.md),
            // Keep the readout inside the arc.
            child: SizedBox(width: size * 0.66, child: child),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.fraction,
    required this.ghost,
    required this.track,
    required this.fill,
    required this.ghostColor,
  });
  final double fraction;
  final double? ghost;
  final Color track;
  final Color fill;
  final Color ghostColor;

  static const double _sweep = 240 * math.pi / 180;
  static const double _start = 150 * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    const double stroke = 16;
    final double r = math.min(size.width, size.height / 0.82) / 2 - stroke;
    final Offset c = Offset(size.width / 2, r + stroke);
    final Rect rect = Rect.fromCircle(center: c, radius: r);
    Paint p(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, _start, _sweep, false, p(track));
    final double? g = ghost;
    if (g != null && g > 0) {
      canvas.drawArc(rect, _start, _sweep * g, false, p(ghostColor));
    }
    if (fraction > 0) {
      canvas.drawArc(rect, _start, _sweep * fraction, false, p(fill));
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.fraction != fraction ||
      old.ghost != ghost ||
      old.track != track ||
      old.fill != fill;
}
