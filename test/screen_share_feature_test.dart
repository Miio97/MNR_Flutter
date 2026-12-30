import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/api/connection_state.dart';
import 'package:mnr_flutter/api/media_api.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/media_controller.dart';
import 'package:mnr_flutter/controller/mock_meeting_controller.dart';
import 'package:mnr_flutter/services/audio_service.dart';
import 'package:mnr_flutter/services/camera_service.dart';
import 'package:mnr_flutter/services/media_publisher.dart';
import 'package:mnr_flutter/services/permission_service.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/screen_playback.dart';
import 'package:mnr_flutter/services/screen_share_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/components/meeting_widgets.dart';
import 'package:mnr_flutter/ui/components/video_grid.dart';
import 'package:mnr_flutter/ui/components/recording_stage.dart';
import 'package:mnr_flutter/ui/components/video_tile.dart';
import 'package:mnr_flutter/ui/dialogs/screen_share_permission_dialog.dart';
import 'package:mnr_flutter/ui/screens/meeting_screen.dart';

class _FakeTrack extends Fake implements MediaStreamTrack {
  _FakeTrack(this.kind);
  @override
  String get id => 'track-$kind';
  @override
  final String kind;
  bool stopped = false;
  @override
  bool get enabled => !stopped;
  @override
  Function()? onEnded;

  @override
  Future<void> stop() async {
    stopped = true;
  }
}

class _FakeStream extends Fake implements MediaStream {
  _FakeStream({bool withAudio = true})
    : _videoTracks = [_FakeTrack('video')],
      _audioTracks = withAudio ? [_FakeTrack('audio')] : [];

  final List<_FakeTrack> _videoTracks;
  final List<_FakeTrack> _audioTracks;

  @override
  List<MediaStreamTrack> getVideoTracks() => _videoTracks;

  @override
  List<MediaStreamTrack> getAudioTracks() => _audioTracks;

  @override
  List<MediaStreamTrack> getTracks() => [..._videoTracks, ..._audioTracks];

  @override
  Future<void> removeTrack(
    MediaStreamTrack track, {
    bool removeFromNative = true,
  }) async {
    _audioTracks.remove(track);
    _videoTracks.remove(track);
  }

  @override
  Future<void> dispose() async {}
}

class _FakeTransceiver extends Fake implements RTCRtpTransceiver {}

class _FakePeer extends Fake implements RTCPeerConnection {
  bool disposed = false;
  String? answer;
  MediaStreamTrack? addedTrack;

  @override
  Function(RTCIceGatheringState)? onIceGatheringState;
  @override
  Function(RTCPeerConnectionState)? onConnectionState;
  @override
  Function(RTCIceCandidatePair)? onSelectedCandidatePairChanged;

  @override
  RTCIceGatheringState get iceGatheringState =>
      RTCIceGatheringState.RTCIceGatheringStateGathering;

  @override
  Future<RTCRtpTransceiver> addTransceiver({
    MediaStreamTrack? track,
    RTCRtpMediaType? kind,
    RTCRtpTransceiverInit? init,
  }) async {
    addedTrack = track;
    return _FakeTransceiver();
  }

  @override
  Future<RTCSessionDescription> createOffer([
    Map<String, dynamic>? constraints,
  ]) async => RTCSessionDescription('offer-raw', 'offer');

  @override
  Future<void> setLocalDescription(RTCSessionDescription description) async {
    scheduleMicrotask(
      () => onIceGatheringState?.call(
        RTCIceGatheringState.RTCIceGatheringStateComplete,
      ),
    );
  }

  @override
  Future<RTCSessionDescription?> getLocalDescription() async =>
      RTCSessionDescription('v=0\r\ns=complete-offer\r\n', 'offer');

