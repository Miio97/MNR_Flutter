import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/connection_state.dart';
import 'package:mnr_flutter/api/media_api.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/effect_controller.dart';
import 'package:mnr_flutter/controller/media_controller.dart';
import 'package:mnr_flutter/services/audio_service.dart';
import 'package:mnr_flutter/services/camera_service.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/services/webrtc_service.dart';

final class _FakeSignal implements SignalGateway {
  final ServerConnectionState _state = ServerConnectionState.connected;
  final _states = StreamController<ServerConnectionState>.broadcast();
  final _events = StreamController<SignalEvent>.broadcast();

  Future<Map<String, dynamic>> Function(
    String type,
    Map<String, dynamic> body,
    String? roomId,
    String? expected,
  )?
  onRequest;

  @override
  ServerConnectionState get state => _state;

  @override
  bool get connected => _state == ServerConnectionState.connected;

  @override
  Stream<ServerConnectionState> get states => _states.stream;

  @override
  Map<String, dynamic>? get capabilities => null;

  void emit(
    String type,
    Map<String, dynamic> body, {
    String? roomId,
    int? revision,
  }) {
    _events.add(SignalEvent.create(type, roomId, revision, body));
  }

  @override
  StreamSubscription<SignalEvent> onEvent(
    String type,
    void Function(SignalEvent) handler, {
    String? roomId,
  }) {
    return _events.stream
        .where((e) => e.type == type && (roomId == null || e.roomId == roomId))
        .listen(handler);
  }

  @override
  Future<Map<String, dynamic>> request(
    String type,
    Map<String, dynamic> body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) async {
    if (!connected) throw const ApiException('CONNECTION_CLOSED');
    if (onRequest != null) {
      return onRequest!(type, body, roomId, expected);
    }
    return const {'ok': true};
  }

  void dispose() {
    unawaited(_states.close());
    unawaited(_events.close());
  }
}

class _Camera extends CameraService {
  _Camera(super.onMessage);
  final calls = <String>[];
  bool denied = false;

  @override
  Future<void> open() async {
    ready = true;
    devices = const [
      MediaDeviceOption(
        deviceId: 'cam_front',
        label: 'Camera trước',
        isFrontFacing: true,
      ),
      MediaDeviceOption(
        deviceId: 'cam_back',
        label: 'Camera sau',
        isFrontFacing: false,
      ),
      MediaDeviceOption(
        deviceId: 'cam_wide',
        label: 'Camera góc rộng',
        isFrontFacing: false,
      ),
    ];
    onMessage({'event': 'ready'});
    onMessage({
      'event': 'devices',
      'devices': [for (final d in devices) d.toJson()],
    });
  }

  @override
  Future<void> start(bool front, {String? deviceId}) async {
    isFrontCamera = front;
    selectedDeviceId = deviceId ?? (front ? 'cam_front' : 'cam_back');
    calls.add(
      deviceId != null ? 'start:$deviceId' : (front ? 'front' : 'back'),
    );
    onMessage(
      denied
          ? {'event': 'error', 'code': 'DENIED'}
          : {'event': 'camera', 'front': front, 'deviceId': selectedDeviceId},
    );
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
  }
}

class _Media extends MediaApi {
  _Media(super.signal, super.roomId);
  final calls = <String>[];
  final bodies = <Map<String, dynamic>>[];
  Map<String, String> initialVideoSources = const {};
  int _subSeq = 0;

  @override
  Future<CameraMessage> send(
    String type, [
    CameraMessage body = const {},
  ]) async {
    calls.add(type);
    bodies.add(body);
    return switch (type) {
      'ICE_CONFIG' => {'iceServers': const []},
      'MEDIA_WATCH' => {
        'revision': 1,
        'sources': {'VIDEO': initialVideoSources},
      },
      'VIDEO_PUBLISH' => {
        'transport': 'pub_self_1',
        'sdp': 'v=0\r\ns=sfu-pub-ans\r\n',
      },
      'VIDEO_SUBSCRIBE' ||
      'AUDIO_SUBSCRIBE' ||
      'SCREEN_SUBSCRIBE' ||
      'SCREEN_AUDIO_SUBSCRIBE' => {
        'transport': 'sub_tx_${++_subSeq}',
        'sdp': 'v=0\r\ns=remote-sdp\r\n',
      },
      _ => const {'ok': true},
    };
  }
}

final class _FakeAudioGw implements AudioHardwareGateway {
  bool speaker = true;
  bool active = false;

  @override
  Future<List<MediaDeviceOption>> enumerateAudioInputs() async => const [
    MediaDeviceOption(deviceId: 'mic_1', label: 'Micro trên máy'),
  ];

