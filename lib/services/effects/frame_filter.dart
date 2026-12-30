import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'artwork.dart';
import 'gestures.dart';
import 'vision.dart';

part 'face_filter.dart';

class YuvFrame {
  YuvFrame(this.width, this.height, this.y, this.u, this.v);
  final int width, height;
  final Uint8List y, u, v;
  void black() {
    y.fillRange(0, y.length, 16);
    u.fillRange(0, u.length, 128);
    v.fillRange(0, v.length, 128);
  }

  int chroma(int x, int row) => (row >> 1) * ((width + 1) >> 1) + (x >> 1);
  Uint8List sample(int w, int h) {
    final pixels = Uint8ClampedList(w * h * 4);
    int dest = 0;
    for (int row = 0; row < h; row++) {
      final sy = row * height ~/ h;
      for (int col = 0; col < w; col++) {
        final sx = col * width ~/ w, uv = chroma(sx, sy);
        final l = 298 * (y[sy * width + sx] - 16),
            b = u[uv] - 128,
            r = v[uv] - 128;
        pixels[dest++] = (l + 409 * r) >> 8;
        pixels[dest++] = (l - 100 * b - 208 * r) >> 8;
        pixels[dest++] = (l + 516 * b) >> 8;
        pixels[dest++] = 255;
      }
    }
    return pixels.buffer.asUint8List();
  }

  void blend(int x, int row, Raster image, int i, int alpha) {
    final p = image.pixels, r = p[i], g = p[i + 1], b = p[i + 2];
    final l = row * width + x;
    final grey = 16 + ((66 * r + 129 * g + 25 * b + 128) >> 8);
    y[l] += ((grey - y[l]) * alpha) ~/ 255;
    if (x.isOdd || row.isOdd) return;
    final uv = chroma(x, row);
    final blue = 128 + ((-38 * r - 74 * g + 112 * b + 128) >> 8);
    final red = 128 + ((112 * r - 94 * g - 18 * b + 128) >> 8);
    u[uv] += ((blue - u[uv]) * alpha) ~/ 255;
    v[uv] += ((red - v[uv]) * alpha) ~/ 255;
  }
}

class FrameFilter {
  FrameFilter(this.onError, {this.onVision, this.visionWorker = runVision});
  final void Function(int, bool, double)? onVision;
  bool _privacy = false, _gesture = false;
  int? _frameTime;
  final void Function(SendPort) visionWorker;
  final void Function(String) onError;
  int _interval = 100;
  final _clock = Stopwatch()..start();
  ReceivePort? _replies;
  SendPort? _worker;
  bool _busy = false, _failed = false, _show = false;
  int _last = -1000, _sent = -1000, _generation = 0, _request = 0;
  VisionResult? _latest;
  GestureTracker _tracker = GestureTracker();
  Map _filter = {}, _sticker = {};
  double _strength = 0;
  Raster? _background, _accessory, _art;
  bool _auto = false,
      _face = false,
      _pose = false,
      _hands = false,
      _shape = false;
  String _trigger = '';
  List<Uint8List>? _tone;
  bool get active =>
      _tone != null || _face || _pose || _hands || _privacy || _gesture;
  bool get observationOnly =>
      !_face && !_pose && !_hands && _tone == null && (_gesture || _privacy);
  bool get wantsSample =>
      !_busy &&
      !_failed &&
      _worker != null &&
      _clock.elapsedMilliseconds - _sent >= _interval;
  bool get privateBackground => _background != null;
  Map _tuning = {};
  double _value(String key) {
    final base = ((_filter[key] as num?) ?? 0).toDouble() * _strength;
    final adjustment = _tuning[key] as num?;
    if (adjustment == null) return base;
    return (base + adjustment)
        .clamp(key == 'smooth' ? 0 : -100, 100)
        .toDouble();
  }