  @override
  Future<void> setRemoteDescription(RTCSessionDescription description) async {
    answer = description.sdp;
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _FakeMediaApi extends Fake implements MediaApi {
  final sent = <(String, Map<String, dynamic>)>[];

  @override
  Future<Map<String, dynamic>> send(
    String type, [
    Map<String, dynamic> body = const {},
  ]) async {
    sent.add((type, body));
    return switch (type) {
      'ICE_CONFIG' => {'iceServers': const [], 'ttlSeconds': 300},
      'MEDIA_WATCH' => {
        'revision': 1,
        'sources': {
          'VIDEO': const {},
          'AUDIO': const {},
          'SCREEN': const {},
          'SCREEN_AUDIO': const {},
        },
      },
      'SCREEN_PUBLISH' => {
        'transport': 'pub_screen_1',
        'sdp': 'v=0\r\ns=screen-answer\r\n',
      },
      'SCREEN_AUDIO_PUBLISH' => {
        'transport': 'pub_screen_audio_1',
        'sdp': 'v=0\r\ns=screen-audio-answer\r\n',
      },
      _ => {'ok': true},
    };
  }
}

final class _FakeSignal implements SignalGateway {
  _FakeSignal({this.otherSharing = false});

  final bool otherSharing;
  final _states = StreamController<ServerConnectionState>.broadcast();
  final _events = StreamController<SignalEvent>.broadcast();

  @override
  ServerConnectionState get state => ServerConnectionState.connected;

  @override
  bool get connected => true;

  @override
  Map<String, dynamic>? get capabilities => null;

  @override
  Stream<ServerConnectionState> get states => _states.stream;

  void emit(String type, Map<String, dynamic> body, {String? roomId}) {
    _events.add(SignalEvent.create(type, roomId, 2, body));
  }

  Map<String, dynamic> _roomJson() => {
    'roomId': 'r_share_1',
    'joinCode': 'MMR-SHARE01',
    'roomType': 'MEETING',
    'name': 'Phòng kiểm thử chia sẻ',
    'status': 'ACTIVE',
    'revision': 1,
    'capacity': 12,
    'locked': false,
    'hostParticipantId': 'p_self',
    'participants': [
      {
        'participantId': 'p_self',
        'displayName': 'Nguyễn Minh Anh',
        'role': 'HOST',
        'stickersAllowed': true,
        'mediaState': {
          'micRequested': false,
          'cameraRequested': false,
          'shareRequested': false,
          'audioPublishing': false,
          'videoPublishing': false,
          'sharePublishing': false,
        },
      },
      {
        'participantId': 'p_other',
        'displayName': 'Trần Đức Khang',
        'role': 'MEMBER',
        'stickersAllowed': true,
        'mediaState': {
          'micRequested': false,
          'cameraRequested': false,
          'shareRequested': otherSharing,
          'audioPublishing': false,
          'videoPublishing': false,
          'sharePublishing': otherSharing,
        },
      },
    ],
  };

  @override
  StreamSubscription<SignalEvent> onEvent(
    String type,
    void Function(SignalEvent) handler, {
    String? roomId,
  }) => _events.stream
      .where((e) => e.type == type && (roomId == null || e.roomId == roomId))
      .listen(handler);

  @override
  Future<Map<String, dynamic>> request(
    String type,
    Map<String, dynamic> body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) async {
    if (type == 'JOIN_ROOM') {
      return {
        'join': {'selfParticipantId': 'p_self', 'room': _roomJson()},
      };
    }
    if (type == 'SET_MEDIA_STATE') {
      return {'revision': 2, 'room': _roomJson()};
    }
    return const {'ok': true};
  }

  void dispose() {
    unawaited(_states.close());
    unawaited(_events.close());
  }
}

class _FakeCameraService extends CameraService {
  _FakeCameraService(super.onMessage);

  @override
  Future<void> open() async {}

  @override
  Future<void> configure(Map<String, dynamic> recipe) async {}

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}

final class _FakeAudioGateway implements AudioHardwareGateway {
  @override
  Future<List<MediaDeviceOption>> enumerateAudioInputs() async => const [];

  @override
  Future<MediaStream?> openAudioStream({String? deviceId}) async => null;

  @override
  Future<void> selectAudioInput(String deviceId) async {}

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {}

  @override
  Future<void> stopStream(MediaStream? stream) async {}
}

final class _FakePermissionGateway implements PermissionGateway {
  DevicePermissionResult micResult = DevicePermissionResult.granted;

  @override
  Future<DevicePermissionResult> ensureCamera() async =>
      DevicePermissionResult.granted;

  @override
  Future<DevicePermissionResult> ensureMicrophone() async => micResult;

  @override
  Future<DevicePermissionResult> ensureBluetoothConnect() async =>
      DevicePermissionResult.granted;

  @override
  Future<bool> openSettings() async => true;
}

class _FakeScreenService extends ScreenService {
  bool supported = true;
  bool provideAudio = true;
  bool cancelConsent = false;
  String? fallbackNotice;
  bool _fakeActive = false;
  bool _fakeAudioActive = false;
  bool _fakeAppOnly = false;
  int startCalls = 0;
  int stopCalls = 0;
  int stopAudioCalls = 0;

  @override
  bool get isSupportedPlatform => supported;

  @override
  bool get active => _fakeActive;

  @override
  bool get audioActive => _fakeActive && _fakeAudioActive;

  @override
  bool get appOnly => _fakeAppOnly;

  @override
  Future<ScreenShareCapture?> start({
    required bool fullScreenOnly,
    bool shareAudio = false,
    required void Function() onEnded,
  }) async {
    startCalls++;
    if (!supported || cancelConsent) return null;
    _fakeAppOnly = !fullScreenOnly;
    final hasAudio = shareAudio && provideAudio;
    final fakeStream = _FakeStream(withAudio: hasAudio);
    stream = fakeStream;
    _fakeActive = true;
    _fakeAudioActive = hasAudio;
    return ScreenShareCapture(
      stream: fakeStream,
      hasAudio: hasAudio,
      audioNotice: shareAudio && !hasAudio ? fallbackNotice : null,
    );
  }

  @override
  Future<void> stopAudioTrack() async {
    stopAudioCalls++;
    _fakeAudioActive = false;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _fakeActive = false;
    _fakeAudioActive = false;
    stream = null;
  }
}

Future<({SessionService session, _FakeSignal signal, RoomSessionService room})>
_createJoinedRoom({bool otherSharing = false}) async {
  final session = SessionService(AppConfig());
  final signal = _FakeSignal(otherSharing: otherSharing);
  final room = RoomSessionService(session: session, signal: signal);
  await room.joinRoom(
    roomId: 'r_share_1',
    joinCode: 'MMR-SHARE01',
    mic: false,
    camera: false,
  );
  return (session: session, signal: signal, room: room);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('MediaPublisher & MediaController SCREEN + SCREEN_AUDIO', () {
    testWidgets('Android phát tiếng từ phiên màn hình, không lấy track micro', (
      tester,
    ) async {
      const channel = MethodChannel('mmr/screen_playback');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'attach' => true,
          'offer' => 'playback-offer',
          _ => null,
        };
      });
      final api = _FakeMediaApi();
      final errors = <String>[];
      final publisher = MediaPublisher(api, errors.add);
      var ended = false;
      final playback = ScreenPlayback('track-video', () => ended = true);
      addTearDown(() async {
        publisher.close();
        await playback.detach();
        messenger.setMockMethodCallHandler(channel, null);
      });
      expect(await playback.attach(true), isTrue);
      expect(
        await publisher.publish(
          'SCREEN_AUDIO',
          _FakeStream(withAudio: false),
          [],
          direct: false,
          relay: true,
          screenPublication: 'pub_screen_1',
        ),
        isTrue,
      );
      expect(api.sent.single.$2, {
        'publication': 'pub_screen_1',
        'sdp': 'playback-offer',
      });
      expect(calls[1].arguments['relay'], isTrue);
      expect(calls.last.method, 'answer');
      expect(calls.last.arguments['sdp'], contains('screen-audio-answer'));
      final peer = calls.last.arguments['peer'] as int;
      Future<void> emit(String method, int id) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall(method, {'videoId': 'track-video', 'peer': id}),
          ),
          (_) {},
        );
        await tester.pump();
      }

