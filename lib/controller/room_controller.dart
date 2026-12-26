import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/notification_api.dart';
import '../api/room_api.dart';
import '../config.dart';
import '../model/room.dart';
import '../services/room_session_service.dart';
import '../services/session_service.dart';

/// Kết quả tổng hợp sau khi tạo phòng, vào phòng và gửi lời mời.
final class CreateRoomFlowResult {
  final Room room;
  final bool joined;
  final ApiException? joinError;
  final InviteResult? inviteResult;
  final ApiException? inviteError;
  final List<String> pendingEmails;

  const CreateRoomFlowResult({
    required this.room,
    required this.joined,
    this.joinError,
    this.inviteResult,
    this.inviteError,
    this.pendingEmails = const [],
  });
}

/// Kết quả sau khi tra cứu phòng thành công trên card Tham gia phòng.
final class JoinLookupResult {
  final RoomPreview preview;
  final String pin;
  final String? invitationId;

  const JoinLookupResult({
    required this.preview,
    required this.pin,
    this.invitationId,
  });
}

/// Kết quả khi người dùng nhấn 'Vào phòng' từ màn Xem trước camera.
enum EnterRoomOutcome { entered, waitingApproval }

/// Điều khiển form tạo phòng, tham gia phòng và luồng vào/rời phòng.
final class RoomController extends ChangeNotifier {
  RoomController({
    required this.session,
    required this._roomSession,
    RoomApi? roomApi,
    NotificationApi? notificationApi,
  }) : _config = session.api.config,
       _roomApi =
           roomApi ?? RoomApi(api: session.api, signal: _roomSession.signal),
       _notificationApi =
           notificationApi ?? NotificationApi(signal: session.signal);

  static const int maxInviteEmails = 100;
  static const int maxInviteChars = 8192;
  static final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final RegExp _pinPattern = RegExp(r'^\d{4,6}$');
  static final RegExp _codeChars = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  final SessionService session;
  final AppConfig _config;
  final RoomSessionService _roomSession;
  final RoomApi _roomApi;
  final NotificationApi _notificationApi;

  List<RoomTypeOption> _roomTypes = const [];
  bool _loadingTypes = false;
  bool _submitting = false;
  bool _inviting = false;
  ApiException? _joinError;
  InviteResult? _lastInviteResult;
  ApiException? _lastInviteError;
  List<String> _pendingEmails = const [];
  String? _pendingInvitationId;
  String? _idempotencyKey;
  String? _idempotencySignature;
  bool _disposed = false;

  RoomSessionService get roomSession => _roomSession;
  List<RoomTypeOption> get roomTypes => _roomTypes;
  bool get loadingTypes => _loadingTypes;
  bool get submitting => _submitting;
  bool get inviting => _inviting;
  ApiException? get joinError => _joinError;
  InviteResult? get lastInviteResult => _lastInviteResult;
  ApiException? get lastInviteError => _lastInviteError;
  List<String> get pendingEmails => _pendingEmails;

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  /// Tạo link tham gia phòng từ cấu hình server và mã phòng.
  String inviteLinkFor(String joinCode) => _config.roomInviteLink(joinCode);

  /// Tải danh sách loại phòng qua [RoomApi.roomTypes].
  Future<void> loadRoomTypes() async {
    if (_disposed || _loadingTypes) return;
    _loadingTypes = true;
    _publish();
    try {
      _roomTypes = await _roomApi.roomTypes();
    } finally {
      if (!_disposed) {
        _loadingTypes = false;
        _publish();
      }
    }
  }

  /// Trích xuất mã phòng từ chuỗi nhập (chấp nhận link `?room=MMR-...`,
  /// link `/j/MMR-...` hoặc mã `MMR-...` rời). Trả về `null` nếu không hợp lệ.
  static String? parseJoinCode(String rawInput) {
    final compact = rawInput.trim().replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty) return null;

