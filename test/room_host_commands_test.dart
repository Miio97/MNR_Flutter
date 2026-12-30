import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/api/api_client.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/connection_state.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/board_controller.dart';
import 'package:mnr_flutter/model/board_stroke.dart';
import 'package:mnr_flutter/ui/components/board_painter.dart';
import 'package:mnr_flutter/controller/collaboration_controller.dart';
import 'package:mnr_flutter/controller/mock_meeting_controller.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/app_policy.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/components/meeting_widgets.dart';
import 'package:mnr_flutter/ui/screens/meeting_screen.dart';

JsonMap _body(String name) {
  final file = File('docs/api/examples/responses/ws-$name.json');
  return jsonDecode(file.readAsStringSync())['body'] as JsonMap;
}

JsonMap _view(int version, {bool approval = true, bool waiting = true}) {
  final body = _body('admission');
  body['admission']['version'] = version;
  body['admission']['state']['room']['approval'] = approval;
  if (!waiting) body['admission']['state']['waiting'] = [];
  return body;
}

JsonMap _guest({bool mic = true, bool stickers = false}) {
  final participant =
      _body('join')['join']['room']['participants'][0] as JsonMap;
  participant['mediaState']['micRequested'] = mic;
  participant['mediaState']['audioPublishing'] = mic;
  return {
    ...participant,
    'participantId': 'p_guest',
    'displayName': 'An',
    'role': 'MEMBER',
    'stickersAllowed': stickers,
  };
}

final class _Signal implements SignalGateway {
  final _states = StreamController<ServerConnectionState>.broadcast(sync: true);
  final _events = StreamController<SignalEvent>.broadcast(sync: true);
  final requests = <(String, JsonMap, String?, String?)>[];
  final replies = <String, FutureOr<JsonMap> Function()>{
    'JOIN_ROOM': () => _body('join'),
    'RESUME_ROOM': () => _body('resume'),
    'GET_ADMISSION_VIEW': () => _view(5),
    'LEAVE_ROOM': () => {'ok': true},
  };

  @override
  ServerConnectionState state = ServerConnectionState.connected;
  @override
  bool get connected => state == ServerConnectionState.connected;
  @override
  Stream<ServerConnectionState> get states => _states.stream;
  @override
  JsonMap? get capabilities => null;
  void transition(ServerConnectionState next) => _states.add(state = next);

  @override
  Future<JsonMap> request(
    String type,
    JsonMap body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) async {
    requests.add((type, body, roomId, expected));
    return replies[type]!();
  }

  @override
  StreamSubscription<SignalEvent> onEvent(
    String type,
    void Function(SignalEvent) handler, {
    String? roomId,
  }) => _events.stream
      .where((event) => event.type == type && event.roomId == roomId)
      .listen(handler);

  void emit(String type, JsonMap body, {String? roomId = 'r_demo'}) =>
      _events.add(SignalEvent.create(type, roomId, null, body));

  void addGuest() => emit('PARTICIPANT_JOINED', {
    'delta': {'revision': 13, 'member': _guest(), 'userId': 42},
  });

  Future<void> dispose() async {
    await _states.close();
    await _events.close();
  }
}

