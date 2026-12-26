import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_exception.dart';
import '../api/connection_state.dart';
import '../api/notification_api.dart';
import '../config.dart';
import '../services/background_notification_worker.dart';
import '../services/local_notification_service.dart';
import '../services/session_service.dart';
import 'schedule_controller.dart';

/// Trạng thái phản hồi cục bộ cho thông báo Lời mời (`INVITATION`).
enum InvitationStatus { pending, accepted, rejected }

/// Đồng bộ hộp thư (`INBOX_SYNC`, `INBOX_READ`, `INBOX_DELETE`, `INBOX_CHANGED`),
/// nhắc lịch trước 10 phút và kích hoạt thông báo đẩy trong app + nền/tắt app.
final class NotificationController extends ChangeNotifier {
  NotificationController({
    required SessionService session,
    NotificationApi? api,
    this._localNotifications,
    this._scheduleController,
    AppConfig? config,
    DateTime Function()? clock,
    this.onAvatarVersionChanged,
    this._coalesceDelay = const Duration(milliseconds: 300),
    this._enableBackgroundWorker = true,
  }) : _session = session,
       _api = api ?? NotificationApi(signal: session.signal),
       _config = config ?? session.api.config,
       _clock = clock ?? (() => DateTime.now().toUtc()) {
    _session.addListener(_onSessionChanged);
    _scheduleController?.addListener(_onScheduleChanged);
    _signalSub = _session.signal.states.listen(_onSignalStateChanged);
    _inboxSub = _api.onInboxChanged(_scheduleCoalescedSync);
    _onSessionChanged();
  }

  final SessionService _session;
  final NotificationApi _api;
  final LocalNotificationService? _localNotifications;
  final ScheduleController? _scheduleController;
  final AppConfig _config;
  final DateTime Function() _clock;
  final void Function(String? avatarVersion)? onAvatarVersionChanged;
  final Duration _coalesceDelay;
  final bool _enableBackgroundWorker;

  late final SharedPreferencesAsync _prefs = SharedPreferencesAsync();
  final StreamController<InboxItem> _incomingAlerts =
      StreamController<InboxItem>.broadcast();

  late final StreamSubscription<ServerConnectionState> _signalSub;
  late final StreamSubscription<dynamic> _inboxSub;
  Timer? _coalesceTimer;
  Timer? _reminderTick;

  List<InboxItem> _serverItems = const [];
  final Map<int, InvitationStatus> _invitationResponses =
      <int, InvitationStatus>{};
  final Set<String> _readLocalReminders = <String>{};
  final Set<String> _dismissedLocalReminders = <String>{};

  int _serverUnread = 0;
  int _highestKnownId = 0;
  bool _hasSyncedOnce = false;
  bool _hasMore = false;
  String? _avatarVersion;
  int? _activeUserId;
  int _generation = 0;
  bool _loading = false;
  bool _loadingMore = false;
  bool _disposed = false;
  ApiException? _error;

  Stream<InboxItem> get incomingAlerts => _incomingAlerts.stream;
  bool get hasMore => _hasMore;
  String? get avatarVersion => _avatarVersion;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  ApiException? get error => _error;

  /// Danh sách đầy đủ gồm dữ liệu từ `INBOX_SYNC` ghép thêm thẻ nhắc lịch ≤ 10 phút (nếu server chưa gửi).
  List<InboxItem> get items {
    final localReminders = _buildLocalReminders();
    if (localReminders.isEmpty) return _serverItems;
    final combined = <InboxItem>[...localReminders, ..._serverItems]
      ..sort((a, b) => b.created.compareTo(a.created));
    return List.unmodifiable(combined);
  }

  /// Tổng số thông báo chưa đọc (đồng bộ từ server + nhắc lịch cục bộ chưa đọc).
  int get unreadCount {
    final localUnread = _buildLocalReminders().where((e) => !e.read).length;
    return _serverUnread + localUnread;
  }

