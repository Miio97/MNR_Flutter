import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/connection_state.dart';
import '../api/notification_api.dart';
import '../services/session_service.dart';

/// Đồng bộ hộp thư và số thông báo chưa đọc (`INBOX_SYNC` / `INBOX_CHANGED`).
final class NotificationController extends ChangeNotifier {
  NotificationController({
    required SessionService session,
    NotificationApi? api,
    this.onAvatarVersionChanged,
    this._coalesceDelay = const Duration(milliseconds: 300),
  }) : _session = session,
       _api = api ?? NotificationApi(signal: session.signal) {
    _session.addListener(_onSessionChanged);
    _signalSub = _session.signal.states.listen(_onSignalStateChanged);
    _inboxSub = _api.onInboxChanged(_scheduleCoalescedSync);
    _onSessionChanged();
  }

  final SessionService _session;
  final NotificationApi _api;
  final void Function(String? avatarVersion)? onAvatarVersionChanged;
  final Duration _coalesceDelay;

  late final StreamSubscription<ServerConnectionState> _signalSub;
  late final StreamSubscription<dynamic> _inboxSub;
  Timer? _coalesceTimer;

  List<InboxItem> _items = const [];
  int _unreadCount = 0;
  String? _avatarVersion;
  int? _activeUserId;
  int _generation = 0;
  bool _loading = false;
  bool _disposed = false;
  ApiException? _error;

  List<InboxItem> get items => _items;
  int get unreadCount => _unreadCount;
  bool get hasUnread => _unreadCount > 0;
  String? get avatarVersion => _avatarVersion;
  bool get loading => _loading;
  ApiException? get error => _error;

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _onSessionChanged() {
    final userId = _session.user?.id;
    if (userId == _activeUserId) return;
    _activeUserId = userId;
    _generation++;
    _coalesceTimer?.cancel();
    _items = const [];
    _unreadCount = 0;
    _avatarVersion = null;
    _loading = false;
    _error = null;
    _publish();
    if (userId != null && _session.signal.connected) {
      unawaited(refresh());
    }
  }

  void _onSignalStateChanged(ServerConnectionState state) {
    if (_disposed || !_session.signedIn) return;
    if (state == ServerConnectionState.connected) {
      unawaited(refresh());
    }
  }

  /// Gom các push `INBOX_CHANGED` đến gần nhau rồi mới đồng bộ trang đầu (theo docs/api/notification.md).
  void _scheduleCoalescedSync() {
    if (_disposed || !_session.signedIn || !_session.signal.connected) return;
    _coalesceTimer?.cancel();
    _coalesceTimer = Timer(_coalesceDelay, () {
      unawaited(refresh());
    });
  }

  /// Tải trang đầu hộp thư qua WSS `INBOX_SYNC`.
  Future<void> refresh() async {
    if (_disposed || !_session.signedIn || !_session.signal.connected) return;
    final generation = ++_generation;
    _loading = true;
    _error = null;
    _publish();

    try {
      final page = await _api.syncInbox();
      if (_disposed || generation != _generation) return;
      _items = page.items;
      _unreadCount = page.unread;
      final prevAvatar = _avatarVersion;
      _avatarVersion = page.avatarVersion;
      _error = null;
      if (page.avatarVersion != null && page.avatarVersion != prevAvatar) {
        onAvatarVersionChanged?.call(page.avatarVersion);
      }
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
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _coalesceTimer?.cancel();
    _session.removeListener(_onSessionChanged);
    unawaited(_signalSub.cancel());
    unawaited(_inboxSub.cancel());
    super.dispose();
  }
}
