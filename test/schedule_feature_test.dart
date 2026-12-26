import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/api/api_exception.dart';
import 'package:mnr_flutter/api/schedule_api.dart';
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
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/components/room_type_selector.dart';
import 'package:mnr_flutter/ui/screens/meeting_screen.dart';
import 'package:mnr_flutter/ui/screens/schedule_screen.dart';
import 'package:mnr_flutter/ui/theme/app_theme.dart';

class _FakeScheduleApi implements ScheduleApi {
  _FakeScheduleApi({required this.board, this.pins = const {}});

  ScheduleBoard board;
  final Map<String, String> pins;
  final List<String> calls = [];

  @override
  Future<ScheduleBoard> viewSchedule({String? date}) async {
    calls.add('VIEW:${date ?? ''}');
    return board;
  }

  @override
  Future<Schedule> bookSchedule({
    required String title,
    required DateTime startsAt,
    required bool requirePin,
    required String roomType,
    String? requestId,
  }) async {
    calls.add('BOOK:$title:$roomType:$requirePin');
    return Schedule.fromJson({
      'joinCode': 'MMR-NEW001',
      'title': title,
      'startsAt': startsAt.toUtc().toIso8601String(),
      'reserved': true,
      'hasPin': requirePin,
      'roomType': roomType,
    });
  }

  @override
  Future<void> editSchedule({
    required String joinCode,
    required String title,
    required DateTime startsAt,
    String? roomType,
    String? requestId,
  }) async {
    calls.add('EDIT:$joinCode:$title');
  }

  @override
  Future<void> cancelSchedule({
    required String joinCode,
    String? requestId,
  }) async {
    calls.add('CANCEL:$joinCode');
  }

  @override
  Future<Room> openSchedule({
    required String joinCode,
    String pin = '',
    String? requestId,
  }) async {
    calls.add('OPEN:$joinCode:$pin');
    return Room.fromJson({
      'roomId': 'r_sched_1',
      'joinCode': joinCode,
      'name': 'Họp kế hoạch sản phẩm',
      'status': 'ACTIVE',
      'locked': false,
      'capacity': 20,
      'revision': 1,
      'participants': const [],
      'roomType': 'MEETING',
    });
  }

  @override
  Future<String> viewRoomPin({required String joinCode}) async {
    calls.add('PIN:$joinCode');
    return pins[joinCode] ?? '';
  }

  @override
  Future<void> resetSchedulePin({
    required String joinCode,
    String? requestId,
  }) async {
    calls.add('RESET_PIN:$joinCode');
  }
}

ScheduleBoard _sampleBoard() => ScheduleBoard.fromJson({
  'date': '2026-12-22',
  'earliestDate': '2026-12-22',
  'openWindowMinutes': 15,
  'slots': [
    '2026-12-22T02:30:00Z', // 09:30 VN
    '2026-12-22T07:00:00Z', // 14:00 VN
  ],
  'meetings': [
    {
      'joinCode': 'MMR-PLAN01',
      'title': 'Họp kế hoạch sản phẩm',
      'startsAt': '2026-12-22T02:30:00Z', // 22/12 09:30 VN
      'reserved': true,
      'hasPin': true,
      'roomType': 'MEETING',
    },
    {
      'joinCode': 'MMR-SYNC02',
      'title': 'Đồng bộ đội phát triển',
      'startsAt': '2026-12-22T07:00:00Z', // 22/12 14:00 VN
      'reserved': true,
      'hasPin': false,
      'roomType': 'CLASSROOM',
    },
    {
      'joinCode': 'MMR-HAND03',
      'title': 'Bàn giao giao diện Mobile',
      'startsAt': '2026-12-24T03:00:00Z', // 24/12 10:00 VN
      'reserved': true,
      'hasPin': false,
      'roomType': 'WEBINAR',
    },
  ],
});

