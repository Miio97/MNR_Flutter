import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../api/notification_api.dart';
import '../controller/schedule_controller.dart';
import '../model/schedule.dart';

/// Entry point cấp top-level bắt sự kiện bấm thông báo khi app ở nền (yêu cầu của Dart 3).
@pragma('vm:entry-point')
void onBackgroundNotificationResponse(NotificationResponse response) {
  // Khi hệ điều hành mở app từ thông báo, getNotificationAppLaunchDetails() sẽ điều hướng.
}

/// Quản lý thông báo cục bộ hệ điều hành (`flutter_local_notifications`) và
/// lên lịch nhắc trước 10 phút theo múi giờ Việt Nam (`timezone`) hoạt động cả khi tắt hẳn app.
class LocalNotificationService {
  LocalNotificationService({bool? enabled})
    : _enabled = enabled ?? _isSupportedMobilePlatform;

  static const String inboxChannelId = 'mmr_inbox_alerts';
  static const String inboxChannelName = 'Thông báo hộp thư';
  static const String inboxChannelDescription =
      'Lời mời cuộc họp, cập nhật lịch, bảo mật và hỗ trợ từ Mini Meeting Room.';

  static const String reminderChannelId = 'mmr_schedule_reminders';
  static const String reminderChannelName = 'Nhắc lịch cuộc họp';
  static const String reminderChannelDescription =
      'Nhắc trước 10 phút trước khi cuộc họp đã đặt lịch bắt đầu.';

  static const String openNotificationsPayload = 'open_notifications';
  static const String _scheduledIdsKey = 'mmr.notifications.scheduled_ids';

  static bool get _isSupportedMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  final bool _enabled;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  late final SharedPreferencesAsync _prefs = SharedPreferencesAsync();
  final StreamController<String?> _taps = StreamController<String?>.broadcast();

  bool _initialized = false;
  bool _pendingOpenFromLaunch = false;
  tz.Location? _vietnamLocation;

  Stream<String?> get taps => _taps.stream;
  bool get hasPendingLaunchOpen => _pendingOpenFromLaunch;

  bool consumePendingLaunchOpen() {
    if (!_pendingOpenFromLaunch) return false;
    _pendingOpenFromLaunch = false;
    return true;
  }

