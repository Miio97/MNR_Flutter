import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../api/api_client.dart';
import '../api/notification_api.dart';
import '../api/signaling_client.dart';
import '../config.dart';
import 'local_notification_service.dart';
import 'storage_service.dart';

/// Khóa định danh tác vụ nền WorkManager (khớp với `BGTaskSchedulerPermittedIdentifiers` trên iOS).
const String kInboxSyncTaskName = 'com.minimeeting.mnrFlutter.inboxSync';

String lastSeenInboxKey(AppConfig config, int userId) =>
    'mmr.${config.base.origin}.$userId.inbox.lastSeenId';

/// Entry point chạy trên background isolate khi app đang ở nền hoặc đã tắt hẳn.
@pragma('vm:entry-point')
void notificationWorkmanagerDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await BackgroundNotificationWorker.runInboxSyncOnce();
      return true;
    } catch (_) {
      return false;
    }
  });
}

/// Quản lý đăng ký tác vụ nền định kỳ (`workmanager`) đồng bộ `INBOX_SYNC` khi tắt app.
abstract final class BackgroundNotificationWorker {
  static bool _initialized = false;

  static bool get _isSupportedMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static Future<void> initialize() async {
    if (_initialized || !_isSupportedMobilePlatform) return;
    _initialized = true;
    try {
      await Workmanager().initialize(notificationWorkmanagerDispatcher);
    } catch (_) {}
  }

  static Future<void> registerPeriodicSync() async {
    if (!_isSupportedMobilePlatform) return;
    await initialize();
    try {
      await Workmanager().registerPeriodicTask(
        kInboxSyncTaskName,
        kInboxSyncTaskName,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (_) {}
  }

  static Future<void> cancelPeriodicSync() async {
    if (!_isSupportedMobilePlatform) return;
    try {
      await Workmanager().cancelByUniqueName(kInboxSyncTaskName);
    } catch (_) {}
  }

  /// Đồng bộ 1 lượt `INBOX_SYNC` trong background isolate và bắn OS notification nếu có mục mới.
  static Future<void> runInboxSyncOnce() async {
    final config = AppConfig();
    final storage = StorageService(config);
    final saved = await storage.readSession();
    if (saved == null || saved.token.isEmpty) return;

    final api = ApiClient(config, clientInfo: storage.clientInfo);
    final signal = SignalingClient(config);
    try {
      api.setToken(saved.token);
      final serverConfig = await api.getServerConfig().timeout(
        const Duration(seconds: 10),
      );
      await signal
          .connect(serverConfig, saved.token)
          .timeout(const Duration(seconds: 10));

      final page = await NotificationApi(signal: signal)
          .syncInbox()
          .timeout(const Duration(seconds: 10));
      if (page.items.isEmpty) return;

      final prefs = SharedPreferencesAsync();
      final userKey = lastSeenInboxKey(config, saved.id ?? 0);
      final lastSeen = await prefs.getInt(userKey) ?? 0;
      final newestId = page.items.first.id;

      if (lastSeen > 0) {
        final freshUnread = page.items
            .where((item) => !item.read && item.id > lastSeen)
            .take(3)
            .toList(growable: false);
        for (final item in freshUnread.reversed) {
          await LocalNotificationService.showFromBackground(item);
        }
      }

      if (newestId > lastSeen) {
        await prefs.setInt(userKey, newestId);
      }
    } finally {
      signal.disconnect();
      signal.dispose();
      api.close();
    }
  }
}
