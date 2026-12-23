import '../model/user.dart';
import 'api_client.dart';
import 'api_exception.dart';

/// Các thao tác trước khi có phiên. SessionService quản lý token và khôi phục phiên.
final class AuthApi {
  const AuthApi(this._client);

  final ApiClient _client;

  Future<AuthResponse> login({
    required String username,
    required String password,
  }) => _post('LOGIN', {'username': username, 'password': password});

  Future<AuthResponse> register({
    required String username,
    required String password,
    required String displayName,
    required String email,
  }) => _post('REGISTER', {
    'username': username,
    'password': password,
    'displayName': displayName,
    'email': email,
  });

  Future<AuthResponse> resendRegistrationOtp({
    required String email,
    required String registrationChallenge,
  }) => _post('RESEND_REGISTRATION_OTP', {
    'email': email,
    'registrationChallenge': registrationChallenge,
  });

  Future<AuthResponse> verifyRegistration({
    required String email,
    required String otp,
    required String registrationChallenge,
  }) => _post('VERIFY_REGISTRATION', {
    'email': email,
    'otp': otp,
    'registrationChallenge': registrationChallenge,
  });

  Future<AuthResponse> requestPasswordReset({required String email}) =>
      _post('REQUEST_PASSWORD_RESET', {'email': email});

  Future<AuthResponse> resetPassword({
    required String email,
    required String otp,
    required String password,
  }) => _post('RESET_PASSWORD', {
    'email': email,
    'otp': otp,
    'password': password,
  });

  Future<AuthResponse> _post(String action, JsonMap fields) async {
    final json = await _client.post(
      'auth',
      authenticated: false,
      data: {'action': action, ...fields},
    );
    final AuthResponse result;
    try {
      result = AuthResponse.fromJson(json);
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    }

    // ApiClient đã chặn success=false, kể cả khi HTTP trả 200.
    if (result.code == 'OTP_REQUIRED') {
      if ((action != 'REGISTER' && action != 'RESEND_REGISTRATION_OTP') ||
          result.registrationChallenge?.trim().isNotEmpty != true) {
        throw const ApiException('INVALID_RESPONSE');
      }
    } else if (result.code != 'OK' || action == 'RESEND_REGISTRATION_OTP') {
      throw const ApiException('INVALID_RESPONSE');
    }
    if (action == 'LOGIN' &&
        (result.user == null ||
            result.expiresAt == null ||
            !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(result.token ?? ''))) {
      throw const ApiException('INVALID_SESSION_RESPONSE');
    }
    return result;
  }
}
