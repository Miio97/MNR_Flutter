import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:web_socket_channel/io.dart';

import '../config.dart';
import 'api_client.dart';
import 'api_exception.dart';
import 'connection_state.dart';

final class SignalEvent {
  final String type;
  final String? roomId;
  final int? revision;
  final JsonMap body;
  final int _socket;
  SignalEvent.create(
    this.type,
    this.roomId,
    this.revision,
    this.body, [
    this._socket = 0,
  ]);

  SignalEvent._(this.type, this.roomId, this.revision, this.body, this._socket);
}

/// Giao diện tối thiểu cho lớp signaling để dễ kiểm thử đơn vị.
abstract interface class SignalGateway {
  ServerConnectionState get state;
  bool get connected;
  Stream<ServerConnectionState> get states;
  JsonMap? get capabilities;

  StreamSubscription<SignalEvent> onEvent(
    String type,
    void Function(SignalEvent) handler, {
    String? roomId,
  });

  Future<JsonMap> request(
    String type,
    JsonMap body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  });
}

final class SignalingClient implements SignalGateway {
  SignalingClient(this.config);
  final AppConfig config;
  final _events = StreamController<SignalEvent>.broadcast();
  final _states = StreamController<ServerConnectionState>.broadcast();
  final _pending = <String, Completer<JsonMap>>{};
  IOWebSocketChannel? _channel;
  HttpClient? _transport;
  StreamSubscription<dynamic>? _listener;
  Completer<void>? _welcome;
  JsonMap? _hello;
  String? _token;
  Uri? _uri;
  Timer? _heartbeat, _retry;
  int _socket = 0, _attempt = 0;
  bool _disposed = false, _paused = false;
  var _state = ServerConnectionState.disconnected;
  ApiException? lastError;
  void Function()? onSessionInvalid;

  @override
  ServerConnectionState get state => _state;
  @override
  bool get connected => state == ServerConnectionState.connected;
  @override
  Stream<ServerConnectionState> get states => _states.stream;
  Stream<SignalEvent> get events =>
      _events.stream.where((e) => e._socket == _socket);
  int? get generation => _hello?['generation'] as int?;
  @override
  JsonMap? get capabilities => _hello?['body'] as JsonMap?;
  int get pendingCount => _pending.length;

  @override
  StreamSubscription<SignalEvent> onEvent(
    String type,
    void Function(SignalEvent) handler, {
    String? roomId,
  }) => events
      .where((e) => e.type == type && (roomId == null || e.roomId == roomId))
      .listen(handler);

  void _setState(ServerConnectionState next) {
    if (_state == next || _disposed) return;
    _state = next;
    _states.add(next);
  }

