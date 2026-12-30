import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnr_flutter/api/api_client.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/connection_state.dart';
import 'package:mnr_flutter/api/schedule_api.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/account_controller.dart';
import 'package:mnr_flutter/controller/home_controller.dart';
import 'package:mnr_flutter/controller/notification_controller.dart';
import 'package:mnr_flutter/controller/schedule_controller.dart';
import 'package:mnr_flutter/controller/settings_controller.dart';
import 'package:mnr_flutter/main.dart';
import 'package:mnr_flutter/model/room.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/avatar_cache_service.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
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
  unawaited(openMockMeetingLobby(t.element(find.byType(HomeScreen))));
}

class _RoomSignal extends Fake implements SignalGateway {
  final calls = <String>[];
  ApiException? openError;
  bool disconnectOnOpen = false;

  @override
  bool connected = true;

  @override
  Stream<ServerConnectionState> get states => const Stream.empty();

  @override
  StreamSubscription<SignalEvent> onEvent(
    String type,
    void Function(SignalEvent) handler, {
    String? roomId,
  }) => const Stream<SignalEvent>.empty().listen(handler);

  @override
  Future<JsonMap> request(
    String type,
    JsonMap body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) async {
    calls.add(type);
    if (type == 'VIEW_ROOM_PIN') return {'pin': '047291'};
    if (type == 'SCHEDULE_OPEN') {
      expectSync(
        body['pin'],
        calls.contains('VIEW_ROOM_PIN') ? '047291' : isNull,
      );
      if (openError != null) throw openError!;
    } else {
      expect(type, 'REOPEN_ROOM');
      expect(expected, 'ROOM_REOPENED');
      expect(body, {'joinCode': 'MMR-ROOMFROMLOBBY'});
    }
    if (disconnectOnOpen) connected = false;
    return {
      'room': {
        'roomId': 'r_new',
        'joinCode': body['joinCode'],
        'name': 'Họp thử',
        'status': 'READY',
        'locked': false,
        'capacity': 0,
        'revision': 1,
        'participants': [],
      },
    };
  }
}

