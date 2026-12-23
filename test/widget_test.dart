import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/auth_controller.dart';
import 'package:mnr_flutter/main.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/screens/login_screen.dart';

typedef Json = Map<String, dynamic>;

const ok = {'success': true, 'code': 'OK'};

Json signedIn() => {
  ...ok,
  'user': {'id': 7, 'username': 'TestUser', 'displayName': 'Mai'},
  'token': 't' * 43,
  'expiresAt': DateTime.now()
      .toUtc()
      .add(const Duration(hours: 1))
      .toIso8601String(),
};

Future<SessionService> start(
  WidgetTester tester,
  FutureOr<Json> Function(Json) answer, {
  double width = 390,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, width < 360 ? 690 : 844);
  addTearDown(tester.view.reset);
  final session = SessionService(
    AppConfig(),
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/config') return http.Response('{}', 200);
      expect(request.url.path, '/api/v1/auth');
      final data = await answer(
        jsonDecode(utf8.decode(request.bodyBytes)) as Json,
      );
      return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
    }),
  );
  addTearDown(session.dispose);
  await tester.pumpWidget(
    SessionScope(
      session: session,
      child: MaterialApp(
        home: Builder(
          builder: (context) => LoginScreen(session: SessionScope.of(context)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return session;
}

Future<void> press(WidgetTester tester, String label) async {
  final button = find.text(label).last;
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Finder field(int index) => find.byType(TextField).at(index);

Future<void> fill(WidgetTester tester, List<String> values) async {
  for (final (index, text) in values.indexed) {
    await tester.enterText(field(index), text);
    await tester.pump();
  }
}

Future<void> registration(WidgetTester tester) async {
  await press(tester, 'Chưa có tài khoản? Đăng ký');
  await fill(tester, [
    'Ngọc Mai',
    'TestUser',
    'test@example.invalid',
    'MậtKhẩu1! ',
    'MậtKhẩu1! ',
  ]);
  await press(tester, 'Tạo tài khoản');
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('Kiểm tra đúng quy tắc đăng ký và vẫn chấp nhận mật khẩu cũ', () {
    expect(AuthValidation.password('1'), isNull);
    expect(AuthValidation.newPassword('MậtKhẩu1!'), isNull);
    for (final bad in [
      'MậtKhẩu1 ',
      'onlylower1!',
      'UPPERCASE1!',
      'NoDigits!',
      'A1!a',
      'Aa1!${'x' * 125}',
    ]) {
      expect(AuthValidation.newPassword(bad), isNotNull);
    }
    expect(AuthValidation.newUsername('a b'), isNotNull);
    expect(AuthValidation.newUsername('A' * 51), isNotNull);
    expect(AuthValidation.displayName('a' * 101), isNotNull);
    expect(AuthValidation.email('${'a' * 250}@ex.org'), isNotNull);
  });

  testWidgets('Khởi động ngoại tuyến và kiểm tra trường đăng nhập', (
    tester,
  ) async {
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();
    expect(find.text('Chào mừng trở lại'), findsOneWidget);
    await press(tester, 'Đăng nhập');
    expect(find.text('Vui lòng nhập tên đăng nhập.'), findsOneWidget);
    expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
    await tester.tap(find.byTooltip('Hiện mật khẩu'));
    await tester.pump();
    expect(tester.widget<TextField>(field(1)).obscureText, isFalse);
    await press(tester, 'Dùng tài khoản đã lưu');
    expect(find.textContaining('Chưa có tài khoản khả dụng'), findsOneWidget);
    await press(tester, 'Dùng tài khoản khác');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Đăng nhập chỉ thành công sau phản hồi, chọn lại tài khoản qua RESUME_SESSION',
    (tester) async {
      final actions = <String>[];
      final reply = Completer<Json>();
      final session = await start(tester, (body) {
        actions.add(body['action'] as String);
        if (actions.length == 1) {
          expect(body['password'], '1');
          return reply.future;
        }
        if (body['action'] == 'LOGOUT') return ok;
        return signedIn();
      });
      await fill(tester, ['TestUser', '1']);
      await tester.tap(find.text('Đăng nhập'));
      await tester.pump();
      expect(find.text('Đang đăng nhập…'), findsOneWidget);
      expect(session.signedIn, isFalse);
      reply.complete({'success': false, 'code': 'INVALID_CREDENTIALS'});
      await tester.pumpAndSettle();
      expect(find.text('Không thể đăng nhập'), findsOneWidget);
      await tester.enterText(field(1), 'edited-pass');
      await tester.pumpAndSettle();
      expect(find.text('Không thể đăng nhập'), findsNothing);
      await press(tester, 'Lưu tài khoản');
      await press(tester, 'Đăng nhập');
      expect(find.text('Xin chào, Mai!'), findsOneWidget);
      expect(await session.savedAccounts(), hasLength(1));
      await press(tester, 'Đổi tài khoản');
      expect(session.signedIn, isFalse);
      await press(tester, 'Mai');
      expect(session.signedIn, isTrue);
      await press(tester, 'Đăng xuất');
      expect(await session.savedAccounts(), isEmpty);
      expect(actions, ['LOGIN', 'LOGIN', 'RESUME_SESSION', 'LOGOUT']);
      expect(tester.widget<TextField>(field(1)).controller!.text, isEmpty);
    },
  );

  testWidgets(
    'Chỉ tài khoản được chọn hiện trạng thái chờ, không tự chuyển sang đăng nhập khác',
    (tester) async {
      final pending = Completer<Json>();
      final actions = <String>[];
      final session = await start(tester, (body) {
        actions.add(body['action'] as String);
        return body['action'] == 'LOGIN' ? signedIn() : pending.future;
      });
      await fill(tester, ['TestUser', '1']);
      await press(tester, 'Lưu tài khoản');
      await press(tester, 'Đăng nhập');
      await press(tester, 'Đổi tài khoản');

      final other = find.text('Dùng tài khoản khác');
      final button = find.widgetWithText(FilledButton, 'Dùng tài khoản khác');
      Color? background() => tester
          .widget<Material>(
            find.descendant(of: button, matching: find.byType(Material)).first,
          )
          .color;
      final idleColor = background();
      await tester.tap(find.text('Mai'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(background(), idleColor);
      expect(other.hitTestable(), findsNothing);
      await tester.tap(other, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Chọn tài khoản'), findsOneWidget);
      expect(session.signedIn, isFalse);
      pending.complete(signedIn());
      await tester.pumpAndSettle();
      expect(find.text('Xin chào, Mai!'), findsOneWidget);
      expect(actions, ['LOGIN', 'RESUME_SESSION']);
    },
  );

  testWidgets('Mở danh sách không tự chọn dùng tài khoản khác', (tester) async {
    await start(tester, (_) => fail('Không được gọi API'));
    await tester.enterText(field(0), 'TestUser');
    await tester.tap(find.text('Dùng tài khoản đã lưu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Dùng tài khoản khác'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Chọn tài khoản'), findsOneWidget);
    await press(tester, 'Dùng tài khoản khác');
    expect(find.text('Chào mừng trở lại'), findsOneWidget);
    expect(tester.widget<TextField>(field(0)).controller!.text, isEmpty);
  });

  testWidgets('Chặn đăng ký nếu thiếu hoặc sai mật khẩu xác nhận', (
    tester,
  ) async {
    final sent = <Json>[];
    await start(tester, (body) {
      sent.add(body);
      return ok;
    });
    await press(tester, 'Chưa có tài khoản? Đăng ký');
    await fill(tester, [
      'Ngọc Mai',
      'TestUser',
      'test@example.invalid',
      'MậtKhẩu1! ',
    ]);
    expect(find.text('Xác nhận mật khẩu'), findsOneWidget);
    expect(
      tester.widget<TextField>(field(3)).textInputAction,
      TextInputAction.next,
    );
    expect(tester.widget<TextField>(field(4)).obscureText, isTrue);
    await press(tester, 'Tạo tài khoản');
    expect(find.text('Vui lòng xác nhận mật khẩu.'), findsOneWidget);
    await tester.enterText(field(4), 'MậtKhẩu1!');
    await press(tester, 'Tạo tài khoản');
    expect(find.text('Mật khẩu xác nhận chưa khớp.'), findsOneWidget);
    expect(sent, isEmpty);
    await tester.tap(find.byTooltip('Hiện mật khẩu').last);
    await tester.pump();
    expect(tester.widget<TextField>(field(3)).obscureText, isTrue);
    expect(tester.widget<TextField>(field(4)).obscureText, isFalse);
    await tester.enterText(field(4), 'MậtKhẩu1! ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(sent.single, {
      'action': 'REGISTER',
      'username': 'TestUser',
      'displayName': 'Ngọc Mai',
      'email': 'test@example.invalid',
      'password': 'MậtKhẩu1! ',
    });
  });

  testWidgets(
    'Đăng ký trên màn hình hẹp, giữ đúng mã yêu cầu sau khi gửi lại',
    (tester) async {
      final sent = <Json>[];
      await start(tester, (body) {
        sent.add(body);
        return switch (body['action']) {
          'REGISTER' => {
            'success': true,
            'code': 'OTP_REQUIRED',
            'registrationChallenge': 'a' * 43,
          },
          'RESEND_REGISTRATION_OTP' => {
            'success': true,
            'code': 'OTP_REQUIRED',
            'registrationChallenge': 'b' * 43,
          },
          'VERIFY_REGISTRATION' when body['otp'] == '000000' => {
            'success': false,
            'code': 'OTP_INVALID',
          },
          'VERIFY_REGISTRATION' => {...ok, 'registrationChallenge': 'c' * 43},
          _ => fail('Unexpected request'),
        };
      }, width: 320);
      await press(tester, 'Chưa có tài khoản? Đăng ký');
      await fill(tester, [
        'Ngọc Mai',
        'Test User',
        'test@example.invalid',
        'weak',
      ]);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      await press(tester, 'Tạo tài khoản');
      expect(sent, isEmpty);
      expect(
        find.textContaining('không được chứa khoảng trắng'),
        findsOneWidget,
      );
      expect(find.textContaining('Mật khẩu cần'), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.enterText(field(1), 'TestUser');
      await tester.enterText(field(3), 'MậtKhẩu1! ');
      await tester.enterText(field(4), 'MậtKhẩu1! ');
      await press(tester, 'Tạo tài khoản');
      expect(sent.single['displayName'], 'Ngọc Mai');
      expect(sent.single['password'], 'MậtKhẩu1! ');
      expect(find.text('Xác minh OTP'), findsOneWidget);
      expect(find.textContaining('Gửi lại mã sau'), findsOneWidget);
      await fill(tester, ['000000']);
      await press(tester, 'Xác minh');
      expect(sent.last['registrationChallenge'], 'a' * 43);
      expect(find.text('Mã xác minh không hợp lệ'), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
      await press(tester, 'Gửi lại mã');
      expect(sent.last['registrationChallenge'], 'a' * 43);
      expect(tester.widget<TextField>(field(0)).controller!.text, isEmpty);
      await fill(tester, ['012345']);
      await press(tester, 'Xác minh');
      expect(sent.last['otp'], '012345');
      expect(sent.last['registrationChallenge'], 'b' * 43);
      expect(find.text('Chào mừng trở lại'), findsOneWidget);
      expect(find.text('TestUser'), findsOneWidget);
      expect(sent, hasLength(4));
    },
  );

  testWidgets('Máy chủ trả OK trực tiếp khi đăng ký không yêu cầu OTP', (
    tester,
  ) async {
    final session = await start(tester, (_) => ok);
    await registration(tester);
    expect(find.text('Xác minh OTP'), findsNothing);
    expect(find.text('TestUser'), findsOneWidget);
    expect(session.signedIn, isFalse);
  });

  testWidgets(
    'Mã khôi phục hết hạn, yêu cầu lại và đặt mật khẩu trong một lần xác nhận',
    (tester) async {
      final sent = <Json>[];
      await start(tester, (body) {
        sent.add(body);
        return ok;
      });
      await press(tester, 'Quên mật khẩu?');
      await fill(tester, ['test@example.invalid']);
      await press(tester, 'Gửi mã khôi phục');
      expect(sent.single['action'], 'REQUEST_PASSWORD_RESET');
      expect(find.textContaining('Nếu test@example.invalid'), findsOneWidget);
      await tester.pump(const Duration(minutes: 5));
      expect(find.textContaining('Mã đã hết hạn'), findsOneWidget);
      await press(tester, 'Gửi lại mã');
      await fill(tester, ['012345', 'Abcd123!', 'different']);
      await press(tester, 'Lưu mật khẩu');
      expect(find.text('Mật khẩu xác nhận chưa khớp.'), findsOneWidget);
      expect(sent, hasLength(2));
      await tester.enterText(field(2), 'Abcd123!');
      await press(tester, 'Lưu mật khẩu');
      expect(sent.last, {
        'action': 'RESET_PASSWORD',
        'email': 'test@example.invalid',
        'otp': '012345',
        'password': 'Abcd123!',
      });
      expect(find.text('Chào mừng trở lại'), findsOneWidget);
      expect(tester.widget<TextField>(field(0)).controller!.text, isEmpty);
    },
  );
}
