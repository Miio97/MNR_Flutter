import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/account_api.dart';
import '../api/api_exception.dart';
import '../model/user.dart';
import '../services/avatar_cache_service.dart';
import '../services/session_service.dart';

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

  /// Tạo chữ cái đầu từ tên hiển thị (ví dụ: "Nguyễn Minh Anh" -> "MA").
  static String initialsOf(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) return 'K';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    final secondLast = parts[parts.length - 2].substring(0, 1);
    final last = parts.last.substring(0, 1);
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
    _error = null;
    _publish();

    if (userId != null) {
      unawaited(refreshAvatar());
    }
  }

  /// Đọc cache đĩa (nếu có) rồi đối chiếu `X-Avatar-Version` với `/api/v1/avatar/get`.
  Future<void> refreshAvatar({bool ignoreCache = false}) async {
    final currentUser = _session.user;
    if (_disposed || currentUser == null) return;

    final userId = currentUser.id;
    final generation = ++_generation;
    _loadingAvatar = true;
    _error = null;
    _publish();

    try {
      CachedAvatar? cached;
      if (!ignoreCache) {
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
      if (result.unchanged && _avatarBytes == null) {
        result = await _api.getAvatar();
        if (_disposed || generation != _generation) return;
      }

      if (!result.hasAvatar) {
        _avatarBytes = null;
        _avatarVersion = null;
        await _cache.clear(userId);
      } else if (result.imageBytes != null) {
        _avatarBytes = result.imageBytes;
        _avatarVersion = result.version;
        await _cache.save(userId, result.version, result.imageBytes!);
      } else {
        _avatarVersion = result.version;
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
        _loadingAvatar = false;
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