Future<void> home(
  WidgetTester t, {
  SignalGateway? signal,
  bool closed = false,
  int host = 9,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.reset);
  FlutterSecureStorage.setMockInitialValues({});
  final login = {
    'success': true,
    'code': 'OK',
    'user': {'id': 7, 'username': 'TestUser', 'displayName': 'Mai'},
    'token': 't' * 43,
    'expiresAt': DateTime.now()
        .toUtc()
        .add(const Duration(hours: 1))
        .toIso8601String(),
  };
  final client = MockClient((request) async {
    if (request.url.path == '/api/v1/rooms' && request.method == 'POST') {
      final reqBody = jsonDecode(request.body) as Map<String, dynamic>;
      if (reqBody['action'] == 'LOOKUP_ROOM') {
        expectSync(closed, isFalse);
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
            'hostId': host,
            'createdAt': '2026-06-16T03:00:00Z',
            'status': closed ? 'DA_DONG' : 'ACTIVE',
            'locked': false,
            'capacity': 8,
            'people': 1,
            'roomType': 'MEETING',
          },
        ],
      },
      '/api/v1/avatar/get' => {'success': true, 'version': ''},
      _ => login,
    };
    return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
  });
  if (signal != null) {
    final config = AppConfig();
    final session = SessionService(config, client: client);
    await session.start(AuthResponse.fromJson(login));
    final rooms = RoomSessionService(session: session, signal: signal);
    final dashboard = HomeController(session: session);
    final schedule = ScheduleController(
      session: session,
      api: ScheduleApi(signal: signal),
    );
    final settings = SettingsController(session: session);
    final account = AccountController(
      session: session,
      avatarCache: AvatarCacheService(config),
    );
    final notification = NotificationController(session: session);
    addTearDown(() {
      rooms.dispose();
      dashboard.dispose();
      schedule.dispose();
      settings.dispose();
      account.dispose();
      notification.dispose();
      session.dispose();
    });
    await t.pumpWidget(
      SessionScope(
        session: session,
        child: HomeScope(
          home: dashboard,
          schedule: schedule,
          notification: notification,
          account: account,
          settings: settings,
          roomSession: rooms,
          child: const MaterialApp(home: HomeScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();
    return;
  }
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
      await home(t, signal: _RoomSignal());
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

  Future<void> showBanner(
    WidgetTester t,
    _RoomSignal signal, {
    bool hasPin = true,
  }) async {
    await home(t, signal: signal);
    final scope = HomeScope.of(t.element(find.byType(HomeScreen)));
    final now = DateTime.now().toUtc();
    final day = ScheduleController.formatVietnamDate(now);
    scope.schedule.applyBoard(
      ScheduleBoard.fromJson({
        'date': day,
        'earliestDate': day,
        'slots': [],
        'meetings': [
          {
            'joinCode': 'MMR-ABCDEFGHJKLMNPQR',
            'title': 'Họp thử',
            'startsAt': now.toIso8601String(),
            'reserved': true,
            'hasPin': hasPin,
          },
        ],
      }),
    );
    await t.pumpAndSettle();
  }

  testWidgets('Banner lấy PIN thật và mở phòng chờ đúng phiên', (t) async {
    final signal = _RoomSignal();
    await showBanner(t, signal);
    await tap(t, 'Vào phòng');
    expect(signal.calls, ['VIEW_ROOM_PIN', 'SCHEDULE_OPEN']);
    final waiting = t.widget<RoomWaitingScreen>(find.byType(RoomWaitingScreen));
    expect(waiting.initialRoom?.roomId, 'r_new');
    expect(waiting.controller.roomSession.activePin, '047291');
    expect(find.byType(JoinRoomScreen), findsNothing);
  });

  testWidgets('Lịch không có PIN chỉ gửi lệnh mở lịch', (t) async {
    final signal = _RoomSignal();
    await showBanner(t, signal, hasPin: false);
    await tap(t, 'Vào phòng');
    expect(signal.calls, ['SCHEDULE_OPEN']);
    final waiting = t.widget<RoomWaitingScreen>(find.byType(RoomWaitingScreen));
    expect(waiting.controller.roomSession.activePin, isNull);
  });

  testWidgets('Rớt WSS lúc mở lịch không lưu phiên phòng hoặc chuyển màn', (
    t,
  ) async {
    final signal = _RoomSignal()..disconnectOnOpen = true;
    await showBanner(t, signal);
    await tap(t, 'Vào phòng');
    expect(find.textContaining('Chưa kết nối tới máy chủ'), findsOneWidget);
    expect(find.byType(RoomWaitingScreen), findsNothing);
    final scope = HomeScope.of(t.element(find.byType(HomeScreen)));
    expect(scope.roomSession.room, isNull);
    expect(scope.roomSession.activePin, isNull);
  });

  testWidgets('Chi tiết giữ nguyên khi mở quá sớm, sau đó thử lại', (t) async {
    final signal = _RoomSignal()
      ..openError = const ApiException('SCHEDULE_TOO_EARLY');
    await showBanner(t, signal);
    await t.tap(find.text('Họp thử').first);
    await t.pumpAndSettle();
    await tap(t, 'Vào phòng');
    expect(find.textContaining('Chưa đến thời điểm'), findsOneWidget);
    signal.openError = null;
    await tap(t, 'Vào phòng');
    expect(find.byType(RoomWaitingScreen), findsOneWidget);
  });

  testWidgets('Phòng gần đây của chủ phòng dùng REOPEN_ROOM và roomId mới', (
    t,
  ) async {
    final signal = _RoomSignal();
    await home(t, signal: signal, host: 7, closed: true);
    final arrow = find.byTooltip('Mở lại phòng');
    await t.ensureVisible(find.text('Phòng từ sảnh'));
    await t.pumpAndSettle();
    expect(arrow, findsOneWidget);
    await t.tap(arrow);
    await t.pumpAndSettle();
    expect(signal.calls, ['REOPEN_ROOM']);
    final waiting = t.widget<RoomWaitingScreen>(find.byType(RoomWaitingScreen));
    expect(waiting.isHostFlow, isTrue);
    expect(waiting.controller.roomSession.room?.roomId, 'r_new');
  });

  testWidgets('Khách không được mở lại phòng đã đóng', (t) async {
    final signal = _RoomSignal();
    await home(t, signal: signal, closed: true);
    expect(find.byTooltip('Mở lại phòng'), findsNothing);
    await tap(t, 'Phòng từ sảnh');
    expect(signal.calls, isEmpty);
    expect(find.textContaining('chờ chủ phòng mở lại'), findsOneWidget);
  });

  testWidgets('Mũi tên mở lại chỉ hiện sau khi dọn xong phiên', (t) async {
    final signal = _RoomSignal();
    await home(t, signal: signal, host: 7, closed: true);
    final dashboard = HomeScope.of(t.element(find.byType(HomeScreen))).home;
    final room = dashboard.recentRooms.single;
    void updateCleaning(bool cleaning) {
      dashboard.applyCatalog(
        RoomCatalog.fromJson({
          'watchId': 'home',
          'snapshot': cleaning,
          'revision': cleaning ? 1 : 2,
          'rooms': [if (cleaning) room.toJson()],
          'removed': const [],
          'evicted': const [],
          'cleaning': [if (cleaning) room.id],
        }),
      );
    }

    updateCleaning(true);
    await t.pumpAndSettle();
    await tap(t, 'Phòng từ sảnh');
    expect(find.byTooltip('Mở lại phòng'), findsNothing);
    expect(signal.calls, isEmpty);
    updateCleaning(false);
    await t.pumpAndSettle();
    expect(find.byTooltip('Mở lại phòng'), findsOneWidget);
  });

  testWidgets('Mất WSS khi chạm thẻ phòng không vào phòng mẫu', (t) async {
    await home(t);
    await tap(t, 'Phòng từ sảnh');
    expect(
      find.textContaining('Kết nối máy chủ tạm gián đoạn'),
      findsOneWidget,
    );
    expect(find.byType(JoinRoomScreen), findsNothing);
    expect(find.byType(RoomWaitingScreen), findsNothing);
  });

  testWidgets('Thẻ phòng đang mở và nhập liên kết đều đến phòng chờ thật', (
    t,
  ) async {
    await home(t, signal: _RoomSignal());
    await tap(t, 'Phòng từ sảnh');
    expect(find.byType(RoomWaitingScreen), findsOneWidget);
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

  const code = 'MMR-ABCDEFGHJKLMNPQR';
  const link = 'https://minimeetingroom.duckdns.org/?room=$code';

  testWidgets(
    'Link mở app trước đăng nhập chỉ mở một hộp thoại sau đăng nhập',
    (t) async {
      t.binding.platformDispatcher.defaultRouteNameTestValue = link;
      addTearDown(t.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      await home(t);
      expect(find.byType(JoinRoomDialog), findsOneWidget);
      expect(find.text(code), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    },
  );

  testWidgets('Link khi app đang chạy được kiểm tra và điền mã một lần', (
    t,
  ) async {
    await home(t);
    for (final invalid in [
      'https://example.org/?room=$code',
      '$link&room=$code',
      'https://minimeetingroom.duckdns.org/?room=abc',
      'https://minimeetingroom.duckdns.org/x?room=$code',
      'http://minimeetingroom.duckdns.org/?room=$code',
    ]) {
      await t.binding.handlePushRoute(invalid);
      await t.pumpAndSettle();
      expect(find.byType(JoinRoomDialog), findsNothing);
    }
    await t.binding.handlePushRoute(link);
    await t.binding.handlePushRoute(link);
    await t.pumpAndSettle();
    expect(find.byType(JoinRoomDialog, skipOffstage: false), findsOneWidget);
    expect(find.text(code), findsOneWidget);
    await tap(t, 'Tham gia');
    final waiting = t.widget<RoomWaitingScreen>(find.byType(RoomWaitingScreen));
    expect(waiting.initialPreview?.joinCode, code);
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

  testWidgets('Mã trực tiếp vào phòng khi xoay ngang trong luồng mẫu', (
    t,
  ) async {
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

  testWidgets(
    'Tạo phòng mở action card frosted glass và sang thẳng Xem trước camera',
    (t) async {
      await home(t);
      await tap(t, 'Tạo phòng');
      expect(find.byType(CreateRoomDialog), findsOneWidget);
      expect(find.text('Tạo phòng mới'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, 'Họp nhóm sản phẩm');
      await tap(t, 'Tạo phòng');
      expect(find.byType(RoomWaitingScreen), findsOneWidget);
      expect(find.text('Xem trước camera'), findsOneWidget);
      expect(find.textContaining('MMR-CREATEDROOM1234'), findsOneWidget);
    },
  );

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