      await emit('failed', peer - 1);
      expect(errors, isEmpty);
      await emit('failed', peer);
      expect(errors, ['SCREEN_AUDIO']);
      expect(calls.last.method, 'closePeer');
      expect(ended, isFalse);
      await emit('ended', peer);
      expect(ended, isTrue);
    });
    test(
      'MediaPublisher gửi SCREEN_AUDIO_PUBLISH kèm publication của SCREEN',
      () async {
        final api = _FakeMediaApi();
        final peers = <_FakePeer>[];
        final pub = MediaPublisher(
          api,
          (kind) => fail('Không mong đợi lỗi $kind'),
          createPeer: (_) async {
            final p = _FakePeer();
            peers.add(p);
            return p;
          },
        );
        addTearDown(pub.close);

        final stream = _FakeStream(withAudio: true);
        expect(await pub.publish('SCREEN', stream, [], direct: false), isTrue);
        final screenPub = pub.publication('SCREEN');
        expect(screenPub, 'pub_screen_1');

        expect(
          await pub.publish(
            'SCREEN_AUDIO',
            stream,
            [],
            direct: false,
            screenPublication: screenPub,
          ),
          isTrue,
        );

        expect(api.sent.map((e) => e.$1).toList(), [
          'SCREEN_PUBLISH',
          'SCREEN_AUDIO_PUBLISH',
        ]);
        expect(api.sent[1].$2['publication'], 'pub_screen_1');
        expect(peers[1].addedTrack?.kind, 'audio');
      },
    );

    test('MediaController phát SCREEN trước SCREEN_AUDIO, tắt riêng âm thanh và dừng trọn bộ', () async {
      final env = await _createJoinedRoom();
      final api = _FakeMediaApi();
      final fakeScreen = _FakeScreenService();
      final media = MediaController.offline(
        roomSession: env.room,
        permission: PermissionService(gateway: _FakePermissionGateway()),
        audio: AudioService(gateway: _FakeAudioGateway()),
        screen: fakeScreen,
        createCamera: _FakeCameraService.new,
        createMediaApi: (_, _) => api,
        createPeer: (_) async => _FakePeer(),
        activateRoomImmediately: true,
      );
      addTearDown(() {
        media.dispose();
        env.room.dispose();
        env.session.dispose();
        env.signal.dispose();
      });

      final start = media.startSharing(appOnly: true, shareAudio: true);
      expect(media.shareStarting, isTrue);
      expect(
        await media.startSharing(appOnly: false),
        ScreenShareOutcome.cancelled,
      );
      final outcome = await start;
      expect(fakeScreen.startCalls, 1);
      expect(outcome, ScreenShareOutcome.started);
      expect(media.sharing, isTrue);
      expect(media.sharingAudio, isTrue);
      expect(media.sharingAppOnly, isTrue);

      final publishTypes = api.sent
          .where((e) => e.$1.endsWith('_PUBLISH'))
          .map((e) => e.$1)
          .toList();
      expect(publishTypes, ['SCREEN_PUBLISH', 'SCREEN_AUDIO_PUBLISH']);
      final screenAudioReq = api.sent.firstWhere(
        (e) => e.$1 == 'SCREEN_AUDIO_PUBLISH',
      );
      expect(screenAudioReq.$2['publication'], 'pub_screen_1');

      // Tắt riêng âm thanh chia sẻ: chỉ gửi SCREEN_AUDIO_STOP, giữ nguyên hình ảnh SCREEN
      await media.stopScreenAudio();
      expect(media.sharing, isTrue);
      expect(media.sharingAudio, isFalse);
      expect(api.sent.last.$1, 'SCREEN_AUDIO_STOP');

      // Dừng toàn bộ chia sẻ
      await media.stopSharing();
      expect(media.sharing, isFalse);
      expect(api.sent.any((e) => e.$1 == 'SCREEN_STOP'), isTrue);
      expect(fakeScreen.stopCalls, greaterThanOrEqualTo(1));
      final pending = media.startSharing(appOnly: false, shareAudio: true);
      await media.stopSharing();
      expect(await pending, ScreenShareOutcome.cancelled);
      expect(fakeScreen.startCalls, 1);
      expect(media.sharing, isFalse);
    });

    test('Fallback chỉ chia sẻ hình ảnh khi thiết bị không cung cấp âm thanh hệ thống', () async {
      final env = await _createJoinedRoom();
      final api = _FakeMediaApi();
      final fakeScreen = _FakeScreenService()
        ..provideAudio = false
        ..fallbackNotice =
            'Thiết bị không hỗ trợ thu âm thanh hệ thống. Đang chia sẻ hình ảnh màn hình.';
      final media = MediaController.offline(
        roomSession: env.room,
        permission: PermissionService(gateway: _FakePermissionGateway()),
        audio: AudioService(gateway: _FakeAudioGateway()),
        screen: fakeScreen,
        createCamera: _FakeCameraService.new,
        createMediaApi: (_, _) => api,
        createPeer: (_) async => _FakePeer(),
        activateRoomImmediately: true,
      );
      addTearDown(() {
        media.dispose();
        env.room.dispose();
        env.session.dispose();
        env.signal.dispose();
      });

      final outcome = await media.startSharing(
        appOnly: false,
        shareAudio: true,
      );
      expect(outcome, ScreenShareOutcome.startedWithoutAudio);
      expect(media.sharing, isTrue);
      expect(media.sharingAudio, isFalse);
      expect(media.screenShareNotice, contains('không hỗ trợ'));
      expect(api.sent.any((e) => e.$1 == 'SCREEN_AUDIO_PUBLISH'), isFalse);
    });

    test('Chủ phòng gửi PUBLISH_STOPPED SCREEN_AUDIO chỉ tắt âm thanh, không ngắt hình ảnh', () async {
      final env = await _createJoinedRoom();
      final api = _FakeMediaApi();
      final fakeScreen = _FakeScreenService();
      final media = MediaController.offline(
        roomSession: env.room,
        permission: PermissionService(gateway: _FakePermissionGateway()),
        audio: AudioService(gateway: _FakeAudioGateway()),
        screen: fakeScreen,
        createCamera: _FakeCameraService.new,
        createMediaApi: (_, _) => api,
        createPeer: (_) async => _FakePeer(),
        activateRoomImmediately: true,
      );
      addTearDown(() {
        media.dispose();
        env.room.dispose();
        env.session.dispose();
        env.signal.dispose();
      });

      await media.startSharing(appOnly: false, shareAudio: true);
      expect(media.sharingAudio, isTrue);

      media.handleRoomEvent('PUBLISH_STOPPED', 'r_share_1', 3, {
        'participantId': 'p_self',
        'kind': 'SCREEN_AUDIO',
      });
      await Future<void>.delayed(Duration.zero);

      expect(media.sharing, isTrue);
      expect(media.sharingAudio, isFalse);
      expect(media.error, contains('âm thanh chia sẻ'));
    });

    test('Nền tảng không hỗ trợ (iOS) báo unsupportedPlatform', () async {
      final env = await _createJoinedRoom();
      final fakeScreen = _FakeScreenService()..supported = false;
      final media = MediaController.offline(
        roomSession: env.room,
        permission: PermissionService(gateway: _FakePermissionGateway()),
        audio: AudioService(gateway: _FakeAudioGateway()),
        screen: fakeScreen,
        createCamera: _FakeCameraService.new,
        createMediaApi: (_, _) => _FakeMediaApi(),
        createPeer: (_) async => _FakePeer(),
        activateRoomImmediately: true,
      );
      addTearDown(() {
        media.dispose();
        env.room.dispose();
        env.session.dispose();
        env.signal.dispose();
      });

      final outcome = await media.startSharing(
        appOnly: false,
        shareAudio: true,
      );
      expect(outcome, ScreenShareOutcome.unsupportedPlatform);
      expect(fakeScreen.startCalls, 0);
      expect(media.error, contains('Android'));
    });
  });

  testWidgets('Home thu nhỏ phòng, che bảng công cụ và khôi phục khi mở lại', (
    tester,
  ) async {
    const pip = MethodChannel('mmr/pip');
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pip, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(pip, null));
    final env = await _createJoinedRoom();
    final media = MediaController.offline(
      roomSession: env.room,
      permission: PermissionService(gateway: _FakePermissionGateway()),
      audio: AudioService(gateway: _FakeAudioGateway()),
      screen: _FakeScreenService(),
      createCamera: _FakeCameraService.new,
      createMediaApi: (_, _) => _FakeMediaApi(),
      createPeer: (_) async => _FakePeer(),
      activateRoomImmediately: true,
    );
    addTearDown(() {
      media.dispose();
      env.room.dispose();
      env.session.dispose();
      env.signal.dispose();
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: meetingTheme(),
        home: MeetingScreen(
          demo: RoomDemo.team,
          roomSession: env.room,
          media: media,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls.firstWhere((call) => call.method == 'active').arguments, true);
    final grid = tester.widget<VideoGrid>(find.byType(VideoGrid));
    final stage = measureStage(
      grid.key! as GlobalKey,
      selfId: env.room.selfParticipantId,
      mirror: true,
      presenter: null,
    )!;
    expect(stage.tiles.length, 2);
    expect(stage.tiles.first.bounds.overlaps(stage.tiles.last.bounds), isTrue);
    expect(stage.tiles.last.small, isTrue);
    final sources = stage.compose(
      [
        {'kind': 'AUDIO', 'key': 'AUDIO/p_self', 'trackId': 'mic'},
        {'kind': 'VIDEO', 'key': 'VIDEO/p_self', 'trackId': 'camera'},
        {'kind': 'VIDEO', 'key': 'VIDEO/invisible', 'trackId': 'hidden'},
      ],
      {'p_self', 'p_other'},
    );
    expect(sources.map((s) => s['kind']), ['STAGE', 'AUDIO', 'VIDEO', 'VIDEO']);
    expect(
      sources.singleWhere((s) => s['key'] == 'VIDEO/p_self')['mirror'],
      'true',
    );
    expect(
      sources.singleWhere((s) => s['key'] == 'VIDEO/p_other')['trackId'],
      isNull,
    );
    expect(sources.any((s) => s['trackId'] == 'hidden'), isFalse);
    await tester.tap(find.text('Thêm'));
    await tester.pumpAndSettle();
    expect(find.text('Cửa sổ nổi'), findsNothing);
    Future<void> change(bool active) async {
      await messenger.handlePlatformMessage(
        pip.name,
        pip.codec.encodeMethodCall(MethodCall('changed', active)),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    await change(true);
    tester.view.physicalSize = const Size(240, 135);
    await tester.pumpAndSettle();
    expect(find.text('Công cụ cuộc họp'), findsNothing);
    expect(find.byType(VideoTile), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await change(false);
    expect(find.text('Công cụ cuộc họp'), findsOneWidget);
    expect(calls.any((call) => call.method == 'enter'), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(calls.last.method, 'ended');
  });

  group('Giao diện Panel.share, hộp thoại hỏi quyền & VideoGrid', () {
    testWidgets(
      'Hỏi quyền trước mỗi lần chia sẻ, bật âm thanh chia sẻ và tắt nhanh trên VideoGrid',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);

        final env = await _createJoinedRoom(otherSharing: true);
        final api = _FakeMediaApi();
        final fakeScreen = _FakeScreenService();
        final media = MediaController.offline(
          roomSession: env.room,
          permission: PermissionService(gateway: _FakePermissionGateway()),
          audio: AudioService(gateway: _FakeAudioGateway()),
          screen: fakeScreen,
          createCamera: _FakeCameraService.new,
          createMediaApi: (_, _) => api,
          createPeer: (_) async => _FakePeer(),
          activateRoomImmediately: true,
        );
        addTearDown(() {
          media.dispose();
          env.room.dispose();
          env.session.dispose();
          env.signal.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: meetingTheme(),
            home: MeetingScreen(
              demo: RoomDemo.team,
              roomSession: env.room,
              media: media,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final state = tester.widget<VideoGrid>(find.byType(VideoGrid)).s;
        media.handleRoomEvent('MEETING_STAGE', 'r_share_1', null, {
          'primary': 'p_other',
          'revision': 2,
        });
        media.handleRoomEvent('MEETING_STAGE', 'r_share_1', null, {
          'primary': 'p_self',
          'revision': 1,
        });
        expect(state.speaker.participantId, 'p_other');
        expect(state.speaking(state.speaker), isFalse);
        state.select(state.self);
        expect(state.speaker.participantId, 'p_self');
        state.select(state.self);
        await tester.pumpAndSettle();
        expect(find.text('Tốt'), findsNothing);
        await tester.tap(find.byTooltip('Chất lượng mạng'));
        await tester.pumpAndSettle();
        expect(find.text('Chất lượng mạng'), findsOneWidget);
        expect(find.textContaining('Chưa có số liệu'), findsOneWidget);
        await tester.tapAt(const Offset(10, 20));
        await tester.pumpAndSettle();
        // Chia sẻ màn hình ngay trên thanh điều khiển.
        expect(find.byTooltip('Chia sẻ màn hình'), findsOneWidget);
        expect(find.text('Chất lượng mạng'), findsNothing);
        await tester.tap(find.text('Chia sẻ'));
        await tester.pumpAndSettle();

        // Cảnh báo người đang trình chiếu và công tắc Chia sẻ âm thanh hiển thị ngay cả ở phòng thật
        expect(
          find.text('Trần Đức Khang đang chia sẻ màn hình'),
          findsOneWidget,
        );
        expect(find.text('Chia sẻ âm thanh'), findsOneWidget);

        // Bật công tắc Chia sẻ âm thanh
        await tester.tap(find.text('Chia sẻ âm thanh'));
        await tester.pumpAndSettle();

        // Bấm Bắt đầu chia sẻ -> hiện hộp thoại hỏi quyền trước mỗi lần chia sẻ
        await tester.tap(find.text('Bắt đầu chia sẻ'));
        await tester.pumpAndSettle();
        expect(find.text('Xác nhận trước khi chia sẻ'), findsOneWidget);
        expect(find.text('Có chia sẻ âm thanh hệ thống'), findsOneWidget);

        // Thử bấm Hủy -> không bắt đầu chia sẻ
        await tester.tap(find.text('Hủy'));
        await tester.pumpAndSettle();
        expect(fakeScreen.startCalls, 0);
        expect(media.sharing, isFalse);

        // Bấm Bắt đầu chia sẻ lần 2 -> hỏi quyền lại -> bấm Cho phép & tiếp tục
        await tester.tap(find.text('Bắt đầu chia sẻ'));
        await tester.pumpAndSettle();
        expect(find.text('Xác nhận trước khi chia sẻ'), findsOneWidget);
        await tester.tap(find.text('Cho phép & tiếp tục'));
        await tester.pumpAndSettle();

        expect(fakeScreen.startCalls, 1);
        expect(media.sharing, isTrue);
        expect(media.sharingAudio, isTrue);
        expect(media.scanSource?.id, 'track-video');
        expect(find.byTooltip('Dừng chia sẻ màn hình'), findsOneWidget);

        // VideoGrid hiển thị thẻ trạng thái trực quan + nút Tắt âm thanh chia sẻ + Dừng chia sẻ
        expect(find.byType(VideoGrid), findsOneWidget);
        expect(find.text('Bạn đang chia sẻ màn hình'), findsOneWidget);
        expect(find.text('Có âm thanh hệ thống'), findsOneWidget);
        expect(find.text('Tắt âm thanh chia sẻ'), findsOneWidget);

        // Tắt nhanh âm thanh chia sẻ ngay trên VideoGrid
        await tester.ensureVisible(find.text('Tắt âm thanh chia sẻ'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tắt âm thanh chia sẻ'));
        await tester.pumpAndSettle();
        expect(media.sharing, isTrue);
        expect(media.sharingAudio, isFalse);
        expect(find.text('Không âm thanh'), findsOneWidget);

        // Dừng chia sẻ
        await tester.ensureVisible(find.text('Dừng chia sẻ'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dừng chia sẻ'));
        await tester.pumpAndSettle();
        expect(media.sharing, isFalse);
        expect(media.scanSource, isNull);
      },
    );

    testWidgets('showScreenSharePermissionDialog trả về true/false chính xác', (
      tester,
    ) async {
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: meetingTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await showScreenSharePermissionDialog(
                    context,
                    appOnly: true,
                    shareAudio: false,
                  );
                },
                child: const Text('Mở hỏi quyền'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở hỏi quyền'));
      await tester.pumpAndSettle();
      expect(find.text('Chỉ một ứng dụng'), findsOneWidget);
      expect(find.text('Không chia sẻ âm thanh'), findsOneWidget);

      await tester.tap(find.text('Cho phép & tiếp tục'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  });
}
