import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/effect_api.dart';
import 'package:mnr_flutter/controller/effect_controller.dart';
import 'package:mnr_flutter/controller/media_controller.dart';
import 'package:mnr_flutter/model/effect.dart';
import 'package:mnr_flutter/services/camera_service.dart';
import 'package:mnr_flutter/services/effect_service.dart';
import 'package:mnr_flutter/ui/components/effect_picker.dart';
import 'package:mnr_flutter/ui/sheets/meeting_sheet.dart';
import 'package:mnr_flutter/ui/theme/app_theme.dart';

Map<String, dynamic> item(String id, {bool visible = true}) => {
  'id': id,
  'name': 'Mẫu $id',
  'width': 0,
  'height': 0,
  'bytes': 0,
  'visible': visible,
  'options': {'amount': 62, 'futureOption': true},
};
Map<String, dynamic> page(
  List<Map<String, dynamic>> items, {
  int revision = 1,
  bool more = false,
}) => {
  'items': items,
  'revision': revision,
  'chunkBytes': 1024,
  if (more) 'more': true,
};

class _TestCamera extends CameraService {
  _TestCamera(super.onMessage);

  Map<String, dynamic> lastRecipe = {};

  @override
  Future<void> configure(Map<String, dynamic> recipe) async {
    lastRecipe = recipe;
  }
}

