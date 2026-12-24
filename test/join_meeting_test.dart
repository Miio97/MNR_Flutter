import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnr_flutter/main.dart';
import 'package:mnr_flutter/model/schedule.dart';
import 'package:mnr_flutter/ui/screens/meeting_entry.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/controller/mock_join_controller.dart';
import 'package:mnr_flutter/ui/components/video_grid.dart';
import 'package:mnr_flutter/ui/screens/join_room_screen.dart';
import 'package:mnr_flutter/ui/screens/home_screen.dart';
import 'package:mnr_flutter/ui/screens/meeting_screen.dart';

Future<void> tap(WidgetTester t, String label) async {
  final f = find.text(label).last;
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> type(WidgetTester t, String value, String button) async {
  await t.enterText(find.byType(TextField).last, value);
  await tap(t, button);
}

Future<void> home(WidgetTester t) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.reset);
  FlutterSecureStorage.setMockInitialValues({});
  final client = MockClient((request) async {
    final body = switch (request.url.path) {
      '/api/v1/config' => <String, dynamic>{},
      '/api/v1/rooms' => {
        'success': true,
        'code': 'OK',
        'hasMoreRooms': false,
        'rooms': [
          {
            'id': 71,
            'name': 'Phòng từ sảnh',
            'code': 'MMR-ROOMFROMLOBBY',
            'hostId': 9,
            'createdAt': '2026-06-16T03:00:00Z',
            'status': 'ACTIVE',
            'locked': false,
            'capacity': 8,
            'people': 1,
            'roomType': 'MEETING',
          },
        ],
      },
      '/api/v1/avatar/get' => {'success': true, 'version': ''},
      _ => {
        'success': true,
        'code': 'OK',
        'user': {'id': 7, 'username': 'TestUser', 'displayName': 'Mai'},
        'token': 't' * 43,
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String(),
      },
    };
    return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
  });
  await t.pumpWidget(
    MainApp(createSession: (config) => SessionService(config, client: client)),
  );
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField).first, 'TestUser');
  await t.enterText(find.byType(TextField).last, '1');
  await tap(t, 'Đăng nhập');
  expect(find.byType(HomeScreen), findsOneWidget);
  expect(find.text('Mai'), findsOneWidget);
}

