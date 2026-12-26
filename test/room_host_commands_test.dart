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
import 'package:mnr_flutter/controller/mock_meeting_controller.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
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

  void emit(String type, JsonMap body, {String roomId = 'r_demo'}) =>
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
      await tap(t, 'Thêm');
      await tap(t, 'Thông tin phòng');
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

  testWidgets('Danh sách chờ dùng userId và chỉ đổi khi nhận bản mới', (
    t,
  ) async {
    await meeting(t);
    await tap(t, 'Thành viên');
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
      await tap(t, 'Thêm');
      await tap(t, 'Cài đặt');
      await tap(t, 'Tắt micro');
      await tap(t, 'Tắt tiếng tất cả');
      expect(
        signal.requests
            .singleWhere((r) => r.$1 == 'STOP_PUBLISH')
            .$2['targetParticipantId'],
        'p_guest',
      );
      expect(find.text('Không có micro đang bật'), findsOneWidget);
      await tap(t, 'Hủy');
      await tap(t, 'Thêm');
      await tap(t, 'Cài đặt');
      await tap(t, 'Mời ra khỏi phòng');
      expect(find.text('Chặn tham gia lại'), findsNothing);
      await tap(t, 'An');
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