  /// Dùng cấu hình lấy từ GET config. Không cho chuyển token sang host tùy ý.
  Future<void> connect(JsonMap serverConfig, String token) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    final uri = config.signalingUri(serverConfig);
    if (connected && _token == token && _uri == uri) return;
    _token = token;
    _uri = uri;
    _attempt = 0;
    await reconnect();
  }

  /// Thay hẳn socket, không gửi lại các yêu cầu đang dở.
  Future<void> reconnect() async {
    final token = _token;
    final uri = _uri;
    if (_disposed || token == null || uri == null) {
      throw const ApiException('AUTH_REQUIRED');
    }
    _release();
    final socket = _socket;
    _setState(
      _attempt == 0
          ? ServerConnectionState.connecting
          : ServerConnectionState.reconnecting,
    );
    try {
      final client = _transport = config.newHttpClient();
      final channel = _channel = IOWebSocketChannel.connect(
        uri,
        headers: {'Origin': config.origin},
        customClient: client,
        connectTimeout: config.connectTimeout,
      );
      final received = _welcome = Completer<void>();
      _listener = channel.stream.listen(
        (data) => _receive(socket, data),
        onError: (Object error) =>
            _lost(socket, const ApiException('NETWORK_ERROR')),
        onDone: () => _lost(socket, const ApiException('CONNECTION_CLOSED')),
        cancelOnError: true,
      );
      await Future.wait([
        channel.ready,
        received.future,
      ], eagerError: true).timeout(config.connectTimeout);
      if (socket != _socket) throw const ApiException('CONNECTION_CLOSED');
      _setState(ServerConnectionState.authenticating);
      await _request('AUTHENTICATE', {
        'token': token,
        'maxFrameBytes': AppConfig.maxFrameBytes,
      }, expected: 'AUTHENTICATED');
      if (socket != _socket) throw const ApiException('CONNECTION_CLOSED');
      _attempt = 0;
      lastError = null;
      _setState(ServerConnectionState.connected);
      _scheduleHeartbeat(socket);
    } catch (e) {
      final error = ApiException.transport(e);
      _lost(socket, error);
      throw error;
    }
  }

  void _receive(int socket, dynamic data) {
    if (socket != _socket) return;
    try {
      if (data is! String ||
          data.length > AppConfig.maxFrameBytes ||
          utf8.encode(data).length > AppConfig.maxFrameBytes) {
        throw const ApiException('FRAME_LIMIT');
      }
      final raw = jsonDecode(data);
      if (raw is! JsonMap ||
          raw['version'] != AppConfig.protocolVersion ||
          raw['type'] is! String ||
          raw['body'] is! JsonMap) {
        throw const ApiException('INVALID_RESPONSE');
      }
      final type = raw['type'] as String;
      final body = raw['body'] as JsonMap;
      if (_hello == null) {
        if (type != 'SERVER_WELCOME' ||
            body['protocolVersion'] != AppConfig.protocolVersion ||
            raw['generation'] is! int ||
            raw['connectionId'] is! String ||
            raw['serverEpoch'] is! String ||
            body['maxFrameBytes'] is! int) {
          throw const ApiException('PROTOCOL_VERSION');
        }
        _hello = raw;
        _welcome!.complete();
        return;
      }
      for (final k in ['serverEpoch', 'connectionId', 'generation']) {
        if (raw[k] != _hello![k]) return;
      }
      final id = raw['requestId'];
      if (id != null) {
        if (id is! String) throw const ApiException('INVALID_RESPONSE');
        final pending = _pending.remove(id);
        if (pending == null) return; // ACK quá hạn không phải push.
        if (type == 'ERROR') {
          final code = body['code'];
          final failure = ApiException(
            code is String ? code : 'SERVER_ERROR',
            requestId: id,
          );
          pending.completeError(failure);
          if (failure.sessionInvalid) _lost(socket, failure);
        } else {
          pending.complete(raw);
        }
      } else if (connected) {
        _events.add(
          SignalEvent._(
            type,
            raw['roomId'] as String?,
            raw['revision'] as int?,
            body,
            socket,
          ),
        );
      }
    } on ApiException catch (e) {
      _lost(socket, e);
    } on FormatException {
      _lost(socket, const ApiException('INVALID_RESPONSE'));
    } on TypeError {
      _lost(socket, const ApiException('INVALID_RESPONSE'));
    }
  }

  @override
  Future<JsonMap> request(
    String type,
    JsonMap body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) async {
    if (!connected) throw const ApiException('CONNECTION_CLOSED');
    if (type == 'AUTHENTICATE') {
      throw const ApiException('ALREADY_AUTHENTICATED');
    }
    return _request(
      type,
      body,
      roomId: roomId,
      id: id,
      expected: expected,
      timeout: timeout,
    );
  }

  Future<JsonMap> _request(
    String type,
    JsonMap body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) async {
    final hello = _hello!;
    final requestId = id ?? newId();
    if (!RegExp(r'^[A-Z_][A-Z0-9_]{1,47}$').hasMatch(type) ||
        !RegExp(r'^[A-Za-z0-9_-]{1,96}$').hasMatch(requestId) ||
        (roomId != null &&
            !RegExp(r'^[A-Za-z0-9_-]{1,96}$').hasMatch(roomId))) {
      throw const ApiException('INVALID_REQUEST');
    }
    if (_pending.containsKey(requestId)) {
      throw const ApiException('REQUEST_ID_REUSED');
    }
    if (_pending.length >= 12) throw const ApiException('SERVER_BUSY');
    final message = jsonEncode({
      'version': AppConfig.protocolVersion,
      'type': type,
      'requestId': requestId,
      'serverEpoch': hello['serverEpoch'],
      'connectionId': hello['connectionId'],
      'generation': hello['generation'],
      'roomId': ?roomId,
      'body': body,
    });
    if (utf8.encode(message).length >
        min(AppConfig.maxFrameBytes, capabilities!['maxFrameBytes'] as int)) {
      throw const ApiException('FRAME_LIMIT');
    }
    final entry = _pending[requestId] = Completer<JsonMap>();
    try {
      _channel!.sink.add(message);
      final frame = await entry.future.timeout(
        timeout ?? config.requestTimeout,
      );
      if (expected != null && frame['type'] != expected ||
          roomId != null && frame['roomId'] != roomId) {
        throw ApiException('UNEXPECTED_REPLY', requestId: requestId);
      }
      return frame['body'] as JsonMap;
    } catch (e) {
      throw ApiException.transport(e, requestId: requestId);
    } finally {
      if (_pending[requestId] == entry) _pending.remove(requestId);
    }
  }

  void _scheduleHeartbeat(int socket, {bool immediate = false}) {
    if (_paused || !connected || socket != _socket) return;
    _heartbeat?.cancel();
    _heartbeat = Timer(
      immediate ? Duration.zero : config.heartbeatInterval,
      () async {
        try {
          await request('HEARTBEAT', {}, expected: 'HEARTBEAT_ACK');
        } on ApiException catch (e) {
          if (e.code != 'SERVER_BUSY') {
            _lost(socket, e);
            return;
          }
        }
        _scheduleHeartbeat(socket);
      },
    );
  }

  void _lost(int socket, ApiException error) {
    if (socket != _socket || _disposed) return;
    _release();
    lastError = error;
    if (error.sessionInvalid) {
      _token = null;
      _setState(ServerConnectionState.failed);
      onSessionInvalid?.call();
    } else if (error.retryable && _token != null) {
      _setState(ServerConnectionState.reconnecting);
      if (!_paused) {
        final delay = min(16, 1 << min(_attempt++, 4));
        _retry = Timer(Duration(seconds: delay), _retryConnect);
      }
    } else {
      _setState(ServerConnectionState.failed);
    }
  }

  Future<void> _retryConnect() async {
    try {
      await reconnect();
    } on ApiException {
      // _lost đã cập nhật trạng thái và lịch thử tiếp theo.
    }
  }

  /// iOS/Android có thể đóng socket khi ứng dụng chạy nền.
  void setForeground(bool active) {
    if (_disposed || active == !_paused) return;
    _paused = !active;
    if (!active) {
      _retry?.cancel();
      _heartbeat?.cancel();
    } else if (connected) {
      _scheduleHeartbeat(_socket, immediate: true);
    } else if (_channel == null &&
        state == ServerConnectionState.reconnecting &&
        _retry?.isActive != true) {
      unawaited(_retryConnect());
    }
  }

  void _release() {
    _socket++;
    _heartbeat?.cancel();
    _retry?.cancel();
    unawaited(_listener?.cancel());
    _listener = null;
    unawaited(_channel?.sink.close());
    _channel = null;
    _transport?.close(force: true);
    _transport = null;
    if (_welcome != null && !_welcome!.isCompleted) {
      _welcome!.completeError(const ApiException('CONNECTION_CLOSED'));
    }
    _welcome = null;
    _hello = null;
    for (final e in _pending.entries) {
      e.value.completeError(
        ApiException('CONNECTION_CLOSED', requestId: e.key),
      );
    }
    _pending.clear();
  }

  void disconnect() {
    lastError = null;
    _attempt = 0;
    _token = null;
    _uri = null;
    _release();
    _setState(ServerConnectionState.disconnected);
  }

  void dispose() {
    if (_disposed) return;
    disconnect();
    _disposed = true;
    unawaited(_events.close());
    unawaited(_states.close());
  }
}
