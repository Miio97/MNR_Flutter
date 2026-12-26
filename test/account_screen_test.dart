import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/api/notification_api.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/main.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/components/account_widgets.dart';
import 'package:mnr_flutter/ui/screens/account_screen.dart';
import 'package:mnr_flutter/ui/screens/account_security_screen.dart';
import 'package:mnr_flutter/ui/screens/feedback_screen.dart';
import 'package:mnr_flutter/ui/screens/home_screen.dart';
import 'package:mnr_flutter/ui/screens/login_screen.dart';
import 'package:mnr_flutter/ui/screens/notification_screen.dart';

typedef Json = Map<String, dynamic>;

Future<void> press(WidgetTester t, Finder button) async {
  await t.ensureVisible(button);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
}

Future<SessionService> openApp(
  WidgetTester t,
  List<Json> updates, {
  bool expire = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.reset);
  FlutterSecureStorage.setMockInitialValues({});
  final config = AppConfig(baseUrl: 'https://profile-tests.invalid');
  const user = {
    'id': 92,
    'username': 'minhanh',
    'displayName': 'Nguyễn Minh Anh',
    'email': 'minhanh@example.org',
    'emailVerified': true,
  };
  http.Response response(Json json) =>
      http.Response.bytes(utf8.encode(jsonEncode(json)), 200);
  const ok = {'success': true, 'code': 'OK'};
  final session = SessionService(
    config,
    client: MockClient((request) async {
      switch (request.url.path) {
        case '/api/v1/avatar/get':
          return response({'success': true, 'version': ''});
        case '/api/v1/rooms':
          return response({...ok, 'rooms': [], 'hasMoreRooms': false});
        case '/api/v1/auth':
          final payload = jsonDecode(utf8.decode(request.bodyBytes)) as Json;
          if (payload['action'] == 'LOGIN') {
            return response({
              ...ok,
              'user': user,
              'token': 't' * 43,
              'expiresAt': DateTime.now()
                  .toUtc()
                  .add(const Duration(hours: 1))
                  .toIso8601String(),
            });
          }
          expect(payload['action'], 'UPDATE_PROFILE');
          updates.add(payload);
          if (expire) {
            return response({'success': false, 'code': 'SESSION_EXPIRED'});
          }
          if (payload['username'] == 'taken') {
            return response({'success': false, 'code': 'USERNAME_TAKEN'});
          }
          return response({
            ...ok,
            'user': {
              ...user,
              ...payload,
              'emailVerified': payload['email'] == user['email'],
            },
          });
        default:
          return response({});
      }
    }),
  );
  await t.pumpWidget(MainApp(createSession: (_) => session));
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField).first, 'minhanh');
  await t.enterText(find.byType(TextField).last, '1');
  await press(t, find.text('Lưu tài khoản'));
  await press(t, find.text('Đăng nhập'));
  final account = HomeScope.of(t.element(find.byType(HomeScreen))).account;
  // The disk cache reads use real I/O outside the widget test clock.
  for (var tries = 0; account.loadingAvatar && tries < 50; tries++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump();
  }
  expect(account.loadingAvatar, isFalse);
  await t.pumpAndSettle();
  return session;
}

