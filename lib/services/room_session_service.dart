import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/connection_state.dart';
import '../api/meeting_api.dart';
import '../api/room_api.dart';
import '../api/signaling_client.dart';
import '../model/participant.dart';
import '../model/room.dart';
import 'session_service.dart';

/// Trạng thái phiên phòng hiện tại trên client.
enum RoomSessionPhase {
  idle,
  created,
  joining,
  waitingApproval,
  joined,
  reconnecting,
  leaving,
  closed,
}

/// Quản lý phòng đang hoạt động hoặc đang chờ duyệt dùng chung qua [HomeScope].
/// Chỉ giữ PIN trong bộ nhớ của phiên hiện tại, không lưu xuống thiết bị.
final class RoomSessionService extends ChangeNotifier {
  RoomSessionService({
    required SessionService session,
    RoomApi? roomApi,
    MeetingApi? meetingApi,
    SignalGateway? signal,
  }) : _session = session,
       _signal = signal ?? session.signal,
       _roomApi =
           roomApi ?? RoomApi(api: session.api, signal: signal ?? session.signal),
       _meetingApi =
           meetingApi ??
           MeetingApi.fromSignal(
             signal: signal ?? session.signal,
             session: session,
           ) {
    _session.addListener(_onSessionChanged);
    _signalSub = _signal.states.listen(_onSignalState);
  }

  final SessionService _session;
  final SignalGateway _signal;

  SessionService get session => _session;
  SignalGateway get signal => _signal;
  final RoomApi _roomApi;
  final MeetingApi _meetingApi;
  late final StreamSubscription<ServerConnectionState> _signalSub;
  final List<StreamSubscription<SignalEvent>> _roomSubs = [];

  RoomSessionPhase _phase = RoomSessionPhase.idle;
  Room? _room;
  RoomPreview? _pendingPreview;
  String? _selfParticipantId;
  String? _activePin;
  String? _pendingRoomId;
  ApiException? _lastError;
  bool _closedByHost = false;
  bool _disposed = false;
  int _generation = 0;
  bool _syncingSnapshot = false;

  RoomSessionPhase get phase => _phase;
  Room? get room => _room;
  RoomPreview? get pendingPreview => _pendingPreview;
  String? get selfParticipantId => _selfParticipantId;

  /// PIN chỉ giữ trong bộ nhớ của phiên này để host xem/sao chép ở Phòng chờ.
  String? get activePin => _activePin;
  ApiException? get lastError => _lastError;
  bool get closedByHost => _phase == RoomSessionPhase.closed && _closedByHost;

  bool get inRoom =>
      (_phase == RoomSessionPhase.joined ||
          _phase == RoomSessionPhase.reconnecting) &&
      _room != null &&
      _selfParticipantId != null;

  bool get isWaitingApproval => _phase == RoomSessionPhase.waitingApproval;

  bool get isHost =>
      _selfParticipantId != null &&
      _room?.hostParticipantId == _selfParticipantId;

  List<Participant> get participants =>
      List.unmodifiable(_room?.participants ?? const []);

  Participant? get selfParticipant =>
      (_room?.participants ?? const [])
          .where((p) => p.participantId == _selfParticipantId)
          .firstOrNull;

  /// Danh sách thành viên khác (không bao gồm bản thân) để chuyển chủ phòng.
  List<Participant> get otherParticipants => List.unmodifiable(
    (_room?.participants ?? const []).where(
      (p) => p.participantId != _selfParticipantId,
    ),
  );

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _onSessionChanged() {
    if (_disposed) return;
    if (!_session.signedIn && _phase != RoomSessionPhase.idle) {
      clear();
    }
  }

  void _onSignalState(ServerConnectionState state) {
    if (_disposed) return;
    if (state == ServerConnectionState.reconnecting ||
        state == ServerConnectionState.disconnected) {
      if (_phase == RoomSessionPhase.joined &&
          _room != null &&
          _selfParticipantId != null) {
        _phase = RoomSessionPhase.reconnecting;
        _publish();
      }
      return;
    }
    if (state == ServerConnectionState.connected &&
        _phase == RoomSessionPhase.reconnecting &&
        _room != null &&
        _selfParticipantId != null) {
      unawaited(resumeRoom());
    }
  }

  /// Gắn phòng vừa tạo (HTTPS `CREATE_ROOM`) trước khi gọi WSS `JOIN_ROOM`.
  void attachCreatedRoom(Room room, {String? pin}) {
    _clearSubscriptions();
    _generation++;
    _room = room;
    _pendingPreview = null;
    _pendingRoomId = room.roomId;
    _selfParticipantId = null;
    _activePin = (pin != null && pin.isNotEmpty) ? pin : null;
    _lastError = null;
    _phase = RoomSessionPhase.created;
    _publish();
  }

