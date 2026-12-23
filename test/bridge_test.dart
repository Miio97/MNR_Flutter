import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/connection_state.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/services/storage_service.dart';

Matcher fails(String code) =>
    throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('Chỉ nhận HTTPS và địa chỉ gốc', () {
    for (final bad in [
      'http://host',
      'https://user@host',
      'https://host/api/v1',
      'https://host?x=1',
      'https://host#x',
    ]) {
      expect(() => AppConfig(baseUrl: bad), fails('INVALID_API_URL'));
    }
    expect(() => AppConfig(certificate: '!'), fails('INVALID_CERTIFICATE'));
  });

  test('WSS phải đúng phiên bản, máy chủ và đường dẫn', () {
    final config = AppConfig(baseUrl: 'https://a.test:9443/');
    expect(config.origin, 'https://a.test:9443');
    Uri parse(String uri) =>
        config.signalingUri({'protocolVersion': 1, 'signalingUrl': uri});
    expect(parse('wss://a.test:9444/signaling').port, 9444);
    expect(
      () => config.signalingUri({'protocolVersion': 2}),
      fails('PROTOCOL_VERSION'),
    );
    for (final bad in [
      'ws://a.test/signaling',
      'wss://b.test/signaling',
      'wss://a.test/',
      'wss://a.test/signaling?key=x',
    ]) {
      expect(() => parse(bad), fails('INVALID_SIGNALING_URL'));
    }
    final override = AppConfig(
      baseUrl: 'https://a.test',
      signalingUrl: 'wss://b.test/signaling',
    );
    expect(override.signalingUri({'protocolVersion': 1}).host, 'b.test');
  });

  test('ID phù hợp lệnh phòng Java và không trùng trong lô thử', () {
    final ids = List.generate(200, (_) => newId());
    expect(ids.toSet(), hasLength(200));
    expect(ids, everyElement(matches(RegExp(r'^[a-zA-Z0-9_-]{16,64}$'))));
  });

  test('Lỗi tạm thời khác thu hồi phiên, không in dữ liệu máy chủ', () {
    const revoked = ApiException('SESSION_REVOKED', message: 'private');
    expect(revoked.toString(), isNot(contains('private')));
    expect(revoked.retryable, isFalse);
    expect(revoked.sessionInvalid, isTrue);
    expect(ApiException.transport(TimeoutException('')).code, 'TIMEOUT');
    const down = ApiException('DATABASE_UNAVAILABLE');
    expect(down.retryable, isTrue);
    expect(down.sessionInvalid, isFalse);
  });

  test(
    'Kho phiên và clientInfo tách theo server, ID ổn định sau logout',
    () async {
      final config = AppConfig();
      final storage = StorageService(config);
      final other = StorageService(AppConfig(baseUrl: 'https://other.test'));
      final ids = await Future.wait([
        storage.clientInfo(),
        storage.clientInfo(),
      ]);
      expect(ids.first, ids.last);
      expect(await other.clientInfo(), isNot(ids.first));
      await storage.saveToken('opaque');
      expect(await other.readToken(), isNull);
      final again = StorageService(config);
      expect(await again.readToken(), 'opaque');
      await storage.clearToken();
      expect(await again.readToken(), isNull);
      expect(await again.clientInfo(), ids.first);
    },
  );

  test(
    'HTTPS chặn ghi đè Bearer, URL ngoài, JSON quá lớn và stream phiên cũ',
    () async {
      final session = SessionService(AppConfig());
      addTearDown(session.dispose);
      final api = session.api;
      expect(() => api.setToken('bad'), fails('INVALID_TOKEN'));
      await expectLater(api.get('../other'), fails('INVALID_REQUEST'));
      await expectLater(
        api.get('rooms', headers: {'Authorization': 'x'}),
        fails('INVALID_REQUEST'),
      );
      await expectLater(
        api.post('auth', data: {'test': 'à' * 8192}),
        fails('REQUEST_TOO_LARGE'),
      );
      final old = api.downloadStream([1]);
      api.clearToken();
      await expectLater(old.drain<void>(), fails('CONNECTION_CLOSED'));
      api.close();
      await expectLater(api.healthCheck(), fails('CONNECTION_CLOSED'));
    },
  );

  test('Không gửi lệnh trước xác thực hoặc sau hủy socket', () async {
    final signal = SignalingClient(AppConfig());
    expect(signal.state, ServerConnectionState.disconnected);
    await expectLater(
      signal.request('HEARTBEAT', {}),
      fails('CONNECTION_CLOSED'),
    );
    await expectLater(signal.reconnect(), fails('AUTH_REQUIRED'));
    final done = signal.events.drain<void>();
    signal.dispose();
    await done;
    await expectLater(signal.connect({}, 'x'), fails('CONNECTION_CLOSED'));
    expect(signal.pendingCount, 0);
  });

  test(
    'Không khôi phục phiên lỗi hoặc chấp nhận kết quả đăng nhập thiếu dữ liệu',
    () async {
      final session = SessionService(AppConfig());
      addTearDown(session.dispose);
      await session.storage.saveToken('malformed');
      await session.restore();
      expect(session.signedIn, false);
      expect(session.lastError?.sessionInvalid, true);
      await session.restore();
      expect(await session.storage.readToken(), isNull);
      await expectLater(
        session.start(AuthResponse.fromJson({'success': true, 'code': 'OK'})),
        fails('INVALID_SESSION_RESPONSE'),
      );
      expect(session.signedIn, false);
    },
  );
}
