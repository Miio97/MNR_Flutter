import 'dart:math';

import 'vision.dart';

Landmark midpoint(Landmark a, Landmark b) => (
  x: (a.x + b.x) / 2,
  y: (a.y + b.y) / 2,
  visibility: min(a.visibility, b.visibility),
);

/// Khớp các nhãn và mẫu đã lưu trong Khám phá theo cùng tỉ lệ vai/bàn tay.
bool matchesSample(VisionResult result, List samples) {
  final p = result.pose, aspect = result.height / result.width;
  if ([0, 11, 12].any((i) => (p[i]?.visibility ?? 0) < .5)) return false;
  final center = midpoint(p[11]!, p[12]!);
  double distance(Landmark a, Landmark b) =>
      sqrt(pow(a.x - b.x, 2) + pow((a.y - b.y) * aspect, 2));
  final span = distance(p[11]!, p[12]!);
  if (span < .06) return false;
  final v = <double>[];
  void add(Landmark? point, Landmark origin, double scale) {
    if (point == null || point.visibility < .45) {
      v.addAll([0, 0]);
      return;
    }
    v.addAll([
      (point.x - origin.x) / scale,
      (point.y - origin.y) * aspect / scale,
    ]);
  }

  for (final i in [0, 13, 14, 15, 16]) {
    add(p[i], center, span);
  }
  for (final h in result.hands..sort((a, b) => a[0]!.x.compareTo(b[0]!.x))) {
    add(h[0], center, span);
    final palm = max(.01, distance(h[0]!, h[9]!));
    for (final i in [4, 8, 12, 16, 20]) {
      add(h[i], h[0]!, palm);
    }
  }
  for (final s in samples.whereType<List>()) {
    if (s.length != v.length || s.any((x) => x is! num)) continue;
    double sum = 0;
    int used = 0;
    for (int i = 0; i < v.length; i += 2) {
      if (i >= 2 &&
          i < 10 &&
          ((v[i] == 0 && v[i + 1] == 0) || (s[i] == 0 && s[i + 1] == 0))) {
        continue;
      }
      sum += pow(v[i] - s[i], 2) + pow(v[i + 1] - s[i + 1], 2);
      used += 2;
    }
    if (used >= 6 && sum / used < .19 * .19) return true;
  }
  return false;
}

class GestureTracker {
  int? _closed, _open;
  int _last = -1000, _down = -1000, _turned = -1000, _until = -1000;
  double _yaw = 0;
  String _motion = '';
  bool _previous = false;
  bool match(VisionResult data, String trigger, List samples, int now) {
    if (now - _last > 350) {
      _previous = false;
      _closed = _open = null;
      _down = _turned = _until = -1000;
      _yaw = 0;
    }
    _last = now;
    final current = switch (trigger) {
      'custom' => matchesSample(data, samples),
      _ when trigger.startsWith('Face_') => _expressions(
        data,
        now,
      ).contains(trigger),
      _ => data.labels.contains(trigger),
    };
    final visible = current && _previous;
    _previous = current;
    return visible;
  }

  Set<String> _expressions(VisionResult data, int now) {
    final f = data.face;
    if (f.isEmpty) {
      _closed = _open = null;
      _yaw = 0;
      _down = _until = -1000;
      return {};
    }
    double score(String name) => data.scores[name] ?? 0;
    final l = score('eyeBlinkLeft'), r = score('eyeBlinkRight');
    final a = score('mouthSmileLeft'), b = score('mouthSmileRight');
    _closed = l > .65 && r > .65 ? (_closed ?? now) : null;
    _open = score('jawOpen') > .62 ? (_open ?? now) : null;
    final labels = {
      if (l > .67 && r < .28) 'Face_WinkLeft',
      if (r > .67 && l < .28) 'Face_WinkRight',
      if (_closed != null && now - _closed! >= 175) 'Face_Closed',
      if (_open != null && now - _open! >= 110) 'Face_Open',
      if (score('mouthPucker') > .68) 'Face_Pucker',
      if (score('browInnerUp') > .62) 'Face_Raise',
      if (min(score('browDownLeft'), score('browDownRight')) > .46)
        'Face_Frown',
      if (min(a, b) > .62) 'Face_Smile',
      if (max(a, b) > .6 && (a - b).abs() > .43) 'Face_Smirk',
    };
    final left = midpoint(f[33]!, f[133]!), right = midpoint(f[362]!, f[263]!);
    final center = midpoint(left, right), aspect = data.height / data.width;
    final dx = right.x - left.x, dy = (right.y - left.y) * aspect;
    final square = dx * dx + dy * dy;
    if (square < .0004) return labels;
    final angle = atan2(dy, dx);
    if (angle > .32) labels.add('Face_TiltLeft');
    if (angle < -.32) labels.add('Face_TiltRight');
    final x = f[1]!.x - center.x, y = (f[1]!.y - center.y) * aspect;
    final yaw = (x * dx + y * dy) / square, pitch = (y * dx - x * dy) / square;
    if (pitch > .79) _down = now;
    if (pitch < .57 && now - _down < 650) {
      _motion = 'Face_Nod';
      _until = now + 360;
      _down = -1000;
    }
    if (yaw.abs() > .27) {
      if (_yaw * yaw < 0 && now - _turned < 750) {
        _motion = 'Face_Shake';
        _until = now + 360;
      }
      _yaw = yaw;
      _turned = now;
    }
    if (now < _until) labels.add(_motion);
    return labels;
  }
}
