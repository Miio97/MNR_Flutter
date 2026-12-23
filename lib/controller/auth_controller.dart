import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../services/session_service.dart';
import '../services/storage_service.dart';

/// Only the registration flow has a challenge. A password reset uses the
/// mailbox and OTP together, in the same request as the new password.
final class OtpChallenge {
  OtpChallenge._(this.email, this._registrationKey);

  final String email;
  String? _registrationKey;
  bool get resettingPassword => _registrationKey == null;
}

final class AuthController {
  AuthController(this._session) : _api = AuthApi(_session.api);

  final SessionService _session;
  final AuthApi _api;

  Future<void> login({
    required String username,
    required String password,
    required bool remember,
  }) async {
    if (_session.restoring || _session.signedIn) {
      throw const ApiException('SERVER_BUSY');
    }
    final result = await _api.login(username: username, password: password);
    await _session.start(result, remember: remember);
    if (!_session.signedIn) {
      throw _session.lastError ?? const ApiException('SESSION_INVALID');
    }
  }

  /// A server without registration OTP may create the account immediately.
  Future<OtpChallenge?> register({
    required String username,
    required String password,
    required String displayName,
    required String email,
  }) async {
    final result = await _api.register(
      username: username,
      displayName: displayName.trim(),
      password: password,
      email: email.trim(),
    );
    if (result.code == 'OK') return null;
    return OtpChallenge._(email.trim(), result.registrationChallenge!);
  }

  Future<OtpChallenge> requestPasswordReset(String email) async {
    await _api.requestPasswordReset(email: email.trim());
    return OtpChallenge._(email.trim(), null);
  }

  Future<void> resend(OtpChallenge challenge) async {
    final key = challenge._registrationKey;
    if (key == null) {
      await _api.requestPasswordReset(email: challenge.email);
    } else {
      final response = await _api.resendRegistrationOtp(
        email: challenge.email,
        registrationChallenge: key,
      );
      challenge._registrationKey = response.registrationChallenge ?? key;
    }
  }

  Future<void> confirm(
    OtpChallenge challenge,
    String otp, {
    String? newPassword,
  }) async {
    if (!RegExp(r'^[0-9]{6}$').hasMatch(otp)) {
      throw const ApiException('OTP_INCOMPLETE');
    }
    final key = challenge._registrationKey;
    if (key == null) {
      if (newPassword == null) throw const ApiException('VALIDATION_ERROR');
      await _api.resetPassword(
        email: challenge.email,
        otp: otp,
        password: newPassword,
      );
    } else {
      // VERIFY_REGISTRATION may return an avatar ticket, never a login session.
      await _api.verifyRegistration(
        email: challenge.email,
        otp: otp,
        registrationChallenge: key,
      );
    }
  }

  Future<List<SavedAccount>> savedAccounts() => _session.savedAccounts();
  Future<void> resume(SavedAccount account) => _session.resumeSaved(account.id);
  Future<void> forget(SavedAccount account) => _session.forgetSaved(account.id);
  Future<void> switchAccount() => _session.switchAccount();
  Future<void> logout() => _session.logout();
}

abstract final class AuthValidation {
  static String? username(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập tên đăng nhập.';
    }
    if (value.length > 50) return 'Tên đăng nhập tối đa 50 ký tự.';
    return null;
  }

  static String? newUsername(String? value) {
    final error = username(value);
    if (error != null) return error;
    return RegExp(r'\s').hasMatch(value!)
        ? 'Tên đăng nhập không được chứa khoảng trắng.'
        : null;
  }

  static String? displayName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Vui lòng nhập họ và tên.';
    if (name.length > 100) return 'Họ và tên tối đa 100 ký tự.';
    return null;
  }

  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Vui lòng nhập email.';
    if (email.length > 255 ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Vui lòng nhập địa chỉ email hợp lệ, tối đa 255 ký tự.';
    }
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Vui lòng nhập mật khẩu.';
    if (value.length > 128) return 'Mật khẩu tối đa 128 ký tự.';
    return null;
  }

  static const requirements =
      '8–128 ký tự, gồm chữ hoa, chữ thường, số và ký tự đặc biệt.';
  static final _classes = [
    r'\p{Lowercase}',
    r'\p{Uppercase}',
    r'\p{Nd}',
    r'[\p{P}\p{S}]',
  ].map((pattern) => RegExp(pattern, unicode: true)).toList();

  static String? newPassword(String? value) {
    if (value == null ||
        value.length < 8 ||
        value.length > 128 ||
        !_classes.every((pattern) => pattern.hasMatch(value))) {
      return 'Mật khẩu cần $requirements';
    }
    return null;
  }
}
