import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart'
    show MethodChannel, MethodCall, StandardMethodCodec;
import 'package:mnr_flutter/controller/assistant_controller.dart';
import 'package:mnr_flutter/controller/collaboration_controller.dart';
import 'package:mnr_flutter/controller/chat_controller.dart';
import 'package:mnr_flutter/controller/media_controller.dart';
import 'package:mnr_flutter/ui/sheets/assistant_sheet.dart';
import 'package:mnr_flutter/ui/overlays/assistant_overlay.dart';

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
import 'package:mnr_flutter/controller/live_recording_controller.dart';
import 'package:mnr_flutter/controller/mock_meeting_controller.dart';
import 'package:mnr_flutter/controller/recording_controller.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/recording_capture.dart';
import 'package:mnr_flutter/services/recording_service.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/components/meeting_widgets.dart';
import 'package:mnr_flutter/ui/screens/meeting_screen.dart';
import 'package:mnr_flutter/ui/sheets/meeting_sheet.dart';

JsonMap _body(String name) =>
    jsonDecode(
          File('docs/api/examples/responses/ws-$name.json').readAsStringSync(),
        )['body']
        as JsonMap;

JsonMap _snapshot(
  int revision, {
  List<String> requested = const [],
  List<String> allowed = const [],
  List<String> active = const [],
  List<String> paused = const [],
}) => {
  'revision': revision,
  'requested': requested,
  'allowed': allowed,
  'active': active,
  'paused': paused,
};

class _Signal implements SignalGateway {
  JsonMap message(int id, {int user = 10}) => {
    'id': id,
    'userId': user,
    'displayName': 'An',
    'content': 'Ngọc ơi, khi nào họp?',
    'sentAt': '2026-02-01T12:00:00Z',
  };
  void chat(int id, {int user = 10}) => events.add(
    SignalEvent.create('CHAT_MESSAGE', 'r_demo', null, message(id, user: user)),
  );
  void hand(bool up) => events.add(
    SignalEvent.create('HAND_CHANGED', 'r_demo', null, {
      'raised': [if (up) 'p_demo'],
    }),
  );
  final List<bool> handCalls = [];
  int handSyncs = 0;
  int handListeners = 0;
  final events = StreamController<SignalEvent>.broadcast(sync: true);
  final joined = _body('join');
  final calls = <String>[];
  final replies = <String, FutureOr<JsonMap> Function()>{
    'RECORDING_SYNC': () => _snapshot(1),
    'RECORDING_START': () => _snapshot(3, active: ['p_demo']),
    'RECORDING_PAUSE': () => _snapshot(4, paused: ['p_demo']),
    'RECORDING_RESUME': () => _snapshot(5, active: ['p_demo']),
    'RECORDING_STOP': () => _snapshot(6),
  };
  JsonMap? permission;

  @override
  ServerConnectionState get state => ServerConnectionState.connected;
  @override
  bool get connected => true;
  @override
  Stream<ServerConnectionState> get states => const Stream.empty();
  @override
  JsonMap? get capabilities => null;

  @override
  StreamSubscription<SignalEvent> onEvent(
    String type,
    void Function(SignalEvent) handler, {
    String? roomId,
  }) {
    if (type == 'HAND_CHANGED') handListeners++;
    return events.stream
        .where((event) => event.type == type && event.roomId == roomId)
        .listen(handler);
  }

  void push(JsonMap data, {String roomId = 'r_demo'}) {
    events.add(SignalEvent.create('RECORDING_CHANGED', roomId, null, data));
  }