  @override
  Future<MediaStream?> openAudioStream({String? deviceId}) async {
    active = true;
    return null;
  }

  @override
  Future<void> selectAudioInput(String deviceId) async {}

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    speaker = enabled;
  }

  @override
  Future<void> stopStream(MediaStream? stream) async {
    active = false;
  }
}

final class _FakeRemoteReceiver implements RemoteVideoReceiver {
  _FakeRemoteReceiver(this.onTrackReady);
  final VoidCallback onTrackReady;
  bool _hasTrack = false;
  bool disposed = false;

  @override
  RTCVideoRenderer? get renderer => null;

  @override
  bool get hasVideoTrack => _hasTrack && !disposed;

  @override
  Future<String> createSfuOffer() async => 'v=0\r\ns=sfu-recv-offer\r\n';

  @override
  Future<void> applySfuAnswer(String sdp) async {
    _hasTrack = true;
    onTrackReady();
  }

  @override
  Future<String> acceptDirectOfferAndCreateAnswer(String offerSdp) async {
    _hasTrack = true;
    onTrackReady();
    return 'v=0\r\ns=direct-recv-answer\r\n';
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    _hasTrack = false;
  }
}

final class _FakeRemoteVideoGateway implements RemoteVideoGateway {
  final List<_FakeRemoteReceiver> created = [];

  @override
  Future<RemoteVideoReceiver> createReceiver({
    required List<dynamic> iceServers,
    required VoidCallback onTrackReady,
  }) async {
    final r = _FakeRemoteReceiver(onTrackReady);
    created.add(r);
    return r;
  }
}

