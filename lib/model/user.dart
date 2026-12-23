import 'room.dart';

/// Thông tin công khai của tài khoản (common.auth.AuthUser).
final class User {
  final int id;
  final String username;
  final String displayName;
  final String? email;
  final bool emailVerified;

  const User({
    required this.id,
    required this.username,
    required this.displayName,
    this.email,
    this.emailVerified = false,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    final email = json['email'] as String?;
    return User(
      id: json['id'] as int,
      username: json['username'] as String,
      displayName: json['displayName'] as String,
      email: email,
      emailVerified:
          (json['emailVerified'] as bool? ?? false) &&
          email != null &&
          email.trim().isNotEmpty,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'displayName': displayName,
    'email': ?email,
    'emailVerified': emailVerified,
  };
}

/// Kết quả đăng nhập, OTP hoặc danh sách phòng. Không ghi cả phản hồi vào cache.
final class AuthResponse {
  final bool success;
  final String code;
  final String message;
  final User? user;
  final String? token;
  final DateTime? expiresAt;
  final String? registrationChallenge;
  final RoomInfo? room;
  final List<RoomInfo> rooms;
  final bool? hasMoreRooms;

  AuthResponse.fromJson(Map<String, dynamic> json)
    : success = json['success'] as bool,
      code = json['code'] as String,
      message = json['message'] as String? ?? '',
      user = json['user'] == null
          ? null
          : User.fromJson(json['user'] as Map<String, dynamic>),
      token = json['token'] as String?,
      expiresAt = json['expiresAt'] == null
          ? null
          : DateTime.parse(json['expiresAt'] as String).toUtc(),
      registrationChallenge = json['registrationChallenge'] as String?,
      room = json['room'] == null
          ? null
          : RoomInfo.fromJson(json['room'] as Map<String, dynamic>),
      rooms = List.unmodifiable(
        (json['rooms'] as List? ?? const []).cast<Map<String, dynamic>>().map(
          RoomInfo.fromJson,
        ),
      ),
      hasMoreRooms = json['hasMoreRooms'] as bool?;
}
