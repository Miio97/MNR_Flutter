import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/connection_state.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/session_service.dart';

// Chuyển nguyên luồng TLS tới Java. Chỉ ngắt kết nối của bài thử.
Future<void> _forward(Socket mobile, Set<Socket> sockets) async {
  final java = await Socket.connect(InternetAddress.loopbackIPv4, 9444);
  sockets.addAll([mobile, java]);
  void close() {
    sockets.removeAll([mobile, java]);
    mobile.destroy();
    java.destroy();
  }

  mobile.listen(java.add, onDone: close, onError: (Object _) => close());
  java.listen(mobile.add, onDone: close, onError: (Object _) => close());
}

void main() {
  final env = Platform.environment;
  final name = env['MMR_TEST_USER'] ?? '';
  final password = env['MMR_TEST_PASSWORD'] ?? '';
  final cert = env['MMR_TEST_CERT'] ?? '';
  test(
    'Java local • HTTPS, WSS, push, MMRF, khôi phục và thu hồi phiên',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final relay = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <Socket>{};
      relay.listen((s) => _forward(s, sockets));
      final config = AppConfig(
        baseUrl: 'https://127.0.0.1:9443',
        webOrigin: 'https://127.0.0.1:9443',
        signalingUrl: 'wss://127.0.0.1:${relay.port}/signaling',
        certificate: cert,
        heartbeatInterval: const Duration(seconds: 1),
      );
      final session = SessionService(config);
      addTearDown(() async {
        session.dispose();
        await relay.close();
        for (final socket in sockets.toList()) {
          socket.destroy();
        }
      });
      await session.restore();
      expect(session.signedIn, isFalse);
      final api = session.api;
      expect((await api.healthCheck())['status'], 'ok');
      await expectLater(
        api.get('rooms'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'AUTH_REQUIRED')
              .having((e) => e.statusCode, 'HTTP', 401),
        ),
      );
      final serverConfig = await api.getServerConfig();
      expect(serverConfig['protocolVersion'], 1);
      final login = AuthResponse.fromJson(
        await api.post(
          'auth',
          data: {'action': 'LOGIN', 'username': name, 'password': password},
          authenticated: false,
        ),
      );
      expect(login.user?.username, name);
      await session.start(login);
      final signal = session.signal;
      expect(signal.connected, isTrue, reason: session.lastError.toString());
      expect(signal.generation, isNotNull);
      expect((await api.get('rooms'))['success'], true);
      await api.uploadBytes('avatar/get', []);
      await Future.wait([
        signal.request('INBOX_SYNC', {}, expected: 'INBOX_PAGE'),
        signal.request('HEARTBEAT', {}, expected: 'HEARTBEAT_ACK'),
      ]);
      await Future.wait<Object>([
        signal.events
            .firstWhere((e) => e.type == 'INBOX_CHANGED')
            .timeout(const Duration(seconds: 8)),
        api.post(
          'auth',
          data: {
            'action': 'UPDATE_PROFILE',
            'displayName': 'Kiểm thử mobile',
            'username': name,
            'email': '',
          },
        ),
      ]);
      final hex = (await File(
        'docs/api/examples/requests/mmrf-list.hex',
      ).readAsString()).trim().replaceFirst('3a3731', '3a2d31');
      // roomId = -1, không đọc dữ liệu phòng thật.
      final frame = [
        for (int i = 0; i < hex.length; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16),
      ];
      final reply = await api
          .downloadStream(frame)
          .expand((chunk) => chunk)
          .toList();
      expect(reply.take(8), [77, 77, 82, 70, 0, 1, 0, 14]);
      final streamed = await api
          .transferStream(
            Stream.fromIterable([frame.sublist(0, 12), frame.sublist(12)]),
          )
          .expand((chunk) => chunk)
          .toList();
      expect(streamed.take(8), reply.take(8));
      final id = newId();
      final pending = signal.request(
        'HEARTBEAT',
        {},
        id: id,
        expected: 'HEARTBEAT_ACK',
      );
      await expectLater(
        signal.request('HEARTBEAT', {}, id: id),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'REQUEST_ID_REUSED',
          ),
        ),
      );
      await pending;
      await expectLater(
        signal.request('HEARTBEAT', {
          'oversize': 'x' * AppConfig.maxFrameBytes,
        }),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'FRAME_LIMIT'),
        ),
      );
      final inFlight = List.generate(
        12,
        (_) => signal.request('HEARTBEAT', {}, expected: 'HEARTBEAT_ACK'),
      );
      await expectLater(
        signal.request('HEARTBEAT', {}),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'SERVER_BUSY'),
        ),
      );
      await Future.wait(inFlight);
      await expectLater(
        signal.request('HEARTBEAT', {}, timeout: Duration.zero),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'TIMEOUT')),
      );
      expect(signal.pendingCount, 0);
      session.setForeground(false);
      final lost = signal.states.firstWhere(
        (s) => s == ServerConnectionState.reconnecting,
      );
      for (final socket in sockets.toList()) {
        socket.destroy();
      }
      await lost.timeout(const Duration(seconds: 5));
      final reconnected = signal.states.firstWhere(
        (s) => s == ServerConnectionState.connected,
      );
      session.setForeground(true);
      await reconnected.timeout(const Duration(seconds: 10));
      await signal.request('INBOX_SYNC', {}, expected: 'INBOX_PAGE');
      // Lần hai mất mạng ngay khi ứng dụng ở tiền cảnh, không gọi reconnect().
      final auto = signal.states.firstWhere(
        (s) => s == ServerConnectionState.connected,
      );
      for (final socket in sockets.toList()) {
        socket.destroy();
      }
      await auto.timeout(const Duration(seconds: 10));
      expect(session.lastError, isNull);
      await signal.request('HEARTBEAT', {}, expected: 'HEARTBEAT_ACK');
      session.dispose();
      final restored = SessionService(
        AppConfig(
          baseUrl: 'https://127.0.0.1:9443',
          webOrigin: 'https://127.0.0.1:9443',
          signalingUrl: '',
          certificate: cert,
        ),
      );
      addTearDown(restored.dispose);
      await restored.restore();
      expect(
        restored.user?.displayName,
        'Kiểm thử mobile',
        reason: restored.lastError.toString(),
      );
      expect(restored.signal.connected, true);
      await restored.logout();
      expect(restored.signedIn, false);
      expect(restored.signal.connected, false);
      expect(await restored.storage.readToken(), isNull);
      await restored.storage.saveToken(login.token!);
      await restored.restore();
      expect(restored.signedIn, false);
      expect(restored.lastError?.sessionInvalid, true);
      await pumpEventQueue();
      expect(await restored.storage.readToken(), isNull);
    },
    skip:
        !RegExp(r'^mnrqa_[0-9a-f]{32}$').hasMatch(name) ||
            password.isEmpty ||
            cert.isEmpty
        ? 'Cần tài khoản QA riêng và chứng chỉ local.'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
