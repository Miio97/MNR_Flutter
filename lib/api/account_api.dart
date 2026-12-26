import 'dart:convert';
import 'dart:typed_data';

import '../model/user.dart';
import 'api_client.dart';
import 'api_exception.dart';

/// Kết quả gọi `POST /api/v1/avatar/get`.
final class AvatarFetchResult {
  final String version;
  final Uint8List? imageBytes;

  const AvatarFetchResult({required this.version, this.imageBytes});

  bool get hasAvatar => version.isNotEmpty;
  bool get unchanged => version.isNotEmpty && imageBytes == null;
}

/// Các thao tác của tài khoản đang đăng nhập, dùng Bearer từ phiên hiện tại.
final class AccountApi {
  AccountApi({required this._api});

  final ApiClient _api;

  Future<AuthResponse> updateProfile({
    required String username,
    required String displayName,
    required String email,
  }) => _auth('UPDATE_PROFILE', {
    'username': username,
    'displayName': displayName,
    'email': email,
  });

  Future<AuthResponse> changePassword({
    required String password,
    required String newPassword,
  }) => _auth('CHANGE_PASSWORD', {
    'password': password,
    'newPassword': newPassword,
  });

  Future<AuthResponse> requestEmailVerification(String email) =>
      _auth('REQUEST_EMAIL_VERIFICATION', {'email': email}, requestOtp: true);

  Future<AuthResponse> verifyEmail(String email, String otp) async {
    final result = await _auth('VERIFY_EMAIL', {'email': email, 'otp': otp});
    final user = result.user;
    if (user == null ||
        !user.emailVerified ||
        user.email?.trim().toLowerCase() != email.trim().toLowerCase()) {
      throw const ApiException('INVALID_RESPONSE');
    }
    return result;
  }

  Future<AuthResponse> requestPasswordReset(String email) => _auth(
    'REQUEST_ACCOUNT_PASSWORD_RESET',
    {'email': email},
    requestOtp: true,
  );

  Future<AuthResponse> resetPassword(
    String email,
    String otp,
    String password,
  ) => _auth('RESET_ACCOUNT_PASSWORD', {
    'email': email,
    'otp': otp,
    'password': password,
  });

  Future<AuthResponse> _auth(
    String action,
    JsonMap fields, {
    bool requestOtp = false,
  }) async {
    final json = await _api.post('auth', data: {'action': action, ...fields});
    try {
      final result = AuthResponse.fromJson(json);
      if (!result.success ||
          (result.code != 'OK' &&
              !(requestOtp && result.code == 'OTP_REQUIRED')) ||
          (action == 'UPDATE_PROFILE' && result.user == null)) {
        throw const ApiException('INVALID_RESPONSE');
      }
      return result;
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    }
  }

  /// Tải ảnh đại diện của bản thân hoặc `targetUserId`, đối chiếu `knownVersion`.
  Future<AvatarFetchResult> getAvatar({
    int? targetUserId,
    String? knownVersion,
  }) async {
    final headers = <String, String>{
      if (targetUserId != null && targetUserId > 0)
        'X-Avatar-Target': '$targetUserId',
      if (knownVersion != null && knownVersion.isNotEmpty)
        'X-Avatar-Version': knownVersion,
    };

    return _avatar(
      await _api.uploadBytes('avatar/get', const <int>[], headers: headers),
    );
  }

  Future<AvatarFetchResult> uploadAvatar(Uint8List bytes) async {
    if (bytes.length > 5 * 1024 * 1024) {
      throw const ApiException('AVATAR_TOO_LARGE');
    }
    final mime = switch (bytes) {
      [0xff, 0xd8, 0xff, ...] => 'image/jpeg',
      [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, ...] => 'image/png',
      _ => throw const ApiException('INVALID_AVATAR'),
    };
    final result = _avatar(
      await _api.uploadBytes('avatar/upload', bytes, contentType: mime),
    );
    if (!result.hasAvatar || result.imageBytes == null) {
      throw const ApiException('INVALID_RESPONSE');
    }
    return result;
  }

  Future<AvatarFetchResult> deleteAvatar() async {
    final result = _avatar(await _api.uploadBytes('avatar/delete', const []));
    if (result.hasAvatar) throw const ApiException('INVALID_RESPONSE');
    return result;
  }

  AvatarFetchResult _avatar(JsonMap data) {
    if (data['success'] != true) throw const ApiException('INVALID_RESPONSE');
    try {
      final version = data['version'] as String? ?? '';
      final rawImage = data['image'] as String?;
      Uint8List? bytes;
      if (rawImage != null && rawImage.isNotEmpty) {
        bytes = base64Decode(rawImage);
        if (version.isEmpty || bytes.isEmpty) {
          throw const ApiException('INVALID_RESPONSE');
        }
      }
      return AvatarFetchResult(version: version, imageBytes: bytes);
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    }
  }
}
