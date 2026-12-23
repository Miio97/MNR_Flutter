import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/connection_state.dart';
import '../api/signaling_client.dart';
import '../config.dart';
import '../model/user.dart';
import 'storage_service.dart';

/// Một phiên chung cho ứng dụng. API nghiệp vụ quản lý việc vào lại từng phòng.
final class SessionService extends ChangeNotifier {
  SessionService(AppConfig config)
    : signal = SignalingClient(config),
      storage = StorageService(config) {
    api = ApiClient(config, clientInfo: storage.clientInfo);
    api.onSessionInvalid = _invalidated;
    signal.onSessionInvalid = _invalidated;
    _stateChanges = signal.states.listen((state) {
      if (!signedIn || state != signal.state) return;
      if (state == ServerConnectionState.connected) {
        lastError = null;
      } else if (signal.lastError != null) {
        lastError = signal.lastError;
      }
      _publish();
    });
  }

  late final ApiClient api;
  final SignalingClient signal;
  late final StreamSubscription<ServerConnectionState> _stateChanges;
  final StorageService storage;
  User? _user;
  DateTime? _expiresAt;
  User? get user => _user;
  DateTime? get expiresAt => _expiresAt;
  bool get signedIn => _user != null;
  bool get restoring => _restoring;
  bool _restoring = false, _disposed = false;
  ApiException? lastError;
  Timer? _expiry;
  int _version = 0;
  Future<void> _writes = Future.value();
  Future<void>? _opening;

  // Ghi/xóa tuần tự để logout chậm không xóa nhầm token phiên mới.
  Future<void> _persist(String? token) {
    final pending = _writes.then(
      (_) => token == null ? storage.clearToken() : storage.saveToken(token),
    );
    _writes = pending.catchError((Object _) {});
    return pending;
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _reset() {
    _version++;
    _opening = null;
    _restoring = false;
    _expiry?.cancel();
    signal.disconnect();
    api.clearToken();
    _user = null;
    _expiresAt = null;
  }

  void _invalidated() {
    if (_disposed) return;
    _reset();
    lastError = const ApiException('SESSION_INVALID');
    final version = _version;
    unawaited(
      _persist(null).catchError((Object _) {
        if (_version == version) {
          lastError = const ApiException('STORAGE_ERROR');
          _publish();
        }
      }),
    );
    _publish();
  }

  /// Gọi khi khởi động. Chỉ dùng danh tính đã được server xác minh lại.
  Future<void> restore() async {
    if (_disposed || _restoring || signedIn) return;
    _restoring = true;
    lastError = null;
    final version = _version;
    _publish();
    try {
      await _writes;
      final token = await storage.readToken();
      if (version != _version || token == null) return;
      api.setToken(token);
      final data = await api.post('auth', data: {'action': 'RESUME_SESSION'});
      if (version != _version) return;
      final response = AuthResponse.fromJson(data);
      await _activate(response, version, save: response.token != token);
    } on ApiException catch (e) {
      if (version != _version) return;
      if (e.sessionInvalid || e.code == 'INVALID_TOKEN') {
        _invalidated();
      } else {
        if (!signedIn) api.clearToken();
        lastError = e;
      }
    } catch (_) {
      if (version == _version) {
        if (!signedIn) api.clearToken();
        lastError = const ApiException('STORAGE_OR_RESPONSE_ERROR');
      }
    } finally {
      if (version == _version) {
        _restoring = false;
        _publish();
      }
    }
  }

  /// Nhận kết quả LOGIN từ auth_api.dart, không nhận mật khẩu.
  Future<void> start(AuthResponse result) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    _validate(result);
    _reset();
    lastError = null;
    _publish();
    await _activate(result, _version, save: true);
  }

  void _validate(AuthResponse result) {
    if (!result.success ||
        result.user == null ||
        result.token == null ||
        result.expiresAt == null ||
        !result.expiresAt!.isAfter(DateTime.now()) ||
        !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(result.token!)) {
      throw const ApiException('INVALID_SESSION_RESPONSE');
    }
  }

  Future<void> _activate(
    AuthResponse result,
    int version, {
    required bool save,
  }) async {
    _validate(result);
    if (save) {
      try {
        await _persist(result.token);
      } catch (_) {
        throw const ApiException('STORAGE_ERROR');
      }
    }
    if (version != _version) return;
    api.setToken(result.token!);
    _user = result.user;
    _expiresAt = result.expiresAt;
    _expiry = Timer(_expiresAt!.difference(DateTime.now()), _invalidated);
    _publish();
    await connectSignal();
  }

  /// Lỗi WSS không hủy phiên HTTPS hợp lệ. Có thể gọi lại khi mạng phục hồi.
  Future<void> connectSignal() {
    if (!signedIn ||
        _disposed ||
        signal.connected ||
        signal.state == ServerConnectionState.reconnecting) {
      return Future.value();
    }
    final version = _version;
    return _opening ??= _open(version).whenComplete(() {
      if (_version == version) _opening = null;
    });
  }

  Future<void> _open(int version) async {
    try {
      final config = await api.getServerConfig();
      if (version != _version) return;
      final token = await storage.readToken();
      if (version != _version) return;
      if (token == null) throw const ApiException('STORAGE_ERROR');
      await signal.connect(config, token);
      if (version == _version) lastError = null;
    } catch (e) {
      if (version == _version) {
        lastError = e is ApiException ? e : const ApiException('STORAGE_ERROR');
      }
    } finally {
      if (version == _version) _publish();
    }
  }

  void setForeground(bool active) {
    if (_disposed) return;
    if (active && _expiresAt?.isBefore(DateTime.now()) == true) {
      _invalidated();
    }
    signal.setForeground(active);
    if (!active) return;
    if (!signedIn && lastError?.retryable == true) {
      unawaited(restore());
    } else if (signedIn && !signal.connected && lastError != null) {
      unawaited(connectSignal());
    }
  }

  /// Luôn dọn cục bộ. Trả lỗi nếu server chưa xác nhận thu hồi phiên.
  Future<void> logout() async {
    if (_disposed) return;
    ++_version;
    _opening = null;
    _expiry?.cancel();
    signal.disconnect();
    final revoked = api.logout();
    final saved = _persist(null);
    _user = null;
    _expiresAt = null;
    _restoring = false;
    lastError = null;
    _publish();
    try {
      await Future.wait<void>([saved, revoked]);
    } on ApiException catch (e) {
      if (!e.sessionInvalid) rethrow;
    } catch (_) {
      throw const ApiException('STORAGE_ERROR');
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_stateChanges.cancel());
    _reset();
    signal.dispose();
    api.close();
    super.dispose();
  }
}
