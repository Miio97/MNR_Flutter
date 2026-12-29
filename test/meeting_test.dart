import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/meeting_preview.dart';
import 'package:mnr_flutter/model/meeting_file.dart';
import 'package:mnr_flutter/model/message.dart';
import 'package:mnr_flutter/model/room.dart';
import 'package:mnr_flutter/ui/components/video_grid.dart';
import 'package:mnr_flutter/ui/components/video_tile.dart';
import 'package:mnr_flutter/ui/components/meeting_widgets.dart';
import 'package:mnr_flutter/ui/overlays/chat_file_drawer.dart';
import 'package:mnr_flutter/ui/screens/meeting_screen.dart';
import 'package:mnr_flutter/controller/mock_meeting_controller.dart';
import 'package:mnr_flutter/ui/sheets/meeting_sheet.dart';

void viewport(WidgetTester t, [double w = 390, double h = 844]) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(w, h);
  addTearDown(t.view.reset);
}

Future<void> tap(WidgetTester t, String text) async {
  final item = find.text(text).last;
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}

void main() {
  for (final size in [const Size(390, 844), const Size(844, 390)]) {
    testWidgets(
      'Thanh điều khiển tự ẩn sau 5 giây và hiện lại khi chạm $size',
      (t) async {
        viewport(t, size.width, size.height);
        await t.pumpWidget(
          MaterialApp(
            theme: meetingTheme(),
            home: const MeetingScreen(demo: RoomDemo.team),
          ),
        );
        await t.pump(const Duration(milliseconds: 4900));
        expect(find.text('Thêm'), findsOneWidget);
        final point = t.getCenter(find.byType(VideoGrid));
        final touch = await t.startGesture(point);
        await t.pump(const Duration(seconds: 6));
        expect(find.text('Thêm'), findsOneWidget);
        await touch.up();
        await t.pump();
        await t.pump(const Duration(milliseconds: 4999));
        expect(find.text('Thêm'), findsOneWidget);
        await t.pump(const Duration(milliseconds: 1));
        expect(find.text('Thêm'), findsNothing);
        final session = t.widget<VideoGrid>(find.byType(VideoGrid)).s;
        final pin = session.focused;
        final reveal = await t.startGesture(point);
        await t.pump();
        expect(find.text('Thêm'), findsOneWidget);
        await reveal.up();
        await t.pump();
        expect(session.focused, pin);
        await tap(t, 'Thêm');
        await t.pump(const Duration(seconds: 7));
        await t.tap(find.byTooltip('Đóng'));
        await t.pumpAndSettle();
        expect(find.text('Thêm'), findsOneWidget);
        await t.pump(const Duration(seconds: 5));
        expect(find.text('Thêm'), findsNothing);
      },
    );
  }

  test('Meeting text and button color pairs have at least 4.5:1 contrast', () {
    for (final (light, dark) in [
      (canvas, ink),
      (surface, ink),
      (surface, muted),
      (canvas, muted),
      (tint, mint),
      (surface, primary),
      (surface, pink),
      (dangerTint, pink),
      (warningTint, gold),
      (tint, ink),
    ]) {
      final ratio =
          (light.computeLuminance() + 0.05) / (dark.computeLuminance() + 0.05);
      expect(ratio, greaterThanOrEqualTo(4.5), reason: '$light on $dark');
    }
  });
  testWidgets('Light meeting theme and glass controls in both orientations', (
    t,
  ) async {
    viewport(t);
    await t.pumpWidget(const MeetingPreview());
    await tap(t, 'Họp nhóm');
    for (final size in [const Size(390, 844), const Size(844, 390)]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      final theme = Theme.of(t.element(find.byType(VideoGrid)));
      expect(theme.brightness, Brightness.light);
      expect(theme.scaffoldBackgroundColor.computeLuminance(), greaterThan(.8));
      final glass = find.ancestor(
        of: find.text('Rời phòng'),
        matching: find.byType(BackdropFilter),
      );
      expect(glass, findsOneWidget);
      expect(t.widget<BackdropFilter>(glass).enabled, true);
    }
  });
  testWidgets('Primary room controls meet Android touch targets', (t) async {
    viewport(t, 320, 568);
    final handle = t.ensureSemantics();
    try {
      await t.pumpWidget(
        MaterialApp(
          theme: meetingTheme(),
          home: const MeetingScreen(demo: RoomDemo.team),
        ),
      );
      await t.pumpAndSettle();
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    } finally {
      handle.dispose();
    }
  });
  Map<String, dynamic> sample(String name) {
    final json = jsonDecode(
      File('docs/api/examples/responses/ws-$name.json').readAsStringSync(),
    );
    return json['body'] as Map<String, dynamic>;
  }

  test(
    'Solo host reproduces JOIN, RESUME, admission and public chat samples',
    () {
      final s = MockMeetingController(RoomDemo.team, scenario: Scenario.alone);
      addTearDown(s.dispose);
      expect(s.join.toJson(), sample('join')['join']);
      expect(s.join.toJson(), sample('resume')['join']);
      final admission = AdmissionState.fromJson(
        sample('admission')['admission'],
      );
      expect(
        s.waiting.single.toJson(),
        admission.state.waiting.single.toJson(),
      );
      expect(s.approval, admission.state.room!.approval);
      expect(s.code, admission.state.room!.code);
      expect(s.selfId, admission.state.ticket);

      final parsedMessage = Message.fromJson(sample('message'));
      final parsedHistory = Message.history(sample('history'));
      final parsedAck = ChatAck.fromJson(sample('chat'));
      expect(parsedMessage.toJson(), sample('message'));
      expect(parsedMessage.id, parsedHistory.single.id);
      expect(parsedMessage.clientMessageId, parsedAck.clientMessageId);

      final parsedFiles = FilePage.fromJson(sample('files')).files;
      expect(
        parsedFiles.map((f) => f.toJson()).toList(),
        sample('files')['files'],
      );
      expect(parsedFiles.map((f) => f.catalogKey), ['server:44', 'rtc:44']);
      s.admit(10, false);
      expect(s.waiting, isEmpty);
      expect(s.members, hasLength(1));
    },
  );

  test('Layout variants keep numeric identities distinct from session IDs', () {
    for (final d in RoomDemo.values) {
      final s = MockMeetingController(d, host: false);
      final join = s.join;
      expect(join.isHost, false);
      expect(join.room.roomId, 'r_demo');
      expect(RoomType.fromCode(join.room.roomType), d.type);
      final info = join.room.collaborationRoom!;
      expect(info.id, 71);
      expect(info.people, d.count);
      expect(
        info.participants.map((p) => p.userId).toSet(),
        hasLength(d.count),
      );
      expect(info.hostId, s.userIds[s.owner!.participantId]);
      expect(s.waiting, isEmpty);
      expect(s.can(Panel.stickers), false);
      expect(s.can(Panel.invite), false);
      s.dispose();
    }
  });

  test('Join fixture and mock distinguish requests from publications', () {
    final fixture = jsonDecode(
      File('test/fixtures/server.json').readAsStringSync(),
    );
    final join = RoomJoinReply.fromJson(fixture['join']);
    final s = MockMeetingController(RoomDemo.team);
    expect(RoomType.fromCode(join.room.roomType), s.demo.type);
    expect(s.isHost, join.isHost);
    expect(
      s.self.mediaState.toJson(),
      join.room.participants.single.mediaState.toJson(),
    );
    s.media(mic: true, share: true, camera: false);
    expect(s.self.mediaState.audioPublishing, false);
    expect(s.self.mediaState.sharePublishing, false);
    s.dispose();
  });
  test(
    'Host decisions update the same roster and revoke management after handoff',
    () {
      final s = MockMeetingController(RoomDemo.team);
      s.locked = true;
      s.admit(10, true);
      expect(s.waiting.single.userId, 10);
      s.locked = false;
      s.admit(10, true);
      expect(s.waiting, isEmpty);
      expect(s.members.last.displayName, 'Minh');
      expect(s.join.room.collaborationRoom!.participants.last.userId, 10);
      expect(s.members.last.mediaState.cameraRequested, false);
      expect(s.members.length, 9);
      s.mute();
      expect(s.others.any((p) => p.mediaState.micRequested), false);
      s.remove(s.members.last, block: true);
      expect(s.members.length, 8);
      s.transfer(s.others.first);
      expect(s.isHost, false);
      expect(s.members.where((p) => p.isHost).length, 1);
      for (final p in Panel.values.where((p) => p.host)) {
        expect(s.can(p), false);
      }
      s.remove(s.owner!, block: false);
      expect(s.members.length, 8);
      s.dispose();
    },
  );
  testWidgets('Preview → controls → search → chat → cancel and confirm leave', (
    t,
  ) async {
    viewport(t);
    await t.pumpWidget(const MeetingPreview());
    await tap(t, 'Họp nhóm');
    expect(find.byType(VideoTile), findsNWidgets(2));
    await tap(t, 'Micrô');
    await tap(t, 'Camera');
    final bar = t.widget<VideoGrid>(find.byType(VideoGrid));
    expect(bar.s.self.mediaState.micRequested, true);
    expect(bar.s.self.mediaState.cameraRequested, false);
    expect(find.text('Thành viên'), findsNothing);
    await t.tap(find.byTooltip('Danh sách thành viên'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Khang');
    await t.pumpAndSettle();
    expect(find.text('Trần Đức Khang'), findsOneWidget);
    await tap(t, 'Trần Đức Khang');
    await tap(t, 'Chat');
    expect(find.byType(ChatFileDrawer), findsOneWidget);
    expect(find.text('Chưa kết nối máy chủ trò chuyện'), findsOneWidget);
    expect(find.text('Xin chào!'), findsNothing);
    await tap(t, 'Tệp chia sẻ');
    expect(find.text('Chưa kết nối máy chủ tệp'), findsOneWidget);
    await t.tap(find.byTooltip('Đóng'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, 'Ở lại cuộc họp');
    await tap(t, 'Rời phòng');
    expect(find.text('Rời cuộc họp?'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Rời phòng'));
    await t.pumpAndSettle();
    expect(find.byType(MeetingScreen), findsNothing);
    expect(find.byKey(const ValueKey(RoomDemo.team)), findsOneWidget);
  });
  testWidgets('Host opens settings, transfers the room and loses controls', (
    t,
  ) async {
    viewport(t);
    await t.pumpWidget(const MeetingPreview());
    await tap(t, 'Họp nhóm');
    await tap(t, 'Thêm');
    await tap(t, 'Cài đặt');
    expect(find.text('Quyền vào phòng'), findsOneWidget);
    expect(find.text('Quản lý thành viên'), findsNothing);
    expect(find.text('Quản lý phòng chờ'), findsNothing);
    expect(find.text('Quyền chủ phòng'), findsNothing);
    expect(find.text('Chuyển chủ phòng'), findsNothing);
    await t.tap(find.byTooltip('Đóng'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Danh sách thành viên'));
    await t.pumpAndSettle();
    final guest = t.widget<VideoGrid>(find.byType(VideoGrid)).s.others.first;
    await t.tap(find.byKey(ValueKey('manage-${guest.participantId}')));
    await t.pumpAndSettle();
    await tap(t, 'Chuyển chủ phòng');
    await tap(t, 'Chuyển quyền cho Đức Khang');
    final session = t.widget<VideoGrid>(find.byType(VideoGrid)).s;
    expect(session.isHost, false);
    await tap(t, 'Thêm');
    expect(find.text('Cài đặt'), findsNothing);
  });
  testWidgets('Share, stop and end for all through preview', (t) async {
    viewport(t);
    await t.pumpWidget(const MeetingPreview());
    await tap(t, 'Họp nhóm');
    await tap(t, 'Chia sẻ');
    await tap(t, 'Bắt đầu chia sẻ');
    expect(find.text('Dừng chia sẻ'), findsOneWidget);
    expect(find.text('Chia sẻ'), findsNothing);
    await t.tap(find.byTooltip('Dừng chia sẻ màn hình'));
    await t.pumpAndSettle();
    expect(find.text('Dừng chia sẻ'), findsNothing);
    await tap(t, 'Thêm');
    await tap(t, 'Cài đặt');
    await tap(t, 'Kết thúc cuộc họp');
    await tap(t, 'Kết thúc cho tất cả');
    expect(find.byType(MeetingScreen), findsNothing);
    expect(find.byKey(const ValueKey(RoomDemo.team)), findsOneWidget);
  });
  testWidgets('Camera, phông nền và nhãn dán nằm cùng một nhóm', (t) async {
    viewport(t);
    await t.pumpWidget(const MeetingPreview());
    await tap(t, 'Họp nhóm');
    await tap(t, 'Thêm');
    expect(find.text('Hình nền ảo'), findsNothing);
    expect(find.text('Nhãn dán'), findsNothing);
    await tap(t, 'Hiệu ứng');
    expect(find.text('Nhãn dán'), findsOneWidget);
    expect(find.text('Áp dụng'), findsNothing);
    await tap(t, 'Sắc nét');
    final session = t.widget<VideoGrid>(find.byType(VideoGrid)).s;
    expect(session.effect, 2);
    await tap(t, 'Hình nền ảo');
    expect(find.text('Dùng hình nền'), findsNothing);
    await tap(t, 'Đồi sương');
    expect(session.background, 2);
    await t.tap(find.byTooltip('Quay lại'));
    await t.pumpAndSettle();
    expect(find.text('Nhãn dán'), findsOneWidget);
  });
  testWidgets('Single person, missing photo, access and data states', (
    t,
  ) async {
    viewport(t, 320, 568);
    for (final scenario in Scenario.values) {
      await t.pumpWidget(
        MaterialApp(
          theme: meetingTheme(),
          home: MeetingScreen(
            key: UniqueKey(),
            demo: RoomDemo.team,
            scenario: scenario,
          ),
        ),
      );
      await t.pump();
      if ([
        Scenario.loading,
        Scenario.empty,
        Scenario.error,
        Scenario.waiting,
        Scenario.disconnected,
        Scenario.reconnecting,
      ].contains(scenario)) {
        expect(find.text(scenario.label), findsOneWidget);
      } else if (scenario == Scenario.alone) {
        expect(find.byType(VideoTile), findsOneWidget);
      } else if (scenario == Scenario.denied) {
        await tap(t, 'Camera');
        expect(
          t
              .widget<VideoGrid>(find.byType(VideoGrid))
              .s
              .self
              .mediaState
              .cameraRequested,
          isFalse,
        );
      } else if (scenario == Scenario.longName) {
        expect(t.widget<VideoTile>(find.byType(VideoTile).first).photo, isNull);
      }
      expect(t.takeException(), isNull, reason: '$scenario');
    }
  });
  testWidgets(
    'Slide-over Chat & Files drawer has ~3/4 width and empty state without mock data',
    (t) async {
      viewport(t, 400, 800);
      await t.pumpWidget(
        MaterialApp(
          theme: meetingTheme(),
          home: const MeetingScreen(demo: RoomDemo.team),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, 'Chat');
      await tap(t, 'Tệp chia sẻ');
      expect(find.byType(ChatFileDrawer), findsOneWidget);
      expect(find.text('Chọn tệp từ thiết bị'), findsOneWidget);
      expect(find.text('Chưa kết nối máy chủ tệp'), findsOneWidget);
      final drawerBox = t.getSize(
        find.descendant(
          of: find.byType(ChatFileDrawer),
          matching: find.byType(BackdropFilter),
        ),
      );
      expect(drawerBox.width, closeTo(400 * 0.76, 4.0));
    },
  );
  testWidgets('Member has no waiting, recording, settings or end controls', (
    t,
  ) async {
    viewport(t);
    await t.pumpWidget(
      MaterialApp(
        theme: meetingTheme(),
        home: const MeetingScreen(demo: RoomDemo.team, host: false),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, 'Thêm');
    expect(
      find.descendant(
        of: find.byType(MeetingSheet),
        matching: find.text('Chia sẻ'),
      ),
      findsNothing,
    );
    for (final title in [
      'Cài đặt',
      'Ghi hình',
      'Quản lý phòng chờ',
      'Mời thành viên',
    ]) {
      expect(find.text(title), findsNothing);
    }
    await t.tap(find.byTooltip('Đóng'));
    await t.pumpAndSettle();
    await tap(t, 'Rời phòng');
    expect(find.text('Chuyển chủ phòng'), findsNothing);
    expect(find.text('Kết thúc cho tất cả'), findsNothing);
  });
  testWidgets('Reconnect keeps room and controls', (t) async {
    viewport(t);
    await t.pumpWidget(
      MaterialApp(
        theme: meetingTheme(),
        home: const MeetingScreen(
          demo: RoomDemo.team,
          scenario: Scenario.disconnected,
        ),
      ),
    );
    await t.tap(find.text('Kết nối lại'));
    await t.pump();
    expect(find.text('Đang kết nối lại'), findsOneWidget);
    await t.tap(find.text('Tiếp tục xem mẫu'));
    await t.pumpAndSettle();
    expect(find.text('Họp thử'), findsOneWidget);
  });
  testWidgets('Room types, 1–12 tiles, safe areas and rotation', (t) async {
    viewport(t);
    for (final size in [
      const Size(390, 844),
      const Size(844, 390),
      const Size(320, 568),
      const Size(640, 320),
    ]) {
      t.view.physicalSize = size;
      t.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      for (final d in RoomDemo.values) {
        await t.pumpWidget(
          MaterialApp(
            theme: meetingTheme(),
            home: MeetingScreen(key: UniqueKey(), demo: d),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$d $size');
        expect(find.text(d.title), findsOneWidget);
        if (d.type == RoomType.social) {
          expect(find.byType(VideoTile), findsNWidgets(d.count));
        }
      }
    }
  });
  testWidgets('Every panel fits a narrow portrait and landscape display', (
    t,
  ) async {
    viewport(t);
    final s = MockMeetingController(RoomDemo.team, scenario: Scenario.longName);
    for (final size in [const Size(320, 568), const Size(640, 320)]) {
      t.view.physicalSize = size;
      for (final p in Panel.values) {
        await t.pumpWidget(
          MaterialApp(
            theme: meetingTheme(),
            home: Scaffold(
              resizeToAvoidBottomInset: false,
              body: Align(
                alignment: Alignment.bottomCenter,
                child: MeetingSheet(key: UniqueKey(), session: s, initial: p),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$p $size');
        expect(find.text(p.title), findsWidgets);
        await expectLater(
          t,
          meetsGuideline(androidTapTargetGuideline),
          reason: '$p $size',
        );
        if (p == Panel.chat || p == Panel.invite) {
          t.view.viewInsets = FakeViewPadding(bottom: size.height * .55);
          await t.pump();
          expect(t.takeException(), isNull, reason: 'keyboard $p');
          t.view.resetViewInsets();
          await t.pump();
        }
      }
    }
    s.dispose();
  });
}