void main() {
  testWidgets('Bell and banner share one inbox route', (t) async {
    await openApp(t, []);
    final scope = HomeScope.of(t.element(find.byType(HomeScreen)));
    const item = InboxItem(
      id: 27,
      kind: 'SECURITY',
      detail: 'Test alert',
      created: 123456,
      read: false,
    );
    await press(t, find.byKey(const Key('home-notification-bell')));
    expect(find.byType(NotificationScreen), findsOneWidget);
    scope.notification.emitAlertForTest(item);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('in-app-push-banner')), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    scope.notification.emitAlertForTest(item);
    await t.pumpAndSettle();
    await press(t, find.byKey(const Key('in-app-push-banner')));
    expect(find.byType(NotificationScreen), findsOneWidget);
    expect(find.byKey(const Key('in-app-push-banner')), findsNothing);
  });

  testWidgets(
    'Sửa hồ sơ từ Cài đặt, kiểm tra email và cập nhật tên trên trang chủ',
    (t) async {
      final updates = <Json>[];
      final session = await openApp(t, updates);
      await press(t, find.byIcon(Icons.tune_rounded));
      await press(t, find.text('Xem hồ sơ'));
      expect(find.text('Email đã xác minh'), findsOneWidget);
      final fields = find.byType(TextField);
      await t.enterText(fields.at(0), 'Minh An');
      await t.enterText(fields.at(1), 'taken');
      await t.enterText(fields.at(2), 'an@');
      await press(t, find.text('Lưu thay đổi'));
      expect(updates, isEmpty);
      await t.enterText(fields.at(2), 'an@example.org');
      await press(t, find.text('Lưu thay đổi'));
      expect(
        find.textContaining('Tên đăng nhập đã được sử dụng'),
        findsOneWidget,
      );
      await t.enterText(fields.at(1), 'minhan');
      await press(t, find.text('Lưu thay đổi'));
      expect(updates.last, {
        'action': 'UPDATE_PROFILE',
        'displayName': 'Minh An',
        'username': 'minhan',
        'email': 'an@example.org',
      });
      expect(find.text('Xác minh email'), findsOneWidget);
      expect(session.user?.emailVerified, isFalse);
      expect((await session.savedAccounts()).single.username, 'minhan');
      await press(t, find.byTooltip('Quay lại'));
      expect(find.text('Minh An'), findsOneWidget);
      await press(t, find.byIcon(Icons.home_outlined));
      expect(find.text('Minh An'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Mở từ ảnh ở Trang chủ, hủy chọn ảnh và xác nhận bỏ chỉnh sửa', (
    t,
  ) async {
    final updates = <Json>[];
    await openApp(t, updates);
    await press(t, find.byTooltip('Mở hồ sơ'));
    t.view.physicalSize = const Size(320, 640);
    await t.pumpAndSettle();
    await press(t, find.byIcon(Icons.photo_camera_outlined));
    expect(find.text('Chọn từ thư viện'), findsOneWidget);
    expect(find.text('Chụp ảnh mới'), findsOneWidget);
    expect(find.text('Xóa ảnh đại diện'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Chưa lưu');
    await press(t, find.byTooltip('Quay lại'));
    await press(t, find.text('Hủy'));
    expect(find.text('Chưa lưu'), findsOneWidget);
    await press(t, find.byTooltip('Quay lại'));
    await press(t, find.text('Bỏ thay đổi'));
    expect(find.byType(AccountScreen), findsNothing);
    expect(updates, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('Phiên hết hạn khi lưu đóng hồ sơ và về đăng nhập', (t) async {
    final session = await openApp(t, [], expire: true);
    await press(t, find.byTooltip('Mở hồ sơ'));
    await t.enterText(find.byType(TextField).first, 'Minh An');
    await press(t, find.text('Lưu thay đổi'));
    expect(session.signedIn, isFalse);
    expect(find.byType(AccountScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Tùy chọn thiết bị, chấm thông báo và hủy đăng xuất', (t) async {
    final session = await openApp(t, []);
    await press(t, find.byIcon(Icons.tune_rounded));
    final settings = HomeScope.of(t.element(find.byType(HomeScreen))).settings;
    await press(t, find.text('Camera'));
    await press(t, find.text('Camera sau'));
    await press(t, find.text('Mic'));
    final micOptions = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(ListTile),
    );
    expect(micOptions, findsNWidgets(3));
    for (final label in [
      'Mic trên máy',
      'Mic tai nghe có dây',
      'Mic Bluetooth',
    ]) {
      expect(
        find.descendant(of: micOptions, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(settings.inputId, 'builtin');
    await press(t, find.text('Làm mới danh sách'));
    await press(t, find.text('Mic tai nghe có dây'));
    expect(settings.inputId, 'wired-headset');
    await press(t, find.text('Loa'));
    expect(find.text('Tự động'), findsOneWidget);
    await press(t, find.text('Loa thoại'));
    expect(settings.speakerphone, isFalse);
    expect(settings.outputId, 'earpiece');
    expect(settings.frontCamera, isFalse);
    await press(t, find.text('Loa'));
    await press(t, find.text('Tai nghe Bluetooth'));
    expect(settings.outputId, 'bluetooth');
    expect(settings.inputId, 'wired-headset');
    await press(t, find.text('Chấm thông báo'));
    expect(settings.showNotificationBadge, isFalse);
    await t.drag(find.text('Chấm thông báo'), const Offset(0, -380));
    await t.pumpAndSettle();
    final security = find.ancestor(
      of: find.text('Đổi mật khẩu'),
      matching: find.byType(AccountPanel),
    );
    expect(
      find.descendant(of: security, matching: find.byType(AccountTile)),
      findsOneWidget,
    );
    expect(find.text('Email đã xác minh'), findsNothing);
    await press(t, find.text('Đổi mật khẩu'));
    expect(find.byType(AccountSecurityScreen), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await press(t, find.text('Đăng xuất'));
    await press(t, find.text('Hủy'));
    expect(session.signedIn, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('Trợ giúp và phản hồi mở được trên màn hình nhỏ ở chế độ tối', (
    t,
  ) async {
    await openApp(t, []);
    await press(t, find.byIcon(Icons.tune_rounded));
    await press(t, find.text('Giao diện'));
    await press(t, find.text('Tối'));
    t.view.physicalSize = const Size(320, 640);
    await t.pumpAndSettle();
    await press(t, find.text('Trợ giúp và phản hồi'));
    expect(find.byType(FeedbackScreen), findsOneWidget);
    expect(find.text('Gửi và xem phản hồi'), findsOneWidget);
    expect(find.text('Phản hồi đã gửi'), findsOneWidget);
    expect(find.text('Gửi phản hồi'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