  bool get hasUnread => unreadCount > 0;

  /// Nhãn badge hiển thị trên nút chuông Trang chủ (`1..99`, `99+`).
  String get badgeLabel {
    final count = unreadCount;
    if (count <= 0) return '';
    return count > 99 ? '99+' : '$count';
  }

  InvitationStatus invitationStatusOf(int itemId) =>
      _invitationResponses[itemId] ?? InvitationStatus.pending;

  /// Lọc danh sách theo 5 loại thông báo hệ thống hoặc `null` cho mục `Tất cả`.
  List<InboxItem> filteredItems(NotificationKind? filter) {
    final all = items;
    if (filter == null) return all;
    return List.unmodifiable(all.where((item) => item.category == filter));
  }

  int countForFilter(NotificationKind? filter) => filteredItems(filter).length;

  /// Chia danh sách thành 2 nhóm `Hôm nay` và `Trước đó` theo ngày Việt Nam (UTC+7).
  ({List<InboxItem> today, List<InboxItem> earlier}) groupByDay(
    List<InboxItem> source,
  ) {
    final todayKey = ScheduleController.formatVietnamDate(_clock());
    final today = <InboxItem>[];
    final earlier = <InboxItem>[];
    for (final item in source) {
      if (ScheduleController.formatVietnamDate(item.createdAtUtc) == todayKey) {
        today.add(item);
      } else {
        earlier.add(item);
      }
    }
    return (
      today: List.unmodifiable(today),
      earlier: List.unmodifiable(earlier),
    );
  }

  List<InboxItem> _buildLocalReminders() {
    final scheduleController = _scheduleController;
    if (scheduleController == null) return const [];
    final nowUtc = _clock().toUtc();
    final window = Duration(minutes: scheduleController.openWindowMinutes);

    final serverReminderCodes = _serverItems
        .where(
          (item) =>
              item.category == NotificationKind.reminder &&
              !item.isScheduleRescheduled &&
              item.joinCode != null &&
              item.joinCode!.isNotEmpty,
        )
        .map((item) => item.joinCode!.trim().toUpperCase())
        .toSet();

    final result = <InboxItem>[];
    for (final meeting in scheduleController.allMeetings) {
      if (!meeting.reserved) continue;
      final normalizedCode = meeting.joinCode.trim().toUpperCase();
      if (_dismissedLocalReminders.contains(normalizedCode) ||
          serverReminderCodes.contains(normalizedCode)) {
        continue;
      }

      final remindStart = meeting.startsAt.subtract(
        const Duration(minutes: 10),
      );
      final openEnd = meeting.startsAt.add(window);
      if (!nowUtc.isBefore(remindStart) && nowUtc.isBefore(openEnd)) {
        final clockText = ScheduleController.formatVietnamClock(
          meeting.startsAt,
        );
        final localId = -normalizedCode.hashCode.abs() - 1;
        result.add(
          InboxItem(
            id: localId,
            kind: NotificationKind.reminder.code,
            detail:
                'Cuộc họp "${meeting.title}" bắt đầu lúc $clockText · Mã ${meeting.joinCode}',
            created: remindStart.millisecondsSinceEpoch,
            read: _readLocalReminders.contains(normalizedCode),
            joinCode: meeting.joinCode,
            isLocalReminder: true,
            scheduledStartUtc: meeting.startsAt,
          ),
        );
      }
    }
    return result;
  }