void main() {
  testWidgets('Phòng từ lịch có PIN phải qua xem trước và giữ mã lịch', (
    t,
  ) async {
    await home(t);
    final item = Schedule.fromJson({
      'joinCode': 'MMR-ABCDEFGHJKLMNPQR',
      'title': 'Họp thử',
      'startsAt': DateTime.now().toUtc().toIso8601String(),
      'reserved': true,
      'hasPin': true,
      'roomType': 'CLASSROOM',
    });
    final opened = openMeetingLobby(
      t.element(find.byType(HomeScreen)),
      schedule: item,
    );
    await t.pumpAndSettle();
    await type(t, '012345', 'Xác nhận');
    expect(find.byType(CameraPreviewScreen), findsOneWidget);
    await t.tap(find.byTooltip('Bật micro'));
    await t.pumpAndSettle();
    await tap(t, 'Vào phòng');
    final meeting = t.widget<MeetingScreen>(find.byType(MeetingScreen));
    expect(meeting.joinCode, item.joinCode);
    expect(meeting.initialMic, isTrue);
    expect(meeting.host, isTrue);
    Navigator.of(t.element(find.byType(MeetingScreen))).pop();
    await t.pumpAndSettle();
    await opened;
  });

  testWidgets('Chọn thẻ phòng và nhập mã từ sảnh đều mở xem trước', (t) async {
    await home(t);
    await tap(t, 'Phòng từ sảnh');
    expect(find.byType(CameraPreviewScreen), findsOneWidget);
    expect(find.text('Mai (Bạn)'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, 'Tham gia');
    await type(t, 'MMR-ROOMFROMLOBBY', 'Tiếp tục');
    await tap(t, 'Tham gia');
    final meeting = t.widget<MeetingScreen>(find.byType(MeetingScreen));
    expect(meeting.host, isFalse);
    expect(meeting.roomTitle, 'Phòng từ sảnh');
    expect(meeting.joinCode, 'MMR-ROOMFROMLOBBY');
  });

  testWidgets('PIN sáu số giữ số 0 đầu, xem trước trước khi vào', (t) async {
    await home(t);
    await tap(t, 'Tham gia');
    await type(t, 'MMR-HJKLMNPQRSTUVWXY', 'Tiếp tục');
    await type(t, '012345', 'Xác nhận');
    expect(find.byType(CameraPreviewScreen), findsOneWidget);
    expect(find.byTooltip('Bật micro'), findsOneWidget);
    expect(find.byTooltip('Tắt camera'), findsOneWidget);
    await tap(t, 'Tham gia');
    expect(find.byType(MeetingScreen), findsOneWidget);
  });

  testWidgets('Mã trực tiếp vào phòng khi xoay ngang', (t) async {
    await home(t);
    await tap(t, 'Tham gia');
    t.view.physicalSize = const Size(844, 390);
    await t.pumpAndSettle();
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    await type(t, 'MMR-ABCDEFGHJKLMNPQR', 'Tiếp tục');
    await tap(t, 'Tham gia');
    expect(t.widget<MeetingScreen>(find.byType(MeetingScreen)).host, isFalse);
    expect(find.byType(WaitingRoomScreen), findsNothing);
  });

  test('Mã, liên kết, trạng thái khóa và đầy', () {
    final flow = MockJoinController();
    expect(flow.lookup('MMR-FGHJKLMNPQRSTUVW'), 'Phòng đã khóa.');
    expect(flow.lookup('MMR-GHJKLMNPQRSTUVWX'), 'Phòng đã đầy.');
    expect(flow.lookup('MMR-ABCDEFGHJKLMNPQR'), isNull);
    expect(flow.step, JoinStep.preview);
    expect(
      flow.lookup('https://minimeeting.app/j/MMR-BCDEFGHJKLMNPQRS'),
      isNull,
    );
    expect(flow.step, JoinStep.pin);
    expect(flow.lookup('482751'), isNotNull);
    expect(
      flow.lookup('https://example.invalid/j/MMR-BCDEFGHJKLMNPQRS'),
      isNotNull,
    );
  });
  testWidgets('Trang chủ → mã → PIN → camera → duyệt → thành viên', (t) async {
    await home(t);
    await tap(t, 'Tham gia');
    await tap(t, 'Tiếp tục');
    expect(find.text('Vui lòng nhập mã phòng.'), findsOneWidget);
    await type(t, 'MMR-BCDEFGHJKLMNPQRS', 'Tiếp tục');
    await type(t, '0000', 'Xác nhận');
    expect(find.textContaining('PIN chưa đúng'), findsOneWidget);
    await type(t, '1234', 'Xác nhận');
    for (final label in ['Đổi camera', 'Tắt camera', 'Bật micro']) {
      await t.tap(find.byTooltip(label));
      await t.pumpAndSettle();
    }
    await tap(t, 'Yêu cầu tham gia');
    expect(find.byType(WaitingRoomScreen), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    final s = t.widget<VideoGrid>(find.byType(VideoGrid)).s;
    expect(s.isHost, isFalse);
    expect(s.code, 'MMR-BCDEFGHJKLMNPQRS');
    expect(s.self.mediaState.cameraRequested, isFalse);
    expect(s.self.mediaState.micRequested, isTrue);
  });
  testWidgets('Quay lại và rời phòng chờ hủy việc tự động vào', (t) async {
    await home(t);
    await tap(t, 'Tham gia');
    await type(t, 'MMR-CDEFGHJKLMNPQRST', 'Tiếp tục');
    await tap(t, 'Yêu cầu tham gia');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(CameraPreviewScreen), findsOneWidget);
    await tap(t, 'Yêu cầu tham gia');
    await tap(t, 'Rời phòng chờ');
    await t.pump(const Duration(seconds: 6));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(MeetingScreen), findsNothing);
  });
  testWidgets('Không cần PIN, xoay ngang, tên dài và bàn phím', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(568, 320);
    t.view.viewInsets = const FakeViewPadding(bottom: 140);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(home: JoinRoomScreen(name: 'Tên dài ' * 20)),
    );
    await type(t, 'MMR-ABCDEFGHJKLMNPQR', 'Tiếp tục');
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('Tham gia'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Tạo → mời → xác nhận → bắt đầu với mã vừa tạo', (t) async {
    await home(t);
    await tap(t, 'Tạo phòng');
    await tap(t, 'Tạo phòng và mời thành viên');
    await tap(t, 'Mời thành viên');
    await type(t, 'sai', 'Gửi lời mời');
    expect(find.textContaining('email hợp lệ'), findsOneWidget);
    await type(t, 'mock@example.invalid', 'Gửi lời mời');
    expect(find.text('Tạo phòng thành công'), findsOneWidget);
    await tap(t, 'Bắt đầu phòng họp');
    expect(find.byType(CameraPreviewScreen), findsOneWidget);
    expect(find.byType(MeetingScreen), findsNothing);
    await tap(t, 'Vào phòng');
    final s = t.widget<VideoGrid>(find.byType(VideoGrid)).s;
    expect(s.isHost, isTrue);
    expect(s.code, matches(RegExp(r'^MMR-[A-Z2-9]{16}$')));
  });
  for (final pair in {
    'MMR-DEFGHJKLMNPQRSTU': 'từ chối',
    'MMR-EFGHJKLMNPQRSTUV': 'hết hạn',
  }.entries) {
    testWidgets('Chờ duyệt · ${pair.value}', (t) async {
      await home(t);
      await tap(t, 'Tham gia');
      await type(t, pair.key, 'Tiếp tục');
      await tap(t, 'Yêu cầu tham gia');
      await t.pump(const Duration(seconds: 6));
      expect(find.textContaining(pair.value), findsOneWidget);
      expect(find.byType(MeetingScreen), findsNothing);
    });
  }
}
