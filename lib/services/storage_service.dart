import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// Chỉ cho phép lưu các tùy chọn không nhạy cảm ở SharedPreferences.
enum UserSetting { theme, camera, language }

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

  Future<String?> readToken() => _secure.read(key: _sessionKey);
  Future<void> saveToken(String token) =>
      _secure.write(key: _sessionKey, value: token);
  Future<void> clearToken() => _secure.delete(key: _sessionKey);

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