void main() {
  group('ScheduleController logic', () {
    test('Phân nhóm lịch theo ngày Việt Nam, kiểm tra canModify và mã lỗi', () {
      final session = SessionService(AppConfig());
      final fakeApi = _FakeScheduleApi(board: _sampleBoard());
      final controller = ScheduleController(
        session: session,
        api: fakeApi,
        // 22/12/2026 09:20 VN = 02:20 UTC
        clock: () => DateTime.utc(2026, 12, 22, 2, 20),
      );
      addTearDown(() {
        controller.dispose();
        session.dispose();
      });

      controller.applyBoard(_sampleBoard());

      expect(controller.hasMeetingsOnDate(DateTime(2026, 12, 22)), isTrue);
      expect(controller.hasMeetingsOnDate(DateTime(2026, 12, 24)), isTrue);
      expect(controller.hasMeetingsOnDate(DateTime(2026, 12, 25)), isFalse);

      final day22 = controller.meetingsOnDate(DateTime(2026, 12, 22));
      expect(day22.map((m) => m.joinCode), ['MMR-PLAN01', 'MMR-SYNC02']);
      expect(controller.upcomingMeeting?.joinCode, 'MMR-PLAN01');
      expect(controller.statusLabelFor(day22.first), 'Còn 10 phút');
      expect(controller.canModify(day22.first), isTrue);

      expect(
        ScheduleController.messageForError(
          const ApiException('SCHEDULE_EMAIL_REQUIRED'),
        ),
        contains('xác minh email'),
      );
      expect(
        ScheduleController.messageForError(
          const ApiException('SCHEDULE_TIME_CONFLICT'),
        ),
        contains('trùng khung giờ'),
      );
    });
  });

  group('RoomTypeSelector dùng chung', () {
    testWidgets('Chuyển đổi đủ 5 loại phòng chuẩn khớp RoomType', (
      tester,
    ) async {
      var selected = 'MEETING';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Padding(
                padding: const EdgeInsets.all(16),
                child: RoomTypeSelector(
                  selectedCode: selected,
                  onSelected: (code) => setState(() => selected = code),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Họp nhóm'), findsOneWidget);

      await tester.tap(find.byTooltip('Cá nhân'));
      await tester.pumpAndSettle();
      expect(selected, 'PERSONAL');
      expect(find.text('Cá nhân'), findsOneWidget);

      await tester.tap(find.byTooltip('Giải trí'));
      await tester.pumpAndSettle();
      expect(selected, 'SOCIAL');
      expect(find.text('Giải trí'), findsOneWidget);

      await tester.tap(find.byTooltip('Lớp học'));
      await tester.pumpAndSettle();
      expect(selected, 'CLASSROOM');
      expect(find.text('Lớp học'), findsOneWidget);

      await tester.tap(find.byTooltip('Hội thảo'));
      await tester.pumpAndSettle();
      expect(selected, 'WEBINAR');
      expect(find.text('Hội thảo'), findsOneWidget);
    });
  });

  group('ScheduleScreen & Frosted Glass Action Cards', () {
    testWidgets(
      'Hiển thị chấm xanh ngày có lịch, lọc theo ngày, mở card đặt lịch và card chi tiết ẩn/hiện PIN',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);

        final config = AppConfig();
        final session = SessionService(config);
        final fakeApi = _FakeScheduleApi(
          board: _sampleBoard(),
          pins: const {'MMR-PLAN01': '482910'},
        );
        final home = HomeController(session: session);
        final schedule = ScheduleController(
          session: session,
          api: fakeApi,
          clock: () => DateTime.utc(2026, 12, 22, 2, 20),
        );
        final notification = NotificationController(session: session);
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

        schedule.applyBoard(_sampleBoard());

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
                home: const Scaffold(body: ScheduleScreen()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Lịch tháng 12/2026 hiển thị gọn đúng 5 hàng (35 ô, không dính padding đáy thừa)
        final calendarGrid = tester.widget<GridView>(find.byType(GridView));
        expect(calendarGrid.padding, EdgeInsets.zero);
        expect(calendarGrid.childrenDelegate.estimatedChildCount, 35);

        // Chấm xanh lá đánh dấu đúng các ngày có lịch họp
        expect(
          find.byKey(const ValueKey('schedule-dot-2026-12-22')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('schedule-dot-2026-12-24')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('schedule-dot-2026-12-25')),
          findsNothing,
        );

        // Ngày 22 đang chọn hiển thị đủ cả 2 lịch họp
        expect(find.text('Họp kế hoạch sản phẩm'), findsOneWidget);
        expect(find.text('Đồng bộ đội phát triển'), findsOneWidget);

        // 2. Nhấn ngày 24 -> hiển thị đúng lịch của ngày 24
        await tester.tap(find.text('24'));
        await tester.pumpAndSettle();
        expect(find.text('Bàn giao giao diện Mobile'), findsOneWidget);
        expect(find.text('Họp kế hoạch sản phẩm'), findsNothing);

        // Quay lại ngày 22 và mở Frosted Glass Card Chi tiết lịch họp
        await tester.tap(find.text('22'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Họp kế hoạch sản phẩm'));
        await tester.pumpAndSettle();

        // 3. Card chi tiết: không có Chủ phòng, có Mã phòng & Mã PIN mặc định ẩn
        expect(find.text('Chủ phòng'), findsNothing);
        expect(find.text('Loại phòng'), findsOneWidget);
        expect(find.text('Họp nhóm'), findsOneWidget);
        expect(find.text('MMR-PLAN01'), findsWidgets);
        expect(find.text('••••••'), findsOneWidget);
        expect(find.text('482910'), findsNothing);

        // Nhấn nút con mắt kế bên mã PIN -> gọi VIEW_ROOM_PIN và hiện PIN
        await tester.tap(find.byTooltip('Xem mã PIN'));
        await tester.pumpAndSettle();
        expect(find.text('482910'), findsOneWidget);
        expect(fakeApi.calls, contains('PIN:MMR-PLAN01'));

        // Nhấn ẩn lại
        await tester.tap(find.byTooltip('Ẩn mã PIN'));
        await tester.pumpAndSettle();
        expect(find.text('••••••'), findsOneWidget);
        expect(find.text('482910'), findsNothing);

        // Đóng card chi tiết
        await tester.tap(find.byTooltip('Đóng'));
        await tester.pumpAndSettle();

        // 4. Nhấn nút Đặt lịch ở góc trên bên phải -> mở Frosted Glass Card Đặt lịch họp dạng combobox
        await tester.tap(find.byKey(const Key('schedule-top-book-button')));
        await tester.pumpAndSettle();
        expect(find.text('Tên cuộc họp'), findsOneWidget);
        expect(find.text('Ngày họp'), findsOneWidget);
        expect(find.text('Loại cuộc họp'), findsOneWidget);
        expect(find.text('Thời gian bắt đầu'), findsOneWidget);
        expect(find.text('Yêu cầu mã PIN'), findsOneWidget);
        expect(find.text('Kết thúc'), findsNothing);
        expect(find.text('Người tham dự'), findsNothing);
        expect(find.text('Nhắc trước'), findsNothing);

        final combobox = find.byType(DropdownButtonFormField<DateTime>);
        expect(combobox, findsOneWidget);
        expect(find.text('09:30'), findsOneWidget);
        await tester.tap(combobox);
        await tester.pumpAndSettle();
        await tester.tap(find.text('14:00').last);
        await tester.pumpAndSettle();
        expect(find.text('14:00'), findsOneWidget);

        // Đóng form đặt lịch, mở lại chi tiết và bấm nút Vào phòng
        await tester.tap(find.byTooltip('Đóng'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Họp kế hoạch sản phẩm'));
        await tester.pumpAndSettle();
        expect(find.text('Vào phòng'), findsOneWidget);
        await tester.tap(find.text('Vào phòng'));
        await tester.pumpAndSettle();
        expect(fakeApi.calls.where((c) => c.startsWith('OPEN:')), isEmpty);
        expect(find.textContaining('Chưa kết nối tới máy chủ'), findsOneWidget);
        expect(find.byType(MeetingScreen), findsNothing);

        expect(tester.takeException(), isNull);
      },
    );
  });
}
