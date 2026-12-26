import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/account_controller.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/avatar_cache_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/screens/account_security_screen.dart';
import 'package:mnr_flutter/ui/theme/app_theme.dart';

typedef _Json = Map<String, dynamic>;

const _user = {
  'id': 93,
  'username': 'TestUser',
  'displayName': 'Mai',
  'email': 'mai@example.invalid',
  'emailVerified': true,
};
const _success = {'success': true, 'code': 'OK', 'user': _user};
const _sent = {'success': true, 'code': 'OTP_REQUIRED'};

Future<AccountController> _open(
  WidgetTester tester,
  _Json Function(_Json) answer, {
  bool verified = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 690);
  addTearDown(tester.view.reset);
  FlutterSecureStorage.setMockInitialValues({});
  final config = AppConfig(baseUrl: 'https://account-security.invalid');
  final session = SessionService(
    config,
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/config') return http.Response('{}', 200);
      if (request.url.path == '/api/v1/avatar/get') {
        return http.Response('{"success":true,"version":""}', 200);
      }
      expect(request.url.path, '/api/v1/auth');
      final body = jsonDecode(utf8.decode(request.bodyBytes)) as _Json;
      return http.Response(jsonEncode(answer(body)), 200);
    }),
  );
  addTearDown(session.dispose);
  await session.start(
    AuthResponse.fromJson({
      ..._success,
      'user': {..._user, 'emailVerified': verified},
      'token': 't' * 43,
      'expiresAt': DateTime.now()
          .toUtc()
          .add(const Duration(hours: 1))
          .toIso8601String(),
    }),
  );
  final account = AccountController(
    session: session,
    avatarCache: AvatarCacheService(config),
  );
  addTearDown(account.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => AccountSecurityScreen(account: account),
              ),
            ),
            child: const Text('Mở'),
          ),
        ),
      ),
    ),
  );
  await _press(tester, 'Mở');
  return account;
}

Future<void> _press(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester, List<String> values) async {
  for (final (i, value) in values.indexed) {
    await tester.enterText(find.byType(TextField).at(i), value);
    await tester.pump();
  }
}

void main() {
  testWidgets(
    'Đổi mật khẩu kiểm tra trùng, xác nhận và giữ phiên khi nhập sai',
    (tester) async {
      final sent = <_Json>[];
      final account = await _open(tester, (body) {
        sent.add(body);
        return sent.length == 1
            ? {'success': false, 'code': 'WRONG_PASSWORD'}
            : _success;
      });
      await _fill(tester, ['OldPass1!', 'OldPass1!', 'OldPass1']);
      await _press(tester, 'Lưu mật khẩu');
      expect(sent, isEmpty);
      expect(
        find.text('Mật khẩu mới phải khác mật khẩu hiện tại.'),
        findsOneWidget,
      );
      expect(find.text('Mật khẩu xác nhận chưa khớp.'), findsOneWidget);
      await _fill(tester, ['old', 'NewPass1! ', 'NewPass1! ']);
      await _press(tester, 'Lưu mật khẩu');
      expect(find.text('Mật khẩu hiện tại chưa đúng.'), findsOneWidget);
      expect(account.signedIn, isTrue);
      await _fill(tester, ['previous']);
      await _press(tester, 'Lưu mật khẩu');
      expect(sent.last, {
        'action': 'CHANGE_PASSWORD',
        'password': 'previous',
        'newPassword': 'NewPass1! ',
      });
      expect(find.text('Mở'), findsOneWidget);
      expect(account.signedIn, isTrue);
    },
  );

  testWidgets(
    'Xác minh email đã lưu, nhập được OTP cũ khi bị giới hạn gửi lại',
    (tester) async {
      final sent = <_Json>[];
      final account = await _open(tester, (body) {
        sent.add(body);
        return sent.length == 1
            ? {'success': false, 'code': 'OTP_COOLDOWN'}
            : _success;
      }, verified: false);
      await _press(tester, 'Xác minh email');
      expect(sent, isEmpty);
      await _press(tester, 'Gửi mã xác minh');
      expect(sent.single, {
        'action': 'REQUEST_EMAIL_VERIFICATION',
        'email': _user['email'],
      });
      await _fill(tester, ['01']);
      await _press(tester, 'Xác minh');
      expect(sent, hasLength(1));
      await _fill(tester, ['012345']);
      await _press(tester, 'Xác minh');
      expect(sent.last, {
        'action': 'VERIFY_EMAIL',
        'email': _user['email'],
        'otp': '012345',
      });
      expect(account.user?.emailVerified, isTrue);
      expect(find.text('Đổi mật khẩu'), findsOneWidget);
      expect(find.text('Xác minh email'), findsNothing);
    },
  );

  testWidgets(
    'Quên mật khẩu trong phiên dùng OTP tài khoản và cho gửi lại sau 60 giây',
    (tester) async {
      final sent = <_Json>[];
      final account = await _open(tester, (body) {
        sent.add(body);
        if (body['action'] == 'REQUEST_ACCOUNT_PASSWORD_RESET') return _sent;
        if (body['otp'] == '001122') {
          return {'success': false, 'code': 'OTP_LOCKED'};
        }
        return _success;
      });
      await _press(tester, 'Quên mật khẩu?');
      expect(sent, isEmpty);
      await _press(tester, 'Gửi mã khôi phục');
      expect(sent.single, {
        'action': 'REQUEST_ACCOUNT_PASSWORD_RESET',
        'email': _user['email'],
      });
      expect(find.textContaining('Gửi lại mã sau'), findsOneWidget);
      await _fill(tester, ['654321']);
      await tester.pump(const Duration(seconds: 61));
      await _press(tester, 'Gửi lại mã');
      expect(find.text('654321'), findsNothing);
      expect(sent[1], sent[0]);
      await _fill(tester, ['001122', 'NewPass1!', 'NewPass1!']);
      await _press(tester, 'Lưu mật khẩu');
      expect(sent.last, {
        'action': 'RESET_ACCOUNT_PASSWORD',
        'email': _user['email'],
        'otp': '001122',
        'password': 'NewPass1!',
      });
      expect(find.text('Lưu mật khẩu'), findsNothing);
      expect(find.textContaining('Gửi lại mã sau'), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
      await _press(tester, 'Gửi mã khôi phục');
      await _fill(tester, ['005566']);
      await _press(tester, 'Lưu mật khẩu');
      expect(sent.last['otp'], '005566');
      expect(find.text('Mở'), findsOneWidget);
      expect(account.signedIn, isTrue);
    },
  );
}
