import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

typedef Raster = ({int width, int height, Uint8List pixels});

Future<ui.Image> _decode(Uint8List data, int width) async {
  final codec = await ui.instantiateImageCodec(
    data,
    targetWidth: width,
    allowUpscaling: false,
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<Raster> _read(ui.Image image) async {
  try {
    final bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    return (
      width: image.width,
      height: image.height,
      pixels: bytes!.buffer.asUint8List(),
    );
  } finally {
    image.dispose();
  }
}

Future<Raster> _draw(
  int width,
  int height,
  void Function(ui.Canvas) draw,
) async {
  final recorder = ui.PictureRecorder();
  draw(ui.Canvas(recorder));
  final picture = recorder.endRecording();
  try {
    return await _read(await picture.toImage(width, height));
  } finally {
    picture.dispose();
  }
}

ui.Color _color(Object? value, int fallback) {
  final raw = value.toString().replaceFirst('#', '');
  final hex = raw.length == 3 ? raw.split('').map((c) => '$c$c').join() : raw;
  return ui.Color(0xff000000 | (int.tryParse(hex, radix: 16) ?? fallback));
}

Future<Raster> _scene(Map options, Uint8List? data) async {
  final photo = data == null ? null : await _decode(data, 1280);
  double value(String name, double fallback) =>
      (options[name] as num?)?.toDouble() ?? fallback;
  try {
    return await _draw(640, 360, (canvas) {
      canvas.scale(.5);
      canvas.drawColor(_color(options['color'], 0x29494a), ui.BlendMode.src);
      if (photo != null) {
        final k =
            max(1280 / photo.width, 720 / photo.height) * value('zoom', 1);
        canvas.drawImageRect(
          photo,
          ui.Rect.fromLTWH(
            0,
            0,
            photo.width.toDouble(),
            photo.height.toDouble(),
          ),
          ui.Rect.fromCenter(
            center: ui.Offset(value('x', 640), value('y', 360)),
            width: photo.width * k,
            height: photo.height * k,
          ),
          ui.Paint()..filterQuality = ui.FilterQuality.medium,
        );
      }
      final title = options['text']?.toString() ?? '';
      if (title.isEmpty) return;
      final builder =
          ui.ParagraphBuilder(
              ui.ParagraphStyle(
                textAlign: ui.TextAlign.center,
                fontSize: value('size', 58),
                fontWeight: ui.FontWeight.bold,
              ),
            )
            ..pushStyle(ui.TextStyle(color: _color(options['ink'], 0xffffff)))
            ..addText(title);
      final paragraph = builder.build()
        ..layout(const ui.ParagraphConstraints(width: 1280));
      canvas.drawParagraph(
        paragraph,
        ui.Offset(
          value('tx', 640) - 640,
          value('ty', 105) - paragraph.height / 2,
        ),
      );
      paragraph.dispose();
    });
  } finally {
    photo?.dispose();
  }
}

/// Rasterize only when a selection changes. No canvas or image codecs in the
/// capture callback, and no HTTP server or data URLs for private images.
Future<Map<String, dynamic>> prepareArtwork(Map<String, dynamic> recipe) async {
  final result = {...recipe};
  final bg = recipe['BACKGROUND'] as Map?, st = recipe['STICKER'] as Map?;
  final accessory = recipe['FILTER']?['options']?['accessory'];
  if (bg != null) {
    result['scene'] = await _scene(bg['options'] ?? {}, bg['src']);
  }
  if (st != null) {
    final data = st['src'];
    result['stickerArt'] = data == null
        ? await _art(st['options']?['art'] ?? 'heart')
        : await _read(await _decode(data, 400));
  }
  if (accessory is String && accessory.isNotEmpty) {
    result['accessoryArt'] = await _art(accessory);
  }
  for (final kind in ['BACKGROUND', 'STICKER']) {
    if (result[kind] != null) {
      result[kind] = Map.of(result[kind] as Map)..remove('src');
    }
  }
  return result;
}

Future<Raster> _art(String name) => _draw(320, 160, (c) {
  ui.Paint paint(int rgb) => ui.Paint()..color = ui.Color(0xff000000 | rgb);
  void oval(double x, double y, double rx, double ry, int color) => c.drawOval(
    ui.Rect.fromCenter(center: ui.Offset(x, y), width: rx * 2, height: ry * 2),
    color == 0 ? (ui.Paint()..blendMode = ui.BlendMode.clear) : paint(color),
  );
  void shape(ui.Path path, int color, [int? outline]) {
    c.drawPath(path, paint(color));
    if (outline != null) {
      c.drawPath(
        path,
        paint(outline)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeJoin = ui.StrokeJoin.round,
      );
    }
  }

  switch (name) {
    case 'glasses':
      c.drawLine(
        const ui.Offset(5, 50),
        const ui.Offset(315, 50),
        paint(0x151c35)..strokeWidth = 9,
      );
      for (final x in [85.0, 235.0]) {
        oval(x, 81, 65, 48, 0x192345);
        shape(
          ui.Path()
            ..moveTo(x - 40, 78)
            ..lineTo(x - 19, 53)
            ..lineTo(x + 4, 53)
            ..lineTo(x - 17, 78),
          0x79dcff,
        );
      }
    case 'crown':
      shape(
        ui.Path()
          ..moveTo(43, 141)
          ..lineTo(14, 22)
          ..lineTo(103, 85)
          ..lineTo(160, 10)
          ..lineTo(217, 85)
          ..lineTo(306, 22)
          ..lineTo(277, 141)
          ..close(),
        0xffcc36,
        0xec8714,
      );
      oval(160, 97, 22, 22, 0xe83a72);
    case 'cat':
      c.scale(.625);
      for (int i = 0; i < 2; i++) {
        shape(
          ui.Path()
            ..moveTo(15, 228)
            ..quadraticBezierTo(10, -18, 47, 14)
            ..lineTo(215, 160),
          0x392e56,
        );
        shape(
          ui.Path()
            ..moveTo(44, 188)
            ..lineTo(49, 58)
            ..lineTo(167, 147),
          0xff92ac,
        );
        c.translate(512, 0);
        c.scale(-1, 1);
      }
    case 'pup':
      c.scale(.625);
      for (final x in [151.0, 361.0]) {
        oval(x, 160, 120, 88, 0xffdbad);
        for (final d in [-35.0, 0.0, 35.0]) {
          oval(x + d, 155 + d.abs(), 9, 9, 0x965137);
        }
      }
      oval(256, 85, 107, 74, 0x392b3a);
      oval(231, 53, 37, 15, 0x937386);
    case 'mask':
      c.scale(.625);
      for (final x in [159.0, 353.0]) {
        oval(x, 128, 148, 97, 0x342564);
      }
      for (final x in [159.0, 353.0]) {
        for (int i = 0; i < 16; i++) {
          oval(
            x + cos(i * pi / 8) * 117,
            128 + sin(i * pi / 8) * 74,
            8,
            8,
            0xffda71,
          );
        }
        oval(x, 128, 74, 43, 0);
      }
    default:
      for (final x in [78.0, 242.0]) {
        shape(
          ui.Path()
            ..moveTo(x, 143)
            ..cubicTo(x - 148, 37, x - 37, -18, x, 43)
            ..cubicTo(x + 37, -18, x + 148, 37, x, 143),
          0xf33967,
          0xffffff,
        );
      }
  }
});
