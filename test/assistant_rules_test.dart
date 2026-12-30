import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/model/assistant_settings.dart';
import 'package:mnr_flutter/model/message.dart';
import 'package:mnr_flutter/services/assistant_rules.dart';

void main() {
  test('Các mẫu tiếng Việt trong tài liệu gồm tên và câu nhắc theo nguồn', () {
    final failures = <String>[];
    for (final line in File(
      'docs/mobile-ai-media/examples/voice_cases.txt',
    ).readAsLinesSync()) {
      if (line.trim().isEmpty || line.startsWith('#')) continue;
      final f = line.split('|');
      final result = f[0] == 'name'
          ? AssistantRules.mentioned(
              f[3],
              AssistantRules.names(f[2]),
              speech: true,
            )
          : AssistantRules.share(f[3], own: f[0] == 'own');
      if (result != (f[1] == '1')) failures.add(line);
    }
    expect(failures, isEmpty);
  });
  test('Bí danh, dấu câu, biên từ và URL', () {
    final names = AssistantRules.names('Thủy,Tuấn Anh; An');
    expect(AssistantRules.mentioned('@THUỶ!', names), isTrue);
    expect(AssistantRules.mentioned('Tuan   Anh đâu?', names), isTrue);
    expect(
      AssistantRules.mentioned('Lan Anh https://host/an?x=1', names),
      isFalse,
    );
    for (final q in [
      'Cho mình hỏi',
      'Tại sao vậy',
      'Khi nào họp',
      'ở đâu',
      'được không',
      'Có ai？',
      '42?',
    ]) {
      expect(AssistantRules.question(q), isTrue, reason: q);
    }
    expect(
      AssistantRules.question('Xem https://host/a?x=2 www.test.vn/?q'),
      isFalse,
    );
  });
  test('Mặc định tắt các bộ nhận diện và giới hạn thời gian', () {
    final s = AssistantSettings.decode('invalid');
    expect(s.speech || s.privacy || s.gesture, isFalse);
    expect(s.absence, 10);
    s.aliases = 'Ánh';
    s.absence = 150;
    expect(AssistantSettings.decode(s.encode()).absence, 120);
    expect(AssistantSettings.decode(s.encode()).aliases, 'Ánh');
    expect(AssistantSettings.decode('{"absence":1}').absence, 6);
  });
  test('Giới hạn bộ nhớ câu hỏi và thời gian ẩn', () {
    final inbox = QuestionInbox();
    for (int i = 0; i < 1025; i++) {
      expect(inbox.first(i), isTrue);
      inbox.add(
        Message(
          id: i,
          userId: 2,
          displayName: 'An',
          content: '?',
          sentAt: DateTime.utc(2026),
        ),
      );
    }
    expect(inbox.items.length, 50);
    expect(inbox.first(1024), isFalse);
    expect(inbox.first(0), isTrue);
    inbox.hiddenUntil = 300000;
    expect(inbox.hidden(299999), isTrue);
    expect(inbox.hidden(300000), isFalse);
    inbox.clear();
    expect(inbox.items, isEmpty);
  });
  late VisionRules v;
  setUp(() => v = VisionRules());
  ({bool stop, bool? hand}) sample(
    int ms, {
    bool face = false,
    double palm = 0,
    bool up = false,
  }) => v.sample(
    ms,
    face: face,
    palm: palm,
    seconds: 10,
    raised: up,
    gestures: true,
    privacy: true,
  );
  test('Camera chỉ tắt sau 10 giây dữ liệu mới liên tục', () {
    for (int i = 0; i <= 5; i++) {
      sample(i * 1000);
    }
    expect(v.remaining, 5);
    sample(5100, face: true);
    expect(v.remaining, isNull);
    for (int i = 6; i <= 12; i++) {
      sample(i * 1000);
    }
    v.keep();
    expect(sample(13000).stop, isFalse);
    expect(sample(30000).stop, isFalse);
    for (int i = 31; i < 40; i++) {
      expect(sample(i * 1000).stop, isFalse);
    }
    expect(sample(39000).stop, isFalse);
    expect(sample(40000).stop, isTrue);
  });
  test('Giơ 1 giây, hạ sau 5 giây, hủy khi tay xuất hiện lại', () {
    sample(0, palm: .64);
    sample(200, palm: .65);
    expect(sample(1199, palm: .65).hand, isNull);
    expect(sample(1200, palm: .65).hand, isTrue);
    expect(sample(1300, palm: .65).hand, isNull);
    v.confirmed(true);
    sample(1900, up: true);
    sample(2100, up: true, palm: .8);
    for (int i = 0; i < 5; i++) {
      expect(sample(2200 + i * 1000, up: true).hand, isNull);
    }
    expect(sample(7200, up: true).hand, isFalse);
  });
  test('Tôn trọng hạ tay từ host và thao tác tay thủ công', () {
    sample(0, palm: .9);
    sample(1000, palm: .9);
    v.confirmed(true);
    v.confirmed(false);
    sample(2000, palm: .9);
    expect(sample(3000, palm: .9).hand, isNull);
    sample(3100);
    sample(3600);
    sample(3700, palm: .8);
    expect(sample(4700, palm: .8).hand, isTrue);
    v.manual();
    v.confirmed(true);
    for (int i = 5; i <= 12; i++) {
      expect(sample(i * 1000, up: true).hand, isNull);
    }
  });
}
