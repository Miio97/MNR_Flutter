import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/api/api_client.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/connection_state.dart';
import 'package:mnr_flutter/api/notification_api.dart';
import 'package:mnr_flutter/api/room_api.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/media_controller.dart';
import 'package:mnr_flutter/controller/room_controller.dart';
import 'package:mnr_flutter/model/room.dart';
import 'package:mnr_flutter/services/audio_service.dart';
import 'package:mnr_flutter/services/camera_service.dart';
import 'package:mnr_flutter/services/permission_service.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/components/email_chip_input.dart';
import 'package:mnr_flutter/ui/dialogs/create_room_dialog.dart';
import 'package:mnr_flutter/ui/dialogs/join_room_dialog.dart';
import 'package:mnr_flutter/ui/screens/meeting_screen.dart';
import 'package:mnr_flutter/ui/screens/waiting_room_screen.dart';
import 'package:mnr_flutter/ui/theme/app_theme.dart';

final class _RecordedRequest {
  final String type;
  final JsonMap body;
  final String? roomId;
  final String? expected;

  const _RecordedRequest(this.type, this.body, this.roomId, this.expected);
}

final class _FakeSignalGateway implements SignalGateway {
  ServerConnectionState _state = ServerConnectionState.connected;
  final _states = StreamController<ServerConnectionState>.broadcast();
  final _events = StreamController<SignalEvent>.broadcast();
  final List<_RecordedRequest> sent = [];

  Future<JsonMap> Function(
    String type,
    JsonMap body,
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
  JsonMap? get capabilities => null;

  void setState(ServerConnectionState next) {
    _state = next;
    _states.add(next);
  }

  void emit(String type, JsonMap body, {String? roomId, int? revision}) {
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
  Future<JsonMap> request(
    String type,
    JsonMap body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) async {
    sent.add(_RecordedRequest(type, body, roomId, expected));
    if (!connected) throw const ApiException('CONNECTION_CLOSED');
    if (onRequest != null) {
      return onRequest!(type, body, roomId, expected);
    }
    return const {'ok': true};
  }

  Future<void> dispose() async {
    unawaited(_states.close());
    unawaited(_events.close());
  }
}

final class _FakePermissionGateway implements PermissionGateway {
  DevicePermissionResult cameraResult = DevicePermissionResult.granted;
  DevicePermissionResult micResult = DevicePermissionResult.granted;
  int cameraRequests = 0;
  int micRequests = 0;
  int openedSettings = 0;

  @override
  Future<DevicePermissionResult> ensureCamera() async {
    cameraRequests++;
    return cameraResult;
  }

  @override
  Future<DevicePermissionResult> ensureMicrophone() async {
    micRequests++;
    return micResult;
  }

  @override
  Future<DevicePermissionResult> ensureBluetoothConnect() async =>
      DevicePermissionResult.granted;

  @override
  Future<bool> openSettings() async {
    openedSettings++;
    return true;
  }
}

final class _FakeRtcCamera extends CameraService {
  _FakeRtcCamera(super.onMessage);

  List<MediaDeviceOption> available = const [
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
  ];

  int openCount = 0;
  int stopCount = 0;
  String? lastOpenedDeviceId;
  bool streamActive = false;

  @override
  Future<void> open() async {
    ready = true;
    onMessage({'event': 'ready'});
    await refreshDevices();
  }

  @override
  Future<void> refreshDevices() async {
    devices = available;
    onMessage({
      'event': 'devices',
      'devices': [for (final d in available) d.toJson()],
    });
  }

  @override
  Future<void> start(bool front, {String? deviceId}) async {
    openCount++;
    isFrontCamera = front;
    selectedDeviceId = deviceId ?? (front ? 'cam_front' : 'cam_back');
    lastOpenedDeviceId = selectedDeviceId;
    streamActive = true;
    onMessage({
      'event': 'camera',
      'front': front,
      'deviceId': selectedDeviceId,
    });
  }

  @override
  Future<void> stop() async {
    if (streamActive) stopCount++;
    streamActive = false;
  }
}

final class _FakeAudioGateway implements AudioHardwareGateway {
  List<MediaDeviceOption> available = const [
    MediaDeviceOption(deviceId: 'mic_builtin', label: 'Micro trên máy'),
    MediaDeviceOption(deviceId: 'mic_bt', label: 'Micro Bluetooth'),
  ];

  int openCount = 0;
  int stopCount = 0;
  String? lastOpenedDeviceId;
  bool streamActive = false;
  bool speakerphoneOn = true;

  @override
  Future<List<MediaDeviceOption>> enumerateAudioInputs() async => available;

  @override
  Future<MediaStream?> openAudioStream({String? deviceId}) async {
    openCount++;
    lastOpenedDeviceId = deviceId;
    streamActive = true;
    return null;
  }

  @override
  Future<void> selectAudioInput(String deviceId) async {
    lastOpenedDeviceId = deviceId;
  }

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    speakerphoneOn = enabled;
  }

  @override
  Future<void> stopStream(MediaStream? stream) async {
    stopCount++;
    streamActive = false;
  }
}

JsonMap _sampleRoomJson({
  String roomId = 'r_demo',
  String joinCode = 'MMR-ABCDEFGHJKLMNPQR',
  String name = 'Họp sản phẩm',
  String roomType = 'MEETING',
  int revision = 1,
  String? hostParticipantId = 'p_host',
  List<JsonMap>? participants,
}) => {
  'roomId': roomId,
  'joinCode': joinCode,
  'name': name,
  'status': 'ACTIVE',
  'locked': false,
  'capacity': roomType == 'PERSONAL' ? 2 : 0,
  'hostParticipantId': hostParticipantId,
  'revision': revision,
  'participants':
      participants ??
      [
        {
          'participantId': 'p_host',
          'displayName': 'Chủ phòng',
          'role': 'HOST',
          'mediaState': {
            'micRequested': false,
            'cameraRequested': false,
            'shareRequested': false,
            'audioPublishing': false,
            'videoPublishing': false,
            'sharePublishing': false,
          },
          'stickersAllowed': true,
        },
      ],
  'roomType': roomType,
};

JsonMap _memberJson(String id, String name) => {
  'participantId': id,
  'displayName': name,
  'role': 'MEMBER',
  'mediaState': {
    'micRequested': false,
    'cameraRequested': false,
    'shareRequested': false,
    'audioPublishing': false,
    'videoPublishing': false,
    'sharePublishing': false,
  },
  'stickersAllowed': false,
};

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('AppConfig.roomInviteLink và RoomController.parseJoinCode chuẩn hóa mọi định dạng', () {
    final config = AppConfig(baseUrl: 'https://192.168.1.37:9443');
    final link = config.roomInviteLink('MMR-ABC123');
    expect(link, 'https://192.168.1.37:9443/?room=MMR-ABC123');

    expect(RoomController.parseJoinCode(link), 'MMR-ABC123');
    expect(
      RoomController.parseJoinCode('https://minimeeting.app/j/mmr-xyz789'),
      'MMR-XYZ789',
    );
    expect(RoomController.parseJoinCode('  mmr-abc123  '), 'MMR-ABC123');
    expect(RoomController.parseJoinCode('https://evil.test/other'), isNull);
    expect(RoomController.parseJoinCode('   '), isNull);
  });

