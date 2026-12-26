import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnr_flutter/api/api_client.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/auth_api.dart';
import 'package:mnr_flutter/config.dart';

void main() {
  const email = 'demo@example.invalid';
  const ok = {'success': true, 'code': 'OK'};
  JsonMap sample(String name) => jsonDecode(
    File('docs/api/examples/responses/http-$name.json').readAsStringSync(),
  ) as JsonMap;
  Matcher fails(String code) =>
      throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

  test(
    'Cấu hình AWS dùng HTTPS và WSS chung tên miền với link mời',
    () async {
      const origin = 'https://minimeetingroom.duckdns.org';
      final config = AppConfig();
      final client = ApiClient(
        config,
        clientInfo: () async => 'mobile:device',
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.toString(), '$origin/api/v1/config');
          return http.Response(jsonEncode(sample('config')), 200);
        }),
      );
      addTearDown(client.close);
      expect(config.origin, origin);
      expect(config.roomInviteLink('MMR-ABC123'), '$origin/?room=MMR-ABC123');
      final signal = config.signalingUri(await client.getServerConfig());
      expect(signal.toString(), 'wss://minimeetingroom.duckdns.org/signaling');
    },
    skip:
        const bool.hasEnvironment('API_BASE_URL') ||
        const bool.hasEnvironment('SIGNALING_URL') ||
        const bool.hasEnvironment('WEB_ORIGIN'),
  );

  final requests = <JsonMap>[];
  setUp(requests.clear);
  AuthApi apiWith(JsonMap Function(JsonMap) reply) {
    final client = ApiClient(
      AppConfig(baseUrl: 'https://auth.test'),
      clientInfo: () async => 'mobile:device',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), 'https://auth.test/api/v1/auth');
        expect(request.headers.containsKey('Authorization'), isFalse);
        final body = jsonDecode(utf8.decode(request.bodyBytes)) as JsonMap;
        requests.add(body);
        return http.Response.bytes(utf8.encode(jsonEncode(reply(body))), 200);
      }),
    );
    addTearDown(client.close);
    // Mọi lệnh công khai đều phải bỏ qua token cũ.
    client.setToken('z' * 43);
    return AuthApi(client);
  }

  test('LOGIN giữ nguyên hoa thường, khoảng trắng và gắn clientInfo', () async {
    final api = apiWith((_) => sample('login'));
    final result = await api.login(username: 'Demo', password: ' old ');
    expect(requests.single, {
      'action': 'LOGIN',
      'username': 'Demo',
      'password': ' old ',
      'clientInfo': 'mobile:device',
    });
    expect(result.user?.displayName, 'Ngọc');
    expect(result.token, isNotNull);
  });

  test('Đăng ký, gửi lại mã và xác minh OTP có số 0 ở đầu', () async {
    final api = apiWith(
      (body) => switch (body['action']) {
        'REGISTER' => sample('register'),
        'RESEND_REGISTRATION_OTP' => {
          ...sample('register'),
          'registrationChallenge': 'r' * 43,
        },
        'VERIFY_REGISTRATION' => sample('verify'),
        _ => fail('Sai lệnh đăng ký'),
      },
    );
    final initial = await api.register(
      username: 'demo',
      password: 'Demo!1234',
      displayName: 'Ngọc',
      email: email,
    );
    final resent = await api.resendRegistrationOtp(
      email: email,
      registrationChallenge: initial.registrationChallenge!,
    );
    final result = await api.verifyRegistration(
      email: email,
      otp: '012345',
      registrationChallenge: resent.registrationChallenge!,
    );
    expect(requests, [
      {
        'action': 'REGISTER',
        'username': 'demo',
        'password': 'Demo!1234',
        'displayName': 'Ngọc',
        'email': email,
      },
      {
        'action': 'RESEND_REGISTRATION_OTP',
        'email': email,
        'registrationChallenge': 'x' * 43,
      },
      {
        'action': 'VERIFY_REGISTRATION',
        'email': email,
        'otp': '012345',
        'registrationChallenge': 'r' * 43,
      },
    ]);
    expect(result.code, 'OK');
    expect(result.token, isNull);
  });

  test(
    'Yêu cầu và xác nhận đặt lại dùng hai lệnh, giữ nguyên mật khẩu',
    () async {
      final api = apiWith((_) => ok);
      await api.requestPasswordReset(email: email);
      await api.resetPassword(
        email: email,
        otp: '000012',
        password: ' New!1234 ',
      );
      expect(requests, [
        {'action': 'REQUEST_PASSWORD_RESET', 'email': email},
        {
          'action': 'RESET_PASSWORD',
          'email': email,
          'otp': '000012',
          'password': ' New!1234 ',
        },
      ]);
    },
  );

  test(
    'Chấp nhận REGISTER trả OK nhưng OTP_REQUIRED phải có challenge',
    () async {
      JsonMap reply = ok;
      final api = apiWith((_) => reply);
      Future<String> register() async => (await api.register(
        username: 'demo',
        password: 'Demo!1234',
        displayName: 'Ngọc',
        email: email,
      )).code;
      expect(await register(), 'OK');
      reply = {'success': true, 'code': 'OTP_REQUIRED'};
      await expectLater(register(), fails('INVALID_RESPONSE'));
      await expectLater(
        api.requestPasswordReset(email: email),
        fails('INVALID_RESPONSE'),
      );
      reply = ok;
      await expectLater(
        api.resendRegistrationOtp(
          email: email,
          registrationChallenge: 'x' * 43,
        ),
        fails('INVALID_RESPONSE'),
      );
    },
  );

  test(
    'Phân biệt lỗi nghiệp vụ HTTP 200 và phản hồi thiếu hoặc sai kiểu',
    () async {
      JsonMap reply = sample('wrongPassword');
      final api = apiWith((_) => reply);
      Future<void> login() async {
        await api.login(username: 'demo', password: 'demo');
      }

      await expectLater(login(), fails('INVALID_CREDENTIALS'));
      reply = ok;
      await expectLater(login(), fails('INVALID_SESSION_RESPONSE'));
      reply = {...sample('login'), 'expiresAt': 'bad-date'};
      await expectLater(login(), fails('INVALID_RESPONSE'));
      reply = {...sample('login'), 'user': 1};
      await expectLater(login(), fails('INVALID_RESPONSE'));
    },
  );
}