    if (compact.contains('://') ||
        compact.contains('?') ||
        compact.contains('/')) {
      final candidate = compact.contains('://') ? compact : 'https://$compact';
      final uri = Uri.tryParse(candidate);
      if (uri != null) {
        final fromQuery = uri.queryParameters['room']?.trim();
        if (fromQuery != null &&
            fromQuery.isNotEmpty &&
            _codeChars.hasMatch(fromQuery)) {
          return fromQuery.toUpperCase();
        }
        if (uri.pathSegments.length == 2 &&
            uri.pathSegments.first.toLowerCase() == 'j') {
          final fromPath = uri.pathSegments.last.trim();
          if (_codeChars.hasMatch(fromPath)) {
            return fromPath.toUpperCase();
          }
        }
      }
      return null;
    }

    if (!_codeChars.hasMatch(compact)) return null;
    return compact.toUpperCase();
  }

  /// Kiểm tra lỗi máy chủ báo thiếu hoặc sai mã PIN để tự mở ô PIN trên card Tham gia.
  static bool isPinError(ApiException error) =>
      const {'INVALID_PIN', 'WRONG_PIN', 'PIN_REQUIRED'}.contains(error.code);

  /// Kiểm tra ô nhập mã hoặc liên kết phòng.
  static String? validateCodeOrLink(String raw) {
    if (raw.trim().isEmpty) {
      return 'Vui lòng nhập mã hoặc liên kết phòng.';
    }
    if (parseJoinCode(raw) == null) {
      return 'Mã hoặc liên kết phòng không hợp lệ.';
    }
    return null;
  }

  /// Kiểm tra định dạng email đơn lẻ.
  static bool isValidEmail(String raw) => _emailPattern.hasMatch(raw.trim());

  /// Kiểm tra tên phòng: bắt buộc, 1–100 ký tự sau khi trim.
  static String? validateName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Vui lòng nhập tên phòng.';
    if (trimmed.length > 100) return 'Tên phòng tối đa 100 ký tự.';
    return null;
  }

  /// Kiểm tra mã PIN: khi bật, chỉ gồm 4–6 chữ số (giữ nguyên số 0 đầu).
  static String? validatePin(String raw, {required bool requirePin}) {
    if (!requirePin) return null;
    if (!_pinPattern.hasMatch(raw)) {
      return 'PIN phải gồm từ 4 đến 6 chữ số.';
    }
    return null;
  }

  /// Kiểm tra danh sách email mời: hợp lệ, tối đa 100 địa chỉ, tối đa 8192 ký tự khi nối.
  static String? validateInviteEmails(List<String> emails) {
    if (emails.isEmpty) return null;
    if (emails.length > maxInviteEmails) {
      return 'Tối đa $maxInviteEmails địa chỉ email.';
    }
    for (final email in emails) {
      if (!isValidEmail(email)) {
        return 'Có địa chỉ email không hợp lệ. Vui lòng kiểm tra lại.';
      }
    }
    final joined = emails.join(', ');
    if (joined.length > maxInviteChars) {
      return 'Danh sách email vượt quá giới hạn $maxInviteChars ký tự.';
    }
    return null;
  }

  /// Chuẩn hóa và loại trùng danh sách email (không phân biệt hoa/thường).
  static List<String> normalizeEmails(Iterable<String> raw) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in raw) {
      final trimmed = item.trim();
      if (trimmed.isEmpty) continue;
      final key = trimmed.toLowerCase();
      if (seen.add(key)) {
        result.add(trimmed);
      }
    }
    return List.unmodifiable(result);
  }

  /// Thực hiện luồng Tạo phòng:
  /// 1. HTTPS `CREATE_ROOM` (nếu lỗi -> ném [ApiException] để giữ card mở).
  /// 2. WSS `JOIN_ROOM` với `mic: false, camera: false`.
  /// 3. Nếu vào thành công và có email -> WSS `INVITE_MEMBERS`.
  Future<CreateRoomFlowResult> createAndEnter({
    required String name,
    required String roomType,
    required bool requirePin,
    required String pin,
    List<String> inviteEmails = const [],
  }) async {
    final trimmedName = name.trim();
    final effectivePin = requirePin ? pin : '';
    final normalizedEmails = normalizeEmails(inviteEmails);

    if (validateName(trimmedName) != null ||
        validatePin(effectivePin, requirePin: requirePin) != null ||
        validateInviteEmails(normalizedEmails) != null) {
      throw const ApiException('VALIDATION_ERROR');
    }

    final capacity = roomType == 'PERSONAL' ? 2 : null;
    final signature = '$trimmedName|$effectivePin|$roomType|${capacity ?? ''}';
    if (_idempotencySignature != signature || _idempotencyKey == null) {
      _idempotencySignature = signature;
      _idempotencyKey = newId();
    }

    _submitting = true;
    _joinError = null;
    _lastInviteResult = null;
    _lastInviteError = null;
    _pendingEmails = const [];
    _pendingInvitationId = null;
    _publish();

    try {
      final request = CreateRoomRequest(
        name: trimmedName,
        pin: effectivePin,
        roomType: roomType,
        capacity: capacity,
        locked: false,
      );
      final createdRoom = await _roomApi.createRoom(
        request,
        idempotencyKey: _idempotencyKey,
      );

      _idempotencyKey = null;
      _idempotencySignature = null;

      _roomSession.attachCreatedRoom(
        createdRoom,
        pin: requirePin ? effectivePin : null,
      );

      bool joined = false;
      ApiException? joinErr;
      try {
        final reply = await _roomSession.joinRoom(
          roomId: createdRoom.roomId,
          joinCode: createdRoom.joinCode,
          pin: effectivePin,
          mic: false,
          camera: false,
        );
        joined = reply != null;
      } on ApiException catch (e) {
        joinErr = e;
      }

      _joinError = joinErr;

      InviteResult? inviteRes;
      ApiException? inviteErr;
      if (joined && normalizedEmails.isNotEmpty) {
        try {
          inviteRes = await _notificationApi.inviteMembers(
            roomId: _roomSession.room?.roomId ?? createdRoom.roomId,
            emails: normalizedEmails.join(', '),
          );
        } on ApiException catch (e) {
          inviteErr = e;
          _pendingEmails = normalizedEmails;
        }
      } else if (!joined && normalizedEmails.isNotEmpty) {
        _pendingEmails = normalizedEmails;
      }

      _lastInviteResult = inviteRes;
      _lastInviteError = inviteErr;
      _publish();

      return CreateRoomFlowResult(
        room: _roomSession.room ?? createdRoom,
        joined: joined,
        joinError: joinErr,
        inviteResult: inviteRes,
        inviteError: inviteErr,
        pendingEmails: _pendingEmails,
      );
    } finally {
      if (!_disposed) {
        _submitting = false;
        _publish();
      }
    }
  }

  /// Mở lại bằng mã mời và dùng danh tính phiên mới cho JOIN_ROOM.
  Future<Room> reopenRoom(String joinCode) => _roomApi.reopenRoom(joinCode);

  /// Tra cứu phòng từ card Tham gia (`LOOKUP_ROOM`) trước khi sang màn Xem trước camera.
  Future<JoinLookupResult> lookupForJoin({
    required String rawCodeOrLink,
    required bool requirePin,
    required String pin,
    String? invitationId,
  }) async {
    final code = parseJoinCode(rawCodeOrLink);
    final effectivePin = requirePin ? pin : '';
    if (code == null ||
        validatePin(effectivePin, requirePin: requirePin) != null) {
      throw const ApiException('VALIDATION_ERROR');
    }

    _submitting = true;
    _joinError = null;
    _pendingInvitationId = invitationId;
    _publish();

    try {
      final preview = await _roomSession.lookupRoom(
        joinCode: code,
        pin: effectivePin,
        invitationId: invitationId,
      );
      if (preview.locked) {
        throw const ApiException('ROOM_LOCKED');
      }
      if (preview.capacity > 0 &&
          preview.participantCount >= preview.capacity) {
        throw const ApiException('ROOM_FULL');
      }
      return JoinLookupResult(
        preview: preview,
        pin: effectivePin,
        invitationId: invitationId,
      );
    } finally {
      if (!_disposed) {
        _submitting = false;
        _publish();
      }
    }
  }

  /// Thực hiện bước nhấn 'Vào phòng' từ màn Xem trước camera:
  /// - Nếu đã ở trong phòng (chủ phòng vừa tạo): đồng bộ `SET_MEDIA_STATE {mic, camera}`.
  /// - Nếu chưa ở trong phòng (người tham gia hoặc chủ phòng bị hụt JOIN ban đầu):
  ///   gửi WSS `JOIN_ROOM {joinCode, pin, mic, camera}` (và tự gửi lời mời chờ nếu có).
  Future<EnterRoomOutcome> enterFromPreview({
    required bool mic,
    required bool camera,
  }) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');

    _submitting = true;
    _joinError = null;
    _publish();

    try {
      if (_roomSession.inRoom) {
        try {
          await _roomSession.updateMediaState(mic: mic, camera: camera);
        } catch (_) {
          // Không chặn mở giao diện phòng nếu lệnh cập nhật media gặp trễ.
        }
        return EnterRoomOutcome.entered;
      }

      final created = _roomSession.room;
      final preview = _roomSession.pendingPreview;
      final roomId = created?.roomId ?? preview?.roomId;
      final joinCode = created?.joinCode ?? preview?.joinCode;
      if (roomId == null || joinCode == null) {
        throw const ApiException('ROOM_NOT_FOUND');
      }

      final reply = await _roomSession.joinRoom(
        roomId: roomId,
        joinCode: joinCode,
        pin: _roomSession.activePin ?? '',
        mic: mic,
        camera: camera,
        invitationId: _pendingInvitationId,
      );

      if (reply != null) {
        if (_pendingEmails.isNotEmpty) {
          final emails = _pendingEmails;
          _pendingEmails = const [];
          await inviteMore(emails);
        }
        return EnterRoomOutcome.entered;
      }
      if (_roomSession.isWaitingApproval) {
        return EnterRoomOutcome.waitingApproval;
      }
      throw const ApiException('SERVER_ERROR');
    } on ApiException catch (e) {
      _joinError = e;
      _publish();
      rethrow;
    } finally {
      if (!_disposed) {
        _submitting = false;
        _publish();
      }
    }
  }

  /// Hủy yêu cầu đang chờ chủ phòng phê duyệt (`LEAVE_ROOM`).
  Future<void> cancelApprovalWait() async {
    if (!_roomSession.isWaitingApproval) return;
    await _roomSession.leaveRoom();
  }

  /// Thử `JOIN_ROOM` lại nếu bước vào phòng sau khi tạo bị lỗi.
  Future<bool> retryJoin({bool mic = false, bool camera = false}) async {
    final room = _roomSession.room;
    if (_disposed || room == null || _submitting) return false;

    _submitting = true;
    _joinError = null;
    _publish();

    try {
      final reply = await _roomSession.joinRoom(
        roomId: room.roomId,
        joinCode: room.joinCode,
        pin: _roomSession.activePin ?? '',
        mic: mic,
        camera: camera,
      );
      final joined = reply != null;
      if (joined && _pendingEmails.isNotEmpty) {
        final emails = _pendingEmails;
        _pendingEmails = const [];
        await inviteMore(emails);
      }
      return joined;
    } on ApiException catch (e) {
      _joinError = e;
      _publish();
      return false;
    } finally {
      if (!_disposed) {
        _submitting = false;
        _publish();
      }
    }
  }

  /// Gửi lời mời thêm thành viên khi host đã ở trong phòng.
  Future<InviteResult?> inviteMore(List<String> rawEmails) async {
    final room = _roomSession.room;
    if (_disposed || room == null || !_roomSession.inRoom || _inviting) {
      return null;
    }
    final normalized = normalizeEmails(rawEmails);
    if (validateInviteEmails(normalized) != null || normalized.isEmpty) {
      _lastInviteError = const ApiException('VALIDATION_ERROR');
      _publish();
      return null;
    }

    _inviting = true;
    _lastInviteError = null;
    _publish();

    try {
      final result = await _notificationApi.inviteMembers(
        roomId: room.roomId,
        emails: normalized.join(', '),
      );
      _lastInviteResult = result;
      _lastInviteError = null;
      _publish();
      return result;
    } on ApiException catch (e) {
      _lastInviteError = e;
      _publish();
      return null;
    } finally {
      if (!_disposed) {
        _inviting = false;
        _publish();
      }
    }
  }

  /// Rời phòng hoặc đóng phòng hiện tại.
  Future<void> leaveRoom({bool? closeRoom, String? successorParticipantId}) =>
      _roomSession.leaveRoom(
        closeRoom: closeRoom,
        successorParticipantId: successorParticipantId,
      );

  /// Chuyển mã lỗi API thành thông báo tiếng Việt thân thiện cho người dùng.
  static String errorMessage(ApiException error) => switch (error.code) {
    'HOST_REQUIRED' ||
    'NOT_HOST' => 'Chỉ chủ phòng mới có thể thực hiện thao tác này.',
    'PARTICIPANT_NOT_FOUND' ||
    'TARGET_NOT_FOUND' => 'Thành viên này đã rời phòng.',
    'NOT_IN_ROOM' ||
    'NOT_A_MEMBER' => 'Bạn không còn là thành viên của phòng họp.',
    'RATE_LIMIT' ||
    'HTTP_429' => 'Bạn thao tác quá nhanh. Vui lòng thử lại sau ít phút.',
    'PIN_RATE_LIMIT' =>
      'Bạn đã thử PIN quá nhiều lần. Vui lòng chờ rồi thử lại.',
    'VALIDATION_ERROR' => 'Thông tin phòng chưa hợp lệ. Vui lòng kiểm tra lại.',
    'ROOM_LOCKED' => 'Phòng hiện đang khóa.',
    'ROOM_FULL' => 'Phòng đã đạt giới hạn số người tham gia.',
    'ROOM_CLOSED' => 'Phòng đã đóng.',
    'BI_MOI_RA' => 'Chủ phòng đã mời bạn rời cuộc họp.',
    'ROOM_NOT_FOUND' ||
    'INVALID_ROOM' => 'Không tìm thấy phòng họp. Kiểm tra lại mã phòng.',
    'ROOM_NOT_STARTED' ||
    'ROOM_NOT_ACTIVE' => 'Phòng họp hiện chưa bắt đầu hoặc đã kết thúc.',
    'ROOM_CLEANING' =>
      'Phòng đang được dọn dẹp. Vui lòng thử lại sau giây lát.',
    'ROOM_TAB_LIMIT' => 'Bạn đã mở tối đa số phòng cho phép cùng lúc.',
    'QUEUE_FULL' => 'Hàng chờ duyệt của phòng đã đầy. Vui lòng thử lại sau.',
    'ADMISSION_REJECTED' => 'Chủ phòng đã từ chối yêu cầu tham gia của bạn.',
    'ADMISSION_EXPIRED' => 'Yêu cầu chờ duyệt đã hết hạn.',
    'INVITATION_EXPIRED' => 'Lời mời tham gia phòng đã hết hạn.',
    'INVALID_PIN' ||
    'WRONG_PIN' => 'Mã PIN chưa chính xác hoặc phòng yêu cầu mã PIN.',
    'PIN_REQUIRED' => 'Phòng này yêu cầu mã PIN để tham gia.',
    'SERVER_CAPACITY' => 'Máy chủ đang quá tải. Vui lòng thử lại sau.',
    'MAINTENANCE' => 'Hệ thống đang bảo trì. Vui lòng thử lại sau.',
    'CONNECTION_CLOSED' =>
      'Kết nối máy chủ tạm gián đoạn. Vui lòng kiểm tra mạng và thử lại.',
    'TIMEOUT' => 'Máy chủ chưa phản hồi kịp. Vui lòng thử lại.',
    'NETWORK_ERROR' =>
      'Không kết nối được với máy chủ. Kiểm tra mạng và thử lại.',
    'TLS_ERROR' => 'Không xác minh được chứng chỉ của máy chủ.',
    'SESSION_INVALID' ||
    'SESSION_EXPIRED' ||
    'SESSION_REVOKED' => 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
    _ =>
      error.message.isNotEmpty
          ? error.message
          : 'Không thể hoàn tất thao tác (${error.code}).',
  };

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
