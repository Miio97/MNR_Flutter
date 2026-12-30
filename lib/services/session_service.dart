import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/connection_state.dart';
import '../api/signaling_client.dart';
import 'app_policy.dart';
import '../config.dart';
import '../model/user.dart';
import 'storage_service.dart';

/// Một phiên chung cho ứng dụng. API nghiệp vụ quản lý việc vào lại từng phòng.
final class SessionService extends ChangeNotifier {
  SessionService(AppConfig config, {http.Client? client})
    : signal = SignalingClient(config),
      storage = StorageService(config) {
    api = ApiClient(config, clientInfo: storage.clientInfo, client: client);
    // Khi RESUME_SESSION thất bại, _resume biết chính xác mục cần gỡ.
    api.onSessionInvalid = () {
      if (signedIn) _invalidated();
    };
    signal.onSessionInvalid = _invalidated;
    _stateChanges = signal.states.listen((state) {
      if (!signedIn || state != signal.state) return;
      if (state == ServerConnectionState.connected) {
        lastError = null;
        unawaited(policy.refresh());
      } else if (signal.lastError != null) {
        lastError = signal.lastError;
      }
      if (state != ServerConnectionState.connected) policy.disconnect();
      _publish();
    });
  }

  late final ApiClient api;
  final SignalingClient signal;
  late final policy = PolicySync(signal);
  late final StreamSubscription<ServerConnectionState> _stateChanges;
  final StorageService storage;
  User? _user;
  String? _token;
  bool _remembered = false;
  DateTime? _expiresAt;
  User? get user => _user;
  DateTime? get expiresAt => _expiresAt;
  bool get signedIn => _user != null;
  bool get remembered => _remembered;
  bool get restoring => _restoring;
  bool _retryStartup = false;
  bool _restoring = false, _disposed = false;
  ApiException? lastError;
  Timer? _expiry;
  int _version = 0;
  Future<void> _writes = Future.value();
  Future<void>? _opening;

