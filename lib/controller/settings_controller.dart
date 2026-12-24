import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../services/session_service.dart';
import '../services/storage_service.dart';

/// Quản lý tùy chọn giao diện, ngôn ngữ (lưu theo `userId` qua `StorageService`) và đăng xuất phiên.
final class SettingsController extends ChangeNotifier {
  SettingsController({required SessionService session, StorageService? storage})
    : _session = session,
      _storage = storage ?? session.storage {
    _session.addListener(_onSessionChanged);
    _onSessionChanged();
  }

  final SessionService _session;
  final StorageService _storage;

  ThemeMode _themeMode = ThemeMode.light;
  String _language = 'vi';
  int? _activeUserId;
  int _generation = 0;
  bool _loggingOut = false;
  bool _disposed = false;
  ApiException? _lastError;

  ThemeMode get themeMode => _themeMode;
  String get language => _language;
  bool get loggingOut => _loggingOut;
  ApiException? get lastError => _lastError;

  String get themeModeLabel => switch (_themeMode) {
    ThemeMode.light => 'Sáng',
    ThemeMode.dark => 'Tối',
    ThemeMode.system => 'Sáng, tối hoặc theo hệ thống',
  };

  String get languageLabel => switch (_language) {
    'en' => 'English',
    _ => 'Tiếng Việt',
  };

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _onSessionChanged() {
    final userId = _session.user?.id;
    if (userId == _activeUserId) return;
    _activeUserId = userId;
    _generation++;
    if (userId != null) {
      unawaited(_loadUserPreferences(userId, _generation));
    } else {
      _themeMode = ThemeMode.light;
      _language = 'vi';
      _publish();
    }
  }

  Future<void> _loadUserPreferences(int userId, int generation) async {
    try {
      final savedTheme = await _storage.readSetting(userId, UserSetting.theme);
      final savedLanguage = await _storage.readSetting(
        userId,
        UserSetting.language,
      );
      if (_disposed || generation != _generation) return;
      if (savedTheme != null) {
        _themeMode = _parseThemeMode(savedTheme);
      }
      if (savedLanguage != null && savedLanguage.isNotEmpty) {
        _language = savedLanguage;
      }
      _publish();
    } catch (_) {
      // Giữ cấu hình hiện tại nếu bộ nhớ cục bộ tạm lỗi.
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_disposed) return;
    _themeMode = mode;
    _publish();
    final userId = _session.user?.id;
    if (userId != null) {
      try {
        await _storage.saveSetting(
          userId,
          UserSetting.theme,
          _encodeThemeMode(mode),
        );
      } catch (_) {}
    }
  }

  Future<void> setLanguage(String code) async {
    if (_disposed || code.isEmpty) return;
    _language = code;
    _publish();
    final userId = _session.user?.id;
    if (userId != null) {
      try {
        await _storage.saveSetting(userId, UserSetting.language, code);
      } catch (_) {}
    }
  }

  /// Đổi tài khoản nhưng vẫn giữ phiên đã lưu trên thiết bị (theo docs/api/bridge.md).
  Future<bool> switchAccount() async {
    if (_disposed || _loggingOut) return false;
    _loggingOut = true;
    _lastError = null;
    _publish();
    try {
      await _session.switchAccount();
      return true;
    } on ApiException catch (e) {
      _lastError = e;
      return false;
    } catch (_) {
      _lastError = const ApiException('STORAGE_ERROR');
      return false;
    } finally {
      if (!_disposed) {
        _loggingOut = false;
        _publish();
      }
    }
  }

  /// Gọi `SessionService.logout()` để thu hồi phiên hiện tại và dọn dữ liệu người dùng.
  Future<bool> logout() async {
    if (_disposed || _loggingOut) return false;
    _loggingOut = true;
    _lastError = null;
    _publish();
    try {
      await _session.logout();
      return true;
    } on ApiException catch (e) {
      _lastError = e;
      return false;
    } catch (_) {
      _lastError = const ApiException('STORAGE_ERROR');
      return false;
    } finally {
      if (!_disposed) {
        _loggingOut = false;
        _publish();
      }
    }
  }

  static ThemeMode _parseThemeMode(String value) => switch (value) {
    'dark' => ThemeMode.dark,
    'system' => ThemeMode.system,
    _ => ThemeMode.light,
  };

  static String _encodeThemeMode(ThemeMode mode) => switch (mode) {
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
    ThemeMode.light => 'light',
  };

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
