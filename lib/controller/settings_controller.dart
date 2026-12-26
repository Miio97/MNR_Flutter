import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../services/session_service.dart';
import '../services/storage_service.dart';

/// Tùy chọn cục bộ của từng tài khoản trên từng máy chủ.
final class SettingsController extends ChangeNotifier {
  SettingsController({required SessionService session, StorageService? storage})
    : this.withPreferences(
        session: session,
        read: (storage ?? session.storage).readSetting,
        write: (storage ?? session.storage).saveSetting,
      );

  SettingsController.withPreferences({
    required this._session,
    required this._read,
    required this._write,
  }) {
    _session.addListener(_onSessionChanged);
    _onSessionChanged();
  }

  final SessionService _session;
  final Future<String?> Function(int, UserSetting) _read;
  final Future<void> Function(int, UserSetting, String) _write;
  final _values = <UserSetting, String>{};
  final _unsaved = <UserSetting>{};
  Future<void> _writes = Future.value();
  Future<void> _ready = Future.value();

  int? _activeUserId;
  int _generation = 0;
  bool _loggingOut = false;
  bool _disposed = false;
  ApiException? _lastError;

  Future<void> get ready => _ready;
  ThemeMode get themeMode => switch (_values[UserSetting.theme]) {
    'dark' => ThemeMode.dark,
    'system' => ThemeMode.system,
    _ => ThemeMode.light,
  };
  String get language => _values[UserSetting.language] ?? 'vi';
  bool get frontCamera => _values[UserSetting.camera] != 'back';
  // Các bản trước lưu 'auto' hoặc ID của từng mic tích hợp trên máy.
  static String _micType(String? id) =>
      id == 'wired-headset' || id == 'bluetooth' ? id! : 'builtin';
  String get inputId => _micType(_values[UserSetting.microphone]);

  // Giữ khóa cũ để đọc được cả lựa chọn bật/tắt loa ngoài trước đây.
  String get outputId => switch (_values[UserSetting.speakerphone]) {
    'false' || 'auto' => 'auto',
    'earpiece' ||
    'wired-headset' ||
    'bluetooth' => _values[UserSetting.speakerphone]!,
    _ => 'speaker',
  };
  bool get speakerphone => outputId == 'speaker';
  bool get showNotificationBadge =>
      _values[UserSetting.notificationBadge] != 'false';
  bool get loggingOut => _loggingOut;
  ApiException? get lastError => _lastError;
  ApiException? get preferenceError =>
      _unsaved.isEmpty ? null : const ApiException('STORAGE_ERROR');

  String get themeModeLabel => switch (themeMode) {
    ThemeMode.light => 'Sáng',
    ThemeMode.dark => 'Tối',
    ThemeMode.system => 'Theo hệ thống',
  };

  String get languageLabel => switch (language) {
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
    _values.clear();
    _unsaved.clear();
    _ready = userId == null
        ? Future.value()
        : _loadUserPreferences(userId, _generation);
    _publish();
  }

  Future<void> _loadUserPreferences(int userId, int generation) async {
    await _writes;
    if (_disposed || generation != _generation) return;
    const keys = [
      UserSetting.theme,
      UserSetting.language,
      UserSetting.camera,
      UserSetting.microphone,
      UserSetting.speakerphone,
      UserSetting.notificationBadge,
    ];
    await Future.wait(
      keys.map((key) async {
        try {
          final value = await _read(userId, key);
          if (_disposed ||
              generation != _generation ||
              value == null ||
              value.isEmpty) {
            return;
          }
          // Không ghi đè lựa chọn vừa sửa khi thao tác đọc trả về chậm.
          _values.putIfAbsent(key, () => value);
        } catch (_) {
          // Khi một khóa lỗi, các tùy chọn còn lại vẫn được nạp.
        }
      }),
    );
    if (!_disposed && generation == _generation) _publish();
  }

  Future<void> setThemeMode(ThemeMode mode) =>
      _save(UserSetting.theme, mode.name);
  Future<void> setLanguage(String code) => _save(UserSetting.language, code);
  Future<void> setFrontCamera(bool front) =>
      _save(UserSetting.camera, front ? 'front' : 'back');
  Future<void> setInputId(String id) =>
      _save(UserSetting.microphone, _micType(id));
  Future<void> setOutputId(String id) => _save(UserSetting.speakerphone, id);
  Future<void> setSpeakerphone(bool on) => setOutputId(on ? 'speaker' : 'auto');
  Future<void> setShowNotificationBadge(bool show) =>
      _save(UserSetting.notificationBadge, show.toString());

  Future<void> _save(UserSetting key, String value) async {
    if (_disposed || value.isEmpty) return;
    final userId = _activeUserId;
    final generation = _generation;
    _values[key] = value;
    _publish();
    if (userId == null) return;
    // Ghi theo thứ tự thao tác, kể cả khi người dùng đổi tài khoản ngay sau đó.
    _writes = _writes.then((_) async {
      bool saved;
      try {
        await _write(userId, key, value);
        saved = true;
      } catch (_) {
        saved = false;
      }
      if (_disposed || generation != _generation || _values[key] != value) {
        return;
      }
      if (saved ? _unsaved.remove(key) : _unsaved.add(key)) _publish();
    });
    await _writes;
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

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
