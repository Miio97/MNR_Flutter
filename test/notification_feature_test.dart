import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/api/notification_api.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/account_controller.dart';
import 'package:mnr_flutter/controller/home_controller.dart';
import 'package:mnr_flutter/controller/notification_controller.dart';
import 'package:mnr_flutter/controller/schedule_controller.dart';
import 'package:mnr_flutter/controller/settings_controller.dart';
import 'package:mnr_flutter/main.dart';
import 'package:mnr_flutter/model/room.dart';
import 'package:mnr_flutter/model/schedule.dart';
import 'package:mnr_flutter/services/avatar_cache_service.dart';
import 'package:mnr_flutter/services/local_notification_service.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/overlays/in_app_notification_banner.dart';
import 'package:mnr_flutter/ui/screens/home_screen.dart';
import 'package:mnr_flutter/ui/screens/join_room_screen.dart';
import 'package:mnr_flutter/ui/screens/notification_screen.dart';
import 'package:mnr_flutter/ui/theme/app_theme.dart';

class _FakeNotificationApi implements NotificationApi {
  final List<String> calls = [];

  @override
  Future<InboxPage> syncInbox({int? before}) async {
    calls.add('SYNC:${before ?? ''}');
    return const InboxPage(items: [], unread: 0, more: false);
  }

  @override
  Future<InviteResult> inviteMembers({
    required String roomId,
    required String emails,
  }) => throw UnsupportedError('inviteMembers');

  @override
  Future<void> markRead({int? id, bool all = false}) async {
    calls.add(all ? 'READ:ALL' : 'READ:$id');
  }

  @override
  Future<void> deleteNotification({int? id, bool all = false}) async {
    calls.add(all ? 'DELETE:ALL' : 'DELETE:$id');
  }

  @override
  StreamSubscription<SignalEvent> onInboxChanged(void Function() onChanged) {
    return const Stream<SignalEvent>.empty().listen((_) {});
  }
}

