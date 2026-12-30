import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../model/board_stroke.dart';

class BoardPainter extends CustomPainter {
  BoardPainter(this.items, this.images);
  final Iterable<BoardStroke> items;
  final Map<String, ui.Image> images;

  Future<ui.Image> exportImage() async {
    const size = Size(1600, 900);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(Colors.white, BlendMode.src);
    paint(canvas, size);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(size.width.toInt(), size.height.toInt());
    } finally {
      picture.dispose();
    }
  }

  // Use the same bundled font and wrapping for painting and touch selection.
  static TextPainter _text(BoardStroke stroke, double width, double left) =>
      TextPainter(
        text: TextSpan(
          text: stroke.text,
          style: TextStyle(
            fontFamily: 'Be Vietnam Pro',
            fontSize: stroke.width * width / 960,
            color: stroke.color,
            height: 1.2,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: math.max(1, width - left));

  /// Keep the label on the sheet independently of the device's zoom level.
  static Offset textOrigin(BoardStroke stroke, Offset point, double aspect) {
    const width = 960.0;
    final height = width / aspect;
    final label = _text(stroke, width, 0);
    // Wrap long lines instead of snapping their anchor to the far left.
    final room = math.min(width / 3, label.width + 1);
    final x = point.dx.clamp(0.0, 1 - room / width);
    label.layout(maxWidth: (1 - x) * width);
    final y = point.dy.clamp(0.0, math.max(0.0, 1 - label.height / height));
    label.dispose();
    return Offset(x.toDouble(), y.toDouble());
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    if (items.any((item) => item.eraser)) {
      canvas.saveLayer(bounds, Paint());
    } else {
      canvas.save();
    }
    canvas.clipRect(bounds);
    final scale = size.width / 960;
    for (final s in items) {
      if (s.points.isEmpty) continue;
      Offset position(Offset p) =>
          Offset(p.dx * size.width, p.dy * size.height);
      final a = position(s.points.first), b = position(s.points.last);
      final rect = Rect.fromPoints(a, b);
      final paint = Paint()
        ..strokeWidth = s.width * scale
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = s.color
        ..style = PaintingStyle.stroke;
      if (s.eraser) paint.blendMode = BlendMode.clear;
      switch (s.kind) {
        case 'PEN':
          if (s.points.length == 1) {
            canvas.drawCircle(
              a,
              paint.strokeWidth / 2,
              paint..style = PaintingStyle.fill,
            );
          } else {
            canvas.drawPath(
              Path()..addPolygon(s.points.map(position).toList(), false),
              paint,
            );
          }
        case 'LINE':
        case 'ARROW':
          canvas.drawLine(a, b, paint);
          if (s.kind == 'ARROW') {
            final angle = (b - a).direction;
            for (final sign in [-1, 1]) {
              canvas.drawLine(
                b,
                b -
                    Offset.fromDirection(
                      angle + sign * .5,
                      math.max(8 * scale, paint.strokeWidth * 4),
                    ),
                paint,
              );
            }
          }
        case 'RECT':
          if (s.fill) paint.style = PaintingStyle.fill;
          canvas.drawRect(rect, paint);
        case 'ELLIPSE':
          if (s.fill) paint.style = PaintingStyle.fill;
          canvas.drawOval(rect, paint);
        case 'IMAGE':
          final image = images[s.text];
          if (image != null) {
            paintImage(
              canvas: canvas,
              rect: rect,
              image: image,
              fit: BoxFit.contain,
            );
          } else {
            canvas.drawRect(rect, paint..color = Colors.blueGrey);
            canvas.drawLine(rect.topLeft, rect.bottomRight, paint);
          }
        case 'TEXT':
          final label = _text(s, size.width, a.dx);
          label.paint(canvas, a);
          label.dispose();
      }
    }
    canvas.restore();
  }

  static Rect bounds(BoardStroke item, Size size) {
    final points = item.points.map(
      (p) => Offset(p.dx * size.width, p.dy * size.height),
    );
    if (item.kind == 'TEXT') {
      final text = _text(item, size.width, points.first.dx);
      final rect = points.first & text.size;
      text.dispose();
      return rect;
    }
    var result = points.first & Size.zero;
    for (final point in points.skip(1)) {
      result = result.expandToInclude(point & Size.zero);
    }
    return result;
  }

  static BoardStroke? hit(
    Iterable<BoardStroke> items,
    Offset normalized,
    Size size,
  ) {
    Offset pixel(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    final point = pixel(normalized);
    for (final s in items.toList().reversed) {
      if (s.eraser) continue;
      final a = pixel(s.points.first), b = pixel(s.points.last);
      if (s.kind == 'TEXT') {
        final text = _text(s, size.width, a.dx);
        final rect = a & text.size;
        text.dispose();
        if (rect.inflate(6).contains(point)) return s;
      } else if ({'RECT', 'ELLIPSE', 'IMAGE'}.contains(s.kind)) {
        if (Rect.fromPoints(a, b).inflate(5).contains(point)) return s;
      } else {
        var start = a;
        for (final next in s.points) {
          final end = pixel(next), v = end - start, d = point - start;
          final factor = v.distanceSquared == 0
              ? 0.0
              : ((v.dx * d.dx + v.dy * d.dy) / v.distanceSquared).clamp(
                  0.0,
                  1.0,
                );
          if ((point - (start + v * factor)).distance <=
              10 + s.width * size.width / 1920) {
            return s;
          }
          start = end;
        }
      }
    }
    return null;
  }

  @override
  bool shouldRepaint(BoardPainter oldDelegate) => true;
}