  String _responsesKey(int userId) =>
      'mmr.${_config.base.origin}.$userId.inbox.invitationResponses';

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _onSessionChanged() {
    final userId = _session.user?.id;
    if (userId == _activeUserId) return;
    _activeUserId = userId;
    _generation++;
    _coalesceTimer?.cancel();
    _reminderTick?.cancel();
    _serverItems = const [];
    _invitationResponses.clear();
    _readLocalReminders.clear();
    _dismissedLocalReminders.clear();
    _serverUnread = 0;
    _highestKnownId = 0;
    _hasSyncedOnce = false;
    _hasMore = false;
    _avatarVersion = null;
    _loading = false;
    _loadingMore = false;
    _error = null;
    _publish();

    if (userId != null) {
      unawaited(_onSignedIn(userId, _generation));
    } else {
      unawaited(_localNotifications?.cancelAllReminders());
      if (_enableBackgroundWorker) {
        unawaited(BackgroundNotificationWorker.cancelPeriodicSync());
      }
    }
  }

  Future<void> _onSignedIn(int userId, int generation) async {
    await _loadPersistedState(userId, generation);
    if (_disposed || generation != _generation) return;
    await _localNotifications?.requestPermissions();
    if (_enableBackgroundWorker) {
      await BackgroundNotificationWorker.registerPeriodicSync();
    }
    _startReminderTicker();
    _syncOsReminders();
    if (_session.signal.connected) {
      await refresh();
    }
  }

