import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/services/effects/frame_filter.dart';
import 'package:mnr_flutter/services/effects/vision.dart';

// A webcam close-up. No shoulders or pose landmarks are available.
void _closeUp(SendPort output) => _simulateFace(output, .5);
void _highFace(SendPort output) => _simulateFace(output, .12);

void _simulateFace(SendPort output, double eyeY) {
  final input = ReceivePort();
  output.send(input.sendPort);
  input.listen((message) {
    if (message == null) {
      input.close();
      return;
    }
    final request = message as VisionRequest;
    final result = VisionResult(request.width, request.height);
    Landmark point(double x) => (x: x, y: eyeY, visibility: 1.0);
    if (request.face) {
      result.face.addAll({
        33: point(.37),
        133: point(.43),
        362: point(.57),
        263: point(.63),
      });
    }
    if (request.hands) {
      result.labels.add('Victory');
      result.openPalm = .85;
    }
    output.send(result);
  });
}

Map<String, dynamic> _sticker({String trigger = '', bool auto = false}) => {
  'STICKER': {
    'options': {'anchor': 'eyes', 'trigger': trigger},
  },
  'stickerArt': (
    width: 1,
    height: 1,
    pixels: Uint8List.fromList([255, 0, 0, 255]),
  ),
  'auto': auto,
};

YuvFrame _black() =>
    YuvFrame(64, 64, Uint8List(4096), Uint8List(1024), Uint8List(1024))
      ..black();

Future<void> _expectSticker(FrameFilter filter) async {
  for (int i = 0; i < 100; i++) {
    final frame = _black();
    filter.apply(frame);
    if (frame.y[32 * 64 + 32] != 16) {
      expect(frame.y.first, 16);
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail('Nhãn dán không xuất hiện trên khung hình cận mặt.');
}

void main() {
  test('Trợ lý nhận cử chỉ cùng nhãn dán, tắt trợ lý vẫn giữ nhãn', () async {
    final samples = <double>[];
    final filter = FrameFilter(
      fail,
      visionWorker: _closeUp,
      onVision: (_, face, palm) {
        if (face) samples.add(palm);
      },
    );
    addTearDown(filter.close);
    filter.configure({..._sticker(), 'assistantHand': true});
    expect(filter.observationOnly, isFalse);
    await _expectSticker(filter);
    expect(samples, contains(.85));
    samples.clear();
    filter.configure(_sticker());
    await _expectSticker(filter);
    expect(samples, isEmpty);
  });

  test(
    'Vương miện vẫn trong ảnh khi mắt sát cạnh trên và không che mắt',
    () async {
      final filter = FrameFilter(fail, visionWorker: _highFace);
      addTearDown(filter.close);
      filter.configure({
        ..._sticker(),
        'STICKER': {
          'options': {'anchor': 'top'},
        },
        'stickerArt': (
          width: 2,
          height: 1,
          pixels: Uint8List.fromList([255, 0, 0, 255, 255, 0, 0, 255]),
        ),
      });
      for (int i = 0; i < 100; i++) {
        final frame = _black();
        filter.apply(frame);
        if (frame.y.any((value) => value != 16)) {
          expect(frame.y[32 + 2 * 64], isNot(16));
          expect(frame.y.skip(7 * 64), everyElement(16));
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      fail('Nhãn phía trên bị cắt hết.');
    },
  );
  test(
    'Nhãn thủ công bám vào mắt khi thiếu điểm tư thế, bỏ ngay khi mất quyền',
    () async {
      final filter = FrameFilter(fail, visionWorker: _closeUp);
      addTearDown(filter.close);
      filter.configure(_sticker());
      await _expectSticker(filter);
      filter.configure({..._sticker(), 'allowed': false});
      expect(filter.active, isFalse);
      final frame = _black();
      filter.apply(frame);
      expect(frame.y, everyElement(16));
      filter.configure(_sticker());
      await _expectSticker(filter);
    },
  );
  test('Nhãn cử chỉ tay cũng theo khuôn mặt khi không thấy vai', () async {
    final filter = FrameFilter(fail, visionWorker: _closeUp);
    addTearDown(filter.close);
    filter.configure(_sticker(trigger: 'Victory', auto: true));
    await _expectSticker(filter);
  });
  test(
    'Nhãn đã bỏ cử chỉ trong danh mục vẫn hiện khi khôi phục tùy chọn cũ',
    () async {
      final filter = FrameFilter(fail, visionWorker: _closeUp);
      addTearDown(filter.close);
      filter.configure(_sticker(auto: true));
      await _expectSticker(filter);
    },
  );
}
