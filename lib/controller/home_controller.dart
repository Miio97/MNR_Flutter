import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/connection_state.dart';
import '../api/room_api.dart';
import '../config.dart';
import '../model/room.dart';
import '../services/session_service.dart';

/// Đồng bộ sảnh, danh sách phòng đang hoạt động và phòng gần đây theo `watchId` và `revision`.
final class HomeController extends ChangeNotifier {
  HomeController({required SessionService session, RoomApi? api})
    : _session = session,
      _api = api ?? RoomApi(api: session.api, signal: session.signal) {
    _session.addListener(_onSessionChanged);
    _signalSub = _session.signal.states.listen(_onSignalStateChanged);
    _catalogSub = _api.onCatalogChanged(
      applyCatalog,
      onParseError: (_) => _rewatchCatalog(),
    );
    _onSessionChanged();
  }

  final SessionService _session;
  final RoomApi _api;
  late final StreamSubscription<ServerConnectionState> _signalSub;
  late final StreamSubscription<dynamic> _catalogSub;

  final Map<int, RoomInfo> _roomsById = <int, RoomInfo>{};
  Set<int> _cleaningIds = const <int>{};
  int? _activeUserId;
  String? _watchId;
  int? _revision;
  int _generation = 0;
  bool _loading = false;
  bool _watching = false;
  bool _disposed = false;
  ApiException? _error;

  bool get loading => _loading;
  ApiException? get error => _error;
  bool get hasMoreRooms => _hasMoreRooms;
  bool _hasMoreRooms = false;

  /// Các phòng chưa đóng (`!isClosed`), sắp xếp mới tạo nhất trước.
  List<RoomInfo> get activeRooms {
    final list = _roomsById.values.where((r) => !r.isClosed).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(list);
  }

  /// Các phòng đã đóng (`isClosed`), sắp xếp theo `recentAt ?? createdAt` mới nhất trước.
  List<RoomInfo> get recentRooms {
    final list = _roomsById.values.where((r) => r.isClosed).toList()
      ..sort((a, b) {
        final timeA = a.recentAt ?? a.createdAt;
        final timeB = b.recentAt ?? b.createdAt;
        return timeB.compareTo(timeA);
      });
    return List.unmodifiable(list);
  }

  bool isCleaning(int roomId) => _cleaningIds.contains(roomId);

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _onSessionChanged() {
    final userId = _session.user?.id;
    if (userId == _activeUserId) return;
    _activeUserId = userId;
    _resetState(sendUnwatch: false);
    if (userId != null) {
      unawaited(refresh());
    }
  }

  void _onSignalStateChanged(ServerConnectionState state) {
    if (_disposed || !_session.signedIn) return;
    if (state == ServerConnectionState.connected) {
      unawaited(_startCatalogWatch());
    } else if (state == ServerConnectionState.disconnected ||
        state == ServerConnectionState.reconnecting) {
      _watchId = null;
      _revision = null;
      _watching = false;
    }
  }

  void _resetState({required bool sendUnwatch}) {
    _generation++;
    final hadWatch = _watchId != null;
    _watchId = null;
    _revision = null;
    _watching = false;
    _roomsById.clear();
    _cleaningIds = const <int>{};
    _hasMoreRooms = false;
    _loading = false;
    _error = null;
    if (sendUnwatch && hadWatch && _session.signal.connected) {
      unawaited(_api.unwatchCatalog().catchError((Object _) {}));
    }
    _publish();
  }

  /// Chủ động tải lại trang đầu HTTPS và đăng ký lại snapshot WSS nếu đang kết nối.
  Future<void> refresh() async {
    if (_disposed || !_session.signedIn) return;
    final generation = ++_generation;
    _loading = true;
    _error = null;
    _publish();

    try {
      final response = await _api.listRooms();
      if (_disposed || generation != _generation) return;
      // Chỉ ghi đè từ HTTPS nếu chưa nhận snapshot WSS mới hơn.
      if (_watchId == null) {
        _roomsById
          ..clear()
          ..addEntries(response.rooms.map((r) => MapEntry(r.id, r)));
        _hasMoreRooms = response.hasMoreRooms ?? false;
      }
      _error = null;
    } on ApiException catch (e) {
      if (_disposed || generation != _generation) return;
      _error = e;
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _error = const ApiException('INVALID_RESPONSE');
    } finally {
      if (!_disposed && generation == _generation) {
        _loading = false;
        _publish();
      }
    }

    if (!_disposed &&
        generation == _generation &&
        _session.signedIn &&
        _session.signal.connected) {
      await _startCatalogWatch();
    }
  }

  Future<void> _startCatalogWatch() async {
    if (_disposed || !_session.signedIn || !_session.signal.connected) return;
    if (_watching) return;
    _watching = true;
    final generation = _generation;
    final nextWatchId = 'lobby_${newId()}';
    _watchId = nextWatchId;
    _revision = null;

    try {
      final snapshot = await _api.watchCatalog(
        watchId: nextWatchId,
        limit: 20,
        recent: true,
      );
      if (_disposed || generation != _generation || _watchId != nextWatchId) {
        return;
      }
      applyCatalog(snapshot);
      _error = null;
    } on ApiException catch (e) {
      if (_disposed || generation != _generation) return;
      if (_watchId == nextWatchId) {
        _watchId = null;
        _revision = null;
      }
      _error = e;
      _publish();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      if (_watchId == nextWatchId) {
        _watchId = null;
        _revision = null;
      }
    } finally {
      if (!_disposed && generation == _generation) {
        _watching = false;
      }
    }
  }

  void _rewatchCatalog() {
    if (_disposed || !_session.signedIn || !_session.signal.connected) return;
    _watchId = null;
    _revision = null;
    _watching = false;
    unawaited(_startCatalogWatch());
  }

  /// Áp dụng snapshot hoặc delta `ROOM_CATALOG_CHANGED` theo đúng `watchId` và `revision`.
  void applyCatalog(RoomCatalog catalog) {
    if (_disposed) return;

    if (catalog.snapshot) {
      _watchId = catalog.watchId;
      _revision = catalog.revision;
      _roomsById
        ..clear()
        ..addEntries(catalog.rooms.map((room) => MapEntry(room.id, room)));
      _cleaningIds = Set<int>.unmodifiable(catalog.cleaning);
      _error = null;
      _publish();
      return;
    }

    if (_watchId == null || catalog.watchId != _watchId) return;

    final expectedRevision = (_revision ?? -1) + 1;
    if (catalog.revision != expectedRevision) {
      // Hụt revision theo docs/api/room.md -> đăng ký watch mới để lấy lại snapshot.
      _rewatchCatalog();
      return;
    }

    for (final id in catalog.removed) {
      _roomsById.remove(id);
    }
    for (final id in catalog.evicted) {
      _roomsById.remove(id);
    }
    for (final room in catalog.rooms) {
      _roomsById[room.id] = room;
    }
    _cleaningIds = Set<int>.unmodifiable(catalog.cleaning);
    _revision = catalog.revision;
    _publish();
  }

  @override
  void dispose() {
    if (_disposed) return;
    final shouldUnwatch = _watchId != null && _session.signal.connected;
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    unawaited(_signalSub.cancel());
    unawaited(_catalogSub.cancel());
    if (shouldUnwatch) {
      unawaited(_api.unwatchCatalog().catchError((Object _) {}));
    }
    super.dispose();
  }
}