  @override
  Future<JsonMap> request(
    String type,
    JsonMap body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) async {
    if (type == 'JOIN_ROOM' || type == 'RESUME_ROOM') return joined;
    if (type == 'GET_ADMISSION_VIEW') return _body('admission');
    if (type == 'CHAT_HISTORY') {
      return {
        'messages': [message(1)],
      };
    }
    if (type == 'HAND_SET') {
      expect(expected, 'INTERACTION_REPLY');
      handCalls.add(body['raised'] as bool);
      hand(handCalls.last);
      return {};
    }
    if (type == 'INTERACTION_SYNC') {
      handSyncs++;
      return {
        'hands': [],
        'game': {
          'revision': 0,
          'session': 0,
          'players': [],
          'seconds': 0,
          'startsAt': 0,
          'winner': -1,
          'serverTime': 1,
        },
      };
    }
    calls.add(type);
    expect(roomId, 'r_demo');
    expect(expected, 'RECORDING_REPLY');
    if (type == 'RECORDING_PERMISSION' || type == 'RECORDING_CATCHUP') {
      permission = body;
    } else {
      expect(body, isEmpty);
    }
    final result = await replies[type]!();
    // Máy chủ cũng đẩy thay đổi tới người ra lệnh trước ACK.
    if (type != 'RECORDING_SYNC') push(result);
    return result;
  }
}

class _Capture implements RecordingCapture {
  final errors = StreamController<String>.broadcast(sync: true);
  final calls = <String>[];
  String? path;
  final opening = Completer<void>();
  Completer<void>? starting;
  bool failStart = false;
  bool failStop = false;

  @override
  bool supported = true;
  @override
  Stream<String> get failures => errors.stream;

  @override
  Future<void> start(String filePath) async {
    path = filePath;
    calls.add('start');
    if (!opening.isCompleted) opening.complete();
    if (failStart) throw StateError('start');
    await starting?.future;
    await File('test/fixtures/sample_recording.mp4').copy(filePath);
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    if (failStop) throw StateError('stop');
  }

  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> resume() async => calls.add('resume');
}

class _Probe implements RecordingMediaProbe {
  @override
  Future<RecordingProbeData> probe({
    required String videoPath,
    String? thumbnailOutputPath,
  }) async => const RecordingProbeData(
    duration: Duration(seconds: 2),
    width: 640,
    height: 360,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Signal signal;
  late _Capture capture;
  late RecordingController library;
  late RoomSessionService room;
  late LiveRecordingController recorder;

  Future<void> setup({bool host = true}) async {
    FlutterSecureStorage.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('mmr_live_');
    final config = AppConfig(baseUrl: 'https://example.invalid');
    final session = SessionService(
      config,
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    await session.start(
      AuthResponse.fromJson({
        'success': true,
        'code': 'OK',
        'user': {'id': 9, 'username': 'demo', 'displayName': 'Ngọc'},
        'token': 't' * 43,
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 2))
            .toIso8601String(),
      }),
      remember: false,
    );
    final service = RecordingService(
      config,
      baseDirectoryProvider: () async => directory,
      mediaProbe: _Probe(),
    );
    library = RecordingController(session: session, service: service);
    capture = _Capture();
    signal = _Signal();
    final join = signal.joined['join'] as JsonMap;
    final roster = join['room']['participants'] as List;
    roster.add({
      ...roster.first as JsonMap,
      'participantId': 'p_guest',
      'role': 'MEMBER',
      'displayName': 'An',
    });
    if (!host) join['selfParticipantId'] = 'p_guest';
    room = RoomSessionService(session: session, signal: signal);
    await room.joinRoom(roomId: 'r_demo', joinCode: 'MMR-ABCDEFGHJKLMNPQR');
    recorder = LiveRecordingController(
      room,
      capture: capture,
      library: library,
    );
    addTearDown(() async {
      await recorder.finish();
      recorder.dispose();
      room.dispose();
      await library.refresh();
      library.dispose();
      session.dispose();
      service.dispose();
      await signal.events.close();
      await capture.errors.close();
      await directory.delete(recursive: true);
    });
    await Future<void>.delayed(Duration.zero);
    expect(recorder.ready, isTrue);
  }