  /// Tra cứu phòng theo mã mời (`LOOKUP_ROOM`).
  Future<RoomPreview> lookupRoom({
    required String joinCode,
    String pin = '',
    String? invitationId,
  }) async {
    _lastError = null;
    try {
      final preview = await _roomApi.lookupRoom(
        joinCode: joinCode,
        pin: pin,
        invitationId: invitationId,
      );
      if (!inRoom) {
        _clearSubscriptions();
        _room = null;
        _selfParticipantId = null;
        _phase = RoomSessionPhase.idle;
      }
      _pendingPreview = preview;
      _pendingRoomId = preview.roomId;
      _activePin = pin.isNotEmpty ? pin : null;
      _publish();
      return preview;
    } on ApiException catch (e) {
      _lastError = e;
      _publish();
      rethrow;
    }
  }

  /// Tham gia phòng qua WSS `JOIN_ROOM`.
  /// Nếu máy chủ trả `APPROVAL_PENDING`, chuyển sang [RoomSessionPhase.waitingApproval]
  /// và trả về `null` (không ném lỗi).
  Future<RoomJoinReply?> joinRoom({
    required String roomId,
    required String joinCode,
    String pin = '',
    bool mic = false,
    bool camera = true,
    String? invitationId,
  }) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    final gen = ++_generation;
    _pendingRoomId = roomId;
    if (pin.isNotEmpty) _activePin = pin;
    _lastError = null;
    _phase = RoomSessionPhase.joining;
    _publish();