void main() {
  var user = 1;
  var online = true;
  final saved = <int, String?>{};
  EffectController create(EffectRequest request) {
    final c = EffectController.connect(
      api: EffectApi.withRequest(request),
      account: () => user,
      connected: () => online,
      read: (id) async => saved[id],
      write: (id, value) async {
        saved[id] = value;
      },
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    user = 1;
    online = true;
    saved.clear();
  });
  test(
    'Chưa phát hành dùng SERVER_WELCOME, danh mục đã phát hành rỗng vẫn rỗng',
    () async {
      var revision = 0;
      final api = EffectApi.withRequest(
        (_, request) async {
          expect(request['offset'], 0);
          return page([], revision: revision);
        },
        defaults: () => <String, dynamic>{
          'version': 1,
          'filters': [
            for (var i = 0; i < 10; i++)
              <String, dynamic>{'id': 'f$i', 'name': 'Màu $i', 'warmth': 12},
          ],
          'stickers': [
            <String, dynamic>{
              'art': 'crown',
              'name': 'Vương miện',
              'anchor': 'top',
            },
          ],
        },
      );
      final first = await api.page(EffectKind.filter, '', 0);
      expect(first.more, true);
      expect(first.items.length, 8);
      expect((await api.page(EffectKind.filter, '', 8)).items.last.id, 'f9');
      expect(
        (await api.page(
          EffectKind.filter,
          'MÀU 4',
          0,
        )).items.single.options['warmth'],
        12,
      );
      expect(
        (await api.page(EffectKind.sticker, '', 0)).items.single.id,
        'crown',
      );
      expect((await api.page(EffectKind.background, '', 0)).items, isEmpty);
      revision = 1;
      expect((await api.page(EffectKind.filter, '', 0)).items, isEmpty);
    },
  );
  test(
    'Giữ ID chuỗi và tuỳ chọn mới, từ chối trang hoặc dữ liệu sai',
    () async {
      final api = EffectApi.withRequest(
        (_, body) async => page([
          {...item('07'), if (body['offset'] == 1) 'id': 7},
        ]),
      );
      expect(
        (await api.page(
          EffectKind.filter,
          '',
          0,
        )).items.single.options['futureOption'],
        true,
      );
      await expectLater(
        api.page(EffectKind.filter, '', 1),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        api.page(EffectKind.filter, 'a' * 46, 0),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => EffectPage.fromJson(EffectKind.filter, page([], more: true)),
        throwsFormatException,
      );
    },
  );

  final bytes = [1, 2, 3, 4, 5];
  final picture = EffectItem.fromJson(EffectKind.sticker, {
    ...item('003'),
    'width': 1,
    'height': 1,
    'bytes': bytes.length,
    'hash': sha256.convert(bytes).toString(),
  });
  test(
    'Giải mã đoạn Base64 có padding độc lập, kiểm tra offset và cache',
    () async {
      final offsets = <int>[];
      final service = EffectService(
        EffectApi.withRequest((type, body) async {
          expect(type, 'EFFECT_IMAGE');
          expect(body['kind'], 'STICKER');
          final offset = body['offset'] as int;
          offsets.add(offset);
          final next = offset == 0 ? 2 : 5;
          return {
            'data': base64Encode(bytes.sublist(offset, next)),
            'next': next,
            'mime': 'image/png',
          };
        }),
      );
      final results = await Future.wait([
        service.load(picture),
        service.load(picture),
      ]);
      expect(results.first.data, bytes);
      await service.load(picture);
      expect(offsets, [0, 2]);
    },
  );
  for (final next in [0, 4, 5, 6]) {
    test('Không cache ảnh sai SHA-256 hoặc next=$next', () async {
      var count = 0;
      final service = EffectService(
        EffectApi.withRequest((type, body) async {
          count++;
          return {
            'data': base64Encode([9, 2, 3, 4, 5]),
            'next': next,
            'mime': 'image/png',
          };
        }),
      );
      for (var i = 0; i < 2; i++) {
        await expectLater(service.load(picture), throwsA(isA<ApiException>()));
      }
      expect(count, 2);
    });
  }
  test('Offset tính cả mục ẩn, revision thay đổi thì bắt đầu lại', () async {
    final offsets = <int>[];
    final c = create((type, body) async {
      offsets.add(body['offset'] as int);
      if (offsets.length == 1) {
        return page([item('a'), item('b', visible: false)], more: true);
      }
      return page([item('new')], revision: 2);
    });
    await c.fetch();
    expect(c.items.single.id, 'a');
    await c.fetch(append: true);
    expect(offsets, [0, 2, 0]);
    expect(c.items.single.id, 'new');
  });
  test('Bỏ phản hồi cũ khi chuyển danh mục hoặc đổi tài khoản', () async {
    final delayed = Completer<Map<String, dynamic>>();
    final c = create(
      (type, body) async =>
          body['kind'] == 'FILTER' ? delayed.future : page([item('s')]),
    );
    final old = c.fetch();
    c.changeKind(EffectKind.sticker);
    await Future<void>.delayed(Duration.zero);
    delayed.complete(page([item('x')]));
    await old;
    expect(c.items.single.id, 's');
    c.choose(c.items.single);
    expect(c.recipe()['STICKER'], isNull);
    expect(await c.apply(), true);
    expect(c.recipe()['STICKER']['id'], 's');
    user = 2;
    c.sync();
    expect(c.applied, isEmpty);
    expect(saved[2], isNull);
    user = 1;
    c.sync();
    c.activate();
    await Future<void>.delayed(Duration.zero);
    expect(c.applied[EffectKind.sticker]?.id, 's');
    c.reset();
    await c.apply();
    expect(saved[1], isNull);
  });
  test('STALE_EFFECT lấy lại trang, EFFECTS_CHANGED làm mới và ngoại tuyến báo lỗi', () async {
    var calls = 0;
    final c = create((type, body) async {
      calls++;
      if (calls == 1) return page([picture.fields]);
      if (calls == 2) throw const ApiException('STALE_EFFECT');
      return page([item('$calls')]);
    });
    c.activate();
    await Future<void>.delayed(Duration.zero);
    expect(c.items.single.id, '3');
    c.invalidate();
    await Future<void>.delayed(Duration.zero);
    expect(c.items.single.id, '4');
    online = false;
    c.sync();
    expect(c.error, isNotNull);
  });
  testWidgets('Chọn, áp dụng, tìm kiếm, gỡ và chặn sticker trên màn hình hẹp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final requests = <String>[];
    final c = create((type, body) async {
      requests.add(body['search'] as String);
      return page([item('A')]);
    });
    await c.fetch();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(child: EffectPicker(c, allowed: false)),
        ),
      ),
    );
    await tester.tap(find.text('Mẫu A'));
    await tester.pump();
    expect(c.amount, 62);
    expect(c.dirty, true);
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(c.applied.isNotEmpty, true);
    await tester.enterText(find.byType(TextFormField), 'ab');
    await tester.enterText(find.byType(TextFormField), 'abc');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(requests, ['', 'abc']);
    await tester.tap(find.text('Không dùng'));
    await tester.pump();
    expect(c.draft, isEmpty);
    await tester.tap(find.text('Nhãn dán'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mẫu A'));
    expect(c.draft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trong phòng, bộ lọc, nền và nhãn dán đổi ngay khi chạm', (
    t,
  ) async {
    final c = create(
      (type, body) async => page([
        {
          ...item('A'),
          'options': {'trigger': 'Victory', 'amount': 62},
        },
        item('B'),
      ]),
    );
    c.activate();
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(child: EffectPicker(c, inMeeting: true)),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String name) async {
      final target = find.text(name);
      await t.ensureVisible(target);
      await t.tap(target);
      await t.pumpAndSettle();
    }

    expect(find.text('Áp dụng'), findsNothing);
    await tap('Mẫu A');
    expect(c.recipe()['FILTER']['id'], 'A');
    t.widget<Slider>(find.byType(Slider)).onChanged!(32);
    await t.pumpAndSettle();
    expect(c.recipe()['amount'], 32);
    await tap('Hình nền');
    await tap('Mẫu B');
    expect(c.recipe()['BACKGROUND']['id'], 'B');
    await tap('Nhãn dán');
    await tap('Mẫu A');
    await tap('Kích hoạt bằng cử chỉ');
    expect(c.recipe()['STICKER']['id'], 'A');
    expect(c.recipe()['auto'], isTrue);
    expect(jsonDecode(saved[1]!)['STICKER'], 'A');
    await tap('Không dùng');
    expect(c.recipe().containsKey('STICKER'), isFalse);
    expect(c.recipe()['BACKGROUND']['id'], 'B');
    await tap('Gỡ tất cả hiệu ứng');
    expect(c.applied, isEmpty);
    expect(saved[1], isNull);
  });

  testWidgets('Xoay máy và đóng bảng giữ hiệu ứng, không tự bật camera', (
    t,
  ) async {
    final c = create((_, _) async => page([item('A')]));
    late _TestCamera camera;
    final media = MediaController(
      c,
      createCamera: (send) => camera = _TestCamera(send),
    );
    addTearDown(media.dispose);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(340, 680);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showCameraEffects(context, media),
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Mở'));
    await t.pumpAndSettle();
    final preview = find.text('Camera đang tắt');
    final picker = find.byType(EffectPicker);
    expect(t.getCenter(preview).dy, lessThan(t.getTopLeft(picker).dy));
    await t.ensureVisible(find.text('Mẫu A'));
    await t.tap(find.text('Mẫu A'));
    await t.pumpAndSettle();
    expect(c.recipe()['FILTER']['id'], 'A');
    expect(camera.lastRecipe['FILTER']['id'], 'A');
    t.view.physicalSize = const Size(680, 340);
    await t.pumpAndSettle();
    expect(t.getCenter(preview).dx, lessThan(t.getTopLeft(picker).dx));
    await t.tap(find.byTooltip('Đóng'));
    await t.pumpAndSettle();
    expect(picker, findsNothing);
    expect(media.cameraEnabled, isFalse);
    expect(c.recipe()['FILTER']['id'], 'A');
  });

  test('Đổi nhanh khi đang lưu vẫn áp dụng và lưu lần chọn cuối', () async {
    final gate = Completer<void>();
    final persisted = <String>[];
    final c = EffectController.connect(
      api: EffectApi.withRequest(
        (_, _) async => page([item('A'), item('B'), item('C')]),
      ),
      account: () => 1,
      connected: () => true,
      read: (_) async => null,
      write: (_, data) async {
        await gate.future;
        persisted.add(jsonDecode(data!)['FILTER'] as String);
      },
    );
    addTearDown(c.dispose);
    await c.fetch();
    c.choose(c.items.first);
    c.applyInMeeting();
    await Future<void>.delayed(Duration.zero);
    for (final choice in c.items.skip(1)) {
      c.choose(choice);
      c.applyInMeeting();
      expect(c.recipe()['FILTER']['id'], choice.id);
    }
    gate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(persisted, ['A', 'C']);
    expect(c.dirty, isFalse);
  });
}