  // Ghi/xóa tuần tự để logout chậm không xóa nhầm token phiên mới.
  Future<void> _persist(Future<void> Function() write) {
    final pending = _writes.then((_) async {
      try {
        await write();
      } catch (_) {
        throw const ApiException('STORAGE_ERROR');
      }
    });
    _writes = pending.catchError((Object _) {});
    return pending;
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _reset() {
    policy.disconnect(clear: true);
    _version++;
    _opening = null;
    _restoring = false;
    _retryStartup = false;
    _expiry?.cancel();
    signal.disconnect();
    api.clearToken();
    _user = null;
    _token = null;
    _remembered = false;
    _expiresAt = null;
  }

  void _invalidated([int? selectedId]) {
    if (_disposed) return;
    final id = selectedId ?? _user?.id;
    _reset();
    lastError = const ApiException('SESSION_INVALID');
    final version = _version;
    unawaited(
      _persist(
        () => id == null ? storage.clearToken() : storage.forgetSaved(id),
      ).catchError((Object _) {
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
    try {
      await _resume(null);
    } on ApiException {
      // Khi tự khôi phục, UI nhận lỗi qua lastError.
    }
  }

  /// Dừng tự thử lại phiên cũ khi người dùng bắt đầu luồng xác thực mới.
  void cancelRestoreRetry() => _retryStartup = false;

  Future<List<SavedAccount>> savedAccounts() async {
    await _writes;
    try {
      return await storage.savedAccounts();
    } catch (_) {
      throw const ApiException('STORAGE_ERROR');
    }
  }

  Future<void> forgetSaved(int id) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    if (_restoring) throw const ApiException('SERVER_BUSY');
    await _persist(() => storage.forgetSaved(id));
    if (_user?.id == id) _remembered = false;
  }

  /// Giữ các phiên đã lưu để người dùng có thể chọn lại trên thiết bị.
  Future<void> switchAccount() async {
    if (_disposed || !signedIn) return;
    if (!_remembered) return logout();
    final saved = _persist(() => storage.clearToken(keepAccount: true));
    _reset();
    lastError = null;
    _publish();
    await saved;
  }

  Future<void> resumeSaved(int id) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    if (_restoring || signedIn) throw const ApiException('SERVER_BUSY');
    await _resume(id);
  }

  Future<void> _resume(int? id) async {
    _restoring = true;
    _retryStartup = false;
    lastError = null;
    final version = _version;
    _publish();
    try {
      await _writes;
      final saved = await storage.readSession(id);
      if (version != _version) throw const ApiException('CONNECTION_CLOSED');
      if (saved == null) return;
      api.setToken(saved.token);
      final data = await api.post('auth', data: {'action': 'RESUME_SESSION'});
      if (version != _version) throw const ApiException('CONNECTION_CLOSED');
      final AuthResponse response;
      try {
        response = AuthResponse.fromJson(data);
      } on TypeError {
        throw const ApiException('INVALID_SESSION_RESPONSE');
      } on FormatException {
        throw const ApiException('INVALID_SESSION_RESPONSE');
      }
      _validate(response);
      if (saved.id != null && saved.id != response.user!.id) {
        throw const ApiException('SESSION_INVALID');
      }
      await _activate(response, version, remember: true);
    } on ApiException catch (e) {
      if (version != _version) rethrow;
      if (e.sessionInvalid || e.code == 'INVALID_TOKEN') {
        _invalidated(id);
        if (e.code == 'INVALID_TOKEN') {
          throw const ApiException('SESSION_INVALID');
        }
      } else {
        if (!signedIn) api.clearToken();
        _retryStartup = id == null && e.retryable;
        lastError = e;
      }
      rethrow;
    } catch (_) {
      if (version == _version) {
        if (!signedIn) api.clearToken();
        lastError = const ApiException('STORAGE_OR_RESPONSE_ERROR');
      }
      throw const ApiException('STORAGE_OR_RESPONSE_ERROR');
    } finally {
      if (version == _version) {
        _restoring = false;
        _publish();
      }
    }
  }

  /// Nhận kết quả LOGIN từ auth_api.dart, không nhận mật khẩu.
  Future<void> start(AuthResponse result, {bool remember = true}) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    _validate(result);
    _reset();
    lastError = null;
    _publish();
    await _activate(result, _version, remember: remember);
  }

  bool _validUser(User? user) =>
      user != null &&
      user.id > 0 &&
      user.username.trim().isNotEmpty &&
      user.username.length <= 50 &&
      user.displayName.trim().isNotEmpty &&
      user.displayName.length <= 100;

  /// Phản hồi cập nhật tài khoản chỉ đổi hồ sơ. Token, hạn và WSS vẫn
  /// thuộc phiên đăng nhập đang hoạt động.
  Future<void> updateProfile(User updated) async {
    final current = _user;
    if (_disposed || current == null) {
      throw const ApiException('CONNECTION_CLOSED');
    }
    if (!_validUser(updated) || updated.id != current.id) {
      throw const ApiException('INVALID_RESPONSE');
    }
    final version = _version;
    final rename =
        current.username != updated.username ||
        current.displayName != updated.displayName;
    _user = updated;
    final pending = _remembered && rename
        ? _persist(() => storage.updateSavedProfile(updated))
        : null;
    _publish();
    await pending;
    if (version != _version) throw const ApiException('CONNECTION_CLOSED');
  }

  void _validate(AuthResponse result) {
    if (!result.success ||
        result.code != 'OK' ||
        !_validUser(result.user) ||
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
    required bool remember,
  }) async {
    await _persist(() => storage.saveSession(result, remember: remember));
    if (version != _version) throw const ApiException('CONNECTION_CLOSED');
    api.setToken(result.token!);
    _token = result.token;
    _remembered = remember;
    _user = result.user;
    _expiresAt = result.expiresAt;
    _expiry = Timer(_expiresAt!.difference(DateTime.now()), _invalidated);
    _publish();
    await connectSignal();
    if (version != _version) throw const ApiException('CONNECTION_CLOSED');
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
      await signal.connect(config, _token!);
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
    if (!signedIn && _retryStartup) {
      unawaited(restore());
    } else if (signedIn && !signal.connected && lastError != null) {
      unawaited(connectSignal());
    }
  }

  /// Luôn dọn cục bộ. Trả lỗi nếu server chưa xác nhận thu hồi phiên.
  Future<void> logout() async {
    if (_disposed) return;
    policy.disconnect(clear: true);
    ++_version;
    _opening = null;
    _expiry?.cancel();
    signal.disconnect();
    final revoked = api.logout();
    final saved = _persist(() => storage.clearToken());
    _user = null;
    _token = null;
    _remembered = false;
    _expiresAt = null;
    _restoring = false;
    _retryStartup = false;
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
    policy.dispose();
    signal.dispose();
    api.close();
    super.dispose();
  }
}
