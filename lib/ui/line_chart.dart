import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// A small line chart for values over time, with an optional dashed goal line.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.points,
    required this.color,
    required this.gridColor,
    this.goal,
    this.goalColor,
    required this.label,
    this.height = 160,
  });

  final List<(DateTime, double)> points;
  final double? goal;
  final Color color, gridColor;
  final Color? goalColor;
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    excludeSemantics: true,
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _Painter(points, goal, color, gridColor, goalColor ?? gridColor)),
    ),
  );
}

class _Painter extends CustomPainter {
  _Painter(this.points, this.goal, this.color, this.grid, this.goalColor);
  final List<(DateTime, double)> points;
  final double? goal;
  final Color color, grid, goalColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (points.isEmpty) return;

    final values = [for (final p in points) p.$2, ?goal];
    var lo = values.reduce(min), hi = values.reduce(max);
    if (hi - lo < 1) {
      lo -= 0.5;
      hi += 0.5;
    }
    final pad = (hi - lo) * 0.12;
    lo -= pad;
    hi += pad;
    final t0 = points.first.$1.millisecondsSinceEpoch.toDouble();
    final span = max(1.0, points.last.$1.millisecondsSinceEpoch - t0);
    Offset at((DateTime, double) p) => Offset(
      points.length == 1 ? size.width / 2 : (p.$1.millisecondsSinceEpoch - t0) / span * size.width,
      size.height - (p.$2 - lo) / (hi - lo) * size.height,
    );

    if (goal != null) {
      final y = size.height - (goal! - lo) / (hi - lo) * size.height;
      final dash = Paint()
        ..color = goalColor
        ..strokeWidth = 1.5;
      for (var x = 0.0; x < size.width; x += 10) {
        canvas.drawLine(Offset(x, y), Offset(min(x + 5, size.width), y), dash);
      }
    }

    final path = Path()..moveTo(at(points.first).dx, at(points.first).dy);
    for (final p in points.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    final area = Path.from(path)
      ..lineTo(at(points.last).dx, size.height)
      ..lineTo(at(points.first).dx, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = color.withValues(alpha: 0.14));
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(at(points.last), 5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Painter old) => old.points != points || old.goal != goal || old.color != color;
}