  Future<void> showPanel(WidgetTester t, {required bool host}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 720);
    addTearDown(t.view.reset);
    await t.runAsync(() => setup(host: host));
    final meeting = MockMeetingController(
      RoomDemo.team,
      roomSession: room,
      liveRecording: recorder,
    );
    addTearDown(meeting.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: meetingTheme(),
        home: Scaffold(
          body: MeetingSheet(session: meeting, initial: Panel.tools),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Ghi hình'));
    await t.tap(find.text('Ghi hình'));
    await t.pumpAndSettle();
    expect(find.textContaining('ghi hình mẫu'), findsNothing);
  }

  JsonMap epoch(int revision, int epoch) => {
    ..._snapshot(revision),
    'catchUp': epoch.isOdd,
    'catchUpEpoch': epoch,
  };
  final native = <MethodCall>[];
  testWidgets('Phòng có một luồng giơ tay và mở trợ lý từ menu công cụ', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 740);
    addTearDown(t.view.reset);
    await t.runAsync(() => setup());
    final media = MediaController.offline();
    addTearDown(media.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: meetingTheme(),
        home: MeetingScreen(
          demo: RoomDemo.team,
          roomSession: room,
          media: media,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(signal.handListeners, 1);
    await t.tap(find.text('Thêm'));
    await t.pumpAndSettle();
    expect(find.text('Giơ tay'), findsOneWidget);
    expect(find.text('Bảng trắng'), findsOneWidget);
    expect(find.text('Nghe bù'), findsOneWidget);
    final open = find.text('Trợ lý cuộc họp');
    await t.ensureVisible(open);
    await t.pumpAndSettle();
    await t.tap(open);
    await t.pumpAndSettle();
    final assistant = t
        .widget<AssistantSheet>(find.byType(AssistantSheet))
        .assistant;
    signal.hand(true);
    await t.pump();
    expect(assistant.raised, isTrue);
    expect(signal.handListeners, 1);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
    expect(assistant.ended, isTrue);
  });

  Future<AssistantController> assistant({bool host = true}) async {
    await setup(host: host);
    native.clear();
    const ch = MethodChannel('mmr/assistant');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ch, (call) async {
      native.add(call);
      return null;
    });
    final media = MediaController.offline();
    final chat = ChatController(roomSession: room);
    final interactions = CollaborationController(room);
    final a = AssistantController(
      room,
      media,
      chat,
      recorder,
      interactions: interactions,
      audioEnabled: true,
    );
    addTearDown(() {
      a.dispose();
      interactions.dispose();
      chat.dispose();
      media.dispose();
      messenger.setMockMethodCallHandler(ch, null);
    });
    await Future<void>.delayed(Duration.zero);
    a.settings.sound = false;
    signal.push(epoch(2, 0));
    return a;
  }

