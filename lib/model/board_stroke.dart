import 'dart:ui';

import '../config.dart';

/// Geometry is normalized to the content, excluding letterboxing.
final class BoardStroke {
  const BoardStroke(
    this.id,
    this.kind,
    this.points,
    this.color,
    this.width, {
    this.text = '',
    this.fill = false,
    this.eraser = false,
    this.owner = '',
  });
  static const kinds = {
    'PEN',
    'LINE',
    'ARROW',
    'RECT',
    'ELLIPSE',
    'TEXT',
    'IMAGE',
  };
  final String id, kind, text, owner;
  final List<Offset> points;
  final Color color;
  final int width;
  final bool fill, eraser;

  factory BoardStroke.local(
    String kind,
    List<Offset> points,
    Color color,
    int width, {
    String text = '',
    bool fill = false,
    bool eraser = false,
  }) => BoardStroke(
    newId(),
    kind,
    points,
    color,
    width,
    text: text,
    fill: fill,
    eraser: eraser,
  );

  BoardStroke copy({List<Offset>? points, String? text, String? owner}) =>
      BoardStroke(
        id,
        kind,
        points ?? this.points,
        color,
        width,
        text: text ?? this.text,
        owner: owner ?? this.owner,
        fill: fill,
        eraser: eraser,
      );

  Map<String, dynamic> body(String layer, List<Offset> chunk) => {
    'id': id,
    'layer': layer,
    'kind': kind,
    'color':
        '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}',
    'width': width,
    'fill': fill,
    'eraser': eraser,
    if (text.isNotEmpty) 'text': text,
    'pts': [
      for (final p in chunk) ...[p.dx, p.dy],
    ],
    'returnChange': true,
  };

  static BoardStroke? parse(Map data) {
    final id = data['id'],
        kind = data['kind'],
        raw = data['pts'],
        color = data['color'],
        width = data['width'],
        value = data['text'] ?? '',
        owner = data['owner'] ?? '';
    if (id is! String ||
        kind is! String ||
        !kinds.contains(kind) ||
        raw is! List ||
        raw.isEmpty ||
        raw.length.isOdd ||
        raw.length > 4000 ||
        (kind != 'PEN' && raw.length != (kind == 'TEXT' ? 2 : 4)) ||
        raw.any((x) => x is! num || !x.isFinite || x < 0 || x > 1) ||
        color is! String ||
        !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color) ||
        width is! int ||
        width < 1 ||
        width > 96 ||
        value is! String ||
        value.length > 200 ||
        owner is! String) {
      return null;
    }
    return BoardStroke(
      id,
      kind,
      [
        for (int i = 0; i < raw.length; i += 2)
          Offset((raw[i] as num).toDouble(), (raw[i + 1] as num).toDouble()),
      ],
      Color(0xff000000 | int.parse(color.substring(1), radix: 16)),
      width,
      text: value,
      fill: data['fill'] == true,
      eraser: data['eraser'] == true,
      owner: owner,
    );
  }
}
