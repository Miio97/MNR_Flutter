import 'dart:math' as math;
import 'dart:ui';

/// Geometry of the visible meeting stage, in logical pixels. Only WebRTC
/// tracks and these explicit labels are sent to the encoder.
class RecordingLayout {
  const RecordingLayout(this.size, this.tiles);
  final Size size;
  final List<RecordingTile> tiles;

  // The MP4 encoder keeps its orientation until stop, even across a pause.
  bool portraitAtStart(double? shareAspect) {
    if (shareAspect != null && shareAspect > 0 && tiles.any((t) => t.screen)) {
      return shareAspect < 1;
    }
    return size.height > size.width;
  }

  List<Map<String, String>> compose(
    List<Map<String, String>> tracks,
    Set<String> members, {
    bool? portrait,
    double? shareAspect,
  }) {
    final byKey = {for (final track in tracks) track['key']: track};
    final visible = tiles.where((tile) => members.contains(tile.person));
    final screen = visible.where((tile) => tile.screen).firstOrNull;
    final audio = tracks.where(
      (track) => track['kind'] == 'AUDIO' || track['kind'] == 'SCREEN_AUDIO',
    );
    if (screen == null) {
      return [
        {'kind': 'STAGE', 'width': '${size.width}', 'height': '${size.height}'},
        ...audio,
        for (final tile in visible) tile.source(byKey[tile.key]),
      ];
    }

    // Presentation controls, scrollers and the phone toolbar do not belong in
    // the MP4. Lay out just the visible participants on a fixed 2x canvas.
    final frame = (portrait ?? portraitAtStart(shareAspect))
        ? const Size(360, 640)
        : const Size(640, 360);
    final people = <String, RecordingTile>{
      for (final tile in visible)
        if (!tile.screen) tile.person: tile,
    }.values.toList();
    final hasCamera = people.any((p) => byKey[p.key]?['trackId'] != null);
    final aspect =
        shareAspect != null && shareAspect.isFinite && shareAspect > 0
        ? shareAspect
        : frame.aspectRatio;
    final arrangement = _Presentation(frame, aspect, people.length, hasCamera);
    return [
      {
        'kind': 'STAGE',
        'width': '${frame.width}',
        'height': '${frame.height}',
        'layout': 'presentation',
      },
      ...audio,
      screen.source(byKey[screen.key], box: arrangement.screen),
      for (final (index, person) in people.indexed)
        person.source(
          byKey[person.key],
          box: arrangement.participant(index),
          compact: !hasCamera,
        ),
    ];
  }
}

/// Use spare space beside a narrow share, or a small strip below a wide one.
/// All cards are the same size. Never cover any part of the shared source.
class _Presentation {
  static const gap = 4.0;
  late final Rect screen;
  late final int _columns;
  late final Size _card;
  late final Offset _start;

  _Presentation(Size frame, double aspect, int count, bool video) {
    final w = frame.width, h = frame.height;
    if (count == 0) {
      screen = Offset.zero & frame;
      return;
    }
    final landscape = w > h;
    final columns = math.min(count, landscape ? 4 : 2);
    final rows = (count / columns).ceil();
    final rowHeight = video ? (landscape ? 80.0 : 110.0) : 32.0;
    final bottomHeight = math.min(h * .44, rows * (rowHeight + gap) + gap);
    final sideWidth = (w - h * aspect).clamp(video ? 140.0 : 124.0, 202.0);
    // Compare the actual contained image, not the size of the available slot.
    final beside = math.min((w - sideWidth) / aspect, h);
    final above = math.min(w / aspect, h - bottomHeight);
    if (landscape && count <= 4 && beside > above) {
      screen = Rect.fromLTWH(0, 0, w - sideWidth, h);
      _columns = 1;
      final cardHeight = math.min(
        video ? sideWidth * .78 : 38.0,
        (h - gap) / count - gap,
      );
      _card = Size(sideWidth - 2 * gap, cardHeight);
      _start = Offset(
        screen.right + gap,
        (h - count * (cardHeight + gap) + gap) / 2,
      );
    } else {
      _columns = columns;
      final available = h - bottomHeight;
      final imageHeight = math.min(w / aspect, available);
      final top = (available - imageHeight) / 2;
      screen = Rect.fromLTWH(0, top, w, imageHeight);
      final cardWidth = math.min(168.0, (w - gap) / columns - gap);
      _card = Size(cardWidth, (bottomHeight - gap) / rows - gap);
      _start = Offset(
        (w - columns * (cardWidth + gap) + gap) / 2,
        screen.bottom + gap,
      );
    }
  }

  Rect participant(int index) =>
      _start.translate(
        (index % _columns) * (_card.width + gap),
        (index ~/ _columns) * (_card.height + gap),
      ) &
      _card;
}

class RecordingTile {
  const RecordingTile({
    required this.person,
    required this.bounds,
    required this.radius,
    required this.label,
    required this.initial,
    this.screen = false,
    this.active = false,
    this.mirror = false,
    this.muted = false,
    this.small = false,
  });
  final String person, label, initial;
  final Rect bounds;
  final double radius;
  final bool screen, active, mirror, muted, small;

  String get key => '${screen ? 'SCREEN' : 'VIDEO'}/$person';

  Map<String, String> source(
    Map<String, String>? track, {
    Rect? box,
    bool compact = false,
  }) {
    final rect = box ?? bounds;
    return {
      ...?track,
      'key': key,
      'kind': screen ? 'SCREEN' : 'VIDEO',
      'label': label,
      'initial': initial,
      'x': rect.left.toStringAsFixed(2),
      'y': rect.top.toStringAsFixed(2),
      'w': rect.width.toStringAsFixed(2),
      'h': rect.height.toStringAsFixed(2),
      'radius': screen
          ? '0'
          : box == null
          ? '$radius'
          : '7',
      if (compact) 'compact': 'true',
      if (active) 'active': 'true',
      if (muted) 'muted': 'true',
      if (mirror) 'mirror': 'true',
      if (small && box == null) 'small': 'true',
    };
  }
}