  void _startReminderTicker() {
    _reminderTick?.cancel();
    _reminderTick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_disposed || !_session.signedIn) return;
      _publish();
    });
  }

  void _onScheduleChanged() {
    if (_disposed) return;
    _syncOsReminders();
    _publish();
  }

  void _syncOsReminders() {
    final userId = _session.user?.id;
    final schedules = _scheduleController?.allMeetings;
    if (userId == null || schedules == null) return;
    unawaited(
      _localNotifications?.syncTenMinuteReminders(
        userId: userId,
        schedules: schedules,
        nowUtc: _clock(),
      ),
    );
  }

  Future<void> _loadPersistedState(int userId, int generation) async {
    try {
      final raw = await _prefs.getString(_responsesKey(userId));
      final lastSeen =
          await _prefs.getInt(lastSeenInboxKey(_config, userId)) ?? 0;
      if (_disposed || generation != _generation) return;
      if (lastSeen > _highestKnownId) {
        _highestKnownId = lastSeen;
      }
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            final id = int.tryParse(entry.key);
            if (id == null) continue;
            if (entry.value == 'accepted') {
              _invitationResponses[id] = InvitationStatus.accepted;
            } else if (entry.value == 'rejected') {
              _invitationResponses[id] = InvitationStatus.rejected;
            }
          }
        }
      }
      _publish();
    } catch (_) {}
  }

  Future<void> _saveResponses() async {
    final userId = _session.user?.id;
    if (userId == null) return;
    try {
      final encoded = jsonEncode({
        for (final entry in _invitationResponses.entries)
          if (entry.value != InvitationStatus.pending)
            '${entry.key}': entry.value.name,
      });
      await _prefs.setString(_responsesKey(userId), encoded);
    } catch (_) {}
  }

  Future<void> _saveLastSeenId(int maxId) async {
    final userId = _session.user?.id;
    if (userId == null || maxId <= 0) return;
    try {
      await _prefs.setInt(lastSeenInboxKey(_config, userId), maxId);
    } catch (_) {}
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
      unawaited(refresh(emitNewAlerts: true));
    });
  }

  /// Áp dụng dữ liệu `InboxPage` vào state (dùng cho kết quả server và kiểm thử).
  void applyPage(InboxPage page, {bool emitNewAlerts = false}) {
    if (_disposed) return;

    final previousHighest = _highestKnownId;
    final freshUnread = <InboxItem>[];
    if (emitNewAlerts && _hasSyncedOnce) {
      for (final item in page.items) {
        if (!item.read && item.id > previousHighest) {
          freshUnread.add(item);
        }
      }
    }

    _serverItems = page.items;
    _serverUnread = page.unread;
    _hasMore = page.more;
    _error = null;
    _hasSyncedOnce = true;

    if (page.items.isNotEmpty && page.items.first.id > _highestKnownId) {
      _highestKnownId = page.items.first.id;
      unawaited(_saveLastSeenId(_highestKnownId));
    }

    final prevAvatar = _avatarVersion;
    _avatarVersion = page.avatarVersion;
    if (page.avatarVersion != null && page.avatarVersion != prevAvatar) {
      onAvatarVersionChanged?.call(page.avatarVersion);
    }

    _publish();

    for (final item in freshUnread.reversed) {
      if (!_incomingAlerts.isClosed) {
        _incomingAlerts.add(item);
      }
      unawaited(_localNotifications?.showInboxItem(item));
    }
  }

  /// Tải trang đầu hộp thư qua WSS `INBOX_SYNC`.
  Future<void> refresh({bool emitNewAlerts = false}) async {
    if (_disposed || !_session.signedIn || !_session.signal.connected) return;
    final generation = ++_generation;
    _loading = true;
    _error = null;
    _publish();

    try {
      final page = await _api.syncInbox();
      if (_disposed || generation != _generation) return;
      applyPage(page, emitNewAlerts: emitNewAlerts);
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

  /// Tải thêm trang thông báo cũ hơn (`INBOX_SYNC {before: minId}`) khi `hasMore == true`.
  Future<void> loadMore() async {
    if (_disposed ||
        _loading ||
        _loadingMore ||
        !_hasMore ||
        _serverItems.isEmpty ||
        !_session.signedIn ||
        !_session.signal.connected) {
      return;
    }

    final generation = _generation;
    final minId = _serverItems
        .map((item) => item.id)
        .reduce((a, b) => a < b ? a : b);
    _loadingMore = true;
    _publish();

    try {
      final page = await _api.syncInbox(before: minId);
      if (_disposed || generation != _generation) return;
      final byId = <int, InboxItem>{
        for (final item in _serverItems) item.id: item,
        for (final item in page.items) item.id: item,
      };
      final merged = byId.values.toList()..sort((a, b) => b.id.compareTo(a.id));
      _serverItems = List.unmodifiable(merged);
      _serverUnread = page.unread;
      _hasMore = page.more;
      _error = null;
    } on ApiException catch (e) {
      if (_disposed || generation != _generation) return;
      _error = e;
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _error = const ApiException('INVALID_RESPONSE');
    } finally {
      if (!_disposed && generation == _generation) {
        _loadingMore = false;
        _publish();
      }
    }
  }

  /// Đánh dấu 1 thông báo đã đọc (`INBOX_READ {id}`).
  Future<void> markAsRead(InboxItem item) async {
    if (_disposed || item.read) return;

    if (item.isLocalReminder) {
      final code = item.joinCode?.trim().toUpperCase();
      if (code != null && code.isNotEmpty) {
        _readLocalReminders.add(code);
        _publish();
      }
      return;
    }

    // The detail dialog can still hold the unread copy after opening it.
    if (!_serverItems.any((entry) => entry.id == item.id && !entry.read)) {
      return;
    }
    final previousItems = _serverItems;
    final previousUnread = _serverUnread;
    _serverItems = List.unmodifiable(
      _serverItems.map(
        (entry) => entry.id == item.id ? entry.copyWith(read: true) : entry,
      ),
    );
    if (_serverUnread > 0) _serverUnread--;
    _publish();

    if (!_session.signedIn || !_session.signal.connected) return;
    try {
      await _api.markRead(id: item.id);
    } catch (_) {
      if (_disposed) return;
      _serverItems = previousItems;
      _serverUnread = previousUnread;
      _publish();
    }
  }

  /// Đánh dấu toàn bộ thông báo đã đọc (`INBOX_READ {all: true}`).
  Future<bool> markAllAsRead() async {
    if (_disposed || !hasUnread) return true;

    for (final reminder in _buildLocalReminders()) {
      final code = reminder.joinCode?.trim().toUpperCase();
      if (code != null && code.isNotEmpty) {
        _readLocalReminders.add(code);
      }
    }

    final previousItems = _serverItems;
    final previousUnread = _serverUnread;
    _serverItems = List.unmodifiable(
      _serverItems.map((entry) => entry.copyWith(read: true)),
    );
    _serverUnread = 0;
    _publish();

    if (!_session.signedIn || !_session.signal.connected) return true;
    try {
      await _api.markRead(all: true);
      return true;
    } on ApiException catch (e) {
      if (_disposed) return false;
      _serverItems = previousItems;
      _serverUnread = previousUnread;
      _error = e;
      _publish();
      return false;
    } catch (_) {
      if (_disposed) return false;
      _serverItems = previousItems;
      _serverUnread = previousUnread;
      _publish();
      return false;
    }
  }

  /// Xóa từng thông báo (`INBOX_DELETE {id}`).
  Future<bool> deleteItem(InboxItem item) async {
    if (_disposed) return false;

    if (item.isLocalReminder) {
      final code = item.joinCode?.trim().toUpperCase();
      if (code != null && code.isNotEmpty) {
        _dismissedLocalReminders.add(code);
        _publish();
      }
      return true;
    }

    final previousItems = _serverItems;
    final previousUnread = _serverUnread;
    _serverItems = List.unmodifiable(
      _serverItems.where((entry) => entry.id != item.id),
    );
    if (!item.read && _serverUnread > 0) {
      _serverUnread--;
    }
    _publish();

    if (!_session.signedIn || !_session.signal.connected) return true;
    try {
      await _api.deleteNotification(id: item.id);
      return true;
    } on ApiException catch (e) {
      if (_disposed) return false;
      _serverItems = previousItems;
      _serverUnread = previousUnread;
      _error = e;
      _publish();
      return false;
    } catch (_) {
      if (_disposed) return false;
      _serverItems = previousItems;
      _serverUnread = previousUnread;
      _publish();
      return false;
    }
  }

  /// Phản hồi trực tiếp lời mời (`Đồng ý tham gia` / `Từ chối`): lưu cục bộ & đánh dấu đã đọc.
  Future<void> respondToInvitation(
    InboxItem item, {
    required bool accept,
  }) async {
    if (_disposed) return;
    _invitationResponses[item.id] = accept
        ? InvitationStatus.accepted
        : InvitationStatus.rejected;
    _publish();
    unawaited(_saveResponses());
    await markAsRead(item);
  }

  /// Cho phép giả lập / kích hoạt một thông báo đẩy trong app (hữu ích khi kiểm thử).
  @visibleForTesting
  void emitAlertForTest(InboxItem item) {
    if (!_disposed && !_incomingAlerts.isClosed) {
      _incomingAlerts.add(item);
    }
  }

  static String messageForError(Object error) {
    if (error is! ApiException) {
      return 'Không thể đồng bộ thông báo. Vui lòng thử lại.';
    }
    return switch (error.code) {
      'AUTH_REQUIRED' || 'SESSION_INVALID' || 'SESSION_EXPIRED' =>
        'Phiên đăng nhập không hợp lệ. Vui lòng đăng nhập lại.',
      'CONNECTION_CLOSED' =>
        'Chưa kết nối tới máy chủ thời gian thực. Vui lòng thử lại.',
      'TIMEOUT' ||
      'NETWORK_ERROR' => 'Mất kết nối mạng hoặc quá thời gian phản hồi.',
      _ =>
        error.message.isNotEmpty
            ? error.message
            : 'Không thể tải hộp thư (${error.code}).',
    };
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _coalesceTimer?.cancel();
    _reminderTick?.cancel();
    _session.removeListener(_onSessionChanged);
    _scheduleController?.removeListener(_onScheduleChanged);
    unawaited(_signalSub.cancel());
    unawaited(_inboxSub.cancel());
    unawaited(_incomingAlerts.close());
    super.dispose();
  }
}