void main() {
  test('Android chọn theo hướng khi chỉ có một camera mỗi phía', () {
    const front = MediaDeviceOption(
      deviceId: '1',
      label: 'Camera trước',
      isFrontFacing: true,
    );
    const back = MediaDeviceOption(deviceId: '0', label: 'Camera sau');
    const otherBack = MediaDeviceOption(deviceId: '2', label: 'Camera sau 2');
    const pair = [back, front];
    expect(CameraService.useSourceId(front, pair, android: true), isFalse);
    expect(CameraService.useSourceId(back, pair, android: true), isFalse);
    expect(CameraService.useSourceId(front, pair, android: false), isTrue);
    expect(
      CameraService.useSourceId(otherBack, [...pair, otherBack], android: true),
      isTrue,
    );
    expect(
      CameraService.useSourceId(front, [...pair, otherBack], android: true),
      isFalse,
    );
    expect(
      CameraService.useSourceId(
        CameraService.defaultCameras.first,
        pair,
        android: false,
      ),
      isFalse,
    );
  });

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  late EffectController effects;
  late SessionService session;
  late _FakeSignal signal;
  late RoomSessionService roomSession;
  late _Camera camera;
  late _Media api;
  late _FakeAudioGw audioGw;
  late _FakeRemoteVideoGateway remoteGw;
  MediaController? media;

  final joinSample =
      jsonDecode(
            File('docs/api/examples/responses/ws-join.json').readAsStringSync(),
          )['body']['join']
          as CameraMessage;

  setUp(() {
    session = SessionService(AppConfig());
    signal = _FakeSignal();
    effects = EffectController(session);
    roomSession = RoomSessionService(session: session, signal: signal);
    audioGw = _FakeAudioGw();
    remoteGw = _FakeRemoteVideoGateway();
  });

  tearDown(() {
    media?.dispose();
    roomSession.dispose();
    effects.dispose();
    session.dispose();
    signal.dispose();
  });

  Future<MediaController> open(WidgetTester t, {bool withRoom = false}) async {
    final c = media = MediaController(
      effects,
      roomSession: withRoom ? roomSession : null,
      audio: AudioService(gateway: audioGw),
      createCamera: (onMessage) => camera = _Camera(onMessage),
      createMediaApi: (sig, roomId) => api = _Media(sig, roomId),
      remoteVideoGateway: remoteGw,
    );
    addTearDown(c.dispose);
    await t.pump(const Duration(milliseconds: 100));
    return c;
  }

  testWidgets(
    'Lỗi bộ lọc giữ camera mở và hết cảnh báo khi phục hồi hoặc tắt',
    (t) async {
      final c = await open(t);
      await c.start();
      camera.onMessage({'event': 'error', 'code': 'VISION', 'stage': 'attach'});
      expect(c.enabled, isTrue);
      expect(c.error, contains('bộ lọc'));
      camera.onMessage({'event': 'visionReady'});
      expect(c.error, isNull);
      camera.onMessage({'event': 'error', 'code': 'VISION', 'stage': 'frame'});
      expect(c.enabled, isTrue);
      expect(c.error, contains('xử lý hình ảnh'));
      await c.stop();
      expect(c.error, isNull);

      camera.onMessage({'event': 'error', 'code': 'RECEIVE'});
      camera.onMessage({'event': 'visionReady'});
      expect(c.error, contains('thành viên'));
    },
  );

  testWidgets(
    'Từ chối quyền không mở camera WebRTC, đổi camera/deviceId và dừng khi vào nền',
    (t) async {
      final c = await open(t);
      camera.denied = true;
      await c.start();
      expect(c.enabled, false);
      expect(c.error, contains('quyền'));

      camera.denied = false;
      await c.start();
      expect(c.enabled, true);

      await c.flip();
      expect(camera.calls.last, 'start:cam_back');

      await c.selectCameraDevice('cam_wide');
      expect(camera.calls.last, 'start:cam_wide');

      c.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(c.enabled, false);
      expect(camera.calls.last, 'stop');
    },
  );

  testWidgets(
    'Xem trước riêng tư trên WebRTC, phát sau khi kích hoạt phòng và xử lý sticker / PUBLISH_STOPPED theo kind',
    (t) async {
      final roomJson = Map<String, dynamic>.from(
        joinSample['room'] as CameraMessage,
      );
      signal.onRequest = (type, body, roomId, expected) async {
        if (type == 'JOIN_ROOM') {
          return {
            'join': {
              'selfParticipantId': joinSample['selfParticipantId'],
              'room': roomJson,
            },
          };
        }
        return {'room': roomJson};
      };

      final c = await open(t, withRoom: true);
      await c.start();
      await c.toggleMic();
      expect(c.micEnabled, true);
      expect(c.roomMediaActive, false);

      await roomSession.joinRoom(
        roomId: 'r_demo',
        joinCode: 'MMR-ABCDEFGHJKLMNPQR',
        mic: true,
        camera: true,
      );
      // Chưa chuyển vào MeetingScreen -> vẫn là xem trước riêng tư
      expect(c.roomMediaActive, false);

      await c.activateRoomMedia(inMeeting: true);
      expect(api.calls, ['ICE_CONFIG', 'MEDIA_WATCH']);
      expect(c.allowed, true);
      expect(c.roomMediaActive, true);
      expect(api.calls, isNot(contains('VIDEO_PUBLISH')));

      // Thu hồi quyền sticker qua delta thành viên trong RoomSessionService
      final memberCopy = Map<String, dynamic>.from(
        (roomJson['participants'] as List).first as CameraMessage,
      );
      memberCopy['role'] = 'MEMBER';
      memberCopy['stickersAllowed'] = false;
      final nextRev = (roomJson['revision'] as int) + 1;
      signal.emit('PARTICIPANT_STATE', {
        'delta': {'revision': nextRev, 'userId': 9, 'member': memberCopy},
      }, roomId: 'r_demo');
      await t.pump(const Duration(milliseconds: 100));
      expect(c.allowed, false);

      // Chủ phòng tắt riêng AUDIO -> chỉ tắt mic, giữ camera
      signal.emit('PUBLISH_STOPPED', {
        'participantId': 'p_demo',
        'kind': 'AUDIO',
      }, roomId: 'r_demo');
      await t.pump();
      expect(c.micEnabled, false);
      expect(c.cameraEnabled, true);

      // Chủ phòng tắt VIDEO -> dừng camera WebRTC
      signal.emit('PUBLISH_STOPPED', {
        'participantId': 'p_demo',
        'kind': 'VIDEO',
      }, roomId: 'r_demo');
      await t.pump();
      expect(c.cameraEnabled, false);

      // Đóng phòng từ máy chủ
      signal.emit('ROOM_CLOSED', const {}, roomId: 'r_demo');
      await t.pump();
      expect(roomSession.phase, RoomSessionPhase.closed);
    },
  );

  testWidgets(
    'flutter_webrtc nhận video nhiều thành viên: lọc theo viewport, đổi VIDEO_LAYER high/low và hỗ trợ PERSONAL direct',
    (t) async {
      final roomJson = Map<String, dynamic>.from(
        joinSample['room'] as CameraMessage,
      );
      signal.onRequest = (type, body, roomId, expected) async {
        if (type == 'JOIN_ROOM') {
          return {
            'join': {'selfParticipantId': 'p_demo', 'room': roomJson},
          };
        }
        return {'room': roomJson};
      };

      final c = await open(t, withRoom: true);
      await roomSession.joinRoom(
        roomId: 'r_demo',
        joinCode: 'MMR-ABCDEFGHJKLMNPQR',
      );
      await c.activateRoomMedia(inMeeting: true);

      // Chỉ hiển thị p_2 và p_3 trên trang hiện tại (p_4 ở trang khác không subscribe), p_2 là tiêu điểm (high)
      c.updateViewport(
        visibleParticipantIds: {'p_2', 'p_3'},
        highPriorityParticipantId: 'p_2',
      );
      signal.emit('MEDIA_SOURCES', {
        'revision': 2,
        'sources': {
          'AUDIO': {'p_4': 'mic_4'},
          'SCREEN': {'p_4': 'screen_4'},
          'SCREEN_AUDIO': {'p_4': 'sound_4'},
          'VIDEO': {
            'p_demo': 'pub_self',
            'p_2': 'pub_2',
            'p_3': 'pub_3',
            'p_4': 'pub_4',
          },
        },
      }, roomId: 'r_demo');
      await t.pump();

      expect(c.subscribedParticipants, {'p_2', 'p_3'});
      expect(c.hasRemoteVideo('p_2'), true);
      expect(c.hasRemoteVideo('p_3'), true);
      expect(c.hasRemoteVideo('p_4'), false);

      final subBodies = [
        for (int i = 0; i < api.calls.length; i++)
          if (api.calls[i] == 'VIDEO_SUBSCRIBE') api.bodies[i],
      ];
      expect(
        subBodies.firstWhere((b) => b['source'] == 'p_2')['layer'],
        'high',
      );
      expect(subBodies.firstWhere((b) => b['source'] == 'p_3')['layer'], 'low');

      // Đổi tiêu điểm sang p_3 và p_2 cuộn khuất khỏi trang -> gửi VIDEO_UNSUBSCRIBE cho p_2 và VIDEO_LAYER cho p_3
      c.updateViewport(
        visibleParticipantIds: {'p_3'},
        highPriorityParticipantId: 'p_3',
      );
      await t.pump();
      expect(c.subscribedParticipants, {'p_3'});
      expect(api.calls, contains('VIDEO_UNSUBSCRIBE'));
      expect(api.calls, contains('VIDEO_LAYER'));
      // A speaker outside the camera viewport and the presentation stay live.
      for (final kind in ['AUDIO', 'SCREEN', 'SCREEN_AUDIO']) {
        expect(api.calls.where((s) => s == '${kind}_SUBSCRIBE'), hasLength(1));
        expect(api.calls, isNot(contains('${kind}_UNSUBSCRIBE')));
      }
      signal.emit('MEDIA_SOURCES', {
        'revision': 1,
        'sources': <String, dynamic>{},
      }, roomId: 'r_demo');
      await t.pump();
      expect(c.hasRemoteVideo('p_3'), true);
      signal.emit('MEDIA_SOURCES', {
        'revision': 3,
        'sources': <String, dynamic>{},
      }, roomId: 'r_demo');
      await t.pump();
      for (final kind in ['AUDIO', 'SCREEN', 'SCREEN_AUDIO']) {
        expect(api.calls, contains('${kind}_UNSUBSCRIBE'));
      }
      expect(c.hasRemoteVideo('p_3'), false);

      // Kiểm tra phòng PERSONAL (1-1 direct): gửi sdp='direct' và phản hồi DIRECT_ANSWER
      await roomSession.leaveRoom();
      final personalRoom = {
        ...roomJson,
        'roomId': 'r_personal',
        'roomType': 'PERSONAL',
      };
      signal.onRequest = (type, body, roomId, expected) async {
        if (type == 'JOIN_ROOM') {
          return {
            'join': {'selfParticipantId': 'p_demo', 'room': personalRoom},
          };
        }
        return {'room': personalRoom};
      };
      await roomSession.joinRoom(
        roomId: 'r_personal',
        joinCode: 'MMR-ABCDEFGHJKLMNPQR',
      );
      await c.activateRoomMedia(inMeeting: true);
      c.updateViewport(
        visibleParticipantIds: {'p_peer'},
        highPriorityParticipantId: 'p_peer',
      );
      signal.emit('MEDIA_SOURCES', {
        'revision': 2,
        'sources': {
          'VIDEO': {'p_peer': 'pub_direct_peer'},
        },
      }, roomId: 'r_personal');
      await t.pump();

      expect(api.calls, contains('DIRECT_ANSWER'));
      expect(c.hasRemoteVideo('p_peer'), true);
      await t.pump(const Duration(milliseconds: 100));
    },
  );
}