    try {
      final reply = await _meetingApi.joinRoom(
        roomId: roomId,
        joinCode: joinCode,
        pin: pin,
        mic: mic,
        camera: camera,
        invitationId: invitationId,
      );
      if (_disposed || gen != _generation) return null;
      _activateJoined(reply);
      return reply;
    } on ApiException catch (e) {
      if (_disposed || gen != _generation) return null;
      if (e.code == 'APPROVAL_PENDING') {
        _phase = RoomSessionPhase.waitingApproval;
        _lastError = null;
        _subscribeAdmission(roomId, gen);
        _publish();
        return null;
      }
      _lastError = e;
      _phase = _room != null ? RoomSessionPhase.created : RoomSessionPhase.idle;
      _publish();
      rethrow;
    }
  }

  /// Khôi phục phòng sau khi mất mạng tạm thời (`RESUME_ROOM`).
  Future<RoomJoinReply?> resumeRoom() async {
    if (_disposed) return null;
    final currentRoom = _room;
    final selfId = _selfParticipantId;
    if (currentRoom == null || selfId == null) return null;

    final gen = _generation;
    _phase = RoomSessionPhase.reconnecting;
    _publish();

    try {
      final reply = await _meetingApi.resumeRoom(
        roomId: currentRoom.roomId,
        participantId: selfId,
      );
      if (_disposed || gen != _generation) return null;
      _activateJoined(reply);
      return reply;
    } on ApiException catch (e) {
      if (_disposed || gen != _generation) return null;
      _lastError = e;
      if (e.sessionInvalid ||
          e.code == 'RECONNECT_EXPIRED' ||
          e.code == 'ROOM_CLOSED' ||
          e.code == 'ROOM_NOT_ACTIVE' ||
          e.code == 'NOT_A_MEMBER' ||
          e.code == 'ROOM_NOT_FOUND') {
        _endSession(RoomSessionPhase.closed, error: e);
      } else {
        _publish();
      }
      return null;
    }
  }

  /// Hỏi lại trạng thái chờ duyệt (`ADMISSION_STATUS`).
  Future<AdmissionStatusReply?> checkAdmissionStatus() async {
    final roomId = _pendingRoomId;
    if (_disposed || roomId == null || _phase != RoomSessionPhase.waitingApproval) {
      return null;
    }
    final gen = _generation;
    final reply = await _meetingApi.admissionStatus(roomId);
    if (_disposed || gen != _generation) return null;
    if (reply.join != null) {
      _activateJoined(reply.join!);
    } else if (!reply.pending && !reply.approved) {
      _endSession(
        RoomSessionPhase.closed,
        error: ApiException(reply.code ?? 'ADMISSION_REJECTED'),
      );
    }
    return reply;
  }

  /// Đồng bộ lựa chọn mic/camera lên máy chủ khi đã ở trong phòng (`SET_MEDIA_STATE`).
  Future<void> updateMediaState({
    required bool mic,
    required bool camera,
    bool share = false,
  }) async {
    final current = _room;
    if (_disposed || !inRoom || current == null || !_signal.connected) return;
    final gen = _generation;
    final body = await _meetingApi.setMediaState(
      roomId: current.roomId,
      mic: mic,
      camera: camera,
      share: share,
      sinceRevision: current.revision,
    );
    _applySnapshotReply(body, gen);
  }

  /// Chủ phòng bật hoặc tắt quyền nhãn dán của một thành viên (`SET_STICKERS`).
  Future<void> setStickers({
    required String targetParticipantId,
    required bool allowed,
  }) async {
    final current = _room;
    if (_disposed || !inRoom || !isHost || current == null || !_signal.connected) {
      return;
    }
    final gen = _generation;
    final body = await _meetingApi.setStickers(
      roomId: current.roomId,
      targetParticipantId: targetParticipantId,
      allowed: allowed,
      sinceRevision: current.revision,
    );
    _applySnapshotReply(body, gen);
  }

  /// Chủ phòng chuyển quyền host cho một thành viên khác (`TRANSFER_HOST`).
  Future<void> transferHost(String targetParticipantId) async {
    final current = _room;
    if (_disposed || !inRoom || !isHost || current == null || !_signal.connected) {
      return;
    }
    final gen = _generation;
    final body = await _meetingApi.transferHost(
      roomId: current.roomId,
      targetParticipantId: targetParticipantId,
      sinceRevision: current.revision,
    );
    _applySnapshotReply(body, gen);
  }

  /// Chủ phòng khóa hoặc mở khóa phòng (`SET_LOCKED`).
  Future<void> setLocked(bool locked) async {
    final current = _room;
    if (_disposed || !inRoom || !isHost || current == null || !_signal.connected) {
      return;
    }
    final gen = _generation;
    final body = await _meetingApi.setLocked(
      roomId: current.roomId,
      locked: locked,
      sinceRevision: current.revision,
    );
    _applySnapshotReply(body, gen);
  }

  void _applySnapshotReply(Map<String, dynamic> body, int gen) {
    if (_disposed || gen != _generation) return;
    final rawRoom = body['room'];
    if (rawRoom is Map<String, dynamic>) {
      final next = Room.fromJson(rawRoom);
      if (_room == null || next.revision >= _room!.revision) {
        _room = next;
        _publish();
      }
      return;
    }
    final rawDelta = body['delta'];
    if (rawDelta is Map<String, dynamic>) {
      _applyDelta(RoomDelta.fromJson(rawDelta), gen);
    }
  }

  /// Rời phòng hoặc hủy chờ duyệt (`LEAVE_ROOM`).
  Future<void> leaveRoom({
    bool? closeRoom,
    String? successorParticipantId,
  }) async {
    if (_disposed) return;
    final roomId = _room?.roomId ?? _pendingRoomId;
    final shouldNotifyServer =
        roomId != null &&
        (_phase == RoomSessionPhase.joined ||
            _phase == RoomSessionPhase.reconnecting ||
            _phase == RoomSessionPhase.waitingApproval);

    _generation++;
    _clearSubscriptions();
    _phase = RoomSessionPhase.leaving;
    _lastError = null;
    _publish();

    try {
      if (shouldNotifyServer && _signal.connected) {
        await _meetingApi.leaveRoom(
          roomId: roomId,
          closeRoom: closeRoom,
          successorParticipantId: successorParticipantId,
        );
      }
    } finally {
      if (!_disposed) {
        clear();
      }
    }
  }

  /// Xóa sạch trạng thái phòng cục bộ.
  void clear() => _endSession(RoomSessionPhase.idle);

  void _activateJoined(RoomJoinReply reply) {
    _clearSubscriptions();
    _room = reply.room;
    _pendingPreview = null;
    _pendingRoomId = reply.room.roomId;
    _selfParticipantId = reply.selfParticipantId;
    _lastError = null;
    _phase = RoomSessionPhase.joined;
    _subscribeActiveRoom(reply.room.roomId, _generation);
    _publish();
  }

  void _subscribeActiveRoom(String roomId, int gen) {
    _roomSubs.addAll(
      _meetingApi.onRoomDeltas(roomId, (delta) {
        if (_disposed || gen != _generation) return;
        _applyDelta(delta, gen);
      }),
    );
    _roomSubs.add(
      _signal.onEvent('ROOM_SNAPSHOT', (event) {
        if (_disposed || gen != _generation) return;
        _applySnapshotReply(event.body, gen);
      }, roomId: roomId),
    );
    _subscribeRoomEnd(roomId, gen);
  }

  void _subscribeRoomEnd(String roomId, int gen) {
    _roomSubs.addAll(
      _meetingApi.onRoomEnded(roomId, (event) {
        if (_disposed || gen != _generation) return;
        final closed = event.type == 'ROOM_CLOSED';
        _endSession(
          RoomSessionPhase.closed,
          error: closed ? const ApiException('ROOM_CLOSED') : null,
          closedByHost: closed && event.body['reason'] == 'PHONG_DONG',
        );
      }),
    );
  }

  void _subscribeAdmission(String roomId, int gen) {
    _clearSubscriptions();
    _subscribeRoomEnd(roomId, gen);
    _roomSubs.add(
      _meetingApi.onAdmissionDecision(roomId, (decision) {
        if (_disposed || gen != _generation) return;
        unawaited(_handleAdmissionDecision(roomId, decision, gen));
      }),
    );
    _roomSubs.add(
      _meetingApi.onRoomJoined(roomId, (reply) {
        if (_disposed || gen != _generation) return;
        _activateJoined(reply);
      }),
    );
    _roomSubs.add(
      _meetingApi.onAdmissionRejected(roomId, () {
        if (_disposed || gen != _generation) return;
        _endSession(
          RoomSessionPhase.closed,
          error: const ApiException('ADMISSION_REJECTED'),
        );
      }),
    );
    _roomSubs.add(
      _meetingApi.onAdmissionExpired(roomId, () {
        if (_disposed || gen != _generation) return;
        _endSession(
          RoomSessionPhase.closed,
          error: const ApiException('ADMISSION_EXPIRED'),
        );
      }),
    );
  }

  Future<void> _handleAdmissionDecision(
    String roomId,
    AdmissionDecision decision,
    int gen,
  ) async {
    try {
      await _meetingApi.ackAdmission(
        roomId: roomId,
        decisionId: decision.decisionId,
      );
    } catch (_) {
      // Vẫn hỏi lại ADMISSION_STATUS để chốt kết quả.
    }
    if (_disposed || gen != _generation) return;
    if (!decision.approved) {
      _endSession(
        RoomSessionPhase.closed,
        error: const ApiException('ADMISSION_REJECTED'),
      );
      return;
    }
    try {
      await checkAdmissionStatus();
    } catch (_) {
      // Chờ push ROOM_JOINED nếu chưa kịp lấy status.
    }
  }

  void _applyDelta(RoomDelta delta, int gen) {
    final current = _room;
    if (current == null) return;
    if (delta.revision <= current.revision) return;
    if (!delta.follows(current)) {
      unawaited(_refreshRoomSnapshot(current.roomId, gen));
      return;
    }

    final updated = List<Participant>.from(current.participants);
    if (delta.removed != null) {
      updated.removeWhere((p) => p.participantId == delta.removed);
    }
    if (delta.member != null) {
      final index = updated.indexWhere(
        (p) => p.participantId == delta.member!.participantId,
      );
      if (index >= 0) {
        updated[index] = delta.member!;
      } else {
        updated.add(delta.member!);
      }
    }

    _room = Room.fromJson({
      ...current.toJson(),
      'revision': delta.revision,
      'hostParticipantId': delta.host ?? current.hostParticipantId,
      'locked': delta.locked ?? current.locked,
      'participants': updated.map((p) => p.toJson()).toList(),
    });
    _publish();
  }

  Future<void> _refreshRoomSnapshot(String roomId, int gen) async {
    if (_syncingSnapshot) return;
    _syncingSnapshot = true;
    try {
      final snapshot = await _meetingApi.getRoom(roomId);
      if (_disposed || gen != _generation) return;
      _room = snapshot;
      _publish();
    } catch (_) {
      // Giữ trạng thái hiện tại, lần delta tiếp theo hoặc thao tác người dùng sẽ đồng bộ lại.
    } finally {
      _syncingSnapshot = false;
    }
  }

  void _endSession(
    RoomSessionPhase phase, {
    ApiException? error,
    bool closedByHost = false,
  }) {
    // Các phản hồi RESUME_ROOM hoặc snapshot của phiên vừa kết thúc đã hết hiệu lực.
    _generation++;
    _clearSubscriptions();
    _room = null;
    _pendingPreview = null;
    _pendingRoomId = null;
    _selfParticipantId = null;
    _activePin = null;
    _closedByHost = closedByHost;
    _lastError = error;
    _phase = phase;
    _publish();
  }

  void _clearSubscriptions() {
    for (final sub in _roomSubs) {
      unawaited(sub.cancel());
    }
    _roomSubs.clear();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    unawaited(_signalSub.cancel());
    _clearSubscriptions();
    super.dispose();
  }
}
