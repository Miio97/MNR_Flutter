import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnr_flutter/main.dart';
import 'package:mnr_flutter/model/schedule.dart';
import 'package:mnr_flutter/ui/dialogs/create_room_dialog.dart';
import 'package:mnr_flutter/ui/dialogs/join_room_dialog.dart';
import 'package:mnr_flutter/ui/screens/meeting_entry.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/controller/mock_join_controller.dart';
import 'package:mnr_flutter/ui/components/video_grid.dart';
import 'package:mnr_flutter/ui/screens/join_room_screen.dart';
import 'package:mnr_flutter/ui/screens/home_screen.dart';
import 'package:mnr_flutter/ui/screens/meeting_screen.dart';
import 'package:mnr_flutter/ui/screens/waiting_room_screen.dart';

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

void openMockLobby(WidgetTester t) {
  unawaited(openMeetingLobby(t.element(find.byType(HomeScreen))));
}

Future<void> home(WidgetTester t) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.reset);
  FlutterSecureStorage.setMockInitialValues({});
  final client = MockClient((request) async {
    if (request.url.path == '/api/v1/rooms' && request.method == 'POST') {
      final reqBody = jsonDecode(request.body) as Map<String, dynamic>;
      if (reqBody['action'] == 'LOOKUP_ROOM') {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'preview': {
                'roomId': 'r_lookup_1',
                'joinCode': reqBody['joinCode'],
                'name': 'Phòng từ sảnh',
                'status': 'ACTIVE',
                'locked': false,
                'capacity': 8,
                'participantCount': 1,
                'roomType': 'MEETING',
              },
            }),
          ),
          200,
        );
      }
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'room': {
              'roomId': 'r_created_1',
              'joinCode': 'MMR-CREATEDROOM1234',
              'name': 'Họp nhóm sản phẩm',
              'status': 'READY',
              'locked': false,
              'capacity': 0,
              'revision': 0,
              'participants': const [],
              'roomType': 'MEETING',
            },
          }),
        ),
        200,
      );
    }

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
  testWidgets(
    'Chạm liên tiếp chỉ mở một phòng chờ, thoát xong có thể vào lại',
    (t) async {
      await home(t);
      final context = t.element(find.byType(HomeScreen));
      Future<void> openRoom() => openRealJoinFlow(
        context,
        initialCode: 'MMR-ROOMFROMLOBBY',
        autoLookup: true,
      );

      final first = openRoom();
      final second = openRoom();
      await t.pumpAndSettle();
      expect(
        find.byType(RoomWaitingScreen, skipOffstage: false),
        findsOneWidget,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      await Future.wait([first, second]);

      final next = openRoom();
      await t.pumpAndSettle();
      expect(find.byType(RoomWaitingScreen), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await next;
      expect(find.byType(HomeScreen), findsOneWidget);
    },
  );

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

  testWidgets('Chọn thẻ phòng mở xem trước tạm thời, nút Tham gia mở action card thật', (t) async {
    await home(t);
    await tap(t, 'Phòng từ sảnh');
    expect(find.byType(CameraPreviewScreen), findsOneWidget);
    expect(find.text('Mai (Bạn)'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    await tap(t, 'Tham gia');
    expect(find.byType(JoinRoomDialog), findsOneWidget);
    expect(find.text('Tham gia phòng họp'), findsOneWidget);
    await t.enterText(
      find.byType(TextFormField).first,
      'https://192.168.1.37:9443/?room=MMR-ROOMFROMLOBBY',
    );
    await tap(t, 'Tham gia');
    expect(find.byType(RoomWaitingScreen), findsOneWidget);
    expect(find.text('Xem trước camera'), findsOneWidget);
    expect(find.textContaining('MMR-ROOMFROMLOBBY'), findsOneWidget);
  });

  testWidgets('PIN sáu số giữ số 0 đầu trong luồng thẻ mẫu', (t) async {
    await home(t);
    openMockLobby(t);
    await t.pumpAndSettle();
    await type(t, 'MMR-HJKLMNPQRSTUVWXY', 'Tiếp tục');
    await type(t, '012345', 'Xác nhận');
    expect(find.byType(CameraPreviewScreen), findsOneWidget);
    expect(find.byTooltip('Bật micro'), findsOneWidget);
    expect(find.byTooltip('Tắt camera'), findsOneWidget);
    await tap(t, 'Tham gia');
    expect(find.byType(MeetingScreen), findsOneWidget);
  });

  testWidgets('Mã trực tiếp vào phòng khi xoay ngang trong luồng mẫu', (t) async {
    await home(t);
    openMockLobby(t);
    await t.pumpAndSettle();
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

  testWidgets('Luồng mẫu: mã → PIN → camera → duyệt → thành viên', (t) async {
    await home(t);
    openMockLobby(t);
    await t.pumpAndSettle();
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

  testWidgets('Quay lại và rời phòng chờ mẫu hủy việc tự động vào', (t) async {
    await home(t);
    openMockLobby(t);
    await t.pumpAndSettle();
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

  testWidgets('Tạo phòng mở action card frosted glass và sang thẳng Xem trước camera', (t) async {
    await home(t);
    await tap(t, 'Tạo phòng');
    expect(find.byType(CreateRoomDialog), findsOneWidget);
    expect(find.text('Tạo phòng mới'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).first, 'Họp nhóm sản phẩm');
    await tap(t, 'Tạo phòng');
    expect(find.byType(RoomWaitingScreen), findsOneWidget);
    expect(find.text('Xem trước camera'), findsOneWidget);
    expect(find.textContaining('MMR-CREATEDROOM1234'), findsOneWidget);
  });

  for (final pair in {
    'MMR-DEFGHJKLMNPQRSTU': 'từ chối',
    'MMR-EFGHJKLMNPQRSTUV': 'hết hạn',
  }.entries) {
    testWidgets('Chờ duyệt mẫu · ${pair.value}', (t) async {
      await home(t);
      openMockLobby(t);
      await t.pumpAndSettle();
      await type(t, pair.key, 'Tiếp tục');
      await tap(t, 'Yêu cầu tham gia');
      await t.pump(const Duration(seconds: 6));
      expect(find.textContaining(pair.value), findsOneWidget);
      expect(find.byType(MeetingScreen), findsNothing);
    });
  }
}
