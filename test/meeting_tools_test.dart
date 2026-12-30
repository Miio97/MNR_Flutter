import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/controller/board_presence.dart';
import 'package:mnr_flutter/model/search_text.dart';
import 'package:mnr_flutter/services/app_policy.dart';
import 'package:mnr_flutter/ui/sheets/screen_scan_sheet.dart';

void main() {
  test('Tìm tên tiếng Việt có dấu, dấu tách và chữ hoa', () {
    expect(searchText('  Đặng THÙY Dương  '), 'dang thuy duong');
    expect(searchText('Đa\u0323\u0306ng 😃'), 'dang 😃');
  });
  test('Chỉ mở địa chỉ HTTP(S) đã kiểm tra', () {
    expect(scanLink('www.example.com')?.scheme, 'https');
    expect(scanLink('http://10.0.2.2:9090/a?q=123')?.host, '10.0.2.2');
    for (final invalid in [
      'intent://app',
      'javascript:alert(1)',
      'file:///tmp/test',
      'https://a@b.test',
      'https://example.test:65536',
      'https://example.test:abc',
      'https://a.test\\@b.test',
      'https://\nb.test',
      'MMR-ABC',
      'WIFI:T:WPA;S:name;;',
    ]) {
      expect(scanLink(invalid), isNull, reason: invalid);
    }
  });
  test('Bỏ qua giới hạn ngoài phạm vi máy chủ và thông báo hết hạn', () {
    final value = AppPolicy.parse({
      'maintenance': false,
      'mode': 'BLOCK',
      'notice': 'ignored',
      'FPS': -2,
      'KBPS': 20,
      'HEIGHT': 9999,
    });
    expect(value.notice, isEmpty);
    expect(value.blocked, isFalse);
    expect((value.kbps, value.fps, value.height), (2500, 30, 720));
  });
  testWidgets('Gộp con trỏ khi đang gửi và hủy vị trí chờ sau khi rời bảng', (
    t,
  ) async {
    final presence = BoardPresence();
    addTearDown(presence.dispose);
    final sent = <Offset>[];
    final gate = Completer<void>();
    Future<void> send(Offset p) async {
      sent.add(p);
      await gate.future;
    }

    presence.show('a', 'An', Offset.zero);
    presence.send(Offset.zero, send);
    presence.send(const Offset(.5, .5), send);
    presence.send(const Offset(.9, .9), send);
    await t.pump(const Duration(milliseconds: 150));
    expect(sent, [Offset.zero]);
    gate.complete();
    await t.pump();
    expect(sent, [Offset.zero, const Offset(.9, .9)]);
    presence.send(const Offset(.1, .2), send);
    presence.clear();
    await t.pump(const Duration(seconds: 1));
    expect(sent, hasLength(2));
    expect(presence.value, isEmpty);
    presence.show('a', 'An', Offset.zero);
    await t.pump(const Duration(seconds: 2));
    expect(presence.value, isEmpty);
  });
}