  group('RoomApi, MeetingApi và NotificationApi.inviteMembers', () {
    test('roomTypes trả đủ 5 loại phòng chuẩn OpenAPI', () async {
      final config = AppConfig(baseUrl: 'https://demo.test:9443');
      final signal = _FakeSignalGateway();
      addTearDown(signal.dispose);
      final api = ApiClient(config, clientInfo: () async => 'test_client');
      addTearDown(api.close);

      final roomApi = RoomApi(api: api, signal: signal);
      final types = await roomApi.roomTypes();
      expect(types.map((t) => t.code), [
        'MEETING',
        'PERSONAL',
        'SOCIAL',
        'CLASSROOM',
        'WEBINAR',
      ]);
      expect(types.map((t) => t.colorValue).toSet(), hasLength(5));
    });

    test('createRoom gửi Idempotency-Key và lookupRoom gửi pin rỗng', () async {
      final config = AppConfig(baseUrl: 'https://demo.test:9443');
      final signal = _FakeSignalGateway();
      addTearDown(signal.dispose);
      String? capturedKey;
      final capturedBodies = <JsonMap>[];

      final httpClient = MockClient((req) async {
        capturedKey = req.headers['Idempotency-Key'];
        final body = jsonDecode(req.body) as JsonMap;
        capturedBodies.add(body);
        if (body['action'] == 'CREATE_ROOM') {
          return http.Response.bytes(
            utf8.encode(jsonEncode({'room': _sampleRoomJson()})),
            200,
          );
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'preview': {
                'roomId': 'r_demo',
                'joinCode': 'MMR-ABCDEFGHJKLMNPQR',
                'name': 'Họp sản phẩm',
                'status': 'ACTIVE',
                'locked': false,
                'capacity': 0,
                'participantCount': 1,
                'roomType': 'MEETING',
              },
            }),
          ),
          200,
        );
      });

      final api = ApiClient(
        config,
        clientInfo: () async => 'test_client',
        client: httpClient,
      );
      addTearDown(api.close);
      final roomApi = RoomApi(api: api, signal: signal);

      final room = await roomApi.createRoom(
        const CreateRoomRequest(
          name: 'Họp sản phẩm',
          pin: '0123',
          roomType: 'PERSONAL',
          capacity: 2,
          locked: false,
        ),
        idempotencyKey: 'idem_key_1234567890',
      );
      expect(capturedKey, 'idem_key_1234567890');
      expect(capturedBodies.first['pin'], '0123');
      expect(capturedBodies.first['capacity'], 2);
      expect(room.roomId, 'r_demo');

      final preview = await roomApi.lookupRoom(
        joinCode: 'MMR-ABCDEFGHJKLMNPQR',
        invitationId: 'i_test',
      );
      expect(capturedBodies.last['action'], 'LOOKUP_ROOM');
      expect(capturedBodies.last['pin'], '');
      expect(capturedBodies.last['invitationId'], 'i_test');
      expect(preview.roomId, 'r_demo');
    });

    test(
      'NotificationApi.inviteMembers gửi INVITE_MEMBERS kèm roomId',
      () async {
        final signal = _FakeSignalGateway();
        addTearDown(signal.dispose);
        signal.onRequest = (type, body, roomId, expected) async {
          expect(type, 'INVITE_MEMBERS');
          expect(roomId, 'r_demo');
          expect(expected, 'INVITATIONS_SENT');
          expect(body['emails'], 'a@demo.test, b@demo.test');
          return {'sent': 1, 'skipped': 1};
        };

        final api = NotificationApi(signal: signal);
        final result = await api.inviteMembers(
          roomId: 'r_demo',
          emails: 'a@demo.test, b@demo.test',
        );
        expect(result.sent, 1);
        expect(result.skipped, 1);
      },
    );
  });

  group(
    'MediaController hợp nhất (WebRTC Camera + flutter_webrtc Audio/Speaker)',
    () {
      test('Xin quyền khi bật, xử lý từ chối/chặn vĩnh viễn, chọn camera WebRTC & bật/tắt Loa ngoài', () async {
        final permGw = _FakePermissionGateway();
        late _FakeRtcCamera camGw;
        final micGw = _FakeAudioGateway();
        final media = MediaController.offline(
          permission: PermissionService(gateway: permGw),
          createCamera: (onMsg) => camGw = _FakeRtcCamera(onMsg),
          audio: AudioService(gateway: micGw),
        );
        addTearDown(media.dispose);

        await media.loadInitialDevices();
        expect(media.cameraDevices, hasLength(2));
        expect(media.micDevices, hasLength(2));
        expect(media.speakerphoneOn, isTrue);

        await media.toggleSpeakerphone();
        expect(media.speakerphoneOn, isFalse);
        expect(micGw.speakerphoneOn, isFalse);

        // Từ chối quyền camera lần đầu -> không mở phần cứng
        permGw.cameraResult = DevicePermissionResult.denied;
        expect(await media.toggleCamera(), MediaToggleOutcome.permissionDenied);
        expect(media.cameraEnabled, isFalse);
        expect(camGw.openCount, 0);

        // Bị chặn vĩnh viễn -> trả permanentlyDenied và mở cài đặt
        permGw.cameraResult = DevicePermissionResult.permanentlyDenied;
        expect(
          await media.toggleCamera(),
          MediaToggleOutcome.permissionPermanentlyDenied,
        );
        await media.openAppSettings();
        expect(permGw.openedSettings, 1);

        // Cấp quyền -> bật camera trước qua WebRTC, sau đó đổi sang camera sau
        permGw.cameraResult = DevicePermissionResult.granted;
        expect(await media.toggleCamera(), MediaToggleOutcome.enabled);
        expect(media.cameraEnabled, isTrue);
        expect(media.camera.isFrontCamera, isTrue);
        expect(camGw.lastOpenedDeviceId, 'cam_front');

        await media.selectCameraDevice('cam_back');
        expect(media.camera.isFrontCamera, isFalse);
        expect(camGw.lastOpenedDeviceId, 'cam_back');

        // Bật micro và đổi sang Micro Bluetooth qua flutter_webrtc
        expect(await media.toggleMic(), MediaToggleOutcome.enabled);
        expect(media.micEnabled, isTrue);
        await media.selectMicDevice('mic_bt');
        expect(micGw.lastOpenedDeviceId, 'mic_bt');

        // releaseAll tắt cả camera WebRTC và micro flutter_webrtc
        await media.releaseAll();
        expect(media.cameraEnabled, isFalse);
        expect(media.micEnabled, isFalse);
        expect(camGw.streamActive, isFalse);
        expect(micGw.streamActive, isFalse);
      });
    },
  );

  group('RoomSessionService & RoomController', () {
    test('INBOX_PAGE preserves invitationId through LOOKUP_ROOM and JOIN_ROOM', () async {
      const code = 'MMR-ABCDEFGHJKLMNPQR';
      const invitation = 'i_ABC-def_0123';
      final signal = _FakeSignalGateway();
      final session = SessionService(
        AppConfig(baseUrl: 'https://demo.test:9443'),
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as JsonMap;
          expect(body['action'], 'LOOKUP_ROOM');
          expect(body['joinCode'], code);
          expect(body['invitationId'], invitation);
          expect(body['pin'], '');
          final preview = {..._sampleRoomJson(), 'participantCount': 1};
          return http.Response.bytes(
            utf8.encode(jsonEncode({'preview': preview})),
            200,
          );
        }),
      );
      final room = RoomSessionService(session: session, signal: signal);
      final controller = RoomController(session: session, roomSession: room);
      addTearDown(() async {
        controller.dispose();
        room.dispose();
        session.dispose();
        await signal.dispose();
      });
      signal.onRequest = (type, body, roomId, expected) async {
        if (type == 'INBOX_SYNC') {
          return {
            'items': [
              {
                'id': 72,
                'kind': 'INVITATION',
                'joinCode': code,
                'invitationId': invitation,
              },
            ],
            'unread': 1,
          };
        }
        if (type == 'GET_ADMISSION_VIEW') {
          final file = File('docs/api/examples/responses/ws-admission.json');
          return jsonDecode(file.readAsStringSync())['body'] as JsonMap;
        }
        expect(type, 'JOIN_ROOM');
        expect(roomId, 'r_demo');
        expect(body['joinCode'], code);
        expect(body['pin'], '');
        expect(body['invitationId'], invitation);
        return {
          'join': {'selfParticipantId': 'p_host', 'room': _sampleRoomJson()},
        };
      };
      final page = await NotificationApi(signal: signal).syncInbox();
      final item = page.items.single;
      await controller.lookupForJoin(
        rawCodeOrLink: item.joinCode!,
        requirePin: false,
        pin: '',
        invitationId: item.invitationId,
      );
      expect(
        await controller.enterFromPreview(mic: false, camera: false),
        EnterRoomOutcome.entered,
      );
    });

    test(
      'Phòng chờ nhận ROOM_CLOSED của đúng phòng, bỏ qua quyết định đến trễ',
      () async {
        final session = SessionService(
          AppConfig(baseUrl: 'https://demo.test:9443'),
        );
        final signal = _FakeSignalGateway();
        final room = RoomSessionService(session: session, signal: signal);
        addTearDown(() async {
          room.dispose();
          session.dispose();
          await signal.dispose();
        });
        signal.onRequest = (type, body, roomId, expected) async =>
            throw const ApiException('APPROVAL_PENDING');
        await room.joinRoom(roomId: 'r_demo', joinCode: 'MMR-ABCDEFGHJKLMNPQR');
        signal.emit('ROOM_CLOSED', const {}, roomId: 'r_other');
        await Future<void>.delayed(Duration.zero);
        expect(room.isWaitingApproval, isTrue);
        signal.emit('ROOM_CLOSED', const {
          'reason': 'SERVER_SHUTDOWN',
        }, roomId: 'r_demo');
        signal.emit('ROOM_JOINED', {
          'join': {'selfParticipantId': 'p_host', 'room': _sampleRoomJson()},
        }, roomId: 'r_demo');
        await Future<void>.delayed(Duration.zero);
        expect(room.phase, RoomSessionPhase.closed);
        expect(room.closedByHost, isFalse);
        expect(room.room, isNull);
      },
    );

    test('ROOM_CLOSED vô hiệu hóa phản hồi RESUME_ROOM đến trễ', () async {
      final session = SessionService(
        AppConfig(baseUrl: 'https://demo.test:9443'),
      );
      final signal = _FakeSignalGateway();
      final room = RoomSessionService(session: session, signal: signal);
      addTearDown(() async {
        room.dispose();
        session.dispose();
        await signal.dispose();
      });
      final resume = Completer<JsonMap>();
      final reply = {
        'join': {'selfParticipantId': 'p_host', 'room': _sampleRoomJson()},
      };
      signal.onRequest = (type, body, roomId, expected) async {
        if (type == 'RESUME_ROOM') return resume.future;
        return reply;
      };
      await room.joinRoom(roomId: 'r_demo', joinCode: 'MMR-ABCDEFGHJKLMNPQR');
      final pending = room.resumeRoom();
      signal.emit('ROOM_CLOSED', const {}, roomId: 'r_demo');
      await Future<void>.delayed(Duration.zero);
      expect(room.phase, RoomSessionPhase.closed);
      resume.complete(reply);
      expect(await pending, isNull);
      expect(room.phase, RoomSessionPhase.closed);
      expect(room.room, isNull);
    });

    test('Áp dụng delta thành viên, fallback GET_ROOM khi hụt revision và tự RESUME khi nối lại', () async {
      final config = AppConfig(baseUrl: 'https://demo.test:9443');
      final session = SessionService(config);
      final signal = _FakeSignalGateway();
      addTearDown(() async {
        session.dispose();
        await signal.dispose();
      });

      signal.onRequest = (type, body, roomId, expected) async {
        return switch (type) {
          'JOIN_ROOM' => {
            'join': {
              'selfParticipantId': 'p_host',
              'room': _sampleRoomJson(revision: 1),
            },
          },
          'GET_ROOM' => {
            'room': _sampleRoomJson(
              revision: 5,
              participants: [
                (_sampleRoomJson()['participants'] as List).first as JsonMap,
                _memberJson('p_2', 'An'),
              ],
            ),
          },
          'RESUME_ROOM' => {
            'join': {
              'selfParticipantId': 'p_host',
              'room': _sampleRoomJson(revision: 6),
            },
          },
          'LEAVE_ROOM' => {'ok': true},
          _ => const {},
        };
      };

      final roomSession = RoomSessionService(session: session, signal: signal);
      addTearDown(roomSession.dispose);

      final reply = await roomSession.joinRoom(
        roomId: 'r_demo',
        joinCode: 'MMR-ABCDEFGHJKLMNPQR',
        mic: false,
        camera: false,
      );
      expect(reply, isNotNull);
      expect(roomSession.inRoom, isTrue);
      expect(roomSession.isHost, isTrue);

      signal.emit('PARTICIPANT_JOINED', {
        'delta': {
          'revision': 2,
          'member': _memberJson('p_2', 'An'),
          'userId': 12,
        },
      }, roomId: 'r_demo');
      await Future<void>.delayed(Duration.zero);
      expect(roomSession.otherParticipants.map((p) => p.participantId), [
        'p_2',
      ]);

      signal.emit('ROOM_STATE', {
        'delta': {'revision': 5, 'locked': true},
      }, roomId: 'r_demo');
      await Future<void>.delayed(Duration.zero);
      expect(signal.sent.any((r) => r.type == 'GET_ROOM'), isTrue);
      expect(roomSession.room?.revision, 5);

      signal.setState(ServerConnectionState.reconnecting);
      await Future<void>.delayed(Duration.zero);
      expect(roomSession.phase, RoomSessionPhase.reconnecting);
      signal.setState(ServerConnectionState.connected);
      await Future<void>.delayed(Duration.zero);
      expect(signal.sent.any((r) => r.type == 'RESUME_ROOM'), isTrue);
      expect(roomSession.phase, RoomSessionPhase.joined);
      expect(roomSession.room?.revision, 6);

      await roomSession.leaveRoom(closeRoom: true);
      expect(roomSession.phase, RoomSessionPhase.idle);
      final leave = signal.sent.last;
      expect(leave.type, 'LEAVE_ROOM');
      expect(leave.body['closeRoom'], isTrue);
    });

    test('APPROVAL_PENDING -> chờ duyệt -> ADMISSION_DECISION -> ACK & STATUS -> vào phòng', () async {
      final config = AppConfig(baseUrl: 'https://demo.test:9443');
      final session = SessionService(config);
      final signal = _FakeSignalGateway();
      addTearDown(() async {
        session.dispose();
        await signal.dispose();
      });

      signal.onRequest = (type, body, roomId, expected) async {
        return switch (type) {
          'JOIN_ROOM' => throw const ApiException('APPROVAL_PENDING'),
          'ADMISSION_ACK' => {'ok': true},
          'ADMISSION_STATUS' => {
            'pending': false,
            'approved': true,
            'join': {
              'selfParticipantId': 'p_guest',
              'room': _sampleRoomJson(
                participants: [
                  (_sampleRoomJson()['participants'] as List).first as JsonMap,
                  _memberJson('p_guest', 'Khách'),
                ],
              ),
            },
          },
          _ => const {},
        };
      };

      final roomSession = RoomSessionService(session: session, signal: signal);
      addTearDown(roomSession.dispose);

      final reply = await roomSession.joinRoom(
        roomId: 'r_demo',
        joinCode: 'MMR-ABCDEFGHJKLMNPQR',
      );
      expect(reply, isNull);
      expect(roomSession.isWaitingApproval, isTrue);

      signal.emit('ADMISSION_DECISION', {
        'decisionId': 'dec_1',
        'approved': true,
      }, roomId: 'r_demo');
      await Future<void>.delayed(Duration.zero);

      expect(signal.sent.any((r) => r.type == 'ADMISSION_ACK'), isTrue);
      expect(signal.sent.any((r) => r.type == 'ADMISSION_STATUS'), isTrue);
      expect(roomSession.inRoom, isTrue);
      expect(roomSession.selfParticipantId, 'p_guest');
    });

    test(
      'Giữ nguyên Idempotency-Key khi thử lại, tự gửi capacity=2 cho PERSONAL',
      () async {
        final config = AppConfig(baseUrl: 'https://demo.test:9443');
        final signal = _FakeSignalGateway();
        final keys = <String?>[];
        int createAttempts = 0;

        final httpClient = MockClient((req) async {
          keys.add(req.headers['Idempotency-Key']);
          createAttempts++;
          if (createAttempts == 1) {
            return http.Response(
              jsonEncode({'success': false, 'code': 'TIMEOUT'}),
              504,
            );
          }
          final reqBody = jsonDecode(req.body) as JsonMap;
          expect(reqBody['capacity'], 2);
          expect(reqBody['pin'], '0123');
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({'room': _sampleRoomJson(roomType: 'PERSONAL')}),
            ),
            200,
          );
        });

        final session = SessionService(config, client: httpClient);
        final roomSession = RoomSessionService(
          session: session,
          signal: signal,
        );
        final controller = RoomController(
          session: session,
          roomSession: roomSession,
          roomApi: RoomApi(api: session.api, signal: signal),
          notificationApi: NotificationApi(signal: signal),
        );
        addTearDown(() async {
          controller.dispose();
          roomSession.dispose();
          session.dispose();
          await signal.dispose();
        });

        signal.onRequest = (type, body, roomId, expected) async {
          if (type == 'JOIN_ROOM') {
            return {
              'join': {
                'selfParticipantId': 'p_host',
                'room': _sampleRoomJson(roomType: 'PERSONAL'),
              },
            };
          }
          return {'sent': 1, 'skipped': 0};
        };

        await expectLater(
          controller.createAndEnter(
            name: 'Họp 1-1',
            roomType: 'PERSONAL',
            requirePin: true,
            pin: '0123',
            inviteEmails: ['a@demo.test', 'A@demo.test'],
          ),
          throwsA(isA<ApiException>()),
        );

        final res = await controller.createAndEnter(
          name: 'Họp 1-1',
          roomType: 'PERSONAL',
          requirePin: true,
          pin: '0123',
          inviteEmails: ['a@demo.test', 'A@demo.test'],
        );
        expect(keys, hasLength(2));
        expect(keys[0], keys[1]);
        expect(res.joined, isTrue);
        expect(res.inviteResult?.sent, 1);
      },
    );
  });

  group('Widget tests: Create/Join frosted cards, Xem trước camera & luồng 2 người vào phòng mẫu', () {
    testWidgets(
      'EmailChipInput tách chip bằng dấu phẩy, loại trùng và báo email sai',
      (t) async {
        List<String> emails = const [];
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => EmailChipInput(
                  emails: emails,
                  onChanged: (next) => setState(() => emails = next),
                ),
              ),
            ),
          ),
        );

        await t.enterText(
          find.byType(TextField),
          'a@demo.test, A@demo.test, sai_email ',
        );
        await t.pumpAndSettle();

        expect(emails, ['a@demo.test', 'sai_email']);
        expect(find.text('a@demo.test'), findsOneWidget);
        expect(find.text('sai_email'), findsOneWidget);
        expect(find.textContaining('chưa đúng định dạng'), findsOneWidget);

        await t.tap(find.byIcon(Icons.close_rounded).last);
        await t.pumpAndSettle();
        expect(emails, ['a@demo.test']);
      },
    );

    testWidgets(
      'CreateRoomDialog hiện combobox loại phòng, bật PIN 4-6 số và gửi đúng dữ liệu',
      (t) async {
        final config = AppConfig(baseUrl: 'https://demo.test:9443');
        final signal = _FakeSignalGateway();
        JsonMap? sentCreateBody;

        final httpClient = MockClient((req) async {
          sentCreateBody = jsonDecode(req.body) as JsonMap;
          return http.Response.bytes(
            utf8.encode(jsonEncode({'room': _sampleRoomJson()})),
            200,
          );
        });
        signal.onRequest = (type, body, roomId, expected) async {
          if (type == 'JOIN_ROOM') {
            return {
              'join': {
                'selfParticipantId': 'p_host',
                'room': _sampleRoomJson(),
              },
            };
          }
          return {'sent': 1, 'skipped': 0};
        };

        final session = SessionService(config, client: httpClient);
        final roomSession = RoomSessionService(
          session: session,
          signal: signal,
        );
        final controller = RoomController(
          session: session,
          roomSession: roomSession,
          roomApi: RoomApi(api: session.api, signal: signal),
          notificationApi: NotificationApi(signal: signal),
        );
        addTearDown(() async {
          controller.dispose();
          roomSession.dispose();
          session.dispose();
          await signal.dispose();
        });

        CreateRoomFlowResult? flowResult;
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    flowResult = await showCreateRoomDialog(
                      context,
                      controller: controller,
                    );
                  },
                  child: const Text('Mở'),
                ),
              ),
            ),
          ),
        );

        await t.tap(find.text('Mở'));
        await t.pumpAndSettle();

        expect(find.text('Tạo phòng mới'), findsOneWidget);
        expect(find.text('Họp nhóm'), findsOneWidget);
        expect(find.text('PIN gồm 4–6 chữ số'), findsNothing);

        await t.tap(find.text('Yêu cầu PIN'));
        await t.pumpAndSettle();
        expect(find.text('PIN gồm 4–6 chữ số'), findsOneWidget);

        await t.enterText(find.byType(TextFormField).at(0), 'Họp thiết kế');
        await t.enterText(find.byType(TextFormField).at(1), '0123');
        await t.ensureVisible(find.text('Tạo phòng'));
        await t.pumpAndSettle();
        await t.tap(find.text('Tạo phòng'));
        await t.pumpAndSettle();

        expect(sentCreateBody?['name'], 'Họp thiết kế');
        expect(sentCreateBody?['pin'], '0123');
        expect(flowResult?.joined, isTrue);
      },
    );

    testWidgets(
      'JoinRoomDialog tự mở ô PIN khi server báo INVALID_PIN rồi tra cứu thành công',
      (t) async {
        final config = AppConfig(baseUrl: 'https://demo.test:9443');
        final signal = _FakeSignalGateway();
        final httpClient = MockClient((req) async {
          final body = jsonDecode(req.body) as JsonMap;
          if (body['pin'] != '0456') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({'success': false, 'code': 'INVALID_PIN'}),
              ),
              200,
            );
          }
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'preview': {
                  'roomId': 'r_demo',
                  'joinCode': 'MMR-ABCDEFGHJKLMNPQR',
                  'name': 'Họp có PIN',
                  'status': 'ACTIVE',
                  'locked': false,
                  'capacity': 0,
                  'participantCount': 1,
                  'roomType': 'MEETING',
                },
              }),
            ),
            200,
          );
        });

        final session = SessionService(config, client: httpClient);
        final roomSession = RoomSessionService(
          session: session,
          signal: signal,
        );
        final controller = RoomController(
          session: session,
          roomSession: roomSession,
          roomApi: RoomApi(api: session.api, signal: signal),
          notificationApi: NotificationApi(signal: signal),
        );
        addTearDown(() async {
          controller.dispose();
          roomSession.dispose();
          session.dispose();
          await signal.dispose();
        });

        JoinLookupResult? lookupResult;
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    lookupResult = await showJoinRoomDialog(
                      context,
                      controller: controller,
                    );
                  },
                  child: const Text('Mở Tham gia'),
                ),
              ),
            ),
          ),
        );

        await t.tap(find.text('Mở Tham gia'));
        await t.pumpAndSettle();

        await t.enterText(
          find.byType(TextFormField).first,
          'https://demo.test:9443/?room=MMR-ABCDEFGHJKLMNPQR',
        );
        await t.tap(find.text('Tham gia'));
        await t.pumpAndSettle();

        // Quên bật PIN -> card tự mở ô PIN và nhắc nhập PIN
        expect(find.text('PIN gồm 4–6 chữ số'), findsOneWidget);
        expect(find.textContaining('yêu cầu mã PIN'), findsOneWidget);

        await t.enterText(find.byType(TextFormField).at(1), '0456');
        await t.ensureVisible(find.text('Tham gia'));
        await t.pumpAndSettle();
        await t.tap(find.text('Tham gia'));
        await t.pumpAndSettle();

        expect(lookupResult?.preview.name, 'Họp có PIN');
        expect(lookupResult?.pin, '0456');
      },
    );

    for (final (scenario, duplicate) in [
      ('ROOM_CLOSED', false),
      ('ROOM_CLOSED', true),
      ('ROOM_LEFT', false),
      ('LEAVE_ROOM', false),
      ('ROOM_NOT_ACTIVE', false),
      ('NOT_A_MEMBER', false),
    ]) {
      final detail = duplicate ? ' với hai màn chờ và hộp thoại' : '';
      testWidgets('Xem trước, vào họp WebRTC và thoát khi $scenario$detail', (
        t,
      ) async {
        final reconnect =
            scenario == 'ROOM_NOT_ACTIVE' || scenario == 'NOT_A_MEMBER';
        final config = AppConfig(baseUrl: 'https://demo.test:9443');
        final signal = _FakeSignalGateway();
        final permGw = _FakePermissionGateway();
        late _FakeRtcCamera camGw;
        final micGw = _FakeAudioGateway();

        signal.onRequest = (type, body, roomId, expected) async {
          return switch (type) {
            'JOIN_ROOM' => {
              'join': {
                'selfParticipantId': 'p_guest',
                'room': _sampleRoomJson(
                  participants: [
                    (_sampleRoomJson()['participants'] as List).first
                        as JsonMap,
                    _memberJson('p_guest', 'Người thứ 2'),
                  ],
                ),
              },
            },
            'RESUME_ROOM' => throw ApiException(scenario),
            'ICE_CONFIG' => {'iceServers': const []},
            'MEDIA_WATCH' => {
              'revision': 1,
              'sources': {
                'VIDEO': {'p_host': 'pub_host_video'},
              },
            },
            'VIDEO_SUBSCRIBE' => {
              'transport': 'sub_host_1',
              'sdp': 'v=0\r\ns=sfu-ans\r\n',
            },
            'SET_MEDIA_STATE' => {
              'room': _sampleRoomJson(
                revision: 2,
                participants: [
                  (_sampleRoomJson()['participants'] as List).first as JsonMap,
                  _memberJson('p_guest', 'Người thứ 2'),
                ],
              ),
            },
            _ => {'ok': true},
          };
        };

        final httpClient = MockClient((req) async {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'preview': {
                  'roomId': 'r_demo',
                  'joinCode': 'MMR-ABCDEFGHJKLMNPQR',
                  'name': 'Họp sản phẩm',
                  'status': 'ACTIVE',
                  'locked': false,
                  'capacity': 0,
                  'participantCount': 1,
                  'roomType': 'MEETING',
                },
              }),
            ),
            200,
          );
        });

        final session = SessionService(config, client: httpClient);
        final roomSession = RoomSessionService(
          session: session,
          signal: signal,
        );
        final media = MediaController.offline(
          roomSession: roomSession,
          permission: PermissionService(gateway: permGw),
          createCamera: (onMsg) => camGw = _FakeRtcCamera(onMsg),
          audio: AudioService(gateway: micGw),
        );
        final controller = RoomController(
          session: session,
          roomSession: roomSession,
          roomApi: RoomApi(api: session.api, signal: signal),
          notificationApi: NotificationApi(signal: signal),
        );
        addTearDown(() async {
          media.dispose();
          controller.dispose();
          roomSession.dispose();
          session.dispose();
          await signal.dispose();
        });

        final lookup = await controller.lookupForJoin(
          rawCodeOrLink: 'MMR-ABCDEFGHJKLMNPQR',
          requirePin: false,
          pin: '',
        );

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    final nav = Navigator.of(context);
                    if (duplicate) {
                      // Mô phỏng màn chờ cũ còn nghe cùng phiên phía dưới.
                      final previous = MediaController.offline(
                        roomSession: roomSession,
                        permission: PermissionService(gateway: permGw),
                        createCamera: _FakeRtcCamera.new,
                        audio: AudioService(gateway: _FakeAudioGateway()),
                      );
                      addTearDown(previous.dispose);
                      nav.push(
                        MaterialPageRoute<void>(
                          builder: (_) => RoomWaitingScreen(
                            controller: controller,
                            initialPreview: lookup.preview,
                            isHostFlow: false,
                            mediaController: previous,
                          ),
                        ),
                      );
                    }
                    nav.push(
                      MaterialPageRoute<void>(
                        builder: (_) => RoomWaitingScreen(
                          controller: controller,
                          initialPreview: lookup.preview,
                          isHostFlow: false,
                          mediaController: media,
                        ),
                      ),
                    );
                  },
                  child: const Text('Sang Xem trước'),
                ),
              ),
            ),
          ),
        );

        await t.tap(find.text('Sang Xem trước'));
        await t.pumpAndSettle();

        expect(find.text('Xem trước camera'), findsOneWidget);
        expect(find.byTooltip('Đang bật loa ngoài'), findsOneWidget);
        expect(find.byTooltip('Chọn camera'), findsOneWidget);
        expect(find.byTooltip('Chọn thiết bị thu âm'), findsOneWidget);

        // Bật micro và camera
        await t.tap(find.byTooltip('Bật micro'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Bật camera'));
        await t.pumpAndSettle();
        expect(camGw.streamActive, isTrue);
        expect(micGw.streamActive, isTrue);

        // Mở danh sách chọn camera WebRTC và đổi sang Camera sau
        await t.tap(find.byTooltip('Chọn camera'));
        await t.pumpAndSettle();
        await t.tap(find.text('Camera sau'));
        await t.pumpAndSettle();
        expect(camGw.lastOpenedDeviceId, 'cam_back');

        // Bấm Vào phòng -> chuyển giao nguyên phiên MediaController sang MeetingScreen
        await t.tap(find.text('Vào phòng'));
        await t.pumpAndSettle();
        final join = signal.sent.singleWhere((r) => r.type == 'JOIN_ROOM');
        expect(join.body['mic'], isTrue);
        expect(join.body['camera'], isTrue);
        expect(find.byType(MeetingScreen, skipOffstage: false), findsOneWidget);
        expect(find.byTooltip('Đang bật loa ngoài'), findsOneWidget);

        // MeetingScreen hiển thị đúng 2 thành viên thật (không phải 8 người mẫu) và đã subscribe video của Chủ phòng qua flutter_webrtc
        expect(find.text('2'), findsOneWidget);
        expect(media.hasRemoteVideo('p_host'), isTrue);
        expect(
          find.byKey(const ValueKey('remote-video-p_host')),
          findsOneWidget,
        );

        // Stream phần cứng vẫn giữ nguyên không bị tắt khi sang MeetingScreen
        expect(camGw.streamActive, isTrue);
        expect(micGw.streamActive, isTrue);

        final stopsBeforeExit = camGw.stopCount;
        if (duplicate) {
          expect(
            find.byType(RoomWaitingScreen, skipOffstage: false),
            findsNWidgets(2),
          );
          unawaited(
            showDialog<void>(
              context: t.element(find.byType(MeetingScreen)),
              builder: (_) => const AlertDialog(content: Text('Đang mở')),
            ),
          );
          await t.pumpAndSettle();
          signal.emit('ROOM_CLOSED', const {}, roomId: 'r_other');
          await t.pumpAndSettle();
          expect(find.text('Đang mở'), findsOneWidget);
        }
        if (scenario == 'LEAVE_ROOM') {
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          await t.tap(find.widgetWithText(TextButton, 'Rời phòng'));
        } else if (scenario == 'ROOM_LEFT') {
          signal.emit('ROOM_LEFT', const {}, roomId: 'r_demo');
        } else if (reconnect) {
          signal.setState(ServerConnectionState.reconnecting);
          await t.pump();
          expect(camGw.streamActive, isFalse);
          expect(micGw.streamActive, isFalse);
          signal.setState(ServerConnectionState.connected);
          await t.pump();
          expect(roomSession.phase, RoomSessionPhase.closed);
          expect(roomSession.lastError?.code, scenario);
        } else {
          signal.emit('ROOM_CLOSED', const {
            'reason': 'PHONG_DONG',
          }, roomId: 'r_demo');
          signal.emit('ROOM_LEFT', const {}, roomId: 'r_demo');
          signal.emit('ROOM_CLOSED', const {}, roomId: 'r_demo');
        }
        await t.pumpAndSettle();

        expect(t.takeException(), isNull);
        expect(find.byType(MeetingScreen, skipOffstage: false), findsNothing);
        expect(
          find.byType(RoomWaitingScreen, skipOffstage: false),
          findsNothing,
        );
        expect(find.text('Đang mở'), findsNothing);
        final leaves = signal.sent.where((r) => r.type == 'LEAVE_ROOM');
        expect(leaves, hasLength(scenario == 'LEAVE_ROOM' ? 1 : 0));
        expect(find.text('Sang Xem trước'), findsOneWidget);
        if (scenario == 'ROOM_CLOSED') {
          expect(find.text('Chủ phòng đã kết thúc cuộc họp.'), findsOneWidget);
        }
        expect(media.hasRemoteVideo('p_host'), isFalse);
        expect(camGw.stopCount, stopsBeforeExit + 1);
        expect(camGw.streamActive, isFalse);
        expect(micGw.streamActive, isFalse);
      });
    }
  });
}