  /// Khởi tạo timezone `Asia/Ho_Chi_Minh`, channel thông báo và kiểm tra mở lạnh từ thông báo.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _initTimeZone();
    if (!_enabled) return;

    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _handleTap,
        onDidReceiveBackgroundNotificationResponse:
            onBackgroundNotificationResponse,
      );

      if (Platform.isAndroid) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            inboxChannelId,
            inboxChannelName,
            description: inboxChannelDescription,
            importance: Importance.max,
          ),
        );
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            reminderChannelId,
            reminderChannelName,
            description: reminderChannelDescription,
            importance: Importance.max,
          ),
        );
      }

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        _pendingOpenFromLaunch = true;
      }
    } catch (_) {
      // Môi trường test hoặc nền tảng chưa cấu hình plugin: bỏ qua an toàn.
    }
  }

  void _initTimeZone() {
    if (_vietnamLocation != null) return;
    try {
      tz_data.initializeTimeZones();
      _vietnamLocation = tz.getLocation('Asia/Ho_Chi_Minh');
    } catch (_) {
      _vietnamLocation = tz.UTC;
    }
  }

  void _handleTap(NotificationResponse response) {
    if (!_taps.isClosed) {
      _taps.add(response.payload ?? openNotificationsPayload);
    }
  }

  /// Xin quyền hiển thị thông báo trên Android 13+ (`POST_NOTIFICATIONS`) và iOS.
  Future<bool> requestPermissions() async {
    if (!_enabled) return false;
    await initialize();
    try {
      if (Platform.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await android?.requestNotificationsPermission();
        return granted ?? true;
      }
      if (Platform.isIOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }
    } catch (_) {}
    return false;
  }

  NotificationDetails _inboxDetails() => const NotificationDetails(
    android: AndroidNotificationDetails(
      inboxChannelId,
      inboxChannelName,
      channelDescription: inboxChannelDescription,
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  NotificationDetails _reminderDetails() => const NotificationDetails(
    android: AndroidNotificationDetails(
      reminderChannelId,
      reminderChannelName,
      channelDescription: reminderChannelDescription,
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  /// Bắn ngay 1 thông báo hệ điều hành cho một mục hộp thư mới.
  Future<void> showInboxItem(InboxItem item) async {
    if (!_enabled) return;
    await initialize();
    try {
      await _plugin.show(
        id: _notificationIdForInbox(item.id),
        title: item.defaultTitle,
        body: item.detail.isNotEmpty ? item.detail : item.defaultTitle,
        notificationDetails: _inboxDetails(),
        payload: openNotificationsPayload,
      );
    } catch (_) {}
  }

  /// Đồng bộ báo thức nhắc trước 10 phút cho toàn bộ lịch họp sắp tới của tài khoản hiện tại.
  /// Chạy chính xác qua AlarmManager / UNUserNotificationCenter kể cả khi người dùng tắt hẳn app.
  Future<void> syncTenMinuteReminders({
    required int userId,
    required List<Schedule> schedules,
    DateTime? nowUtc,
  }) async {
    if (!_enabled) return;
    await initialize();
    final location = _vietnamLocation ?? tz.UTC;
    final currentUtc = (nowUtc ?? DateTime.now().toUtc()).toUtc();

    final previousIds = await _readScheduledIds();
    final nextIds = <int>{};

    for (final schedule in schedules) {
      if (!schedule.reserved) continue;
      final remindAtUtc = schedule.startsAt.toUtc().subtract(
        const Duration(minutes: 10),
      );
      if (!remindAtUtc.isAfter(currentUtc)) continue;

      final id = reminderNotificationId(userId, schedule.joinCode);
      nextIds.add(id);

      final clock = ScheduleController.formatVietnamClock(schedule.startsAt);
      final scheduledTz = tz.TZDateTime.from(remindAtUtc, location);
      final title = 'Sắp bắt đầu · Còn 10 phút';
      final body = 'Cuộc họp "${schedule.title}" bắt đầu lúc $clock.';

      await _scheduleReminder(
        id: id,
        scheduledDate: scheduledTz,
        title: title,
        body: body,
      );
    }

    // Hủy các báo thức cũ của lịch đã hủy hoặc đổi mã.
    for (final staleId in previousIds.difference(nextIds)) {
      try {
        await _plugin.cancel(id: staleId);
      } catch (_) {}
    }

    await _saveScheduledIds(nextIds);
  }

  Future<void> _scheduleReminder({
    required int id,
    required tz.TZDateTime scheduledDate,
    required String title,
    required String body,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: scheduledDate,
        notificationDetails: _reminderDetails(),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        title: title,
        body: body,
        payload: openNotificationsPayload,
      );
    } catch (_) {
      // Fallback sang inexact nếu người dùng chưa cấp quyền SCHEDULE_EXACT_ALARM trên Android 12+.
      try {
        await _plugin.zonedSchedule(
          id: id,
          scheduledDate: scheduledDate,
          notificationDetails: _reminderDetails(),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
          payload: openNotificationsPayload,
        );
      } catch (_) {}
    }
  }

  /// Hủy toàn bộ báo thức nhắc lịch đã đặt khi người dùng đăng xuất hoặc đổi tài khoản.
  Future<void> cancelAllReminders() async {
    if (!_enabled) return;
    final ids = await _readScheduledIds();
    for (final id in ids) {
      try {
        await _plugin.cancel(id: id);
      } catch (_) {}
    }
    await _saveScheduledIds(const <int>{});
  }

  Future<Set<int>> _readScheduledIds() async {
    try {
      final list = await _prefs.getStringList(_scheduledIdsKey) ?? const [];
      return list.map(int.tryParse).whereType<int>().toSet();
    } catch (_) {
      return const <int>{};
    }
  }

  Future<void> _saveScheduledIds(Set<int> ids) async {
    try {
      if (ids.isEmpty) {
        await _prefs.remove(_scheduledIdsKey);
      } else {
        await _prefs.setStringList(
          _scheduledIdsKey,
          ids.map((e) => '$e').toList(growable: false),
        );
      }
    } catch (_) {}
  }

  static int _notificationIdForInbox(int inboxId) {
    return (inboxId.abs() % 90000) + 1000;
  }

  /// Sinh ID ổn định cho báo thức nhắc trước 10 phút theo `userId` và `joinCode`.
  static int reminderNotificationId(int userId, String joinCode) {
    var hash = 2166136261 ^ userId;
    for (final unit in joinCode.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7FFFFFFF;
    }
    return 100000 + (hash % 800000000);
  }

  /// Hàm tiện ích dùng độc lập trong background isolate (`Workmanager`).
  static Future<void> showFromBackground(InboxItem item) async {
    final service = LocalNotificationService();
    await service.showInboxItem(item);
    service.dispose();
  }

  void dispose() {
    if (!_taps.isClosed) {
      unawaited(_taps.close());
    }
  }
}