void main() {
  // 25/12/2026 09:20 VN = 02:20 UTC
  final fixedNowUtc = DateTime.utc(2026, 12, 25, 2, 20);

  InboxPage sampleInboxPage() => InboxPage(
    unread: 3,
    more: false,
    items: [
      InboxItem(
        id: 205,
        kind: 'INVITATION',
        detail: 'Nguyễn Minh Anh mời bạn vào phòng Review UI/UX',
        created: DateTime.utc(2026, 12, 25, 2, 15).millisecondsSinceEpoch,
        read: false,
        joinCode: 'MMR-INV001',
        invitationId: 'i_future',
      ),
      InboxItem(
        id: 204,
        kind: 'INVITATION',
        detail: 'Mời tham gia phòng đang họp trực tiếp',
        created: DateTime.utc(2026, 12, 25, 2, 10).millisecondsSinceEpoch,
        read: false,
        joinCode: 'MMR-LIVE01',
        invitationId: 'i_live',
      ),
      InboxItem(
        id: 203,
        kind: 'REMINDER',
        detail: 'Lịch họp Tổng kết tuần đã thay đổi thời gian sang 14:00',
        created: DateTime.utc(2026, 12, 24, 5, 0).millisecondsSinceEpoch,
        read: false,
        joinCode: 'MMR-CHG001',
      ),
      InboxItem(
        id: 202,
        kind: 'BOOKING',
        detail: 'Bạn đã đặt lịch họp Họp kế hoạch sản phẩm thành công',
        created: DateTime.utc(2026, 12, 24, 3, 0).millisecondsSinceEpoch,
        read: true,
        joinCode: 'MMR-BOOK01',
      ),
      InboxItem(
        id: 201,
        kind: 'SECURITY',
        detail: 'Phát hiện đăng nhập từ thiết bị mới tại Hà Nội',
        created: DateTime.utc(2026, 12, 23, 8, 0).millisecondsSinceEpoch,
        read: true,
      ),
      InboxItem(
        id: 200,
        kind: 'SUPPORT',
        detail: 'Yêu cầu hỗ trợ của bạn đã được quản trị viên phản hồi',
        created: DateTime.utc(2026, 12, 22, 8, 0).millisecondsSinceEpoch,
        read: true,
      ),
    ],
  );

  group('NotificationKind & NotificationController logic', () {
    test('Phân loại đủ 5 loại hệ thống và nhận diện đổi lịch', () {
      expect(NotificationKind.parse('INVITATION'), NotificationKind.invitation);
      expect(NotificationKind.parse('REMINDER'), NotificationKind.reminder);
      expect(NotificationKind.parse('BOOKING'), NotificationKind.booking);
      expect(NotificationKind.parse('SECURITY'), NotificationKind.security);
      expect(NotificationKind.parse('SUPPORT'), NotificationKind.support);

      final changed = InboxItem(
        id: 1,
        kind: 'REMINDER',
        detail: 'Lịch họp đã thay đổi thời gian sang 15:00',
        created: fixedNowUtc.millisecondsSinceEpoch,
        read: false,
      );
      expect(changed.isScheduleRescheduled, isTrue);
    });

    test('Chia Hôm nay / Trước đó, ghép nhắc lịch trước 10 phút và cập nhật số chưa đọc', () async {
      final config = AppConfig();
      final session = SessionService(config);
      final schedule = ScheduleController(
        session: session,
        clock: () => fixedNowUtc,
      );
      final notification = NotificationController(
        session: session,
        api: _FakeNotificationApi(),
        localNotifications: LocalNotificationService(enabled: false),
        scheduleController: schedule,
        config: config,
        clock: () => fixedNowUtc,
        enableBackgroundWorker: false,
      );
      addTearDown(() {
        notification.dispose();
        schedule.dispose();
        session.dispose();
      });

      // Lịch bắt đầu 09:30 VN (còn đúng 10 phút so với 09:20 VN) -> tự ghép thẻ REMINDER cục bộ
      schedule.applyBoard(
        ScheduleBoard.fromJson({
          'date': '2026-12-25',
          'earliestDate': '2026-12-25',
          'openWindowMinutes': 10,
          'slots': const [],
          'meetings': [
            {
              'joinCode': 'MMR-REM10',
              'title': 'Họp kế hoạch sản phẩm',
              'startsAt': '2026-12-25T02:30:00Z',
              'reserved': true,
              'hasPin': false,
              'roomType': 'MEETING',
            },
          ],
        }),
      );

      notification.applyPage(sampleInboxPage());

      // 3 chưa đọc server + 1 nhắc lịch cục bộ trước 10 phút = 4
      expect(notification.unreadCount, 4);
      expect(notification.badgeLabel, '4');

      final grouped = notification.groupByDay(notification.items);
      expect(grouped.today, hasLength(3)); // 2 invitation + 1 local reminder
      expect(grouped.earlier, hasLength(4));

      // Phản hồi lời mời không cần chuyển trang & tự đánh dấu đã đọc
      final invite = notification.items.firstWhere((e) => e.id == 205);
      await notification.markAsRead(invite);
      expect(notification.unreadCount, 3);
      await notification.respondToInvitation(invite, accept: true);
      expect(notification.invitationStatusOf(205), InvitationStatus.accepted);
      expect(notification.unreadCount, 3);

      // Đánh dấu đã đọc tất cả
      await notification.markAllAsRead();
      expect(notification.unreadCount, 0);
      expect(notification.badgeLabel, '');
    });
  });

  group('NotificationScreen, Home bell badge & Frosted Glass Detail Cards', () {
    testWidgets(
      'Badge chuông Trang chủ, lọc 6 mục, Đồng ý lời mời và báo lỗi khi mất WSS',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);

        final config = AppConfig();
        final session = SessionService(config);
        final home = HomeController(session: session);
        final schedule = ScheduleController(
          session: session,
          clock: () => fixedNowUtc,
        );
        final notification = NotificationController(
          session: session,
          api: _FakeNotificationApi(),
          localNotifications: LocalNotificationService(enabled: false),
          scheduleController: schedule,
          config: config,
          clock: () => fixedNowUtc,
          enableBackgroundWorker: false,
        );
        final account = AccountController(
          session: session,
          avatarCache: AvatarCacheService(config),
        );
        final settings = SettingsController(session: session);
        final roomSession = RoomSessionService(session: session);
        addTearDown(() {
          roomSession.dispose();
          settings.dispose();
          account.dispose();
          notification.dispose();
          schedule.dispose();
          home.dispose();
          session.dispose();
        });

        // Phòng MMR-LIVE01 đang hoạt động để kiểm tra luồng Đồng ý -> mở Phòng chờ
        home.applyCatalog(
          RoomCatalog.fromJson({
            'watchId': 'w1',
            'snapshot': true,
            'revision': 1,
            'rooms': [
              {
                'id': 91,
                'name': 'Phòng Live',
                'code': 'MMR-LIVE01',
                'hostId': 5,
                'createdAt': '2026-12-25T02:00:00Z',
                'status': 'DANG_HOAT_DONG',
                'locked': false,
                'capacity': 20,
                'people': 3,
                'participants': const [],
                'roomType': 'MEETING',
              },
            ],
            'removed': const [],
            'evicted': const [],
            'cleaning': const [],
          }),
        );

        schedule.applyBoard(
          ScheduleBoard.fromJson({
            'date': '2026-12-25',
            'earliestDate': '2026-12-25',
            'openWindowMinutes': 10,
            'slots': const [],
            'meetings': [
              {
                'joinCode': 'MMR-REM10',
                'title': 'Họp kế hoạch sản phẩm',
                'startsAt': '2026-12-25T02:30:00Z',
                'reserved': true,
                'hasPin': false,
                'roomType': 'MEETING',
              },
            ],
          }),
        );

        notification.applyPage(sampleInboxPage());

        await tester.pumpWidget(
          SessionScope(
            session: session,
            child: HomeScope(
              home: home,
              schedule: schedule,
              notification: notification,
              account: account,
              settings: settings,
              roomSession: roomSession,
              child: MaterialApp(
                theme: AppTheme.light,
                home: const HomeScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Nút chuông trên Trang chủ hiển thị badge số chưa đọc thật (4)
        expect(
          find.byKey(const Key('home-notification-badge')),
          findsOneWidget,
        );
        expect(find.text('4'), findsOneWidget);

        await settings.setShowNotificationBadge(false);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('home-notification-badge')), findsNothing);
        expect(notification.unreadCount, 4);

        // Bấm nút chuông mở màn hình Thông báo
        await tester.tap(find.byKey(const Key('home-notification-bell')));
        await tester.pumpAndSettle();

        expect(find.text('Thông báo'), findsOneWidget);
        expect(find.text('Bạn có 4 thông báo chưa đọc'), findsOneWidget);
        expect(find.text('Hôm nay'), findsOneWidget);

        // 2. Thanh lọc 6 chip: Tất cả + 5 loại hệ thống (không có Chưa đọc)
        expect(find.text('Lời mời'), findsOneWidget);
        expect(find.text('Nhắc lịch'), findsOneWidget);
        expect(find.text('Đặt lịch'), findsOneWidget);
        expect(find.text('Bảo mật'), findsOneWidget);
        expect(find.text('Hỗ trợ'), findsOneWidget);

        // 3. Lọc Nhắc lịch: có thẻ nhắc trước 10 phút + thẻ Đã cập nhật lịch
        await tester.ensureVisible(find.text('Nhắc lịch'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Nhắc lịch'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Sắp bắt đầu'), findsOneWidget);
        expect(find.text('Vào phòng họp'), findsOneWidget);
        expect(find.text('Đã cập nhật lịch'), findsOneWidget);

        // Bấm vào thẻ Nhắc lịch 10 phút -> mở Frosted Glass Card chỉ có 1 nút Vào phòng họp
        await tester.tap(find.text('Cuộc họp: "Họp kế hoạch sản phẩm"'));
        await tester.pumpAndSettle();
        expect(find.text('Sửa lịch'), findsNothing);
        expect(find.text('Hủy lịch'), findsNothing);
        expect(find.text('Vào phòng họp'), findsWidgets);
        await tester.tap(find.byTooltip('Đóng'));
        await tester.pumpAndSettle();

        // 4. Lọc Lời mời: bấm trực tiếp Đồng ý tham gia ở lời mời chưa diễn ra -> đổi thành Đã đồng ý tại chỗ
        await tester.ensureVisible(find.text('Lời mời'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lời mời'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đồng ý tham gia').first);
        await tester.pumpAndSettle();
        expect(find.text('Đã đồng ý'), findsOneWidget);
        expect(find.byType(NotificationScreen), findsOneWidget);

        // Khi WSS mất kết nối, giữ người dùng ở hộp thư.
        await tester.tap(find.text('Đồng ý tham gia').first);
        await tester.pumpAndSettle();
        expect(find.byType(JoinRoomScreen), findsNothing);
        expect(find.byType(NotificationScreen), findsOneWidget);
        expect(
          find.textContaining('Kết nối máy chủ tạm gián đoạn'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Banner thông báo đẩy góc trên bên phải bấm vào kích hoạt điều hướng',
      (tester) async {
        var tapped = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: InAppNotificationBanner(
                item: InboxItem(
                  id: 999,
                  kind: 'INVITATION',
                  detail: 'Bạn vừa nhận lời mời tham gia phòng họp mới',
                  created: fixedNowUtc.millisecondsSinceEpoch,
                  read: false,
                ),
                onTap: () => tapped = true,
                onDismiss: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('in-app-push-banner')));
        await tester.pumpAndSettle();
        expect(tapped, isTrue);
      },
    );
  });
}
