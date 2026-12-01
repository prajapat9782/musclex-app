import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../logic/body_map.dart';

/// One shape on the figure. A null region is a neutral part (head, hands, knees, feet).
class _Part {
  const _Part(this.region, this.path);
  final Region? region;
  final Path path;
}

// Figures are drawn in a 100 × 172 box and scaled to fit.
const _w = 100.0, _h = 172.0;

Path _oval(double cx, double cy, double rx, double ry) => Path()..addOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2));

Path _rrect(double l, double t, double r, double b, double rad) => Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(rad)));

Path _poly(List<double> xy) {
  final p = Path()..moveTo(xy[0], xy[1]);
  for (var i = 2; i < xy.length; i += 2) {
    p.lineTo(xy[i], xy[i + 1]);
  }
  return p..close();
}

/// Left-side shape plus its mirror on the right.
List<_Part> _pair(Region? r, Path left) => [
  _Part(r, left),
  _Part(
    r,
    left.transform(
      (Matrix4.identity()
            ..scaleByDouble(-1, 1, 1, 1)
            ..translateByDouble(-_w, 0, 0, 1))
          .storage,
    ),
  ),
];

final _common = [
  _Part(null, _poly([44, 23, 56, 23, 66, 29, 65, 48, 61, 74, 59, 88, 41, 88, 39, 74, 35, 48, 34, 29])), // torso base
  ..._pair(null, _poly([37, 82, 50, 86, 49.5, 122, 38, 122])), // thigh base
  _Part(null, _oval(50, 12, 7.5, 9)),
  _Part(null, _rrect(45.5, 19, 54.5, 26, 2)),
  ..._pair(null, _oval(24.5, 82, 3.4, 5)), // hands
  ..._pair(null, _oval(42.5, 123, 4.2, 3.6)), // knees
  ..._pair(null, _oval(41.5, 165, 5, 3)), // feet
];

final List<_Part> _front = [
  ..._common,
  _Part(null, _poly([39, 74, 61, 74, 58, 84, 50, 90, 42, 84])), // hips
  ..._pair(Region.traps, _poly([45.5, 24, 37, 30.5, 45.5, 30])),
  ..._pair(Region.shoulders, _oval(32, 35.5, 7.5, 7)),
  ..._pair(
    Region.chest,
    Path()
      ..moveTo(49.5, 30)
      ..lineTo(41, 31)
      ..quadraticBezierTo(36.5, 34, 37.5, 41)
      ..quadraticBezierTo(40, 48, 49.5, 46.5)
      ..close(),
  ),
  ..._pair(Region.biceps, _rrect(24.5, 42, 31.5, 58, 3.5)),
  ..._pair(Region.forearms, _rrect(21.5, 60, 29, 77, 3.5)),
  _Part(Region.abs, _rrect(43, 48, 57, 73, 4)),
  ..._pair(Region.obliques, _poly([37.5, 47, 42, 49, 42, 72, 39, 72, 36.5, 60])),
  ..._pair(
    Region.quads,
    Path()
      ..moveTo(38.5, 78)
      ..quadraticBezierTo(35, 96, 37.5, 118)
      ..lineTo(46.5, 119)
      ..quadraticBezierTo(49.5, 100, 49, 88)
      ..lineTo(42, 85)
      ..close(),
  ),
  ..._pair(Region.calves, _rrect(37.5, 128, 46, 159, 4)),
];

final List<_Part> _back = [
  ..._common,
  ..._pair(Region.shoulders, _oval(32, 35.5, 7.5, 7)),
  ..._pair(Region.upperBack, _poly([43, 34, 38.5, 39, 40.5, 48, 49.5, 46, 49.5, 42])),
  ..._pair(Region.lats, _poly([38.5, 42, 36.5, 50, 40, 65, 47, 70, 49.5, 62, 49.5, 50, 41, 49.5])),
  _Part(Region.traps, _poly([50, 21, 45, 24, 37, 30.5, 44, 34.5, 50, 46, 56, 34.5, 63, 30.5, 55, 24])),
  ..._pair(Region.triceps, _rrect(24.5, 42, 31.5, 58, 3.5)),
  ..._pair(Region.forearms, _rrect(21.5, 60, 29, 77, 3.5)),
  _Part(Region.lowerBack, _rrect(43, 64, 57, 77, 4)),
  ..._pair(Region.glutes, _oval(43.5, 86, 7, 9)),
  ..._pair(
    Region.hamstrings,
    Path()
      ..moveTo(37, 95)
      ..lineTo(49, 96)
      ..quadraticBezierTo(48.5, 110, 46.5, 119)
      ..lineTo(38.5, 119)
      ..quadraticBezierTo(36, 108, 37, 95)
      ..close(),
  ),
  ..._pair(Region.calves, _oval(41.8, 138, 5, 11.5)),
  ..._pair(null, _rrect(39.5, 149, 44.5, 160, 2)),
];

/// Front and back figures side by side; regions coloured by [colorOf] and tappable.
class BodyFigure extends StatelessWidget {
  const BodyFigure({super.key, required this.colorOf, this.selected, this.onTap, this.height = 260});
  final Color Function(Region r) colorOf;
  final Region? selected;
  final ValueChanged<Region>? onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    Widget fig(List<_Part> parts, String label) => Expanded(
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final scale = (height / _h).clamp(0.0, box.maxWidth / _w);
              final size = Size(_w * scale, _h * scale);
              return GestureDetector(
                onTapUp: onTap == null
                    ? null
                    : (d) {
                        final p = d.localPosition / scale;
                        for (final part in parts.reversed) {
                          if (part.region != null && part.path.contains(p)) {
                            onTap!(part.region!);
                            return;
                          }
                        }
                      },
                child: CustomPaint(
                  size: size,
                  painter: _Painter(parts, scale, colorOf, selected, neutral: c.surface2, outline: c.bg, highlight: c.text),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: c.muted, fontSize: 12)),
        ],
      ),
    );
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [fig(_front, 'Front'), fig(_back, 'Back')]);
  }
}

class _Painter extends CustomPainter {
  _Painter(this.parts, this.scale, this.colorOf, this.selected, {required this.neutral, required this.outline, required this.highlight});
  final List<_Part> parts;
  final double scale;
  final Color Function(Region r) colorOf;
  final Region? selected;
  final Color neutral, outline, highlight;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(scale);
    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 / scale * 1.4
      ..color = outline;
    for (final p in parts) {
      fill.color = p.region == null ? neutral : colorOf(p.region!);
      canvas.drawPath(p.path, fill);
      canvas.drawPath(p.path, stroke);
    }
    if (selected != null) {
      final sel = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 / scale * 1.4
        ..color = highlight;
      for (final p in parts) {
        if (p.region == selected) canvas.drawPath(p.path, sel);
      }
    }
  }

  @override
  bool shouldRepaint(_Painter old) => true;
}
