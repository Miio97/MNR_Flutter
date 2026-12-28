import 'dart:async';

import '../model/room.dart';
import '../services/session_service.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// Sự kiện quyết định duyệt vào phòng từ máy chủ (`ADMISSION_DECISION`).
final class AdmissionDecision {
  final String decisionId;
  final bool approved;

  const AdmissionDecision({required this.decisionId, required this.approved});

  factory AdmissionDecision.fromJson(Map<String, dynamic> json) =>
      AdmissionDecision(
        decisionId: json['decisionId'] as String,
        approved: json['approved'] as bool,
      );
}

/// Trạng thái yêu cầu chờ duyệt từ `ADMISSION_STATUS`.
final class AdmissionStatusReply {
  final bool pending;
  final bool approved;
  final RoomJoinReply? join;
  final String? code;

  const AdmissionStatusReply({
    required this.pending,
    required this.approved,
    this.join,
    this.code,
  });

  factory AdmissionStatusReply.fromJson(Map<String, dynamic> json) {
    final rawJoin = json['join'];
    return AdmissionStatusReply(
      pending: json['pending'] as bool? ?? false,
      approved: json['approved'] as bool? ?? (rawJoin is Map<String, dynamic>),
      join: rawJoin is Map<String, dynamic>
          ? RoomJoinReply.fromJson(rawJoin)
          : null,
      code: json['code'] as String?,
    );
  }
}

/// Tham gia, khôi phục, rời phòng, đồng bộ thành viên và chờ duyệt qua WSS.
class MeetingApi {
  MeetingApi(SessionService session)
    : _session = session,
      _signal = session.signal;

  MeetingApi.fromSignal({required this._signal, this._session});

  final SessionService? _session;
  final SignalGateway _signal;

  SessionService get session => _session!;

