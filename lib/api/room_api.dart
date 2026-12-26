import 'dart:async';

import '../config.dart';
import '../model/room.dart';
import '../model/user.dart';
import 'api_client.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// Mô tả một loại phòng họp hiển thị trên giao diện tạo phòng.
/// Backend hiện định nghĩa `roomType` là enum cố định; sau này có endpoint
/// danh mục loại phòng thì chỉ cần thay phần thân [RoomApi.roomTypes].
final class RoomTypeOption {
  final String code;
  final String label;
  final int colorValue;

  const RoomTypeOption({
    required this.code,
    required this.label,
    required this.colorValue,
  });
}

/// Giao tiếp sảnh, danh mục loại phòng, tạo/tra cứu/mở lại phòng
/// (HTTPS `/api/v1/rooms` và WSS `ROOM_CATALOG_*`, `REOPEN_ROOM`).
final class RoomApi {
  RoomApi({required this._api, required this._signal});

  final ApiClient _api;
  final SignalGateway _signal;

  static const List<RoomTypeOption> _defaultRoomTypes = [
    RoomTypeOption(code: 'MEETING', label: 'Họp nhóm', colorValue: 0xFF3B82F6),
    RoomTypeOption(
      code: 'PERSONAL',
      label: 'Cá nhân (2 người)',
      colorValue: 0xFF10B981,
    ),
    RoomTypeOption(code: 'SOCIAL', label: 'Giải trí', colorValue: 0xFFEC4899),
    RoomTypeOption(code: 'CLASSROOM', label: 'Lớp học', colorValue: 0xFF8B5CF6),
    RoomTypeOption(code: 'WEBINAR', label: 'Hội thảo', colorValue: 0xFFF59E0B),
  ];

  /// Trả về danh sách loại phòng theo enum OpenAPI hiện tại.
  Future<List<RoomTypeOption>> roomTypes() async =>
      List<RoomTypeOption>.unmodifiable(_defaultRoomTypes);

  /// Lấy trang đầu danh sách phòng qua HTTPS (`GET /api/v1/rooms`).
  Future<AuthResponse> listRooms() async {
    final data = await _api.get('rooms');
    return _parse(() => AuthResponse.fromJson(data));
  }

  /// Tạo phòng mới qua HTTPS (`POST /api/v1/rooms` với `action: CREATE_ROOM`).
  /// Giữ nguyên [idempotencyKey] khi thử lại cùng một ý định tạo phòng.
  Future<Room> createRoom(
    CreateRoomRequest request, {
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? newId();
    final data = await _api.post(
      'rooms',
      data: request.toJson(),
      requestId: key,
    );
    return _parse(() {
      final raw = data['room'];
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Missing room object');
      }
      return Room.fromJson(raw);
    });
  }

  /// Tra cứu phòng theo mã mời qua HTTPS (`POST /api/v1/rooms` với `LOOKUP_ROOM`).
  /// Gửi `pin: ""` khi không dùng PIN.
  Future<RoomPreview> lookupRoom({
    required String joinCode,
    String pin = '',
    String? invitationId,
  }) async {
    final payload = <String, dynamic>{
      'action': 'LOOKUP_ROOM',
      'joinCode': joinCode,
      'pin': pin,
      'invitationId': ?invitationId,
    };
    final data = await _api.post('rooms', data: payload);
    return _parse(() {
      final raw = data['preview'];
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Missing preview object');
      }
      return RoomPreview.fromJson(raw);
    });
  }

  Future<void> setApproval({
    required int roomId,
    required String ticket,
    required bool approval,
  }) => _roomControl(roomId, ticket, {
    'action': 'ROOM_SETTINGS',
    'approval': approval,
  });

  Future<void> decideAdmission({
    required int roomId,
    required String ticket,
    required int userId,
    required bool approve,
  }) => _roomControl(roomId, ticket, {
    'action': approve ? 'ROOM_PENDING_APPROVE' : 'ROOM_PENDING_REJECT',
    'target': userId,
  });

  // ACK không có version, không dùng danh sách trong đó để thay trạng thái WSS.
  Future<void> _roomControl(
    int roomId,
    String ticket,
    Map<String, dynamic> action,
  ) async {
    final data = await _api.post(
      'room-control',
      data: {
        ...action,
        'roomId': roomId,
        'ticket': ticket,
        'omitMembers': true,
      },
    );
    final response = _parse(() => RoomResponse.fromJson(data));
    if (!response.success) throw ApiException(response.code);
    if (response.room != null && response.room!.id != roomId) {
      throw const ApiException('INVALID_RESPONSE');
    }
  }

  /// Mở lại phòng cũ qua WSS (`REOPEN_ROOM` -> `ROOM_REOPENED`).
  Future<Room> reopenRoom(String joinCode) async {
    final body = await _signal.request('REOPEN_ROOM', {
      'joinCode': joinCode,
    }, expected: 'ROOM_REOPENED');
    return _parse(() {
      final raw = body['room'];
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Missing reopened room');
      }
      return Room.fromJson(raw);
    });
  }

  /// Đăng ký theo dõi danh sách phòng thời gian thực qua WSS (`ROOM_CATALOG_WATCH`).
  Future<RoomCatalog> watchCatalog({
    String? watchId,
    int limit = 20,
    bool recent = true,
    List<int>? roomIds,
  }) async {
    final clampedLimit = limit.clamp(3, 200);
    final payload = <String, dynamic>{
      if (watchId != null && watchId.isNotEmpty) 'watchId': watchId,
      'limit': clampedLimit,
      'recent': recent,
      if (roomIds != null && roomIds.isNotEmpty)
        'roomIds': roomIds.take(100).toList(growable: false),
    };
    final body = await _signal.request(
      'ROOM_CATALOG_WATCH',
      payload,
      expected: 'ROOM_CATALOG_SNAPSHOT',
    );
    return _parse(() => RoomCatalog.fromJson(body));
  }

  /// Hủy đăng ký theo dõi sảnh hiện tại qua WSS (`ROOM_CATALOG_UNWATCH`).
  Future<void> unwatchCatalog() async {
    await _signal.request(
      'ROOM_CATALOG_UNWATCH',
      const {},
      expected: 'ROOM_CATALOG_UNWATCHED',
    );
  }

  /// Lắng nghe sự kiện đẩy `ROOM_CATALOG_CHANGED` trên WSS.
  StreamSubscription<SignalEvent> onCatalogChanged(
    void Function(RoomCatalog catalog) onCatalog, {
    void Function(Object error)? onParseError,
  }) {
    return _signal.onEvent('ROOM_CATALOG_CHANGED', (event) {
      try {
        onCatalog(RoomCatalog.fromJson(event.body));
      } catch (e) {
        onParseError?.call(e);
      }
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