void main() {
  late _Signal signal;
  late SessionService session;
  late RoomSessionService room;
  late List<http.Request> controls;
  String? httpFailure;
  const token = 'abcdefghijklmnopqrstuvwxyz_ABCDEFGHIJKLMNOP';

  Future<void> settle() => Future<void>.delayed(Duration.zero);
  Future<void> join() async {
    await room.joinRoom(roomId: 'r_demo', joinCode: 'MMR-ABCDEFGHJKLMNPQR');
    await settle();
  }

  test(
    'APP_CHANGED refreshes limits and discards late profile replies',
    () async {
      final sync = PolicySync(signal);
      addTearDown(sync.dispose);
      final first = Completer<JsonMap>();
      signal.replies['APP_PROFILE'] = () => first.future;
      final pending = sync.refresh();
      signal.replies['APP_PROFILE'] = () => {
        'maintenance': true,
        'mode': 'BLOCK',
        'notice': ' Bảo trì ',
        'KBPS': 450,
        'FPS': 10,
        'HEIGHT': 240,
      };
      signal.emit('APP_CHANGED', {}, roomId: null);
      await settle();
      first.complete({'KBPS': 2200});
      await pending;
      expect(sync.value.notice, 'Bảo trì');
      expect(sync.value.blocked, isTrue);
      expect(
        (sync.value.kbps, sync.value.fps, sync.value.height),
        (450, 10, 240),
      );
      sync.disconnect(clear: true);
      signal.emit('APP_CHANGED', {}, roomId: null);
      await settle();
      expect(sync.value.notice, isEmpty);
      expect(sync.value.kbps, 2500);
      expect(signal.requests.where((r) => r.$1 == 'APP_PROFILE'), hasLength(2));
    },
  );

  test(
    'WB_CURSOR is room-scoped, ignores invalid points and never adds strokes',
    () async {
      await join();
      signal.addGuest();
      signal.replies['INTERACTION_SYNC'] = () => {
        'boardRevision': 0,
        'done': true,
        'strokes': [],
        'wb': {'open': true, 'editors': []},
      };
      signal.replies['WB_CURSOR'] = () => {'ok': true};
      final board = BoardController(room);
      addTearDown(board.dispose);
      await settle();
      final cursor = {'participantId': 'p_guest', 'x': 0.2, 'y': 0.6};
      signal.emit('WB_CURSOR', cursor, roomId: 'other');
      signal.emit('WB_CURSOR', {...cursor, 'participantId': 'p_demo'});
      signal.emit('WB_CURSOR', {...cursor, 'participantId': 'unknown'});
      signal.emit('WB_CURSOR', {...cursor, 'x': 1.01});
      expect(board.presence.value, isEmpty);
      signal.emit('WB_CURSOR', cursor);
      expect(board.presence.value['p_guest']?.point, const Offset(.2, .6));
      board.pointAt(const Offset(.1, .7), laser: true);
      await settle();
      final sent = signal.requests.singleWhere((r) => r.$1 == 'WB_CURSOR');
      expect(sent.$2, {'x': .1, 'y': .7});
      expect(sent.$3, 'r_demo');
      expect(board.strokes, isEmpty);
    },
  );

  Matcher apiError(String code) =>
      throwsA(isA<ApiException>().having((error) => error.code, 'code', code));

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    httpFailure = null;
    controls = [];
    signal = _Signal();
    session = SessionService(
      AppConfig(baseUrl: 'https://demo.test:9443'),
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/room-control') {
          controls.add(request);
        }
        return http.Response(
          jsonEncode({
            'success': httpFailure == null,
            'code': httpFailure ?? 'OK',
            'members': [],
            'waiting': [],
          }),
          200,
        );
      }),
    );
    session.api.setToken(token);
    room = RoomSessionService(session: session, signal: signal);
  });

  tearDown(() async {
    room.dispose();
    session.dispose();
    await signal.dispose();
  });

  Future<void> meeting(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 740);
    addTearDown(t.view.reset);
    signal.replies['INTERACTION_SYNC'] = () => {
      'game': {
        'revision': 0,
        'session': 0,
        'players': [],
        'seconds': 0,
        'startsAt': 0,
        'winner': -1,
        'serverTime': 10000,
      },
    };
    await room.joinRoom(roomId: 'r_demo', joinCode: 'MMR-ABCDEFGHJKLMNPQR');
    signal.addGuest();
    await t.pumpWidget(
      MaterialApp(
        theme: meetingTheme(),
        home: MeetingScreen(demo: RoomDemo.team, roomSession: room),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) async {
    final item = find.text(text).last;
    await t.ensureVisible(item);
    await t.pumpAndSettle();
    await t.tap(item);
    await t.pumpAndSettle();
  }

  test(
    'Khi nối lại, tải danh sách tay mới và bỏ qua sự kiện lúc mất kết nối',
    () async {
      await join();
      signal.replies['INTERACTION_SYNC'] = () => {
        'hands': ['p_demo'],
      };
      final c = CollaborationController(room);
      addTearDown(c.dispose);
      await settle();
      expect(c.raised('p_demo'), isTrue);
      signal.transition(ServerConnectionState.reconnecting);
      signal.emit('HAND_CHANGED', {
        'raised': ['p_demo'],
      });
      expect(c.raised('p_demo'), isFalse);
      signal.transition(ServerConnectionState.connected);
      await settle();
      expect(c.raised('p_demo'), isTrue);
      expect(
        signal.requests.where((r) => r.$1 == 'INTERACTION_SYNC'),
        hasLength(2),
      );
    },
  );

  test('Bảng phân trang, nhận nét mới trong lúc tải và tải lại khi thiếu phiên bản', () async {
    await join();
    final pen = BoardStroke.local(
      'PEN',
      [const Offset(.3, .5)],
      Colors.green,
      4,
    );
    final stroke = pen.body('board', pen.points);
    final pending = Completer<JsonMap>();
    signal.replies['INTERACTION_SYNC'] = () {
      if (signal.requests.last.$2['after'] == 4) return pending.future;
      return {
        'boardRevision': 3,
        'done': false,
        'next': 4,
        'strokes': [stroke],
        'wb': {'open': true, 'editors': []},
      };
    };
    final board = BoardController(room);
    addTearDown(board.dispose);
    await settle();
    expect(signal.requests.last.$2, {'boardOnly': true, 'after': 4});
    signal.emit('WB_STROKE', {
      ...stroke,
      'boardRevision': 4,
      'pts': [.8, .6],
    });
    pending.complete({'boardRevision': 3, 'done': true, 'strokes': []});
    await settle();
    expect(board.strokes.single.points, [
      const Offset(.3, .5),
      const Offset(.8, .6),
    ]);
    signal.emit('WB_CLEARED', {'boardRevision': 3});
    expect(board.strokes, isNotEmpty);
    signal.replies['INTERACTION_SYNC'] = () => {
      'boardRevision': 7,
      'done': true,
      'strokes': [],
    };
    signal.emit('WB_UNDONE', {'boardRevision': 6, 'id': pen.id});
    await settle();
    expect(board.revision, 7);
    expect(board.strokes, isEmpty);
  });

  test(
    'Bút chia từng khối 200 điểm, độc lập với chú thích và quyền của chủ phòng',
    () async {
      await join();
      signal.addGuest();
      signal.replies['INTERACTION_SYNC'] = () => {
        'boardRevision': 0,
        'screenRevision': 0,
        'done': true,
        'strokes': [],
        'wb': {'open': true, 'editors': []},
      };
      final board = BoardController(room),
          screen = BoardController(room, screen: true);
      addTearDown(board.dispose);
      addTearDown(screen.dispose);
      await settle();
      var revision = 0;
      signal.replies['WB_STROKE'] = () => {
        'boardRevision': ++revision,
        'owner': 'p_demo',
      };
      final pen = BoardStroke.local(
        'PEN',
        List.generate(441, (i) => Offset(i / 441, .2)),
        Colors.red,
        3,
      );
      await board.add(pen);
      final chunks = signal.requests
          .where((r) => r.$1 == 'WB_STROKE')
          .map((r) => r.$2);
      expect(chunks.map((b) => b['pts'].length), [400, 400, 82]);
      expect(
        chunks.every((b) => b['id'] == pen.id && b['returnChange'] == true),
        isTrue,
      );
      expect(board.strokes.single.points, pen.points);
      signal.emit('SCREEN_ANNOTATION_STROKE', {
        ...pen.body('screen', [const Offset(.4, .5)]),
        'screenRevision': 1,
      });
      expect(screen.strokes.single.points, hasLength(1));
      signal.replies['WB_UNDO'] = () => {
        'id': pen.id,
        'layer': 'board',
        'boardRevision': 4,
      };
      await board.remove();
      expect(board.strokes, isEmpty);
      expect(board.canRedo, isTrue);
      expect(screen.strokes, isNotEmpty);
      signal.emit('SCREEN_ANNOTATION_CLEARED', {
        'layer': 'screen',
        'screenRevision': 2,
      });
      expect(screen.strokes, isEmpty);
      signal.emit('ROOM_STATE', {
        'delta': {'revision': 14, 'host': 'p_guest'},
      });
      signal.emit('WB_PERMISSION', {'open': false, 'editors': []});
      expect(board.canDraw, isFalse);
      expect(board.canRedo, isFalse);
      expect(screen.canDraw, isFalse);
      final count = signal.requests.length;
      await board.redo();
      await board.add(pen);
      await board.remove(clear: true);
      await board.permission(true);
      expect(signal.requests, hasLength(count));
      signal.emit('WB_PERMISSION', {
        'open': false,
        'editors': ['p_demo'],
      });
      expect(board.canDraw, isTrue);
      revision = 4;
      await board.redo();
      expect(board.strokes.single.id, isNot(pen.id));
      expect(board.strokes.single.points, pen.points);
      expect(board.canRedo, isFalse);
      expect(signal.requests.last.$1, 'WB_STROKE');
      expect(signal.requests.last.$2['layer'], 'board');
    },
  );

  testWidgets('Sửa và di chuyển chữ cập nhật đúng ID, mất quyền hủy bản nháp', (
    t,
  ) async {
    await meeting(t);
    final label = BoardStroke.local(
      'TEXT',
      [const Offset(.5, .5)],
      Colors.blue,
      32,
      text: 'Họp',
    );
    signal.replies['INTERACTION_SYNC'] = () => {
      'boardRevision': 1,
      'done': true,
      'strokes': [
        {...label.body('board', label.points), 'owner': 'p_guest'},
      ],
      'wb': {'open': true, 'editors': []},
    };
    var revision = 1;
    signal.replies['WB_TEXT_UPDATE'] = () => {
      ...signal.requests.last.$2,
      'boardRevision': ++revision,
    };
    await tap(t, 'Thêm');
    await tap(t, 'Bảng trắng');
    await t.tap(find.byTooltip('Văn bản'));
    await t.pumpAndSettle();
    final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is BoardPainter,
    );
    final center = t.getCenter(canvas);
    await t.tapAt(center);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Họp nhóm');
    await t.pump();
    expect(signal.requests.where((r) => r.$1 == 'WB_TEXT_UPDATE'), isEmpty);
    await t.tap(find.byTooltip('Lưu chữ'));
    await t.pumpAndSettle();
    await t.dragFrom(center, const Offset(-60, 72));
    await t.pumpAndSettle();
    final updates = signal.requests.where((r) => r.$1 == 'WB_TEXT_UPDATE');
    expect(updates, hasLength(2));
    expect(updates.last.$2['id'], label.id);
    expect(updates.last.$2['text'], 'Họp nhóm');
    expect(updates.last.$2['x'], lessThan(.5));
    expect(updates.last.$2['y'], greaterThan(.5));
    final moved = center + const Offset(-60, 72);
    await t.tapAt(moved);
    await t.pumpAndSettle();
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'Họp nhóm',
    );
    signal.emit('ROOM_STATE', {
      'delta': {'revision': 14, 'host': 'p_guest'},
    });
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await t.tapAt(moved);
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(updates, hasLength(2));
    expect(signal.requests.where((r) => r.$1 == 'WB_STROKE'), isEmpty);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
  });

  testWidgets('Thêm mở bảng vẽ, bỏ ghi chú và gửi tọa độ chuẩn hóa', (t) async {
    await meeting(t);
    signal.replies['INTERACTION_SYNC'] = () => {
      'boardRevision': 0,
      'done': true,
      'strokes': [],
      'wb': {'open': true, 'editors': []},
    };
    signal.replies['WB_STROKE'] = () => {'boardRevision': 1, 'owner': 'p_demo'};
    await tap(t, 'Thêm');
    expect(find.text('Ghi chú'), findsNothing);
    expect(find.text('Thông tin phòng'), findsNothing);
    expect(find.text('Trò chuyện'), findsNothing);
    expect(find.text('Thành viên'), findsNothing);
    expect(find.text('Tệp'), findsNothing);
    expect(find.text('Chú thích màn hình'), findsNothing);
    for (final name in [
      'Giơ tay',
      'Biểu cảm',
      'Hiệu ứng',
      'Bảng trắng',
      'Mini Game',
      'Ghi hình',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    await tap(t, 'Bảng trắng');
    final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is BoardPainter,
    );
    expect(canvas, findsOneWidget);
    await t.drag(canvas, const Offset(65, 30));
    await t.pumpAndSettle();
    final body = signal.requests.singleWhere((r) => r.$1 == 'WB_STROKE').$2;
    expect(body['layer'], 'board');
    expect(body['pts'], everyElement(inInclusiveRange(0, 1)));
    expect(find.byTooltip('Ảnh trong phòng'), findsOneWidget);
    await t.tap(find.byTooltip('Tùy chọn bảng'));
    await t.pumpAndSettle();
    await tap(t, 'Quyền vẽ');
    expect(find.text('Mọi người được vẽ'), findsOneWidget);
    await t.tapAt(const Offset(12, 12));
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(520, 280);
    await t.pumpAndSettle();
    for (final name in [
      'Kéo',
      'Bút',
      'Hình học',
      'Văn bản',
      'Ảnh trong phòng',
      'Tẩy',
    ]) {
      expect(find.byTooltip(name).hitTestable(), findsOneWidget);
      expect(t.getCenter(find.byTooltip(name)).dx, lessThan(130));
    }
    signal.emit('ROOM_STATE', {
      'delta': {'revision': 14, 'host': 'p_guest'},
    });
    signal.emit('WB_PERMISSION', {'open': false, 'editors': []});
    await t.pumpAndSettle();
    expect(find.byTooltip('Bút'), findsNothing);
    expect(find.text('Chỉ xem · Kéo để di chuyển'), findsOneWidget);
    expect(find.byTooltip('Thu phóng'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    expect(signal.requests.last.$2['watchBoard'], isFalse);
  });

  test(
    'Vẽ liên tiếp vẫn hiển thị ngay và gửi theo thứ tự khi phản hồi chậm',
    () async {
      await join();
      signal.replies['INTERACTION_SYNC'] = () => {
        'boardRevision': 0,
        'done': true,
        'strokes': [],
        'wb': {'open': true, 'editors': []},
      };
      final board = BoardController(room);
      addTearDown(board.dispose);
      await settle();
      final ack = Completer<JsonMap>();
      var sent = 0;
      signal.replies['WB_STROKE'] = () =>
          ++sent == 1 ? ack.future : {'boardRevision': 2};
      final a = BoardStroke.local('PEN', [const Offset(.2, .1)], Colors.red, 2);
      final b = BoardStroke.local('PEN', [const Offset(.4, .5)], Colors.red, 2);
      final first = board.add(a);
      await settle();
      final second = board.add(b);
      expect(board.strokes.map((s) => s.id), [a.id, b.id]);
      expect(sent, 1);
      ack.complete({'boardRevision': 1});
      await Future.wait([first, second]);
      expect(sent, 2);
      expect(board.revision, 2);
      expect(board.strokes.map((s) => s.id), [a.id, b.id]);
    },
  );

  testWidgets('Giơ tay nhanh và vỗ tay từ bảng Biểu cảm trong phòng thật', (
    t,
  ) async {
    await meeting(t);
    signal.replies['HAND_SET'] = () => {'ok': true};
    signal.replies['REACTION_SEND'] = () => {'ok': true};
    await tap(t, 'Thêm');
    await tap(t, 'Giơ tay');
    expect(find.text('✋ Giơ tay'), findsOneWidget);
    await tap(t, 'Thêm');
    expect(find.text('Hạ tay'), findsOneWidget);
    await tap(t, 'Biểu cảm');
    await tap(t, 'Vỗ tay');
    expect(signal.requests.last.$2['kind'], 'CLAP');
    expect(find.text('👏  Bạn'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(find.text('👏  Bạn'), findsNothing);
  });

  test(
    'Đồng bộ tay, bỏ snapshot trễ và biểu cảm sai phòng, gửi đúng mã',
    () async {
      await join();
      signal.addGuest();
      final snapshot = Completer<JsonMap>();
      signal.replies['INTERACTION_SYNC'] = () => snapshot.future;
      for (final command in ['HAND_SET', 'HAND_LOWER', 'REACTION_SEND']) {
        signal.replies[command] = () => {'ok': true};
      }
      final c = CollaborationController(room);
      addTearDown(c.dispose);
      signal.emit('HAND_CHANGED', {
        'raised': ['p_guest', 'missing'],
      });
      snapshot.complete({
        'hands': ['p_demo'],
      });
      await settle();
      expect(c.raised('p_guest'), isTrue);
      expect(c.raised('missing'), isFalse);
      expect(c.raised('p_demo'), isFalse);
      await c.toggle();
      expect(c.raised('p_demo'), isTrue);
      await c.lower('p_guest');
      expect(c.raised('p_guest'), isFalse);
      signal.emit('HAND_CHANGED', {'raised': []});
      expect(c.raised('p_demo'), isFalse);
      final reaction = {'participantId': 'p_guest', 'kind': 'CLAP'};
      signal.emit('REACTION', reaction, roomId: 'other');
      expect(c.feedback, isNull);
      signal.emit('REACTION', reaction);
      expect(c.feedback, '👏  An');
      await c.react('💚');
      await c.react('👍');
      expect(c.feedback, '💚  Bạn');
      final calls = signal.requests.skip(2);
      expect(calls.map((c) => c.$1), [
        'INTERACTION_SYNC',
        'HAND_SET',
        'HAND_LOWER',
        'REACTION_SEND',
      ]);
      expect(calls.map((c) => c.$2), [
        {'includeBoard': false},
        {'raised': true},
        {'targetParticipantId': 'p_guest'},
        {'kind': 'HEART'},
      ]);
      expect(
        calls.every((c) => c.$3 == 'r_demo' && c.$4 == 'INTERACTION_REPLY'),
        isTrue,
      );
    },
  );

  test(
    'Chủ phòng dừng đúng camera và màn hình, mất quyền không gửi lệnh',
    () async {
      await join();
      signal.addGuest();
      var revision = 13;
      signal.replies['STOP_PUBLISH'] = () => {
        'delta': {'revision': ++revision, 'member': _guest(), 'userId': 42},
      };
      await expectLater(
        room.stopCamera('p_demo'),
        apiError('PARTICIPANT_NOT_FOUND'),
      );
      await room.stopCamera('p_guest');
      await room.stopScreen('p_guest');
      signal.emit('ROOM_STATE', {
        'delta': {'revision': 16, 'host': 'p_guest'},
      });
      await expectLater(room.stopCamera('p_guest'), apiError('HOST_REQUIRED'));
      expect(
        signal.requests.where((r) => r.$1 == 'STOP_PUBLISH').map((r) => r.$2),
        [
          {
            'kind': 'VIDEO',
            'targetParticipantId': 'p_guest',
            'sinceRevision': 13,
          },
          {
            'kind': 'SCREEN',
            'targetParticipantId': 'p_guest',
            'sinceRevision': 14,
          },
        ],
      );
    },
  );

  Future<void> manageGuest(WidgetTester t) async {
    await t.tap(find.byTooltip('Danh sách thành viên'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('manage-p_guest')));
    await t.pumpAndSettle();
  }

  testWidgets('Tắt micro đúng người từ menu ⋮', (t) async {
    await meeting(t);
    signal.replies['STOP_PUBLISH'] = () => {
      'delta': {'revision': 14, 'member': _guest(mic: false), 'userId': 42},
    };
    await manageGuest(t);
    await tap(t, 'Tắt micro');
    final request = signal.requests.last;
    expect(request.$1, 'STOP_PUBLISH');
    expect(request.$2['kind'], 'AUDIO');
    expect(request.$2['targetParticipantId'], 'p_guest');
    expect(room.otherParticipants.single.mediaState.micRequested, isFalse);
  });

  testWidgets('Menu ⋮ chọn sẵn người nhận quyền và chờ xác nhận', (t) async {
    await meeting(t);
    signal.replies['TRANSFER_HOST'] = () => {
      'delta': {'revision': 14, 'host': 'p_guest'},
    };
    await manageGuest(t);
    await tap(t, 'Chuyển chủ phòng');
    expect(signal.requests.where((r) => r.$1 == 'TRANSFER_HOST'), isEmpty);
    await tap(t, 'Chuyển quyền cho An');
    final request = signal.requests.singleWhere((r) => r.$1 == 'TRANSFER_HOST');
    expect(request.$2['targetParticipantId'], 'p_guest');
    expect(room.isHost, isFalse);
    await t.tap(find.byTooltip('Danh sách thành viên'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('manage-p_guest')), findsNothing);
    expect(find.text('Tắt micro tất cả'), findsNothing);
  });

  testWidgets('Chủ phòng thấy tay và tắt camera từ danh sách thành viên', (
    t,
  ) async {
    await meeting(t);
    signal.emit('HAND_CHANGED', {
      'raised': ['p_guest'],
    });
    await t.pumpAndSettle();
    await tap(t, '✋ 1 người giơ tay');
    expect(find.text('Nhãn dán'), findsNothing);
    expect(find.byType(Switch), findsNothing);
    await t.tap(find.byKey(const ValueKey('manage-p_guest')));
    await t.pumpAndSettle();
    expect(find.text('Hạ tay'), findsOneWidget);
    signal.replies['STOP_PUBLISH'] = () => {
      'delta': {'revision': 14, 'member': _guest(), 'userId': 42},
    };
    await tap(t, 'Tắt camera');
    expect(signal.requests.last.$2['kind'], 'VIDEO');
  });

  testWidgets('Chủ phòng cấp quyền nhãn dán từ menu thành viên', (t) async {
    await meeting(t);
    signal.replies['SET_STICKERS'] = () => {
      'delta': {'revision': 14, 'member': _guest(stickers: true), 'userId': 42},
    };
    await manageGuest(t);
    await tap(t, 'Cho phép dùng nhãn dán');
    expect(signal.requests.last.$1, 'SET_STICKERS');
    expect(signal.requests.last.$2['targetParticipantId'], 'p_guest');
    expect(signal.requests.last.$2['allowed'], isTrue);
    expect(room.otherParticipants.single.stickersAllowed, isTrue);
  });

  testWidgets('Thành viên thường có thể mở bảng chia sẻ trong phòng thật', (
    t,
  ) async {
    await meeting(t);
    signal.emit('ROOM_STATE', {
      'delta': {'revision': 14, 'host': 'p_guest'},
    });
    await t.pumpAndSettle();
    await tap(t, 'Chia sẻ');
    expect(find.text('Bắt đầu chia sẻ'), findsOneWidget);
  });

  testWidgets('Mở Mini Game từ cuộc họp, mất quyền host khi đang xem công cụ', (
    t,
  ) async {
    await meeting(t);
    await tap(t, 'Thêm');
    await tap(t, 'Mini Game');
    expect(find.text('Mở trò chơi'), findsOneWidget);
    signal.emit('ROOM_STATE', {
      'delta': {'revision': 14, 'host': 'p_guest'},
    });
    await t.pumpAndSettle();
    expect(find.text('Mở trò chơi'), findsNothing);
    await t.tap(find.byTooltip('Đóng bảng trò chơi'));
    await t.pumpAndSettle();
    await tap(t, 'Thêm');
    expect(find.text('Cài đặt'), findsNothing);
    expect(find.text('Mời thành viên'), findsNothing);
    expect(find.text('Quản lý phòng chờ'), findsNothing);
  });

  testWidgets(
    'Sao chép mã từ hai nơi, kiểm tra email và hiển thị sent/skipped',
    (t) async {
      await meeting(t);
      final copied = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add(call.arguments['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      signal.replies['INVITE_MEMBERS'] = () => {'sent': 1, 'skipped': 1};
      await tap(t, room.room!.name);
      await t.tap(find.byTooltip('Sao chép'));
      await t.pumpAndSettle();
      await tap(t, 'Mời thành viên');
      await tap(t, 'Sao chép');
      expect(copied, [room.room!.joinCode, room.room!.joinCode]);
      await t.enterText(find.byType(TextField), 'sai');
      await t.pump();
      await tap(t, 'Gửi lời mời');
      expect(find.textContaining('email không hợp lệ'), findsOneWidget);
      await t.enterText(
        find.byType(TextField),
        'a@demo.test; B@demo.test a@DEMO.test',
      );
      await t.pump();
      await tap(t, 'Gửi lời mời');
      final sent = signal.requests.singleWhere((r) => r.$1 == 'INVITE_MEMBERS');
      expect(sent.$2, {'emails': 'a@demo.test, B@demo.test'});
      expect(sent.$3, 'r_demo');
      expect(sent.$4, 'INVITATIONS_SENT');
      expect(find.text('Đã gửi 1 lời mời · Bỏ qua 1.'), findsOneWidget);
    },
  );

  testWidgets('Cài đặt chỉ giữ các tùy chọn của phòng và kết thúc cuộc họp', (
    t,
  ) async {
    await meeting(t);
    await tap(t, 'Thêm');
    expect(find.text('Quản lý phòng chờ'), findsOneWidget);
    await tap(t, 'Cài đặt');
    expect(find.text('Quản lý phòng chờ'), findsNothing);
    expect(find.text('Quản lý thành viên'), findsNothing);
    expect(find.text('Phòng chờ'), findsOneWidget);
    expect(find.text('Khóa phòng'), findsOneWidget);
    expect(find.text('Kết thúc cuộc họp'), findsOneWidget);
  });

  testWidgets('Danh sách chờ dùng userId và chỉ đổi khi nhận bản mới', (
    t,
  ) async {
    await meeting(t);
    expect(find.byTooltip('Chất lượng mạng'), findsOneWidget);
    expect(find.byTooltip('1 người đang chờ'), findsOneWidget);
    await t.tap(find.byTooltip('Danh sách thành viên'));
    await t.pumpAndSettle();
    await tap(t, 'Quản lý phòng chờ');
    await tap(t, 'Xem yêu cầu');
    await tap(t, 'Cho vào');
    final body = jsonDecode(controls.single.body);
    expect(body['action'], 'ROOM_PENDING_APPROVE');
    expect(body['target'], 10);
    expect(find.text('Minh'), findsOneWidget);
    signal.emit('ADMISSION_CHANGED', _view(6, waiting: false));
    await t.pumpAndSettle();
    expect(find.text('Minh'), findsNothing);
    expect(room.participants, hasLength(2));
  });

  testWidgets(
    'Tắt tiếng không gửi cho chính mình, KICK lỗi không xóa thành viên',
    (t) async {
      await meeting(t);
      signal.replies['STOP_PUBLISH'] = () => {
        'delta': {'revision': 14, 'member': _guest(mic: false), 'userId': 42},
      };
      signal.replies['KICK'] = () => throw const ApiException('TIMEOUT');
      await t.tap(find.byTooltip('Danh sách thành viên'));
      await t.pumpAndSettle();
      await tap(t, 'Tắt micro tất cả');
      await tap(t, 'Tắt tiếng tất cả');
      expect(
        signal.requests
            .singleWhere((r) => r.$1 == 'STOP_PUBLISH')
            .$2['targetParticipantId'],
        'p_guest',
      );
      expect(find.text('Không có micro đang bật'), findsOneWidget);
      await tap(t, 'Hủy');
      await manageGuest(t);
      await tap(t, 'Mời ra khỏi phòng');
      expect(find.text('Chặn tham gia lại'), findsNothing);
      await tap(t, 'Mời An rời phòng');
      expect(find.textContaining('chưa phản hồi kịp'), findsOneWidget);
      expect(room.otherParticipants.single.displayName, 'An');
    },
  );

  test(
    'ADMISSION_CHANGED mới hơn GET đến trễ, chỉ nhận đúng phòng và phiên',
    () async {
      final pending = Completer<JsonMap>();
      signal.replies['GET_ADMISSION_VIEW'] = () => pending.future;
      await join();
      expect(room.admissionLoading, isTrue);
      final sent = signal.requests.last;
      expect(sent.$1, 'GET_ADMISSION_VIEW');
      expect(sent.$2, isEmpty);
      expect(sent.$3, 'r_demo');
      expect(sent.$4, 'ADMISSION_VIEW');
      signal.emit('ADMISSION_CHANGED', _view(20), roomId: 'r_other');
      expect(room.admission, isNull);
      signal.emit('ADMISSION_CHANGED', _view(7, waiting: false));
      pending.complete(_view(6));
      await settle();
      expect(room.admission?.version, 7);
      expect(room.admission?.state.waiting, isEmpty);
      expect(room.admissionLoading, isFalse);
      signal.replies['GET_ADMISSION_VIEW'] = () => _view(8);
      signal.transition(ServerConnectionState.reconnecting);
      await expectLater(room.setApproval(true), apiError('CONNECTION_CLOSED'));
      signal.transition(ServerConnectionState.connected);
      await settle();
      expect(room.admission?.version, 8);
      await room.leaveRoom();
      signal.emit('ADMISSION_CHANGED', _view(9));
      expect(room.admission, isNull);
      expect(room.admissionError, isNull);
    },
  );

  test('ROOM_LEFT báo lý do bị mời ra và kết thúc phiên', () async {
    await join();
    signal.emit('ROOM_LEFT', {'reason': 'BI_MOI_RA'});
    expect(room.phase, RoomSessionPhase.closed);
    expect(room.lastError?.code, 'BI_MOI_RA');
    expect(room.room, isNull);
    expect(room.admission, isNull);
  });

  test(
    'HTTPS gửi roomId số, ticket và target số, không dùng ACK thay danh sách',
    () async {
      await join();
      signal.replies['GET_ADMISSION_VIEW'] = () => _view(6, approval: false);
      await room.setApproval(false);
      expect(room.admission?.state.room?.approval, isFalse);
      expect(room.admission?.state.waiting.single.userId, 10);
      signal.replies['GET_ADMISSION_VIEW'] = () => _view(7, waiting: false);
      await room.decideAdmission(10, approve: true);
      expect(room.admission?.state.waiting, isEmpty);
      expect(room.participants, hasLength(1));
      await expectLater(
        room.decideAdmission(10, approve: false),
        apiError('PARTICIPANT_NOT_FOUND'),
      );
      signal.emit('ADMISSION_CHANGED', _view(8));
      httpFailure = 'ROOM_FULL';
      await expectLater(
        room.decideAdmission(10, approve: false),
        apiError('ROOM_FULL'),
      );
      expect(room.admission?.state.waiting.single.userId, 10);
      for (final request in controls) {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/room-control');
        expect(request.headers['Authorization'], 'Bearer $token');
      }
      const common = {'roomId': 71, 'ticket': 'p_demo', 'omitMembers': true};
      expect(controls.map((r) => jsonDecode(r.body)), [
        {...common, 'action': 'ROOM_SETTINGS', 'approval': false},
        {...common, 'action': 'ROOM_PENDING_APPROVE', 'target': 10},
        {...common, 'action': 'ROOM_PENDING_REJECT', 'target': 10},
      ]);
    },
  );

  test(
    'Tắt mic, khóa, nhãn dán, mời ra đều lấy kết quả và revision từ WSS',
    () async {
      await join();
      signal.addGuest();
      signal.replies['STOP_PUBLISH'] = () => {
        'delta': {'revision': 14, 'member': _guest(mic: false), 'userId': 42},
      };
      signal.replies['SET_LOCKED'] = () => {
        'delta': {'revision': 15, 'locked': true},
      };
      signal.replies['SET_STICKERS'] = () => {
        'delta': {
          'revision': 16,
          'member': _guest(mic: false, stickers: true),
          'userId': 42,
        },
      };
      await room.mute('p_guest');
      expect(room.otherParticipants.single.mediaState.audioPublishing, isFalse);
      await room.setLocked(true);
      expect(room.room?.locked, isTrue);
      expect(room.room?.collaborationRoom?.locked, isTrue);
      await expectLater(
        room.decideAdmission(10, approve: true),
        apiError('ROOM_LOCKED'),
      );
      expect(controls, isEmpty);
      await room.setStickers(targetParticipantId: 'p_guest', allowed: true);
      expect(room.otherParticipants.single.stickersAllowed, isTrue);
      final pending = Completer<JsonMap>();
      signal.replies['KICK'] = () => pending.future;
      final kick = room.kick('p_guest');
      expect(room.otherParticipants, hasLength(1));
      pending.complete({
        'ok': true,
        'delta': {'revision': 17, 'removed': 'p_guest'},
      });
      await kick;
      expect(room.otherParticipants, isEmpty);
      expect(room.room?.collaborationRoom?.participants.single.userId, 9);
      final calls = signal.requests.skip(2);
      expect(calls.map((c) => c.$1), [
        'STOP_PUBLISH',
        'SET_LOCKED',
        'SET_STICKERS',
        'KICK',
      ]);
      expect(calls.map((c) => c.$2), [
        {
          'targetParticipantId': 'p_guest',
          'kind': 'AUDIO',
          'sinceRevision': 13,
        },
        {'locked': true, 'sinceRevision': 14},
        {
          'targetParticipantId': 'p_guest',
          'allowed': true,
          'sinceRevision': 15,
        },
        {'targetParticipantId': 'p_guest', 'sinceRevision': 16},
      ]);
      expect(calls.map((c) => c.$3), everyElement('r_demo'));
      expect(calls.last.$4, 'PARTICIPANT_KICKED');
      expect(calls.take(3).map((c) => c.$4), everyElement('ROOM_SNAPSHOT'));
    },
  );

  test(
    'Mất quyền host dọn danh sách và chặn lệnh, nhận lại quyền tải lại',
    () async {
      await join();
      signal.addGuest();
      await expectLater(room.kick('p_demo'), apiError('PARTICIPANT_NOT_FOUND'));
      signal.emit('ROOM_STATE', {
        'delta': {'revision': 14, 'host': 'p_guest'},
      });
      expect(room.admission, isNull);
      expect(room.room?.collaborationRoom?.hostId, 42);
      expect(room.selfParticipant?.isHost, isFalse);
      signal.emit('ADMISSION_CHANGED', _view(30));
      expect(room.admission, isNull);
      await expectLater(room.mute('p_guest'), apiError('HOST_REQUIRED'));
      await expectLater(room.setLocked(true), apiError('HOST_REQUIRED'));
      await expectLater(room.setApproval(true), apiError('HOST_REQUIRED'));
      expect(controls, isEmpty);
      expect(signal.requests, hasLength(2));
      signal.replies['GET_ADMISSION_VIEW'] = () =>
          throw const ApiException('TIMEOUT');
      signal.emit('ROOM_STATE', {
        'delta': {'revision': 15, 'host': 'p_demo'},
      });
      await settle();
      expect(room.admissionError?.code, 'TIMEOUT');
      expect(room.selfParticipant?.isHost, isTrue);
      signal.replies['GET_ADMISSION_VIEW'] = () => _view(23);
      await room.refreshAdmission();
      expect(room.admissionError, isNull);
      expect(room.admission?.version, 23);
    },
  );

  test(
    'Lệch danh tính gọi GET_ROOM, bỏ snapshot cũ và ACK phiên trước',
    () async {
      await join();
      signal.addGuest();
      final snapshot = Completer<JsonMap>();
      signal.replies['GET_ROOM'] = () => snapshot.future;
      signal.emit('PARTICIPANT_STATE', {
        'delta': {'revision': 14, 'userId': 99, 'member': _guest()},
      });
      expect(signal.requests.last.$1, 'GET_ROOM');
      expect(room.room?.collaborationRoom?.participants.last.userId, 42);
      signal.emit('ROOM_STATE', {
        'delta': {'revision': 14, 'locked': true},
      });
      snapshot.complete({'room': _body('join')['join']['room']});
      await settle();
      expect(room.room?.revision, 14);
      final pending = Completer<JsonMap>();
      signal.replies['SET_LOCKED'] = () => pending.future;
      final lock = room.setLocked(false);
      await room.leaveRoom();
      await join();
      pending.complete({
        'delta': {'revision': 13, 'locked': true},
      });
      await lock;
      expect(room.room?.revision, 12);
      expect(room.room?.locked, isFalse);
    },
  );
}
