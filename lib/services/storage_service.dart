import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_exception.dart';
import '../config.dart';
import '../model/user.dart';

/// Chỉ cho phép lưu các tùy chọn không nhạy cảm ở SharedPreferences.
enum UserSetting {
  theme,
  camera,
  language,
  effects,
  notificationBadge,
  microphone,
  speakerphone,
  assistant,
}

/// Dữ liệu dành cho màn hình chọn tài khoản. Không chứa thông tin xác thực.
final class SavedAccount {
  const SavedAccount(this.id, this.username, this.displayName, this.expiresAt);

  final int id;
  final String username;
  final String displayName;
  final DateTime expiresAt;
}

/// Giữ danh sách và tài khoản tự khôi phục trong cùng một lần ghi bảo mật.
final class _Sessions {
  int? active;
  String? legacyToken;
  final entries = <int, ({SavedAccount account, String token})>{};
}

final class StorageService {
  StorageService(AppConfig config) : _scope = 'mmr.${config.base.origin}';

  final String _scope;
  final _secure = const FlutterSecureStorage();
  late final _preferences = SharedPreferencesAsync();
  String get _sessionKey => '$_scope.session';
  Future<String>? _identity;

  /// Java thu hồi phiên của cùng thiết bị khi đăng nhập lại.
  /// Giữ ID khi logout, tách theo máy chủ, không đọc ID phần cứng.
  Future<String> clientInfo() => _identity ??= _readIdentity();

  Future<String> _readIdentity() async {
    final key = '$_scope.device';
    try {
      final saved = await _secure.read(key: key);
      if (saved != null && saved.isNotEmpty) return saved;
      final id = 'mobile:${newId()}';
      await _secure.write(key: key, value: id);
      return id;
    } catch (_) {
      _identity = null;
      rethrow;
    }
  }

  Future<_Sessions> _readSessions() async {
    final raw = await _secure.read(key: _sessionKey);
    final sessions = _Sessions();
    if (raw == null) return sessions;
    // Bản cũ chỉ có một token. Chỉ chuyển đổi sau khi Java xác nhận phiên.
    if (!raw.startsWith('{')) return sessions..legacyToken = raw;
    final json = jsonDecode(raw) as Map<String, dynamic>;
    sessions.active = json['active'] as int?;
    sessions.legacyToken = json['legacy'] as String?;
    for (final entry
        in (json['accounts'] as List).cast<Map<String, dynamic>>()) {
      final account = SavedAccount(
        entry['id'] as int,
        entry['username'] as String,
        entry['displayName'] as String,
        DateTime.parse(entry['expiresAt'] as String).toUtc(),
      );
      sessions.entries[account.id] = (
        account: account,
        token: entry['token'] as String,
      );
    }
    return sessions;
  }

  Future<void> _writeSessions(_Sessions sessions) {
    final now = DateTime.now();
    sessions.entries.removeWhere(
      (_, entry) => !entry.account.expiresAt.isAfter(now),
    );
    if (sessions.entries.isEmpty && sessions.legacyToken == null) {
      return _secure.delete(key: _sessionKey);
    }
    return _secure.write(
      key: _sessionKey,
      value: jsonEncode({
        if (sessions.entries.containsKey(sessions.active))
          'active': sessions.active,
        'legacy': ?sessions.legacyToken,
        'accounts': [
          for (final entry in sessions.entries.values)
            {
              'id': entry.account.id,
              'username': entry.account.username,
              'displayName': entry.account.displayName,
              'expiresAt': entry.account.expiresAt.toUtc().toIso8601String(),
              'token': entry.token,
            },
        ],
      }),
    );
  }

  Future<List<SavedAccount>> savedAccounts() async {
    final sessions = await _readSessions();
    final now = DateTime.now();
    return sessions.entries.values
        .map((entry) => entry.account)
        .where((account) => account.expiresAt.isAfter(now))
        .toList()
        .reversed
        .toList(growable: false);
  }

  Future<({int? id, String token})?> readSession([int? id]) async {
    final sessions = await _readSessions();
    final selected = id ?? sessions.active;
    if (selected == null) {
      final token = sessions.legacyToken;
      return token == null ? null : (id: null, token: token);
    }
    final entry = sessions.entries[selected];
    if (entry == null) throw const ApiException('SESSION_INVALID');
    if (!entry.account.expiresAt.isAfter(DateTime.now())) {
      throw const ApiException('SESSION_EXPIRED');
    }
    return (id: selected, token: entry.token);
  }

  Future<void> saveSession(
    AuthResponse result, {
    required bool remember,
  }) async {
    final sessions = await _readSessions();
    final user = result.user!;
    sessions.legacyToken = null;
    sessions.active = remember ? user.id : null;
    sessions.entries.remove(user.id);
    if (remember) {
      sessions.entries[user.id] = (
        account: SavedAccount(
          user.id,
          user.username,
          user.displayName,
          result.expiresAt!,
        ),
        token: result.token!,
      );
    }
    await _writeSessions(sessions);
  }

  Future<void> forgetSaved(int id) async {
    final sessions = await _readSessions();
    sessions.entries.remove(id);
    await _writeSessions(sessions);
  }

  /// Chỉ đổi tên trên thẻ đã lưu, giữ nguyên token, hạn và thứ tự tài khoản.
  Future<void> updateSavedProfile(User user) async {
    final sessions = await _readSessions();
    final entry = sessions.entries[user.id];
    if (entry == null || sessions.active != user.id) return;
    sessions.entries[user.id] = (
      account: SavedAccount(
        user.id,
        user.username,
        user.displayName,
        entry.account.expiresAt,
      ),
      token: entry.token,
    );
    await _writeSessions(sessions);
  }

  Future<String?> readToken() async => (await readSession())?.token;

  Future<void> saveToken(String token) async {
    final sessions = await _readSessions();
    sessions.active = null;
    sessions.legacyToken = token;
    await _writeSessions(sessions);
  }

  Future<void> clearToken({bool keepAccount = false}) async {
    final sessions = await _readSessions();
    if (!keepAccount) sessions.entries.remove(sessions.active);
    sessions.active = null;
    sessions.legacyToken = null;
    await _writeSessions(sessions);
  }

  String _key(int userId, UserSetting setting) =>
      '$_scope.$userId.${setting.name}';

  Future<String?> readSetting(int userId, UserSetting setting) =>
      _preferences.getString(_key(userId, setting));

  Future<void> saveSetting(int userId, UserSetting setting, String? value) {
    final key = _key(userId, setting);
    return value == null
        ? _preferences.remove(key)
        : _preferences.setString(key, value);
  }
}
