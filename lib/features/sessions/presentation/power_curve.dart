import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Minimal area chart of (x, watts) points. x is any increasing unit.
class PowerCurve extends StatelessWidget {
  const PowerCurve({super.key, required this.points, this.marker});
  final List<(double, double)> points;

  /// Optional vertical marker at this x (e.g. "now").
  final double? marker;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _CurvePainter(
        points: points,
        line: cs.primary,
        fill: cs.primary.withValues(alpha: 0.18),
        marker: marker,
        markerColor: cs.onSurfaceVariant,
      ),
      size: Size.infinite,
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter({
    required this.points,
    required this.line,
    required this.fill,
    required this.marker,
    required this.markerColor,
  });
  final List<(double, double)> points;
  final Color line;
  final Color fill;
  final double? marker;
  final Color markerColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final double x0 = points.first.$1;
    final double x1 = points.last.$1;
    final double maxY = points.fold(
      0.0,
      (double m, (double, double) p) => math.max(m, p.$2),
    );
    if (x1 <= x0) return;
    final double yMax = maxY <= 0 ? 1 : maxY * 1.1;
    Offset at((double, double) p) => Offset(
      (p.$1 - x0) / (x1 - x0) * size.width,
      size.height - p.$2 / yMax * size.height,
    );
    final Path path = Path()..moveTo(at(points.first).dx, at(points.first).dy);
    for (final (double, double) p in points.skip(1)) {
      final Offset o = at(p);
      path.lineTo(o.dx, o.dy);
    }
    final Path area = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    final double? m = marker;
    if (m != null && m >= x0 && m <= x1) {
      final double x = (m - x0) / (x1 - x0) * size.width;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = markerColor
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.points != points || old.marker != marker || old.line != line;
}
