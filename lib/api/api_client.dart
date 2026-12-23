import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../config.dart';
import 'api_exception.dart';

typedef JsonMap = Map<String, dynamic>;

/// Truyền trực tiếp stream tới IOClient để giữ backpressure khi gửi tệp lớn.
final class _Request extends http.BaseRequest with http.Abortable {
  final Stream<List<int>> bytes;
  @override
  final Future<void> abortTrigger;

  _Request(super.method, super.url, this.bytes, this.abortTrigger);

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(bytes);
  }
}

final class ApiClient {
  ApiClient(this.config, {required this._clientInfo, http.Client? client})
    : _client = client ?? IOClient(config.newHttpClient());

  final AppConfig config;
  final Future<String> Function() _clientInfo;
  final http.Client _client;
  final _active = <Completer<void>>{};
  static const transferType = 'application/vnd.minimeeting.transfer';
  String? _token;
  int _session = 0;
  bool _closed = false;
  void Function()? onSessionInvalid;

  void setToken(String token) {
    if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token)) {
      throw const ApiException('INVALID_TOKEN');
    }
    if (_token != token) clearToken();
    _token = token;
  }

  void clearToken() {
    _session++;
    _token = null;
    for (final abort in _active.toList()) {
      if (!abort.isCompleted) abort.complete();
    }
  }

  /// Tách phiên cũ ngay cả khi Java còn đang xử lý LOGOUT.
  Future<void> logout() async {
    final token = _token;
    clearToken();
    if (token == null) return;
    await _json(
      'auth',
      utf8.encode(jsonEncode({'action': 'LOGOUT'})),
      const {'Content-Type': 'application/json'},
      token,
      null,
    );
  }

  Future<JsonMap> healthCheck() => get('health', authenticated: false);
  Future<JsonMap> getServerConfig() => get('config', authenticated: false);

  Future<JsonMap> get(
    String path, {
    Map<String, String> headers = const {},
    bool authenticated = true,
  }) => request(path, headers: headers, authenticated: authenticated);

  Future<JsonMap> post(
    String path, {
    required JsonMap data,
    Map<String, String> headers = const {},
    String? requestId,
    bool authenticated = true,
    Duration? timeout,
  }) => request(
    path,
    body: data,
    headers: headers,
    requestId: requestId,
    authenticated: authenticated,
    timeout: timeout,
  );

  /// Đường dẫn tương đối dưới /api/v1. Có body là POST, còn lại là GET.
  Future<JsonMap> request(
    String path, {
    JsonMap? body,
    Map<String, String> headers = const {},
    String? requestId,
    bool authenticated = true,
    Duration? timeout,
  }) async {
    final session = _session;
    // Java đối chiếu clientInfo của RESUME_SESSION với bản ghi khi LOGIN.
    // Không dùng phiên bản app hay thông tin đổi theo lần chạy ở đây.
    if (path == 'auth' &&
        (body?['action'] == 'LOGIN' || body?['action'] == 'RESUME_SESSION')) {
      try {
        body = {...body!, 'clientInfo': await _clientInfo()};
      } catch (_) {
        throw const ApiException('STORAGE_ERROR');
      }
      if (session != _session) throw const ApiException('CONNECTION_CLOSED');
    }
    final bytes = body == null ? null : utf8.encode(jsonEncode(body));
    if (bytes != null && bytes.length > 16384) {
      throw const ApiException('REQUEST_TOO_LARGE');
    }
    return _json(
      path,
      bytes,
      {
        if (body != null) 'Content-Type': 'application/json',
        ...headers,
        'Idempotency-Key': ?requestId,
      },
      authenticated ? _token : null,
      timeout,
    );
  }

  /// POST byte ảnh hoặc body rỗng cho avatar/get và avatar/delete.
  /// credential là vé avatar một lần, không ghi đè phiên đăng nhập.
  Future<JsonMap> uploadBytes(
    String path,
    List<int> bytes, {
    String contentType = 'application/octet-stream',
    Map<String, String> headers = const {},
    String? credential,
  }) => _json(
    path,
    bytes,
    {'Content-Type': contentType, ...headers},
    credential ?? _token,
    null,
  );

  Future<JsonMap> _json(
    String path,
    List<int>? bytes,
    Map<String, String> headers,
    String? token,
    Duration? timeout,
  ) async {
    final response = _send(
      _session,
      path,
      token,
      headers,
      body: bytes == null ? null : Stream.value(bytes),
      length: bytes?.length,
      timeout: timeout,
    );
    final value = await response.first;
    return value as JsonMap;
  }

  /// Đọc phản hồi nhị phân của một POST nhỏ, ví dụ DOWNLOAD_REQUEST.
  Stream<List<int>> downloadStream(List<int> frame) =>
      transferStream(Stream.value(frame), contentLength: frame.length);

  /// Nhận và gửi các khung MMRF. FileApi chịu trách nhiệm kiểm tra type 14.
  Stream<List<int>> transferStream(
    Stream<List<int>> frames, {
    int? contentLength,
  }) {
    return _send(
      _session,
      'transfers',
      _token,
      const {'Content-Type': transferType},
      body: frames,
      length: contentLength,
      binary: true,
      timeout: const Duration(seconds: 180),
    ).cast<List<int>>();
  }

  Stream<Object> _send(
    int session,
    String path,
    String? token,
    Map<String, String> headers, {
    Stream<List<int>>? body,
    int? length,
    bool binary = false,
    Duration? timeout,
  }) async* {
    if (_closed || session != _session) {
      throw const ApiException('CONNECTION_CLOSED');
    }
    if (!RegExp(r'^[a-zA-Z0-9_-]+(/[a-zA-Z0-9_-]+)*$').hasMatch(path) ||
        headers.keys.any(
          (k) => const {
            'authorization',
            'host',
            'content-length',
            'transfer-encoding',
          }.contains(k.toLowerCase()),
        )) {
      throw const ApiException('INVALID_REQUEST');
    }
    if (_active.length >= 16) throw const ApiException('SERVER_BUSY');
    final abort = Completer<void>();
    final duration = timeout ?? config.requestTimeout;
    final request =
        _Request(
            body == null ? 'GET' : 'POST',
            config.base.resolve('/api/v1/$path'),
            body ?? const Stream.empty(),
            abort.future,
          )
          ..followRedirects = false
          ..contentLength = length
          ..headers.addAll(headers);
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    _active.add(abort);
    final timer = Timer(duration, () {
      if (!abort.isCompleted) abort.complete();
    });
    try {
      final res = await _client.send(request).timeout(duration);
      if (session != _session) throw const ApiException('CONNECTION_CLOSED');
      final ok = res.statusCode >= 200 && res.statusCode < 300;
      if (binary && ok && res.headers['content-type'] == transferType) {
        await for (final chunk in res.stream) {
          if (abort.isCompleted) {
            throw const ApiException('TRANSFER_INTERRUPTED');
          }
          yield chunk;
        }
        return;
      }
      final buffer = BytesBuilder(copy: false);
      await for (final part in res.stream) {
        if (buffer.length + part.length > 8 * 1024 * 1024) {
          throw const ApiException('RESPONSE_TOO_LARGE');
        }
        buffer.add(part);
      }
      if (session != _session) throw const ApiException('CONNECTION_CLOSED');
      final raw = utf8.decode(buffer.takeBytes(), allowMalformed: !ok);
      Object? data;
      try {
        data = jsonDecode(raw);
      } on FormatException {
        if (ok) rethrow;
      }
      final value = data is JsonMap ? data : null;
      if (!ok || value?['success'] == false) {
        final code = value?['code'];
        final message = value?['message'];
        final error = ApiException(
          code is String ? code : 'HTTP_${res.statusCode}',
          message: message is String ? message : '',
          statusCode: res.statusCode,
          requestId: headers['Idempotency-Key'],
        );
        if (token != null && token == _token && error.sessionInvalid) {
          onSessionInvalid?.call();
        }
        throw error;
      }
      if (binary || value == null) throw const ApiException('INVALID_RESPONSE');
      yield value;
    } on http.RequestAbortedException {
      throw ApiException(
        timer.isActive ? 'CONNECTION_CLOSED' : 'TIMEOUT',
        requestId: headers['Idempotency-Key'],
      );
    } on Exception catch (e) {
      throw ApiException.transport(e, requestId: headers['Idempotency-Key']);
    } finally {
      timer.cancel();
      _active.remove(abort);
      if (!abort.isCompleted) abort.complete();
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    clearToken();
    _client.close();
  }
}