  Future<RoomPreview> lookup(String code, String pin) async {
    final result = await session.api.post(
      'rooms',
      data: {'action': 'LOOKUP_ROOM', 'joinCode': code, 'pin': pin},
    );
    return RoomPreview.fromJson(result['preview'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> request(
    String roomId,
    String type,
    Map<String, dynamic> body,
    String expected,
  ) => _signal.request(type, body, roomId: roomId, expected: expected);

  Future<RoomJoinReply> enter(
    RoomPreview room,
    String pin,
    bool camera, {
    String? resume,
    bool status = false,
  }) async {
    final reply = await request(
      room.roomId,
      resume != null
          ? 'RESUME_ROOM'
          : status
          ? 'ADMISSION_STATUS'
          : 'JOIN_ROOM',
      resume != null
          ? {'participantId': resume}
          : status
          ? {}
          : {
              'joinCode': room.joinCode,
              'pin': pin,
              'mic': false,
              'camera': camera,
            },
      resume != null ? 'ROOM_RESUMED' : 'ROOM_JOINED',
    );
    final joined = RoomJoinReply.fromJson(
      reply['join'] as Map<String, dynamic>,
    );
    if (joined.room.roomId != room.roomId ||
        (resume != null && joined.selfParticipantId != resume)) {
      throw const ApiException('INVALID_RESPONSE');
    }
    return joined;
  }

  /// Gửi `JOIN_ROOM` với `roomId` ở đỉnh phong bì WSS.
  /// Nếu phòng yêu cầu duyệt, máy chủ trả lỗi `APPROVAL_PENDING`.
  Future<RoomJoinReply> joinRoom({
    required String roomId,
    required String joinCode,
    String pin = '',
    bool mic = false,
    bool camera = true,
    String? invitationId,
  }) async {
    final payload = <String, dynamic>{
      'joinCode': joinCode,
      'pin': pin,
      'mic': mic,
      'camera': camera,
      'invitationId': ?invitationId,
    };
    final body = await _signal.request(
      'JOIN_ROOM',
      payload,
      roomId: roomId,
      expected: 'ROOM_JOINED',
    );
    return _parseJoin(body, roomId);
  }

  /// Khôi phục lần tham gia sau khi WSS nối lại (`RESUME_ROOM` -> `ROOM_RESUMED`).
  Future<RoomJoinReply> resumeRoom({
    required String roomId,
    required String participantId,
  }) async {
    final body = await _signal.request(
      'RESUME_ROOM',
      {'participantId': participantId},
      roomId: roomId,
      expected: 'ROOM_RESUMED',
    );
    final reply = _parseJoin(body, roomId);
    if (reply.selfParticipantId != participantId) {
      throw const ApiException('INVALID_RESPONSE');
    }
    return reply;
  }

  /// Rời phòng hoặc đóng phòng (`LEAVE_ROOM` -> `ROOM_LEFT`).
  /// Host chọn `closeRoom: true` để đóng phòng, hoặc `closeRoom: false` kèm
  /// `successorParticipantId` để chuyển quyền chủ phòng.
  Future<void> leaveRoom({
    required String roomId,
    bool? closeRoom,
    String? successorParticipantId,
  }) async {
    final payload = <String, dynamic>{
      'closeRoom': ?closeRoom,
      'successorParticipantId': ?successorParticipantId,
    };
    await _signal.request(
      'LEAVE_ROOM',
      payload,
      roomId: roomId,
      expected: 'ROOM_LEFT',
    );
  }

  /// Lấy toàn bộ snapshot phòng (`GET_ROOM {}` -> `ROOM_SNAPSHOT`).
  Future<Room> getRoom(String roomId) async {
    final body = await _signal.request(
      'GET_ROOM',
      const {},
      roomId: roomId,
      expected: 'ROOM_SNAPSHOT',
    );
    return _parse(() {
      final raw = body['room'];
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Missing room snapshot');
      }
      final room = Room.fromJson(raw);
      if (room.roomId != roomId) throw const ApiException('INVALID_RESPONSE');
      return room;
    });
  }

  /// Cập nhật trạng thái yêu cầu bật/tắt mic, camera và chia sẻ màn hình (`SET_MEDIA_STATE`).
  /// Phải gửi đủ 3 trường vì server mặc định `false` cho trường bị thiếu.
  Future<Map<String, dynamic>> setMediaState({
    required String roomId,
    required bool mic,
    required bool camera,
    bool share = false,
    int? sinceRevision,
  }) {
    return _signal.request(
      'SET_MEDIA_STATE',
      <String, dynamic>{
        'mic': mic,
        'camera': camera,
        'share': share,
        'sinceRevision': ?sinceRevision,
      },
      roomId: roomId,
      expected: 'ROOM_SNAPSHOT',
    );
  }

  /// Chủ phòng cấp hoặc thu hồi quyền dùng nhãn dán của thành viên (`SET_STICKERS`).
  Future<Map<String, dynamic>> setStickers({
    required String roomId,
    required String targetParticipantId,
    required bool allowed,
    int? sinceRevision,
  }) {
    return _signal.request(
      'SET_STICKERS',
      <String, dynamic>{
        'targetParticipantId': targetParticipantId,
        'allowed': allowed,
        'sinceRevision': ?sinceRevision,
      },
      roomId: roomId,
      expected: 'ROOM_SNAPSHOT',
    );
  }

  /// Chủ phòng chuyển quyền điều phối cho thành viên khác ngay trong cuộc họp (`TRANSFER_HOST`).
  Future<Map<String, dynamic>> transferHost({
    required String roomId,
    required String targetParticipantId,
    int? sinceRevision,
  }) {
    return _signal.request(
      'TRANSFER_HOST',
      <String, dynamic>{
        'targetParticipantId': targetParticipantId,
        'sinceRevision': ?sinceRevision,
      },
      roomId: roomId,
      expected: 'ROOM_SNAPSHOT',
    );
  }

  /// Chủ phòng khóa hoặc mở khóa phòng (`SET_LOCKED`).
  Future<Map<String, dynamic>> setLocked({
    required String roomId,
    required bool locked,
    int? sinceRevision,
  }) {
    return _signal.request(
      'SET_LOCKED',
      <String, dynamic>{'locked': locked, 'sinceRevision': ?sinceRevision},
      roomId: roomId,
      expected: 'ROOM_SNAPSHOT',
    );
  }

  Future<Map<String, dynamic>> kick({
    required String roomId,
    required String targetParticipantId,
    required int sinceRevision,
  }) async {
    final body = await request(roomId, 'KICK', {
      'targetParticipantId': targetParticipantId,
      'sinceRevision': sinceRevision,
    }, 'PARTICIPANT_KICKED');
    if (body['ok'] != true) throw const ApiException('INVALID_RESPONSE');
    return body;
  }

  Future<Map<String, dynamic>> stopPublish({
    required String kind,
    required String roomId,
    required String targetParticipantId,
    required int sinceRevision,
  }) => request(roomId, 'STOP_PUBLISH', {
    'targetParticipantId': targetParticipantId,
    'kind': kind,
    'sinceRevision': sinceRevision,
  }, 'ROOM_SNAPSHOT');

  Future<AdmissionState> getAdmissionView(String roomId) async {
    final body = await request(
      roomId,
      'GET_ADMISSION_VIEW',
      const {},
      'ADMISSION_VIEW',
    );
    return _parseAdmission(roomId, body);
  }

  StreamSubscription<SignalEvent> onAdmissionChanged(
    String roomId,
    void Function(AdmissionState) onChanged, {
    required void Function(ApiException) onParseError,
  }) => _signal.onEvent('ADMISSION_CHANGED', (event) {
    try {
      onChanged(_parseAdmission(roomId, event.body));
    } on ApiException catch (error) {
      onParseError(error);
    }
  }, roomId: roomId);

  static AdmissionState _parseAdmission(
    String roomId,
    Map<String, dynamic> body,
  ) => _parse(() {
    final view = AdmissionState.fromJson(
      body['admission'] as Map<String, dynamic>,
    );
    if (view.roomId != roomId) throw const ApiException('INVALID_RESPONSE');
    if (!view.state.success) throw ApiException(view.state.code);
    if (view.state.room == null) throw const ApiException('INVALID_RESPONSE');
    return view;
  });

  /// Xác nhận đã nhận quyết định duyệt (`ADMISSION_ACK`).
  Future<void> ackAdmission({
    required String roomId,
    required String decisionId,
  }) async {
    await _signal.request('ADMISSION_ACK', {
      'decisionId': decisionId,
    }, roomId: roomId);
  }

  /// Truy vấn lại trạng thái chờ duyệt (`ADMISSION_STATUS {}`).
  Future<AdmissionStatusReply> admissionStatus(String roomId) async {
    final body = await _signal.request(
      'ADMISSION_STATUS',
      const {},
      roomId: roomId,
    );
    return _parse(() => AdmissionStatusReply.fromJson(body));
  }

  /// Lắng nghe các sự kiện delta thành viên/phòng trong đúng [roomId].
  List<StreamSubscription<SignalEvent>> onRoomDeltas(
    String roomId,
    void Function(RoomDelta delta) onDelta, {
    void Function(Object error)? onParseError,
  }) {
    const types = [
      'PARTICIPANT_JOINED',
      'PARTICIPANT_LEFT',
      'PARTICIPANT_STATE',
      'ROOM_STATE',
    ];
    return [
      for (final type in types)
        _signal.onEvent(type, (event) {
          try {
            final raw = event.body['delta'];
            if (raw is! Map<String, dynamic>) {
              throw const FormatException('Missing room delta');
            }
            onDelta(RoomDelta.fromJson(raw));
          } catch (e) {
            onParseError?.call(e);
          }
        }, roomId: roomId),
    ];
  }

  StreamSubscription<SignalEvent> onRoomJoined(
    String roomId,
    void Function(RoomJoinReply reply) onJoined, {
    void Function(Object error)? onParseError,
  }) {
    return _signal.onEvent('ROOM_JOINED', (event) {
      try {
        onJoined(_parseJoin(event.body, roomId));
      } catch (e) {
        onParseError?.call(e);
      }
    }, roomId: roomId);
  }

  List<StreamSubscription<SignalEvent>> onRoomEnded(
    String roomId,
    void Function(SignalEvent) onEnded,
  ) => [
    _signal.onEvent('ROOM_CLOSED', onEnded, roomId: roomId),
    _signal.onEvent('ROOM_LEFT', onEnded, roomId: roomId),
  ];

  StreamSubscription<SignalEvent> onAdmissionDecision(
    String roomId,
    void Function(AdmissionDecision decision) onDecision, {
    void Function(Object error)? onParseError,
  }) {
    return _signal.onEvent('ADMISSION_DECISION', (event) {
      try {
        onDecision(AdmissionDecision.fromJson(event.body));
      } catch (e) {
        onParseError?.call(e);
      }
    }, roomId: roomId);
  }

  StreamSubscription<SignalEvent> onAdmissionRejected(
    String roomId,
    void Function() onRejected,
  ) => _signal.onEvent(
    'ADMISSION_REJECTED',
    (_) => onRejected(),
    roomId: roomId,
  );

  StreamSubscription<SignalEvent> onAdmissionExpired(
    String roomId,
    void Function() onExpired,
  ) => _signal.onEvent('ADMISSION_EXPIRED', (_) => onExpired(), roomId: roomId);

  static RoomJoinReply _parseJoin(Map<String, dynamic> body, String roomId) {
    return _parse(() {
      final raw = body['join'];
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Missing join object');
      }
      final reply = RoomJoinReply.fromJson(raw);
      if (reply.room.roomId != roomId) {
        throw const ApiException('INVALID_RESPONSE');
      }
      return reply;
    });
  }

  static T _parse<T>(T Function() parser) {
    try {
      return parser();
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    }
  }
}