  test(
    '20 lượt vào và rời phòng gỡ callback, timer và âm thanh của phiên cũ',
    () async {
      await setup();
      const ch = MethodChannel('mmr/assistant');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final stopped = <int>{};
      messenger.setMockMethodCallHandler(ch, (call) async {
        if (call.method == 'dispose') stopped.add(call.arguments['id'] as int);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
      for (var i = 0; i < 20; i++) {
        if (i > 0) {
          await room.joinRoom(
            roomId: 'r_demo',
            joinCode: 'MMR-ABCDEFGHJKLMNPQR',
          );
        }
        final chat = ChatController(roomSession: room);
        final media = MediaController.offline();
        final interactions = CollaborationController(room);
        final a = AssistantController(
          room,
          media,
          chat,
          recorder,
          interactions: interactions,
          audioEnabled: true,
        );
        await Future<void>.delayed(Duration.zero);
        signal.push(epoch(3, 1));
        a.store(true);
        a.hide(5);
        a.notice('test');
        a.audio.length = 40000;
        room.clear();
        expect(a.audio.length, 0);
        expect(chat.onLiveMessage, isNull);
        expect(media.camera.onVision, isNull);
        expect(a.ended, isTrue);
        a.dispose();
        interactions.dispose();
        chat.dispose();
        media.dispose();
        await Future<void>.delayed(Duration.zero);
        expect(stopped.length, i + 1);
        expect(signal.events.hasListener, isFalse);
      }
    },
  );

  test('Nút và cử chỉ đồng bộ một lần, không tự hạ tay giơ thủ công', () async {
    final a = await assistant();
    a.media.enabled = true;
    a.settings.gesture = true;
    await a.save();
    expect(signal.handSyncs, 1);
    await a.interactions.toggle();
    expect(a.raised, isTrue);
    for (var t = 0; t <= 6000; t += 200) {
      a.media.camera.onVision!(t, true, 0);
    }
    expect(signal.handCalls, [true]);
    await a.interactions.toggle();
    expect(a.raised, isFalse);
    for (var t = 6200; t <= 9000; t += 200) {
      a.media.camera.onVision!(t, true, t < 7200 ? 0 : .9);
    }
    await Future<void>.delayed(Duration.zero);
    expect(a.interactions.raised('p_demo'), isTrue);
    expect(signal.handCalls, [true, false, true]);
    for (var t = 9200; t <= 14000; t += 200) {
      a.media.camera.onVision!(t, true, 0);
    }
    expect(a.raised, isTrue);
    a.media.camera.onVision!(14200, true, 0);
    await Future<void>.delayed(Duration.zero);
    expect(a.interactions.raised('p_demo'), isFalse);
    expect(signal.handCalls, [true, false, true, false]);
    expect(signal.handSyncs, 1);
  });

  test(
    'Trợ lý bỏ qua lịch sử, tin của mình, push trùng và thao tác tay cũ',
    () async {
      final a = await assistant();
      expect(a.inbox.items, isEmpty);
      signal.chat(1);
      signal.chat(2, user: 9);
      expect(a.inbox.items, isEmpty);
      signal.chat(3);
      signal.chat(3);
      expect(a.inbox.items.single.id, 3);
      expect(a.alert, contains('gọi tên'));
      a.dismiss();
      a.resolve(3);
      signal.chat(3);
      signal.chat(4);
      expect(a.inbox.items.single.id, 4);
      expect(a.alert, isNull);
      a.hide(5);
      signal.chat(5);
      expect(a.hidden, isTrue);
      expect(a.inbox.items.length, 2);
      await a.hand(true);
      expect(a.raised, isTrue);
      signal.hand(false);
      expect(a.raised, isFalse);
      expect(signal.handCalls, [true]);
      room.clear();
      expect(a.ended, isTrue);
      expect(a.inbox.items, isEmpty);
      expect(a.media.camera.onVision, isNull);
      expect(a.chat.onLiveMessage, isNull);
      signal.chat(6);
      signal.hand(true);
      expect(a.raised, isFalse);
      expect(a.inbox.items, isEmpty);
    },
  );
  test(
    'Đồng ý riêng, resume cùng epoch, đổi epoch và thu hồi, không phát lại',
    () async {
      final a = await assistant();
      expect(a.allowed, isFalse);
      signal.replies['RECORDING_CATCHUP'] = () => epoch(3, 1);
      await a.policy(true);
      expect(signal.permission, {'allowed': true});
      expect(a.allowed, isTrue);
      expect(a.record, isFalse);
      a.store(true);
      a.audio.length = 42000;
      expect(native.last.arguments['record'], true);
      signal.replies['RECORDING_SYNC'] = () => epoch(4, 1);
      final resume = room.resumeRoom();
      expect(a.allowed, isFalse);
      expect(a.audio.online, isFalse);
      await resume;
      await Future<void>.delayed(Duration.zero);
      expect(a.allowed && a.record, isTrue);
      expect(a.audio.length, 42000);
      signal.replies['RECORDING_SYNC'] = () => epoch(6, 3);
      await room.resumeRoom();
      await Future<void>.delayed(Duration.zero);
      expect(a.allowed, isTrue);
      expect(a.record, isFalse);
      expect(a.audio.length, 0);
      a.store(true);
      a.audio.length = 9000;
      signal.push(epoch(5, 2));
      expect(a.audio.length, 9000);
      signal.push(epoch(7, 4));
      expect(a.allowed, isFalse);
      expect(a.audio.length, 0);
      expect(native.any((m) => m.method == 'clear'), isTrue);
      signal.push({...epoch(8, 5), 'catchUp': false});
      expect(a.verified, isFalse);
      room.clear();
      expect(native.last.method, 'dispose');
    },
  );
  test(
    'Nhận diện và nghe bù trong khi ghi hình, bật camera và chia sẻ',
    () async {
      final a = await assistant();
      signal.push(epoch(3, 1));
      a.store(true);
      signal.replies['RECORDING_START'] = () => {
        ...epoch(4, 1),
        'active': ['p_demo'],
      };
      expect(await recorder.start(), isTrue);
      a.media.enabled = true;
      a.settings
        ..privacy = true
        ..gesture = true
        ..speech = true;
      await a.save();
      Future<void> speech(
        String text, {
        bool own = false,
        int? generation,
      }) async {
        final body =
            native.lastWhere((c) => c.method == 'configure').arguments as Map;
        final msg = MethodCall('speech', {
          'id': body['id'],
          'generation': generation ?? body['generation'],
          'own': own,
          'text': text,
        });
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              'mmr/assistant',
              const StandardMethodCodec().encodeMethodCall(msg),
              (_) {},
            );
      }

      a.dismiss();
      await speech('Ngọc ơi', generation: -1);
      await speech('Ngọc ơi', own: true);
      expect(a.alert, isNull);
      await speech('Ngọc ơi');
      expect(a.alert, contains('gọi tên'));
      a.media.sharingPublished = true;
      await speech('Em chưa thấy màn hình');
      expect(a.offerShare, isFalse);
      a.media.sharingPublished = false;
      await speech('Em chưa thấy màn hình');
      expect(a.offerShare, isTrue);
      a.dismiss();
      await speech('Em chưa thấy màn hình');
      expect(a.offerShare, isFalse);
      for (int t = 0; t <= 1000; t += 200) {
        a.media.camera.onVision!(t, true, .7);
      }
      await Future<void>.delayed(Duration.zero);
      expect(signal.handCalls, [true]);
      signal.hand(false);
      for (int t = 1200; t <= 11200; t += 200) {
        a.media.camera.onVision!(t, false, .7);
      }
      expect(signal.handCalls, [true]);
      expect(a.media.cameraEnabled, isFalse);
      expect(recorder.recording && a.record, isTrue);
      signal.push({
        ...epoch(5, 2),
        'active': ['p_demo'],
      });
      expect(a.record, isFalse);
      expect(recorder.recording, isTrue);
      expect(capture.calls, ['start']);
      await recorder.finish();
    },
  );
  test(
    'Thành viên không đổi chính sách. Kết thúc tài khoản xóa dữ liệu',
    () async {
      final a = await assistant(host: false);
      await a.policy(true);
      expect(signal.permission, isNull);
      signal.push(epoch(3, 1));
      a.store(true);
      a.audio.length = 9000;
      signal.chat(7);
      try {
        await room.session.logout();
      } on ApiException {
        /* mock server */
      }
      expect(a.ended, isTrue);
      expect(a.audio.length, 0);
      expect(a.inbox.items, isEmpty);
      expect(native.last.method, 'dispose');
    },
  );
  testWidgets('Bảng trợ lý và đếm ngược trên màn hình nhỏ, ngang và tối', (
    t,
  ) async {
    final a = (await t.runAsync(() => assistant()))!;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 600);
    addTearDown(t.view.reset);
    Widget app(Widget child) => MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: child),
    );
    await t.pumpWidget(app(AssistantSheet(a)));
    expect(find.text('Trợ lý cuộc họp'), findsOneWidget);
    expect(find.text('Nhận diện giọng nói'), findsOneWidget);
    await t.tap(find.text('Nhận diện giọng nói'));
    await t.pumpAndSettle();
    expect(a.settings.speech, isTrue);
    signal.chat(5);
    await t.pumpWidget(
      app(AssistantOverlay(a, questions: () {}, replay: () {}, share: () {})),
    );
    expect(find.text('1 câu hỏi'), findsOneWidget);
    expect(find.textContaining('gọi tên bạn'), findsOneWidget);
    a.vision.remaining = 5;
    a.notice('test');
    await t.pump();
    await t.tap(find.text('Giữ camera'));
    await t.pump();
    expect(a.vision.remaining, isNull);
    t.view.physicalSize = const Size(600, 320);
    await t.pumpWidget(app(AssistantSheet(a, questions: true)));
    await t.pumpAndSettle();
    expect(find.text('Câu hỏi trong chat'), findsOneWidget);
    await t.ensureVisible(find.text('Đã trả lời'));
    await t.tap(find.text('Đã trả lời'));
    await t.pumpAndSettle();
    expect(a.inbox.items, isEmpty);
    expect(a.chat.entries.last.serverId, 5);
    a.dismiss();
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Giao diện nghe bù chỉ thu khi thành viên bật và xóa khi mất quyền',
    (t) async {
      final a = (await t.runAsync(() => assistant(host: false)))!;
      await t.pumpWidget(
        MaterialApp(home: Scaffold(body: AssistantSheet(a, replay: true))),
      );
      expect(find.text('Chủ phòng chưa cho phép nghe bù.'), findsOneWidget);
      signal.push(epoch(3, 1));
      await t.pumpAndSettle();
      await t.tap(find.text('Lưu tạm trên máy này'));
      await t.pumpAndSettle();
      expect(a.record, isTrue);
      a.audio.length = 65000;
      a.notice('Test');
      await t.pump();
      expect(find.textContaining('01:05'), findsOneWidget);
      await t.tap(find.byTooltip('Phát'));
      await t.pump();
      expect(native.last.method, 'play');
      signal.push(epoch(4, 2));
      await t.pumpAndSettle();
      expect(find.byTooltip('Phát'), findsNothing);
      expect(a.audio.length, 0);
      a.dismiss();
      await t.pumpWidget(const SizedBox());
    },
  );

  test('Phòng xem trước không có nút ghi hình giả kể cả với chủ phòng', () {
    final preview = MockMeetingController(RoomDemo.team, host: true);
    addTearDown(preview.dispose);
    expect(preview.can(Panel.record), isFalse);
  });

  testWidgets('Thành viên xin quyền từ công cụ, chỉ ghi khi tự nhấn bắt đầu', (
    t,
  ) async {
    await showPanel(t, host: false);
    signal.replies['RECORDING_REQUEST'] = () =>
        _snapshot(2, requested: ['p_guest']);
    await t.tap(find.text('Xin quyền ghi hình'));
    await t.pumpAndSettle();
    expect(find.text('Đang chờ chủ phòng duyệt'), findsOneWidget);
    signal.push(_snapshot(3, allowed: ['p_guest']));
    await t.pumpAndSettle();
    expect(find.text('Bắt đầu ghi hình'), findsOneWidget);
    expect(capture.calls, isEmpty);
  });

  testWidgets('Cấp rồi thu hồi quyền ghi hình từ menu ⋮ đúng thành viên', (
    t,
  ) async {
    await t.runAsync(() => setup());
    final meeting = MockMeetingController(
      RoomDemo.team,
      roomSession: room,
      liveRecording: recorder,
    );
    addTearDown(meeting.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: meetingTheme(),
        home: Scaffold(
          body: MeetingSheet(session: meeting, initial: Panel.members),
        ),
      ),
    );
    await t.pumpAndSettle();
    for (final allow in [true, false]) {
      signal.replies['RECORDING_PERMISSION'] = () =>
          _snapshot(allow ? 2 : 3, allowed: allow ? ['p_guest'] : []);
      final menu = find.byKey(const ValueKey('manage-p_guest'));
      await t.ensureVisible(menu);
      await t.tap(menu);
      await t.pumpAndSettle();
      await t.tap(
        find.text(allow ? 'Cho phép ghi hình' : 'Thu hồi quyền ghi hình'),
      );
      await t.pumpAndSettle();
      expect(signal.permission, {
        'targetParticipantId': 'p_guest',
        'allowed': allow,
      });
      expect(recorder.state!.allowed.contains('p_guest'), allow);
      expect(capture.calls, isEmpty);
    }
  });

  testWidgets('Chủ phòng duyệt yêu cầu trực tiếp từ bảng ghi hình', (t) async {
    await showPanel(t, host: true);
    signal.push(_snapshot(2, requested: ['p_guest']));
    await t.pumpAndSettle();
    signal.replies['RECORDING_PERMISSION'] = () =>
        _snapshot(3, allowed: ['p_guest']);
    await t.ensureVisible(find.text('Cho phép'));
    await t.tap(find.text('Cho phép'));
    await t.pumpAndSettle();
    expect(signal.permission, {
      'targetParticipantId': 'p_guest',
      'allowed': true,
    });
    expect(find.text('Đang xin quyền ghi hình'), findsNothing);
    expect(find.text('Bắt đầu ghi hình'), findsOneWidget);
  });

  test(
    'Host cấp quyền, ghi, tạm dừng và lưu MP4 sau đúng một lần dừng',
    () async {
      await setup();
      signal.replies['RECORDING_PERMISSION'] = () =>
          _snapshot(2, allowed: ['p_guest']);
      expect(await recorder.setPermission('p_demo', true), isFalse);
      expect(await recorder.setPermission('p_guest', true), isTrue);
      expect(signal.permission, {
        'targetParticipantId': 'p_guest',
        'allowed': true,
      });
      final started = recorder.start();
      expect(await recorder.start(), isFalse);
      expect(await started, isTrue);
      expect(recorder.recording, isTrue);
      await library.refresh();
      expect(library.managedCount, 0);
      expect(await recorder.pause(), isTrue);
      expect(recorder.paused, isTrue);
      expect(await recorder.pause(), isFalse);
      expect(await recorder.resume(), isTrue);
      expect(recorder.paused, isFalse);
      final stopping = recorder.stop();
      expect(await recorder.stop(), isTrue);
      expect(await stopping, isTrue);
      expect(capture.calls, ['start', 'pause', 'resume', 'stop']);
      expect(signal.calls, [
        'RECORDING_SYNC',
        'RECORDING_PERMISSION',
        'RECORDING_START',
        'RECORDING_PAUSE',
        'RECORDING_RESUME',
        'RECORDING_STOP',
      ]);
      await library.refresh();
      final video = library.allRecordings.single;
      expect(video.ownerId, 9);
      expect(video.meetingId, room.room!.roomId);
      expect(video.meetingName, room.room!.name);
      expect(video.isPlayable, isTrue);
      expect(File(video.filePath).existsSync(), isTrue);
      expect(File(capture.path!).existsSync(), isFalse);
    },
  );

  test('Thành viên xin quyền, không tự ghi khi được cấp và dừng ngay khi bị thu hồi', () async {
    await setup(host: false);
    expect(await recorder.start(), isFalse);
    expect(await recorder.setPermission('p_demo', true), isFalse);
    signal.replies['RECORDING_REQUEST'] = () =>
        _snapshot(2, requested: ['p_guest']);
    expect(await recorder.requestPermission(), isTrue);
    expect(recorder.requested, isTrue);
    expect(await recorder.requestPermission(), isFalse);
    signal.push(_snapshot(3, allowed: ['p_guest']));
    expect(recorder.canRecord, isTrue);
    expect(capture.calls, isEmpty);
    signal.replies['RECORDING_START'] = () =>
        _snapshot(4, allowed: ['p_guest'], active: ['p_guest']);
    expect(await recorder.start(), isTrue);
    signal.push(_snapshot(3));
    signal.push(_snapshot(5), roomId: 'r_other');
    expect(recorder.recording, isTrue);
    signal.push(_snapshot(5));
    expect(recorder.recording, isFalse);
    await recorder.finish();
    expect(recorder.canRecord, isFalse);
    expect(capture.calls, ['start', 'stop']);
    expect(signal.calls, [
      'RECORDING_SYNC',
      'RECORDING_REQUEST',
      'RECORDING_START',
    ]);
    expect(await library.service.loadRecordings(9), hasLength(1));
  });

  test('Server từ chối START thì không gọi bộ ghi, lỗi native thì gửi STOP và bỏ tệp dở', () async {
    await setup();
    signal.replies['RECORDING_START'] = () =>
        throw const ApiException('RECORDING_FORBIDDEN');
    expect(await recorder.start(), isFalse);
    expect(capture.calls, isEmpty);
    expect(signal.calls, ['RECORDING_SYNC', 'RECORDING_START']);
    capture.failStart = true;
    signal.replies['RECORDING_START'] = () => _snapshot(3, active: ['p_demo']);
    expect(await recorder.start(), isFalse);
    expect(signal.calls.last, 'RECORDING_STOP');
    expect(capture.calls, ['start', 'stop']);
    expect(File(capture.path!).existsSync(), isFalse);
    expect(await library.service.loadRecordings(9), isEmpty);
  });

  test('Lỗi khi đóng bộ mã hóa không xuất video dở vào thư viện', () async {
    await setup();
    expect(await recorder.start(), isTrue);
    capture.failStop = true;
    capture.errors.add('Lỗi ghi tệp');
    await recorder.finish();
    expect(recorder.error, isNotNull);
    expect(signal.calls.last, 'RECORDING_STOP');
    expect(File(capture.path!).existsSync(), isFalse);
    expect(await library.service.loadRecordings(9), isEmpty);
  });

  test(
    'Khôi phục phòng không tự tiếp tục ghi, xóa cờ paused do mất kết nối',
    () async {
      await setup();
      expect(await recorder.start(), isTrue);
      signal.replies['RECORDING_SYNC'] = () => _snapshot(5, paused: ['p_demo']);
      await room.resumeRoom();
      await recorder.finish();
      await Future<void>.delayed(Duration.zero);
      expect(capture.calls, ['start', 'stop']);
      expect(recorder.recording, isFalse);
      expect(signal.calls, [
        'RECORDING_SYNC',
        'RECORDING_START',
        'RECORDING_SYNC',
        'RECORDING_STOP',
      ]);
      expect(recorder.state!.paused, isEmpty);
    },
  );

  test(
    'Rời phòng lúc chờ xác nhận không khởi động capture từ phản hồi cũ',
    () async {
      await setup();
      final pending = Completer<JsonMap>();
      final sent = Completer<void>();
      signal.replies['RECORDING_START'] = () {
        sent.complete();
        return pending.future;
      };
      final started = recorder.start();
      await sent.future;
      room.clear();
      pending.complete(_snapshot(10, active: ['p_demo']));
      expect(await started, isFalse);
      await recorder.finish();
      expect(recorder.state, isNull);
      expect(capture.calls, isEmpty);
      expect(await library.service.loadRecordings(9), isEmpty);
    },
  );

  test(
    'Chuyển nền trong khi Android đang mở bộ mã hóa vẫn thu dọn đúng một lần',
    () async {
      await setup();
      capture.starting = Completer<void>();
      final started = recorder.start();
      await capture.opening.future;
      recorder.didChangeAppLifecycleState(AppLifecycleState.paused);
      capture.starting!.complete();
      await recorder.finish();
      expect(await started, isFalse);
      expect(capture.calls, ['start', 'stop']);
      expect(signal.calls.last, 'RECORDING_STOP');
      expect(File(capture.path!).existsSync(), isFalse);
    },
  );
}