  void configure(Map<String, dynamic> value) {
    _generation++;
    _privacy = value['assistantFace'] == true;
    _gesture = value['assistantHand'] == true;
    _tracker = GestureTracker();
    _latest = null;
    _failed = _show = false;
    _filter = value['FILTER']?['options'] ?? {};
    _tuning = value['tuning'] ?? {};
    _strength = ((value['amount'] as num?) ?? 100).clamp(0, 100) / 100;
    _background = value['scene'];
    _accessory = _strength > 0 ? value['accessoryArt'] : null;
    _art = value['allowed'] == false ? null : value['stickerArt'];
    _sticker = value['STICKER']?['options'] ?? {};
    _trigger = value['auto'] == true && _art != null
        ? (_sticker['trigger'] ?? '')
        : '';
    // A saved sticker can lose its trigger when the catalogue is updated.
    _auto = _trigger.isNotEmpty;
    _shape = [
      'head',
      'eyes',
      'mouth',
      'cheeks',
      'stretch',
      'smooth',
      'glow',
      'twist',
    ].any((k) => _value(k) != 0);
    // All stickers are anchored to the eyes, even when a hand activates them.
    // A close-up webcam view often contains no usable body landmarks.
    _face = _shape || _accessory != null || _art != null;
    _hands = _trigger.isNotEmpty && !_trigger.startsWith('Face_');
    _pose = privateBackground || _trigger == 'custom';
    final contrast = 1 + _value('contrast') / 100,
        chroma = contrast * (1 + _value('saturation') / 100);
    final lift = _value('brightness') * 1.29, warmth = _value('warmth') * .25;
    Uint8List lut(double slope, double offset, int low, int high) =>
        Uint8List.fromList(
          List.generate(
            256,
            (i) => ((i - 128) * slope + 128 + offset).round().clamp(low, high),
          ),
        );
    _tone = contrast == 1 && chroma == 1 && lift == 0 && warmth == 0
        ? null
        : [
            lut(contrast, lift, 16, 235),
            lut(chroma, -warmth, 16, 240),
            lut(chroma, warmth, 16, 240),
          ];
    if (_pose || _face || _hands || _privacy || _gesture) {
      _start();
    } else {
      close();
    }
  }

  void _start() {
    if (_replies != null) return;
    final replies = _replies = ReceivePort();
    replies.listen((event) {
      if (event is SendPort) {
        if (replies != _replies) {
          event.send(null);
          replies.close();
        } else {
          _worker = event;
        }
        return;
      }
      _busy = false;
      if (_request != _generation || replies != _replies) return;
      if (event is! VisionResult) {
        _failed = true;
        onError('$event');
        return;
      }
      // Back off inference on slower devices without queueing camera frames.
      final elapsed = _clock.elapsedMilliseconds - _sent;
      if ((_privacy || _gesture) && elapsed <= 350) {
        onVision?.call(_sent, event.face.isNotEmpty, event.openPalm);
      }
      _interval = (elapsed * 1.25).round().clamp(100, 320);
      _latest = event;
      _last = _sent;
      _show = _tracker.match(event, _trigger, _sticker['samples'] ?? [], _last);
    });
    unawaited(
      Isolate.spawn(
        visionWorker,
        replies.sendPort,
        onError: replies.sendPort,
        debugName: 'mmr-vision',
      ).then<void>(
        (_) {},
        onError: (Object e) {
          replies.close();
          if (_replies == replies) {
            _replies = null;
            onError('$e');
          }
        },
      ),
    );
  }

  void apply(YuvFrame frame, {int? timestamp}) {
    final now = _clock.elapsedMilliseconds;
    final w = frame.width, h = frame.height;
    final factor = min(1.0, 256 / max(w, h));
    final sw = max(1, (w * factor).round()), sh = max(1, (h * factor).round());
    if (wantsSample &&
        (timestamp == null || _frameTime == null || timestamp > _frameTime!)) {
      _frameTime = timestamp;
      _request = _generation;
      _busy = true;
      _sent = now;
      _worker!.send((
        width: sw,
        height: sh,
        pixels: frame.sample(sw, sh),
        pose: _pose,
        face: _face || _privacy,
        hands: _hands || _gesture,
      ));
    }
    final data =
        now - _last <= 350 && _latest?.width == sw && _latest?.height == sh
        ? _latest
        : null;
    if (_background case final scene?) {
      final mask = data?.mask;
      for (int row = 0; row < h; row++) {
        final sy = row * scene.height ~/ h, offset = (row * sh ~/ h) * sw;
        for (int col = 0; col < w; col++) {
          final confidence = mask?[offset + col * sw ~/ w] ?? 0;
          if (confidence >= .65) continue;
          final alpha = confidence <= .35
              ? 255
              : ((.65 - confidence) * 850).round();
          frame.blend(
            col,
            row,
            scene,
            (sy * scene.width + col * scene.width ~/ w) * 4,
            alpha,
          );
        }
      }
    }
    if (_tone case final tone?) {
      void tint(Uint8List plane, Uint8List table) {
        for (int i = 0; i < plane.length; i++) {
          plane[i] = table[plane[i]];
        }
      }

      tint(frame.y, tone[0]);
      tint(frame.u, tone[1]);
      tint(frame.v, tone[2]);
    }
    if (data != null) _drawFace(frame, data);
  }

  void close() {
    _worker?.send(null);
    if (_worker != null) _replies?.close();
    _worker = null;
    _replies = null;
    _busy = false;
    _latest = null;
  }
}
