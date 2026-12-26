import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/account_controller.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/avatar_cache_service.dart';
import 'package:mnr_flutter/services/session_service.dart';

typedef _Json = Map<String, dynamic>;

const _ok = {'success': true, 'code': 'OK'};
const _user = {
  'id': 7,
  'username': 'testUser',
  'displayName': 'Hà',
  'email': 'ha@example.invalid',
};
const _updated = {
  'id': 7,
  'username': 'TestMai',
  'displayName': 'Ngọc Mai',
  'email': 'mai@example.invalid',
};

AuthResponse _sessionResponse() => AuthResponse.fromJson({
  ..._ok,
  'user': _user,
  'token': 'a' * 43,
  'expiresAt': DateTime.now()
      .toUtc()
      .add(const Duration(hours: 1))
      .toIso8601String(),
});

Matcher _error(String code) =>
    throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

_Json _body(http.Request request) =>
    jsonDecode(utf8.decode(request.bodyBytes)) as _Json;

void main() {
  late SessionService session;
  late AccountController account;
  late AvatarCacheService cache;
  late FutureOr<_Json> Function(http.Request) respond;

  Future<void> start({bool remember = true}) async {
    FlutterSecureStorage.setMockInitialValues({});
    final config = AppConfig(baseUrl: 'https://example.invalid');
    final temp = await Directory.systemTemp.createTemp('mmr_account_test_');
    addTearDown(() => temp.delete(recursive: true));
    cache = AvatarCacheService(config, baseDirectory: temp);
    final client = MockClient((request) async {
      if (request.url.path == '/api/v1/config') return http.Response('{}', 200);
      expect(request.method, 'POST');
      expect(request.headers['Authorization'], 'Bearer ${'a' * 43}');
      final data = request.url.path == '/api/v1/avatar/get'
          ? {'success': true, 'version': ''}
          : await respond(request);
      return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
    });
    session = SessionService(config, client: client);
    addTearDown(session.dispose);
    await session.start(_sessionResponse(), remember: remember);
    account = AccountController(session: session, avatarCache: cache);
    addTearDown(account.dispose);
    final loaded = Completer<void>();
    void check() {
      if (!account.loadingAvatar && !loaded.isCompleted) loaded.complete();
    }

    account.addListener(check);
    check();
    await loaded.future;
    account.removeListener(check);
  }

  Future<void> rename() => account.updateProfile(
    username: 'TestMai',
    displayName: ' Ngọc Mai ',
    email: ' mai@example.invalid ',
  );

  test('Chữ viết tắt không tách cặp surrogate hoặc dấu tổ hợp', () {
    expect(AccountController.initialsOf('👩‍💻 Mai'), '👩‍💻M');
    expect(AccountController.initialsOf('a\u0301nh'), 'A\u0301');
  });

  test('Đổi hồ sơ đồng bộ tên đã lưu, giữ token và hạn phiên', () async {
    await start();
    final expires = session.expiresAt;
    respond = (request) {
      expect(request.url.path, '/api/v1/auth');
      expect(_body(request), {
        'action': 'UPDATE_PROFILE',
        'username': 'TestMai',
        'displayName': 'Ngọc Mai',
        'email': 'mai@example.invalid',
      });
      return {..._ok, 'user': _updated};
    };
    await rename();
    expect(account.email, 'mai@example.invalid');
    expect(account.initials, 'NM');
    expect(session.user?.emailVerified, isFalse);
    final saved = (await session.savedAccounts()).single;
    expect(saved.username, 'TestMai');
    expect(saved.displayName, 'Ngọc Mai');
    expect(saved.expiresAt, expires);
    expect(session.expiresAt, expires);
    expect(await session.storage.readToken(), 'a' * 43);
  });

  test(
    'OTP tài khoản và mật khẩu dùng email đã lưu, không tự lưu phiên tạm',
    () async {
      await start(remember: false);
      final sent = <_Json>[];
      respond = (request) {
        final body = _body(request);
        sent.add(body);
        if (body['action'] == 'UPDATE_PROFILE') {
          return {..._ok, 'user': _updated};
        }
        if ((body['action'] as String).startsWith('REQUEST_')) {
          return {'success': true, 'code': 'OTP_REQUIRED'};
        }
        return {
          ..._ok,
          'user': {..._updated, 'emailVerified': true},
        };
      };
      await rename();
      await account.requestEmailVerification();
      await expectLater(account.verifyEmail('1'), _error('OTP_INCOMPLETE'));
      await account.verifyEmail('012345');
      expect(session.user?.emailVerified, isTrue);
      await account.changePassword(password: 'old ', newPassword: 'MớiMới1! ');
      await account.requestPasswordReset();
      await account.resetPassword(otp: '000009', password: 'MớiMới2!');
      expect(sent.skip(1), [
        {
          'action': 'REQUEST_EMAIL_VERIFICATION',
          'email': 'mai@example.invalid',
        },
        {
          'action': 'VERIFY_EMAIL',
          'email': 'mai@example.invalid',
          'otp': '012345',
        },
        {
          'action': 'CHANGE_PASSWORD',
          'password': 'old ',
          'newPassword': 'MớiMới1! ',
        },
        {
          'action': 'REQUEST_ACCOUNT_PASSWORD_RESET',
          'email': 'mai@example.invalid',
        },
        {
          'action': 'RESET_ACCOUNT_PASSWORD',
          'email': 'mai@example.invalid',
          'otp': '000009',
          'password': 'MớiMới2!',
        },
      ]);
      expect(session.signedIn, isTrue);
      expect(session.remembered, isFalse);
      expect(await session.savedAccounts(), isEmpty);
      expect(await session.storage.readToken(), isNull);
    },
  );

  test(
    'Không thay danh tính nếu hồ sơ lỗi, bị trùng hoặc trả sai user',
    () async {
      await start();
      for (final reply in [
        _ok,
        {..._ok, 'user': 'invalid'},
        {
          ..._ok,
          'user': {..._updated, 'id': 8},
        },
      ]) {
        respond = (_) => reply;
        await expectLater(rename(), _error('INVALID_RESPONSE'));
      }
      respond = (_) => {'success': false, 'code': 'EMAIL_TAKEN'};
      await expectLater(rename(), _error('EMAIL_TAKEN'));
      expect(session.user?.username, 'testUser');
      expect((await session.savedAccounts()).single.username, 'testUser');
      respond = (_) => {'success': false, 'code': 'SESSION_EXPIRED'};
      await expectLater(rename(), _error('SESSION_EXPIRED'));
      expect(account.signedIn, isFalse);
      expect(await session.savedAccounts(), isEmpty);
    },
  );

  test('Không báo xác minh nếu email khác hoặc chưa được xác minh', () async {
    await start();
    for (final profile in [
      _user,
      {..._updated, 'emailVerified': true},
    ]) {
      respond = (_) => {..._ok, 'user': profile};
      await expectLater(
        account.verifyEmail('012345'),
        _error('INVALID_RESPONSE'),
      );
      expect(account.email, 'ha@example.invalid');
      expect(account.user?.emailVerified, isFalse);
    }
  });

  test('Phản hồi đến sau khi đổi phiên không đổi hồ sơ đã lưu', () async {
    await start();
    final sent = Completer<void>();
    final reply = Completer<_Json>();
    respond = (_) {
      sent.complete();
      return reply.future;
    };
    final pending = expectLater(rename(), _error('CONNECTION_CLOSED'));
    await sent.future;
    await session.switchAccount();
    reply.complete({..._ok, 'user': _updated});
    await pending;
    expect(account.user, isNull);
    expect((await session.savedAccounts()).single.username, 'testUser');
  });

  test('Giữ ảnh máy chủ và cache cho đến khi xóa thành công', () async {
    await start();
    final upload = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 1]);
    final jpeg = Uint8List.fromList([255, 216, 255, 224, 1]);
    respond = (request) {
      expect(request.url.path, '/api/v1/avatar/upload');
      expect(request.headers['Content-Type'], 'image/png');
      expect(request.bodyBytes, upload);
      return {'success': true, 'version': 'v1', 'image': base64Encode(jpeg)};
    };
    await account.uploadAvatar(upload);
    expect(account.avatarBytes, jpeg);
    expect((await cache.read(7))?.version, 'v1');
    respond = (_) => {'success': false, 'code': 'SERVER_BUSY'};
    await expectLater(account.deleteAvatar(), _error('SERVER_BUSY'));
    expect(account.avatarBytes, jpeg);
    expect((await cache.read(7))?.bytes, jpeg);
    respond = (request) {
      expect(request.url.path, '/api/v1/avatar/delete');
      expect(request.bodyBytes, isEmpty);
      return {'success': true, 'version': ''};
    };
    await account.deleteAvatar();
    expect(account.avatarBytes, isNull);
    expect(account.avatarVersion, isNull);
    expect(await cache.read(7), isNull);
  });

  test('Ảnh sai định dạng hay quá 5 MiB được chặn trước khi gửi', () async {
    await start();
    respond = (_) => fail('Không được gửi ảnh lỗi');
    await expectLater(
      account.uploadAvatar(Uint8List(5 * 1024 * 1024 + 1)),
      _error('AVATAR_TOO_LARGE'),
    );
    await expectLater(
      account.uploadAvatar(Uint8List(8)),
      _error('INVALID_AVATAR'),
    );
    expect(account.loadingAvatar, isFalse);
    expect(session.signedIn, isTrue);
  });
}
