import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

import '../api/account_api.dart';
import '../api/api_exception.dart';
import '../model/user.dart';
import '../services/avatar_cache_service.dart';
import '../services/session_service.dart';
import 'auth_controller.dart';

/// Quản lý thông tin hồ sơ từ `SessionService` và đồng bộ ảnh đại diện kèm cache đĩa.
final class AccountController extends ChangeNotifier {
  AccountController({
    required SessionService session,
    required AvatarCacheService avatarCache,
    AccountApi? api,
  }) : _session = session,
       _cache = avatarCache,
       _api = api ?? AccountApi(api: session.api) {
    _session.addListener(_onSessionChanged);
    _onSessionChanged();
  }

  final SessionService _session;
  final AvatarCacheService _cache;
  final AccountApi _api;

  int? _activeUserId;
  int _generation = 0;
  Uint8List? _avatarBytes;
  String? _avatarVersion;
  bool _loadingAvatar = false;
  bool _changingAvatar = false;
  Future<void> _cacheWrite = Future.value();
  bool _disposed = false;
  ApiException? _error;

  User? get user => _session.user;
  bool get signedIn => _session.signedIn;
  String get displayName {
    final name = user?.displayName.trim();
    return (name != null && name.isNotEmpty) ? name : 'Khách';
  }

  String get email => user?.email?.trim() ?? '';
  String get initials => initialsOf(displayName);
  Uint8List? get avatarBytes => _avatarBytes;
  String? get avatarVersion => _avatarVersion;
  bool get loadingAvatar => _loadingAvatar;
  ApiException? get error => _error;

  Future<void> updateProfile({
    required String username,
    required String displayName,
    required String email,
  }) => _run(
    () => _api.updateProfile(
      username: username,
      displayName: displayName.trim(),
      email: email.trim(),
    ),
  );

  Future<void> changePassword({
    required String password,
    required String newPassword,
  }) => _run(() {
    if (password == newPassword ||
        AuthValidation.password(password) != null ||
        AuthValidation.newPassword(newPassword) != null) {
      throw const ApiException('VALIDATION_ERROR');
    }
    return _api.changePassword(password: password, newPassword: newPassword);
  });

  Future<void> requestEmailVerification() =>
      _run(() => _api.requestEmailVerification(_savedEmail));

  Future<void> verifyEmail(String otp) =>
      _run(() => _api.verifyEmail(_savedEmail, _otp(otp)));

  Future<void> requestPasswordReset() =>
      _run(() => _api.requestPasswordReset(_savedEmail));

  Future<void> resetPassword({required String otp, required String password}) =>
      _run(() {
        if (AuthValidation.newPassword(password) != null) {
          throw const ApiException('VALIDATION_ERROR');
        }
        return _api.resetPassword(_savedEmail, _otp(otp), password);
      });

  String get _savedEmail {
    if (email.isEmpty) throw const ApiException('VALIDATION_ERROR');
    return email;
  }

  String _otp(String value) {
    if (!RegExp(r'^[0-9]{6}$').hasMatch(value)) {
      throw const ApiException('OTP_INCOMPLETE');
    }
    return value;
  }

  Future<void> _run(Future<AuthResponse> Function() command) async {
    final current = user;
    if (_disposed || current == null) {
      throw const ApiException('SESSION_INVALID');
    }
    final response = await command();
    if (_disposed || !identical(current, user)) {
      throw const ApiException('CONNECTION_CLOSED');
    }
    final profile = response.user;
    if (profile != null) await _session.updateProfile(profile);
  }

  /// Tạo chữ cái đầu từ tên hiển thị (ví dụ: "Nguyễn Minh Anh" -> "MA").
  static String initialsOf(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) return 'K';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    final secondLast = parts[parts.length - 2].characters.first;
    final last = parts.last.characters.first;
    return '$secondLast$last'.toUpperCase();
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _onSessionChanged() {
    final userId = _session.user?.id;
    if (userId == _activeUserId) {
      _publish();
      return;
    }
    _activeUserId = userId;
    _generation++;
    _avatarBytes = null;
    _avatarVersion = null;
    _loadingAvatar = false;
    _changingAvatar = false;
    _error = null;
    _publish();

    if (userId != null) {
      unawaited(refreshAvatar());
    }
  }

  /// Đọc cache đĩa (nếu có) rồi đối chiếu `X-Avatar-Version` với `/api/v1/avatar/get`.
  Future<void> refreshAvatar({bool ignoreCache = false}) async {
    final currentUser = _session.user;
    if (_disposed || currentUser == null || _changingAvatar) return;

    final userId = currentUser.id;
    final generation = ++_generation;
    _loadingAvatar = true;
    _error = null;
    _publish();

    try {
      CachedAvatar? cached;
      if (!ignoreCache) {
        await _cacheWrite;
        if (_disposed || generation != _generation) return;
        cached = await _cache.read(userId);
        if (_disposed || generation != _generation) return;
        if (cached != null) {
          _avatarBytes = cached.bytes;
          _avatarVersion = cached.version;
          _publish();
        }
      }

      var result = await _api.getAvatar(knownVersion: cached?.version);
      if (_disposed || generation != _generation) return;

      // Nếu server báo trùng version nhưng client không có ảnh, tải lại không kèm version.
      if (result.unchanged &&
          (_avatarBytes == null || _avatarVersion != result.version)) {
        result = await _api.getAvatar();
        if (_disposed || generation != _generation) return;
        if (result.unchanged) throw const ApiException('INVALID_RESPONSE');
      }

      if (!result.unchanged) await _applyAvatar(userId, result);
    } on ApiException catch (e) {
      if (_disposed || generation != _generation) return;
      _error = e;
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _error = const ApiException('INVALID_RESPONSE');
    } finally {
      if (!_disposed && generation == _generation) {
        _loadingAvatar = false;
        _publish();
      }
    }
  }

  Future<void> uploadAvatar(Uint8List bytes) =>
      _changeAvatar(() => _api.uploadAvatar(bytes));

  Future<void> deleteAvatar() => _changeAvatar(_api.deleteAvatar);

  Future<void> _changeAvatar(
    Future<AvatarFetchResult> Function() command,
  ) async {
    final current = user;
    if (_disposed || current == null) {
      throw const ApiException('SESSION_INVALID');
    }
    if (_changingAvatar) throw const ApiException('SERVER_BUSY');
    // Một lần tải cũ không được ghi đè kết quả vừa được máy chủ xác nhận.
    final generation = ++_generation;
    _changingAvatar = true;
    _loadingAvatar = true;
    _error = null;
    _publish();
    try {
      final result = await command();
      if (_disposed || generation != _generation) {
        throw const ApiException('CONNECTION_CLOSED');
      }
      await _applyAvatar(current.id, result);
    } finally {
      if (!_disposed && generation == _generation) {
        _changingAvatar = false;
        _loadingAvatar = false;
        _publish();
      }
    }
  }

  Future<void> _applyAvatar(int userId, AvatarFetchResult result) {
    final bytes = result.imageBytes;
    _avatarBytes = bytes;
    _avatarVersion = result.hasAvatar ? result.version : null;
    return _cacheWrite = _cacheWrite.then(
      (_) => bytes == null
          ? _cache.clear(userId)
          : _cache.save(userId, result.version, bytes),
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
