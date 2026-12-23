import 'dart:async';
import 'dart:io';

/// Không lưu nội dung gói tin, token hoặc lỗi nội bộ vào thông báo log.
final class ApiException implements Exception {
  final String code;
  final String message;
  final int? statusCode;
  final String? requestId;

  const ApiException(
    this.code, {
    this.message = '',
    this.statusCode,
    this.requestId,
  });

  bool get sessionInvalid => const {
    'SESSION_INVALID',
    'SESSION_EXPIRED',
    'SESSION_REVOKED',
  }.contains(code);

  /// Chỉ gợi ý cho kết nối hoặc truy vấn đọc. Không tự phát lại lệnh ghi.
  bool get retryable =>
      const {
        'TIMEOUT',
        'CONNECTION_CLOSED',
        'NETWORK_ERROR',
        'DATABASE_UNAVAILABLE',
        'SERVER_BUSY',
        'SERVER_ERROR',
        'CHAT_BUSY',
        'RATE_LIMIT',
        'PIN_RATE_LIMIT',
      }.contains(code) ||
      (statusCode ?? 0) >= 500;

  static ApiException transport(Object error, {String? requestId}) {
    if (error is ApiException) return error;
    final code = switch (error) {
      TimeoutException() => 'TIMEOUT',
      TlsException() => 'TLS_ERROR',
      FormatException() => 'INVALID_RESPONSE',
      _ => 'NETWORK_ERROR',
    };
    return ApiException(code, requestId: requestId);
  }

  @override
  String toString() => 'ApiException($code)';
}
