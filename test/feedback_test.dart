import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/feedback_api.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/feedback_controller.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/screens/feedback_screen.dart';
import 'package:mnr_flutter/ui/theme/app_theme.dart';

typedef Json = Map<String, dynamic>;

class _Signal extends Fake implements SignalGateway {
  _Signal(this.handle);
  final Future<Json> Function(String, Json) handle;

  @override
  bool get connected => true;

  @override
  Future<Json> request(
    String type,
    Json body, {
    String? roomId,
    String? id,
    String? expected,
    Duration? timeout,
  }) {
    expect(expected, 'APP_RESULT');
    expect(roomId, isNull);
    return handle(type, body);
  }
}

Json _item(int id) => {
  'id': id,
  'title': 'IDEA',
  'detail': 'Thêm chế độ đọc',
  'date': '2026-08-15 16:00',
  'state': 'WORKING',
  'reply': 'Cảm ơn bạn!',
  'image': false,
};

Future<SessionService> _session() async {
  FlutterSecureStorage.setMockInitialValues({});
  final session = SessionService(
    AppConfig(baseUrl: 'https://example.invalid'),
    client: MockClient((_) async => http.Response('{}', 200)),
  );
  await session.start(
    AuthResponse.fromJson({
      'success': true,
      'code': 'OK',
      'user': {'id': 1, 'username': 'demo', 'displayName': 'Demo'},
      'token': 't' * 43,
      'expiresAt': DateTime.now()
          .toUtc()
          .add(const Duration(hours: 1))
          .toIso8601String(),
    }),
  );
  return session;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Ảnh chỉ được gửi nếu vừa giới hạn 80.000 ký tự', () async {
    var sent = 0;
    final api = FeedbackApi(_Signal((type,body) async {
      expect(type,'FEEDBACK_NEW');
      expect(body['image'],hasLength(80000));
      sent++;
      return {};
    }));
    await api.send(FeedbackKind.help,'Ảnh',image:'A'*80000);
    await expectLater(api.send(FeedbackKind.help,'Ảnh',image:'A'*80004),throwsA(isA<ApiException>()));
    expect(sent,1);
  });

  test('Kiểm tra độ dài UTF-16 và ba loại phản hồi trước khi gửi', () async {
    final sent = <String>[];
    final api = FeedbackApi(
      _Signal((type, body) async {
        expect(type, 'FEEDBACK_NEW');
        expect(body['image'], '');
        expect(body['detail'], 'Ý kiến');
        sent.add(body['kind'] as String);
        return {};
      }),
    );
    for (final text in ['   ', '🙂' * 751]) {
      await expectLater(
        api.send(FeedbackKind.help, text),
        throwsA(isA<ApiException>()),
      );
    }
    for (final kind in FeedbackKind.values) {
      await api.send(kind, ' Ý kiến ');
    }
    expect(sent, ['BUG', 'IDEA', 'HELP']);
  });

  test(
    'Tải trang cũ theo ID cuối và loại kết quả về sau khi đổi tài khoản',
    () async {
      final session = await _session();
      addTearDown(session.dispose);
      final latePage = Completer<Json>();
      final requested = Completer<void>();
      final signal = _Signal((type, body) async {
        expect(type, 'MY_FEEDBACK');
        if (body.isEmpty) {
          return {
            'items': [_item(9), _item(6)],
            'more': true,
          };
        }
        if (body['before'] == 6) {
          return {
            'items': [_item(4)],
            'more': true,
          };
        }
        expect(body, {'before': 4});
        requested.complete();
        return latePage.future;
      });
      final controller = FeedbackController(session: session, signal: signal);
      addTearDown(controller.dispose);
      await controller.refresh();
      await controller.refresh(append: true);
      expect(controller.items.map((i) => i.id), [9, 6, 4]);
      final pending = controller.refresh(append: true);
      await requested.future;
      await session.switchAccount();
      latePage.complete({
        'items': [_item(1)],
      });
      await pending;
      expect(controller.items, isEmpty);
      expect(controller.active, isFalse);
    },
  );

  testWidgets('Giữ nội dung khi gửi lỗi và tải lại câu trả lời sau khi gửi', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(340, 810);
    addTearDown(t.view.reset);
    final session = await _session();
    var writes = 0;
    final signal = _Signal((type, body) async {
      if (type == 'MY_FEEDBACK') {
        return {
          'items': [if (writes == 2) _item(3)],
        };
      }
      expect(type, 'FEEDBACK_NEW');
      expect(body, {'kind': 'IDEA', 'detail': 'Thêm chế độ đọc', 'image': ''});
      if (++writes == 1) throw const ApiException('TIMEOUT');
      return {};
    });
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: FeedbackScreen(session: session, signal: signal),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Bạn chưa gửi phản hồi nào.'), findsOneWidget);
    await t.tap(find.text('Góp ý'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Thêm chế độ đọc');
    await t.tap(find.text('Gửi phản hồi'));
    await t.pumpAndSettle();
    expect(writes, 1);
    expect(find.textContaining('Chưa xác nhận'), findsOneWidget);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'Thêm chế độ đọc',
    );
    await t.tap(find.text('Gửi phản hồi'));
    await t.pumpAndSettle();
    expect(writes, 2);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(find.text('Đang xử lý'), findsOneWidget);
    expect(find.text('Cảm ơn bạn!'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    session.dispose();
  });
}
