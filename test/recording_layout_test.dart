import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/model/recording_layout.dart';

typedef Source = Map<String, String>;

const _screen = RecordingTile(
  person: 'p0',
  label: '',
  initial: '',
  radius: 22,
  screen: true,
  bounds: Rect.fromLTWH(0, 0, 470, 300),
);
const _shareTrack = {'kind': 'SCREEN', 'key': 'SCREEN/p0', 'trackId': 'slides'};
const _sound = {
  'kind': 'SCREEN_AUDIO',
  'key': 'SCREEN_AUDIO/p0',
  'trackId': 'system',
};

RecordingLayout _room(
  int count, {
  bool sharing = true,
  Size size = const Size(800, 300),
}) => RecordingLayout(size, [
  if (sharing) _screen,
  for (int i = 0; i < count; i++)
    RecordingTile(
      person: 'p$i',
      label: 'Member $i',
      initial: 'M',
      radius: 16,
      active: i == 0,
      muted: i == 1,
      small: i > 0,
      mirror: i == 0,
      bounds: i == 0
          ? const Rect.fromLTWH(478, 0, 132, 129)
          : Rect.fromLTWH(478 + (i - 1) * 80, 137, 300 / count, 96),
    ),
]);

Rect _rect(Source s) => Rect.fromLTWH(
  double.parse(s['x']!),
  double.parse(s['y']!),
  double.parse(s['w']!),
  double.parse(s['h']!),
);

void main() {
  test('Màn hình 16:9 với hai avatar chiếm gần trọn khung, không lặp ô', () {
    final room = _room(2);
    final output = RecordingLayout(room.size, [...room.tiles, room.tiles.last])
        .compose(
          [
            _shareTrack,
            _sound,
            {'key': 'VIDEO/hidden', 'trackId': 'unseen'},
          ],
          {'p0', 'p1', 'hidden'},
          shareAspect: 16 / 9,
        );
    expect(output.map((s) => s['kind']), [
      'STAGE',
      'SCREEN_AUDIO',
      'SCREEN',
      'VIDEO',
      'VIDEO',
    ]);
    expect(output[1], _sound);
    final screen = _rect(output[2]);
    expect(output[2]['trackId'], 'slides');
    expect(output[2]['radius'], '0');
    expect(screen.height, greaterThanOrEqualTo(360 * .88));
    expect(screen.width, 640);
    expect(_rect(output[3]).top, greaterThan(screen.bottom));
    expect(_rect(output[3]).top, _rect(output[4]).top);
    expect(output[3]['compact'], 'true');
    expect(output[3]['active'], 'true');
    expect(output[4]['muted'], 'true');
    expect(output[4]['label'], 'Member 1');
  });

  test('Chọn hướng theo màn hình chia sẻ lúc bắt đầu, giữ hướng khi xoay', () {
    final room = _room(2, size: const Size(320, 650));
    expect(room.portraitAtStart(16 / 9), isFalse);
    expect(room.portraitAtStart(null), isTrue);
    expect(_room(1).portraitAtStart(9 / 16), isTrue);
    final rotated = room.compose(
      [_shareTrack],
      {'p0', 'p1'},
      portrait: false,
      shareAspect: 9 / 16,
    );
    expect(rotated.first['width'], '640.0');
    expect(_rect(rotated[1]).height, 360);
    expect(_rect(rotated[2]).left, greaterThan(_rect(rotated[1]).right));
    final noCamera = room.compose(
      [_shareTrack],
      {'p0'},
      portrait: false,
      shareAspect: 4 / 3,
    );
    expect(noCamera.length, 3);
    expect(_rect(noCamera[1]).width, 480);
    expect(_rect(noCamera[1]).height, 360);
  });

  test(
    'Thay đổi vị trí thanh công cụ không làm xê dịch bản ghi khi trình chiếu',
    () {
      List<Source> render(Size size) => _room(2, size: size).compose(
        [_shareTrack],
        {'p0', 'p1'},
        portrait: false,
        shareAspect: 16 / 9,
      );
      expect(render(const Size(810, 230)), render(const Size(360, 695)));
    },
  );

  test('Một đến bốn ô đều nhau, nằm trong khung và không che trình chiếu', () {
    for (final portrait in [true, false]) {
      for (final ratio in [null, 9 / 16, 4 / 3, 16 / 9, 21 / 9]) {
        for (int count = 1; count <= 4; count++) {
          for (final camera in [true, false]) {
            final output = _room(count).compose(
              [
                _shareTrack,
                if (camera)
                  {'kind': 'VIDEO', 'key': 'VIDEO/p0', 'trackId': 'camera'},
              ],
              {for (int i = 0; i < count; i++) 'p$i'},
              portrait: portrait,
              shareAspect: ratio,
            );
            final frame =
                Offset.zero &
                (portrait ? const Size(360, 640) : const Size(640, 360));
            final rects = output.skip(1).map(_rect).toList();
            expect(rects.length, count + 1);
            for (final (i, box) in rects.indexed) {
              expect(box.isEmpty, isFalse);
              expect(frame.inflate(.02).intersect(box), box);
              expect(rects.take(i).any(box.overlaps), isFalse);
              if (i > 0) {
                expect(box.width, closeTo(rects[1].width, .02));
                expect(box.height, closeTo(rects[1].height, .02));
              }
            }
            expect(output[2]['compact'], camera ? isNull : 'true');
            if (camera) {
              expect(output[2]['trackId'], 'camera');
              expect(output[2]['mirror'], 'true');
            }
          }
        }
      }
    }
  });

  test(
    'Chỉ có màn hình thì dùng toàn khung, dừng chia sẻ khôi phục bố cục phòng',
    () {
      final alone = _room(0).compose([_shareTrack], {'p0'});
      expect(_rect(alone.last), const Rect.fromLTWH(0, 0, 640, 360));
      final room = _room(2, sharing: false);
      final output = room.compose([_shareTrack, _sound], {'p0', 'p1'});
      expect(output.first['layout'], isNull);
      expect(output.skip(2).map(_rect), room.tiles.map((t) => t.bounds));
      expect(output.last['small'], 'true');
    },
  );
}
