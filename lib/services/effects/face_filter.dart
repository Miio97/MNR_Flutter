part of 'frame_filter.dart';

double _sq(double x) => x * x;

extension on FrameFilter {
  void _drawFace(YuvFrame frame, VisionResult data) {
    final f = data.face, p = data.pose;
    Landmark? left = f.isNotEmpty ? midpoint(f[33]!, f[133]!) : p[2];
    Landmark? right = f.isNotEmpty ? midpoint(f[362]!, f[263]!) : p[5];
    if (left == null ||
        right == null ||
        min(left.visibility, right.visibility) < .5) {
      return;
    }
    if (left.x > right.x) {
      final tmp = right;
      right = left;
      left = tmp;
    }
    final w = frame.width, h = frame.height;
    final dx = (right.x - left.x) * w, dy = (right.y - left.y) * h;
    final span = sqrt(dx * dx + dy * dy);
    if (span < 3) return;
    final cx = (left.x + right.x) * w / 2,
        cy = (left.y + right.y) * h / 2,
        c = dx / span,
        s = dy / span;
    if (_shape && f.isNotEmpty) {
      final lips = midpoint(f[13]!, f[14]!);
      _warp(frame, cx, cy, span, c, s, lips.x * w - cx, lips.y * h - cy);
    }
    void overlay(
      Raster art,
      double scale,
      double offset, {
      bool nose = false,
      bool aboveEyes = false,
      double opacity = 1,
    }) {
      final aspect = art.height / art.width;
      var width = scale * span;
      var ox = nose ? f[1]!.x * w : cx - s * span * offset;
      var oy = nose ? f[1]!.y * h : cy + c * span * offset;
      if (aboveEyes) {
        // Keep the rotated artwork in frame on close-ups without covering
        // the eyes. Preserve the original size when there is enough room.
        final across = c.abs() + s.abs() * aspect;
        final down = s.abs() + c.abs() * aspect;
        final space = (cy - .35 * span).clamp(.08 * h, h.toDouble());
        width = min(width, min(.96 * w / across, space / down));
        final halfW = width * across / 2, halfH = width * down / 2;
        ox = ox.clamp(halfW, w - halfW);
        oy = oy.clamp(halfH, h - halfH);
      }
      final height = width * aspect;
      final radius = sqrt(width * width + height * height) / 2;
      for (
        int row = max(0, (oy - radius).floor());
        row < min(h, oy + radius);
        row++
      ) {
        for (
          int x = max(0, (ox - radius).floor());
          x < min(w, ox + radius);
          x++
        ) {
          final u = (((x - ox) * c + (row - oy) * s) / width + .5) * art.width;
          final v =
              (((row - oy) * c - (x - ox) * s) / height + .5) * art.height;
          if (u < 0 || v < 0 || u >= art.width || v >= art.height) continue;
          final i = 4 * (v.toInt() * art.width + u.toInt());
          frame.blend(x, row, art, i, (art.pixels[i + 3] * opacity).round());
        }
      }
    }

    if (_accessory != null && f.isNotEmpty) {
      final type = _filter['accessory'], pup = type == 'pup';
      overlay(
        _accessory!,
        pup ? 0.95 : 2.65,
        type == 'cat' ? -1.38 - .18 * (data.scores['browInnerUp'] ?? 0) : 0,
        nose: pup,
        opacity: _strength,
      );
    }
    if (_art != null && (!_auto || _show)) {
      overlay(
        _art!,
        3.2 * ((_sticker['scale'] as num?) ?? 1),
        switch (_sticker['anchor']) {
          'top' => -1.65,
          'face' => .55,
          _ => 0,
        },
        aboveEyes: _sticker['anchor'] == 'top',
      );
    }
  }

  void _warp(
    YuvFrame frame,
    double cx,
    double cy,
    double span,
    double c,
    double s,
    double lx,
    double ly,
  ) {
    final w = frame.width, h = frame.height;
    final lipX = (lx * c + ly * s) / span, lipY = (ly * c - lx * s) / span;
    final step = max(1, (span * .025).floor());
    final head = .54 * _value('head');
    final horizontal = min(80 * _strength, head + .65 * _value('cheeks')) / 100;
    final vertical = min(80 * _strength, head + .7 * _value('stretch')) / 100;
    final twist = _value('twist') / 100,
        eyes = .0062 * _value('eyes'),
        mouth = .0075 * _value('mouth');
    final smooth = _value('smooth') * .008, glow = _value('glow') * .45;
    final y0 = Uint8List.fromList(frame.y),
        u0 = Uint8List.fromList(frame.u),
        v0 = Uint8List.fromList(frame.v);
    for (
      int row = max(0, (cy - 2.4 * span).floor());
      row < min(h, cy + 2.4 * span);
      row++
    ) {
      for (
        int x = max(0, (cx - 2.4 * span).floor());
        x < min(w, cx + 2.4 * span);
        x++
      ) {
        final u = ((x - cx) * c + (row - cy) * s) / span,
            v = ((row - cy) * c - (x - cx) * s) / span;
        final radius = u * u + _sq(v - .3);
        if (radius > 4) continue;
        final eye = u < 0 ? -.5 : .5, weight = _sq(1 - radius / 4);
        final ew = _sq(max(0.0, 1 - (_sq(u - eye) + v * v) / .21));
        final lw = _sq(max(0.0, 1 - (_sq(u - lipX) + _sq(v - lipY)) / .48));
        final a =
            u -
            weight * (u * horizontal + (v - .3) * twist) -
            eyes * (u - eye) * ew -
            mouth * (u - lipX) * lw;
        final b =
            v - weight * ((v - .3) * vertical - u * twist) - eyes * v * ew;
        final sx = (cx + span * (a * c - b * s)).round().clamp(0, w - 1);
        final sy = (cy + span * (a * s + b * c)).round().clamp(0, h - 1);
        final i = sy * w + sx;
        final skin =
            ((1 - u * u / 1.12 - _sq(v - .3) / 1.8) * 3).clamp(0, 1) *
            (1 - max(ew, lw));
        final avg =
            smooth != 0 &&
                sx >= step &&
                sy >= step &&
                sx + step < w &&
                sy + step < h
            ? (y0[i - step] +
                      y0[i + step] +
                      y0[i - w * step] +
                      y0[i + w * step]) *
                  .25
            : y0[i];
        frame.y[row * w + x] = (y0[i] + skin * (glow + smooth * (avg - y0[i])))
            .round()
            .clamp(16, 235);
        if (x.isEven && row.isEven) {
          final dest = frame.chroma(x, row), src = frame.chroma(sx, sy);
          frame.u[dest] = u0[src];
          frame.v[dest] = v0[src];
        }
      }
    }
  }
}
