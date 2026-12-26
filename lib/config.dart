import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'api/api_exception.dart';

/// ID có 128 bit ngẫu nhiên, hợp lệ cho Idempotency-Key và requestId.
String newId() {
  final random = Random.secure();
  return base64Url
      .encode(List.generate(16, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

/// Cấu hình theo bản build. Chỉ nhận địa chỉ gốc, không kèm /api/v1.
final class AppConfig {
  static const name = 'Mini Meeting Room';
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://minimeetingroom.duckdns.org',
  );
  final Uri base;
  final String origin;
  final String _signalingUrl;
  final SecurityContext? _context;
  final Duration connectTimeout;
  final Duration requestTimeout;
  final Duration heartbeatInterval;
  static const protocolVersion = 1;
  static const maxFrameBytes = 131072;

  AppConfig({
    String baseUrl = apiBaseUrl,
    String webOrigin = const String.fromEnvironment('WEB_ORIGIN'),
    this._signalingUrl = const String.fromEnvironment('SIGNALING_URL'),
    String certificate = const String.fromEnvironment('TLS_CERT_BASE64'),
    this.connectTimeout = const Duration(seconds: 12),
    this.requestTimeout = const Duration(seconds: 18),
    this.heartbeatInterval = const Duration(seconds: 7),
  }) : base = _https(baseUrl),
       origin = _https(webOrigin.isEmpty ? baseUrl : webOrigin).origin,
       _context = _trust(certificate);

  static Uri _https(String value) {
    final url = Uri.tryParse(value);
    if (url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment ||
        (url.path.isNotEmpty && url.path != '/')) {
      throw const ApiException('INVALID_API_URL');
    }
    return url;
  }

  Uri signalingUri(Map<String, dynamic> config) {
    if (config['protocolVersion'] != protocolVersion) {
      throw const ApiException('PROTOCOL_VERSION');
    }
    final value = _signalingUrl.isEmpty
        ? config['signalingUrl']
        : _signalingUrl;
    final uri = value is String ? Uri.tryParse(value) : null;
    // Chỉ gửi token sang host khác nếu bản build chỉ định WSS tường minh.
    if (uri == null ||
        uri.scheme != 'wss' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.path != '/signaling' ||
        (_signalingUrl.isEmpty && uri.host != base.host)) {
      throw const ApiException('INVALID_SIGNALING_URL');
    }
    return uri;
  }

  /// TLS_CERT_BASE64 chứa chứng chỉ X.509 công khai (DER) cho môi trường nội bộ.
  static SecurityContext? _trust(String encoded) {
    if (encoded.isEmpty) return null;
    try {
      final der = base64Decode(encoded);
      final pem =
          '-----BEGIN CERTIFICATE-----\n${base64Encode(der)}\n-----END CERTIFICATE-----\n';
      return SecurityContext()
        ..setTrustedCertificatesBytes(Platform.isIOS ? der : ascii.encode(pem));
    } on Exception {
      throw const ApiException('INVALID_CERTIFICATE');
    }
  }

  HttpClient newHttpClient() =>
      HttpClient(context: _context)..connectionTimeout = connectTimeout;

  /// Chỉ nhận liên kết HTTPS của máy chủ đang dùng, không đọc PIN từ URL.
  String? inviteCode(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host != base.host ||
        uri.port != base.port ||
        uri.userInfo.isNotEmpty ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return null;
    }
    try {
      final code = uri.queryParametersAll['room']?.singleOrNull?.toUpperCase();
      if (code == null || !RegExp(r'^MMR-[A-Z2-9]{16}$').hasMatch(code)) {
        return null;
      }
      return code;
    } on FormatException {
      return null;
    }
  }

  /// Tạo đường link tham gia phòng từ địa chỉ máy chủ và mã phòng.
  String roomInviteLink(String joinCode) =>
      base.replace(path: '/', queryParameters: {'room': joinCode}).toString();
}
