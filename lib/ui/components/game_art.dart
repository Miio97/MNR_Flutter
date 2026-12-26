import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../controller/game_controller.dart';
import 'meeting_widgets.dart';

extension GamePresentation on GameKind {
  String get label => switch (this) {
    GameKind.wheel => 'Vòng quay',
    GameKind.ducks => 'Đua vịt',
    GameKind.roulette => 'Roulette',
  };

  IconData get icon => switch (this) {
    GameKind.wheel => Icons.donut_large_rounded,
    GameKind.ducks => Icons.water_rounded,
    GameKind.roulette => Icons.view_carousel_rounded,
  };
}

/// Mỗi khung hình phụ thuộc vào thời gian máy chủ, kể cả khi vào phòng muộn.
class GameArt extends CustomPainter {
  GameArt(this.round, this.progress);

  final GameState round;
  final double progress;
  int get count => round.players.length;

  static const _colors = [
    Color(0xff69eabc),
    Color(0xffffcd72),
    Color(0xffa6d9ff),
    Color(0xffffa69b),
    Color(0xffc6b6ff),
  ];

  // Cùng nhịp xoay, trượt và bơi với MiniGameCanvas phía desktop.
  double get _position {
    final remaining = 1 - progress;
    final turns = round.kind == GameKind.wheel ? -5 : math.max(1, 12 ~/ count);
    return (turns * count + round.winner) *
        (1 - remaining * remaining * remaining);
  }

  double _distance(int i) {
    final drag = i == round.winner ? 0.0 : .09 + (i % 5) * .027;
    final wave = math.sin(i * 2.4 + round.winner + progress * 12);
    return progress * (1 - drag * progress * progress) +
        .061 * wave * math.sin(math.pi * progress);
  }

  int get leader {
    if (round.kind != GameKind.ducks) return _position.round() % count;
    var first = 0;
    for (var i = 1; i < count; i++) {
      if (_distance(i) > _distance(first)) first = i;
    }
    return first;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    switch (round.kind!) {
      case GameKind.wheel:
        _wheel(canvas, size);
      case GameKind.ducks:
        _race(canvas, size);
      case GameKind.roulette:
        _carousel(canvas, size);
    }
  }

  void _caption(
    Canvas c,
    String value,
    Offset center,
    double size, {
    double width = double.infinity,
    Color color = ink,
  }) {
    if (size < 8) return;
    final text = TextPainter(
      text: TextSpan(text: value, style: type(size, color, FontWeight.w700)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width);
    text.paint(c, center - Offset(text.width / 2, text.height / 2));
    text.dispose();
  }

  void _wheel(Canvas c, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .44;
    final track = Rect.fromCircle(center: center, radius: radius);
    final step = 2 * math.pi / count;
    final brush = Paint()..color = Colors.white;
    c.drawCircle(center, radius * 1.045, brush);
    for (var i = 0; i < count; i++) {
      final angle = step * (i - _position) - math.pi / 2;
      c.drawArc(
        track,
        angle - step / 2,
        step,
        true,
        brush..color = _colors[i % _colors.length],
      );
    }
    if (count <= 28) {
      for (var i = 0; i < count; i++) {
        final angle = step * (i - _position) - math.pi / 2;
        final showNames = count <= 6 && radius >= 60;
        _caption(
          c,
          showNames ? round.players[i].name : '${i + 1}',
          center + Offset.fromDirection(angle, radius * .64),
          showNames ? radius * .15 : radius * math.min(.23, 3.3 / count),
          width: radius * .63,
        );
      }
    }
    c.drawCircle(center, radius * .22, brush..color = ink);
    c.drawCircle(center, radius * .12, brush..color = Colors.white);
    final top = center.dy - radius;
    c.drawPath(
      Path()
        ..moveTo(center.dx, top + radius * .2)
        ..lineTo(center.dx - radius * .14, top - radius * .11)
        ..lineTo(center.dx + radius * .14, top - radius * .11)
        ..close(),
      brush..color = ink,
    );
    c.drawCircle(
      Offset(center.dx, top - radius * .03),
      radius * .046,
      brush..color = Colors.white,
    );
  }

  void _carousel(Canvas c, Size size) {
    final step = math.min(size.width * .38, size.height * .62);
    final center = size.center(Offset.zero);
    final brush = Paint();
    c.save();
    c.clipRect(Offset.zero & size);
    for (var n = _position.floor() - 2; n <= _position.ceil() + 2; n++) {
      final i = n % count;
      final offset = n - _position;
      final at = center + Offset(offset * step, 0);
      final factor = 1 - offset.abs().clamp(0.0, 1.0) * .23;
      final card = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: at,
          width: .92 * step * factor,
          height: 1.23 * step * factor,
        ),
        Radius.circular(step * .18),
      );
      c.drawRRect(card, brush..color = _colors[i % _colors.length]);
      final cardWidth = step * factor;
      final showNames = cardWidth >= 62;
      _caption(
        c,
        '${i + 1}',
        at - Offset(0, showNames ? cardWidth * .14 : 0),
        cardWidth * .34,
      );
      if (showNames) {
        _caption(
          c,
          round.players[i].name,
          at + Offset(0, cardWidth * .22),
          cardWidth * .13,
          width: cardWidth * .8,
        );
      }
    }
    c.drawPath(
      Path()
        ..moveTo(center.dx, center.dy - step * .65)
        ..relativeLineTo(-step * .1, -step * .12)
        ..relativeLineTo(step * .2, 0)
        ..close(),
      brush..color = Colors.white,
    );
    c.restore();
  }

  void _race(Canvas c, Size size) {
    final lane = size.height / count;
    final unit = math.min(lane * .42, size.width * .075);
    final brush = Paint();
    final finish = size.width - unit * .65;
    final names = size.width > 180 && lane >= 18 ? size.width * .27 : 0.0;
    for (var y = 0.0; y < size.height - 5; y += 10) {
      c.drawRect(Rect.fromLTWH(finish, y, 3, 5), brush..color = Colors.white70);
    }
    for (var i = 0; i < count; i++) {
      final y = lane * (i + .5);
      final x =
          names + unit * 1.2 + _distance(i) * (finish - names - unit * 2.3);
      if (names > 0) {
        _caption(
          c,
          round.players[i].name,
          Offset(names / 2, y),
          math.min(13, lane * .47),
          width: names - 4,
          color: Colors.white,
        );
      }
      c.drawLine(
        Offset(names, y),
        Offset(finish, y),
        brush..color = Colors.white24,
      );
      c.save();
      c.translate(x, y);
      c.scale(unit);
      c.drawOval(
        const Rect.fromLTWH(-1, -.25, 1.68, 1),
        brush..color = _colors[1],
      );
      c.drawOval(
        const Rect.fromLTWH(.44, -.47, .67, .24),
        brush..color = const Color(0xffff8f3c),
      );
      c.drawCircle(const Offset(.4, -.38), .46, brush..color = _colors[1]);
      c.drawCircle(const Offset(.54, -.51), .08, brush..color = ink);
      c.drawOval(
        const Rect.fromLTWH(-.81, -.1, 1.03, .7),
        brush..color = _colors[i % _colors.length],
      );
      c.restore();
      _caption(
        c,
        '${i + 1}',
        Offset(x - .3 * unit, y + .25 * unit),
        unit * .49,
      );
    }
  }

  @override
  bool shouldRepaint(GameArt oldDelegate) =>
      oldDelegate.round != round || oldDelegate.progress != progress;
}
