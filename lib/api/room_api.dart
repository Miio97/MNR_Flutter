import 'dart:async';

import '../model/room.dart';
import '../model/user.dart';
import 'api_client.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// Giao tiếp sảnh và danh sách phòng (HTTPS GET /api/v1/rooms và WSS ROOM_CATALOG_*).
final class RoomApi {
  RoomApi({required this._api, required this._signal});

  final ApiClient _api;
  final SignalingClient _signal;

  /// Lấy trang đầu danh sách phòng qua HTTPS (`GET /api/v1/rooms`).
  Future<AuthResponse> listRooms() async {
    final data = await _api.get('rooms');
    return _parse(() => AuthResponse.fromJson(data));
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
