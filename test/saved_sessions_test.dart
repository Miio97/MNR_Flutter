import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/session_service.dart';

String _token(int id) => '$id' * 43;

Map<String, dynamic> _response(int id, {String? token}) => {
  'success': true,
  'code': 'OK',
  'user': {
    'id': id,
    'username': 'demo$id',
    'displayName': 'Demo $id',
    'email': 'private@example.invalid',
  },
  'token': token ?? _token(id),
  'expiresAt': DateTime.now()
      .toUtc()
      .add(const Duration(hours: 1))
      .toIso8601String(),
};

SessionService _session(
  MockClientHandler auth, {
  String url = 'https://example.invalid',
}) {
  final client = MockClient((request) async {
    // Không mở socket thật. Lỗi WSS không làm mất phiên HTTPS.
    if (request.url.path == '/api/v1/config') return http.Response('{}', 200);
    expect(request.url.path, '/api/v1/auth');
    expect(request.method, 'POST');
    return auth(request);
  });
  final session = SessionService(AppConfig(baseUrl: url), client: client);
  addTearDown(session.dispose);
  return session;
}

Matcher _fails(String code) =>
    throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

Future<List<int>> _ids(SessionService session) async =>
    (await session.savedAccounts()).map((item) => item.id).toList();

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('Đổi, chọn lại và đăng xuất chỉ tác động tài khoản hiện tại', () async {
    final actions = <String>[];
    final session = _session((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      actions.add(body['action'] as String);
      if (body['action'] == 'LOGOUT') {
        expect(request.headers['Authorization'], 'Bearer ${_token(3)}');
        return http.Response('{"success":true}', 200);
      }
      expect(request.headers['Authorization'], 'Bearer ${_token(1)}');
      expect(body.keys, unorderedEquals(['action', 'clientInfo']));
      expect(body['clientInfo'], startsWith('mobile:'));
      return http.Response(jsonEncode(_response(1, token: _token(3))), 200);
    });
    await session.start(AuthResponse.fromJson(_response(1)));
    await session.switchAccount();
    await session.start(AuthResponse.fromJson(_response(2)));
    await session.switchAccount();
    await session.restore();
    expect(session.signedIn, isFalse);
    expect(actions, isEmpty);
    expect(await _ids(session), [2, 1]);
    final other = _session(
      (_) async => fail('Sai server'),
      url: 'https://other.invalid',
    );
    expect(await _ids(other), isEmpty);
    await session.resumeSaved(1);
    expect(session.user?.id, 1);
    expect(session.remembered, isTrue);
    expect(await _ids(session), [1, 2]);
    expect(await session.storage.readToken(), _token(3));
    await session.logout();
    expect(actions, ['RESUME_SESSION', 'LOGOUT']);
    expect(await _ids(session), [2]);
    await session.forgetSaved(2);
    expect(await _ids(session), isEmpty);
  });

  test('Bỏ lưu khi đăng nhập lại không để lại phiên trên máy', () async {
    var loggedOut = false;
    final session = _session((request) async {
      expect(jsonDecode(request.body)['action'], 'LOGOUT');
      expect(request.headers['Authorization'], 'Bearer ${_token(3)}');
      loggedOut = true;
      return http.Response('{"success":true}', 200);
    });
    await session.start(AuthResponse.fromJson(_response(1)));
    await session.switchAccount();
    await session.start(
      AuthResponse.fromJson(_response(1, token: _token(3))),
      remember: false,
    );
    expect(session.signedIn, isTrue);
    expect(session.remembered, isFalse);
    expect(await session.storage.readToken(), isNull);
    expect(await _ids(session), isEmpty);
    await session.switchAccount();
    expect(loggedOut, isTrue);
    expect(session.signedIn, isFalse);
  });

  test('Mất mạng giữ phiên chưa xác minh, thu hồi chỉ gỡ đúng mục', () async {
    var offline = true;
    final session = _session((request) async {
      if (offline) throw http.ClientException('offline');
      return http.Response('{"success":false,"code":"SESSION_REVOKED"}', 200);
    });
    await session.start(AuthResponse.fromJson(_response(1)));
    await session.switchAccount();
    await session.start(AuthResponse.fromJson(_response(2)));
    await session.switchAccount();
    await expectLater(session.resumeSaved(1), _fails('NETWORK_ERROR'));
    expect(session.user, isNull);
    expect(await _ids(session), [2, 1]);
    offline = false;
    await expectLater(session.resumeSaved(1), _fails('SESSION_REVOKED'));
    expect(session.user, isNull);
    expect(await _ids(session), [2]);
  });

  test(
    'Token cũ chỉ được chuyển thành tài khoản sau khi máy chủ xác nhận',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'mmr.https://example.invalid.session': _token(1),
      });
      final ready = Completer<void>();
      final reply = Completer<http.Response>();
      final session = _session((request) async {
        ready.complete();
        return reply.future;
      });
      final restore = session.restore();
      await ready.future;
      expect(session.signedIn, isFalse);
      expect(await _ids(session), isEmpty);
      await expectLater(session.resumeSaved(1), _fails('SERVER_BUSY'));
      reply.complete(http.Response(jsonEncode(_response(1)), 200));
      await restore;
      expect(session.user?.id, 1);
      expect(await _ids(session), [1]);
      final raw = await const FlutterSecureStorage().read(
        key: 'mmr.https://example.invalid.session',
      );
      expect(raw, isNot(contains('private@example.invalid')));
      final next = _session(
        (request) async => http.Response(jsonEncode(_response(2)), 200),
      );
      await next.restore();
      expect(next.user, isNull);
      expect(next.lastError?.sessionInvalid, isTrue);
      expect(await _ids(next), isEmpty);
    },
  );

  test(
    'Không tự chuyển phiên khi quay lại từ nhập OTP hoặc chọn tài khoản khác',
    () async {
      var calls = 0;
      final session = _session((request) async {
        calls++;
        throw http.ClientException('offline');
      });
      await session.start(AuthResponse.fromJson(_response(1)));
      await session.switchAccount();
      await session.start(AuthResponse.fromJson(_response(2)));
      session.dispose();
      final next = _session((request) async {
        calls++;
        throw http.ClientException('offline');
      });
      await next.restore();
      expect(calls, 1);
      next.cancelRestoreRetry();
      next.setForeground(true);
      await pumpEventQueue();
      expect(calls, 1);
      await expectLater(next.resumeSaved(1), _fails('NETWORK_ERROR'));
      next.setForeground(true);
      await pumpEventQueue();
      expect(calls, 2);
      expect(await _ids(next), [2, 1]);
    },
  );

  test(
    'Không nhận phiên từ dữ liệu sai kiểu, sai thời hạn hoặc sai mã thành công',
    () async {
      final reply = _response(1);
      final session = _session(
        (request) async => http.Response(jsonEncode(reply), 200),
      );
      await session.start(AuthResponse.fromJson(_response(1)));
      await session.switchAccount();
      for (final bad in [
        {'user': 'invalid'},
        {'expiresAt': 'invalid'},
        {'code': 'OTP_REQUIRED'},
      ]) {
        reply
          ..clear()
          ..addAll(_response(1))
          ..addAll(bad);
        await expectLater(
          session.resumeSaved(1),
          _fails('INVALID_SESSION_RESPONSE'),
        );
        expect(session.signedIn, isFalse);
        expect(await _ids(session), [1]);
      }
    },
  );
}
