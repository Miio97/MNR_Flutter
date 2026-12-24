import 'package:material_ui/material_ui.dart';

import '../../controller/room_controller.dart';
import '../../controller/schedule_controller.dart';
import '../../main.dart';
import '../../model/schedule.dart';
import '../components/app_button.dart';
import '../components/convex_floating_nav_bar.dart';
import '../components/home_hero_illustration.dart';
import '../components/room_card.dart';
import '../components/room_type_selector.dart';
import '../components/schedule_card.dart';
import '../components/user_avatar.dart';
import '../dialogs/create_room_dialog.dart';
import '../dialogs/join_room_dialog.dart';
import '../dialogs/schedule_detail_dialog.dart';
import '../dialogs/schedule_form_dialog.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'explore_screen.dart';
import 'meeting_entry.dart';
import 'recording_screen.dart';
import 'schedule_screen.dart';
import 'settings_screen.dart';
import 'waiting_room_screen.dart';

/// Khung giao diện chính gồm 5 tab với thanh điều hướng đáy Convex dạng viên thuốc nổi.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  static const List<ConvexNavDestination> destinations = [
    ConvexNavDestination(
      label: 'Trang chủ',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    ConvexNavDestination(
      label: 'Bản ghi',
      icon: Icons.smart_display_outlined,
      activeIcon: Icons.smart_display_rounded,
    ),
    ConvexNavDestination(
      label: 'Khám phá',
      icon: Icons.auto_awesome_outlined,
      activeIcon: Icons.auto_awesome_rounded,
    ),
    ConvexNavDestination(
      label: 'Lịch',
      icon: Icons.calendar_today_outlined,
      activeIcon: Icons.calendar_month_rounded,
    ),
    ConvexNavDestination(
      label: 'Cài đặt',
      icon: Icons.tune_rounded,
      activeIcon: Icons.tune_rounded,
    ),
  ];

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: HomeScreen.destinations.length,
      vsync: this,
    );
    _tabController.addListener(_handleTabChange);
  }

  void _handleTabChange() {
    if (_tabController.index != _currentIndex && mounted) {
      setState(() => _currentIndex = _tabController.index);
    }
  }

  void _selectTab(int index) {
    if (index == _currentIndex) return;
    _tabController.animateTo(index);
    setState(() => _currentIndex = index);
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _currentIndex,
        children: [
          const _HomeDashboardTab(),
          const RecordingScreen(),
          ExploreScreen(active: _currentIndex == 2),
          const ScheduleScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: ConvexFloatingNavBar(
        controller: _tabController,
        currentIndex: _currentIndex,
        destinations: HomeScreen.destinations,
        onTap: _selectTab,
      ),
    );
  }
}

class _HomeDashboardTab extends StatelessWidget {
  const _HomeDashboardTab();

  static String _greetingNow() {
    final vnHour = ScheduleController.toVietnamTime(DateTime.now().toUtc())
        .hour;
    if (vnHour >= 5 && vnHour < 12) return 'Chào buổi sáng';
    if (vnHour >= 12 && vnHour < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openBookSchedule(
    BuildContext context,
    ScheduleController scheduleController,
  ) async {
    final todayVn = ScheduleController.toVietnamTime(DateTime.now().toUtc());
    final created = await showScheduleFormCard(
      context: context,
      controller: scheduleController,
      initialDate: DateTime(todayVn.year, todayVn.month, todayVn.day),
    );
    if (created != null && context.mounted) {
      await showScheduleDetailCard(
        context: context,
        controller: scheduleController,
        schedule: created,
      );
    }
  }

  Future<void> _openScheduleDetail(
    BuildContext context,
    ScheduleController scheduleController,
    Schedule item,
  ) async {
    await showScheduleDetailCard(
      context: context,
      controller: scheduleController,
      schedule: item,
    );
  }

  Future<void> _openCreateRoomDialog(BuildContext context) async {
    final session = SessionScope.of(context);
    final scope = HomeScope.of(context);
    final controller = RoomController(
      session: session,
      roomSession: scope.roomSession,
    );
    try {
      final result = await showCreateRoomDialog(
        context,
        controller: controller,
      );
      if (!context.mounted || result == null) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => RoomWaitingScreen(
            controller: controller,
            initialRoom: result.room,
            isHostFlow: true,
          ),
        ),
      );
      if (context.mounted) {
        scope.home.refresh();
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _openJoinRoomDialog(BuildContext context) async {
    final session = SessionScope.of(context);
    final scope = HomeScope.of(context);
    final controller = RoomController(
      session: session,
      roomSession: scope.roomSession,
    );
    try {
      final lookup = await showJoinRoomDialog(
        context,
        controller: controller,
      );
      if (!context.mounted || lookup == null) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => RoomWaitingScreen(
            controller: controller,
            initialPreview: lookup.preview,
            isHostFlow: false,
          ),
        ),
      );
      if (context.mounted) {
        scope.home.refresh();
      }
    } finally {
      controller.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final scope = HomeScope.of(context);
    final mergedListenable = Listenable.merge([
      scope.account,
      scope.home,
      scope.schedule,
      scope.notification,
    ]);

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: mergedListenable,
        builder: (context, _) {
          final account = scope.account;
          final home = scope.home;
          final schedule = scope.schedule;
          final notification = scope.notification;

          final upcoming = schedule.upcomingMeeting;
          final activeRooms = home.activeRooms;
          final todayMeetings = schedule.todayMeetings;
          final recentRooms = home.recentRooms;

          return RefreshIndicator(
            color: tokens.primary,
            onRefresh: () async {
              await Future.wait<void>([
                home.refresh(),
                schedule.refresh(),
                notification.refresh(),
                account.refreshAvatar(),
              ]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.screenPadding,
                AppDimensions.space12,
                AppDimensions.screenPadding,
                AppDimensions.scrollBottomInset,
              ),
              children: [
                // Thanh chào người dùng + thông báo
                Row(
                  children: [
                    UserAvatar(
                      initials: account.initials,
                      imageBytes: account.avatarBytes,
                      size: AppDimensions.avatarMedium,
                    ),
                    const SizedBox(width: AppDimensions.space12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _greetingNow(),
                            style: AppTextStyles.cardSubtitle.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            account.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.userGreetingName.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space8),
                    _NotificationBellButton(
                      hasUnread: notification.hasUnread,
                      onTap: () => _showMessage(
                        context,
                        notification.hasUnread
                            ? 'Bạn có ${notification.unreadCount} thông báo chưa đọc'
                            : 'Chưa có thông báo mới',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.space16),
                // Banner minh họa vector + thẻ trắng nổi 3 thao tác nhanh
                _HeroWithQuickActions(
                  onCreateRoom: () => _openCreateRoomDialog(context),
                  onJoinRoom: () => _openJoinRoomDialog(context),
                  onSchedule: () => _openBookSchedule(context, schedule),
                ),
                // Thẻ nổi bật Cuộc họp sắp tới: ẩn hoàn toàn khi không có lịch sắp tới
                if (upcoming != null) ...[
                  const SizedBox(height: AppDimensions.space20),
                  _FeaturedUpcomingCard(
                    schedule: upcoming,
                    statusLabel: schedule.statusLabelFor(upcoming),
                    onTapCard: () =>
                        _openScheduleDetail(context, schedule, upcoming),
                    onEnterRoom: () =>
                        openMeetingLobby(context, schedule: upcoming),
                  ),
                ],
                const SizedBox(height: AppDimensions.space24),
                // Phòng đang hoạt động
                const _SectionHeading(title: 'Phòng đang hoạt động'),
                const SizedBox(height: AppDimensions.space12),
                if (home.loading && activeRooms.isEmpty)
                  const _SectionLoadingCard()
                else if (activeRooms.isEmpty)
                  const _SectionEmptyCard(
                    icon: Icons.videocam_off_outlined,
                    title: 'Chưa có phòng đang hoạt động',
                    subtitle: 'Tạo phòng mới hoặc tham gia bằng mã mời MMR.',
                  )
                else
                  for (var i = 0; i < activeRooms.length; i++) ...[
                    RoomCard(
                      room: activeRooms[i],
                      isCleaning: home.isCleaning(activeRooms[i].id),
                      onTap: () => openMeetingLobby(
                        context,
                        initialCode: activeRooms[i].code,
                      ),
                    ),
                    if (i < activeRooms.length - 1)
                      const SizedBox(height: AppDimensions.cardGap),
                  ],
                const SizedBox(height: AppDimensions.space24),
                // Cuộc họp hôm nay
                const _SectionHeading(title: 'Cuộc họp hôm nay'),
                const SizedBox(height: AppDimensions.space12),
                if (schedule.loading && todayMeetings.isEmpty)
                  const _SectionLoadingCard()
                else if (todayMeetings.isEmpty)
                  const _SectionEmptyCard(
                    icon: Icons.event_note_outlined,
                    title: 'Chưa có cuộc họp nào hôm nay',
                    subtitle: 'Các lịch hẹn trong ngày sẽ hiển thị tại đây.',
                  )
                else
                  for (var i = 0; i < todayMeetings.length; i++) ...[
                    ScheduleCard(
                      schedule: todayMeetings[i],
                      dayLabel: 'Hôm nay',
                      icon: RoomTypeMeta.fromCode(
                        todayMeetings[i].roomType,
                      ).icon,
                      onTap: () => _openScheduleDetail(
                        context,
                        schedule,
                        todayMeetings[i],
                      ),
                    ),
                    if (i < todayMeetings.length - 1)
                      const SizedBox(height: AppDimensions.cardGap),
                  ],
                const SizedBox(height: AppDimensions.space24),
                // Phòng gần đây
                const _SectionHeading(title: 'Phòng gần đây'),
                const SizedBox(height: AppDimensions.space12),
                if (home.loading && recentRooms.isEmpty)
                  const _SectionLoadingCard()
                else if (recentRooms.isEmpty)
                  const _SectionEmptyCard(
                    icon: Icons.history_rounded,
                    title: 'Chưa có phòng gần đây',
                    subtitle:
                        'Các phòng bạn từng tham gia sẽ hiển thị tại đây.',
                  )
                else
                  for (var i = 0; i < recentRooms.length; i++) ...[
                    RoomCard(
                      room: recentRooms[i],
                      isCleaning: home.isCleaning(recentRooms[i].id),
                      onTap: () => openMeetingLobby(
                        context,
                        initialCode: recentRooms[i].code,
                      ),
                    ),
                    if (i < recentRooms.length - 1)
                      const SizedBox(height: AppDimensions.cardGap),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SectionLoadingCard extends StatelessWidget {
  const _SectionLoadingCard();

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space16,
        vertical: AppDimensions.space20,
      ),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: tokens.primary,
            ),
          ),
          const SizedBox(width: AppDimensions.space12),
          Text(
            'Đang tải dữ liệu...',
            style: AppTextStyles.cardSubtitle.copyWith(
              color: tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionEmptyCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _SectionEmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          Container(
            width: AppDimensions.iconTileSize,
            height: AppDimensions.iconTileSize,
            decoration: BoxDecoration(
              color: tokens.mintSoft,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: tokens.primary, size: 22),
          ),
          const SizedBox(width: AppDimensions.space14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.cardTitle.copyWith(
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: AppDimensions.space4),
                Text(
                  subtitle,
                  style: AppTextStyles.cardSubtitle.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationBellButton extends StatelessWidget {
  final bool hasUnread;
  final VoidCallback onTap;

  const _NotificationBellButton({required this.hasUnread, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                Icons.notifications_none_rounded,
                color: tokens.textPrimary,
                size: 23,
              ),
              if (hasUnread)
                Positioned(
                  top: 9,
                  right: 10,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: AppColors.notificationDot,
                      shape: BoxShape.circle,
                      border: Border.all(color: tokens.surface, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroWithQuickActions extends StatelessWidget {
  final VoidCallback onCreateRoom;
  final VoidCallback onJoinRoom;
  final VoidCallback onSchedule;

  const _HeroWithQuickActions({
    required this.onCreateRoom,
    required this.onJoinRoom,
    required this.onSchedule,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);

    return Column(
      children: [
        const HomeHeroIllustration(height: 170),
        Transform.translate(
          offset: const Offset(0, -18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
              border: Border.all(color: tokens.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0E0E3B2C),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: _QuickActionItem(
                    label: 'Tạo phòng',
                    icon: Icons.add_rounded,
                    badgeColor: tokens.blueSoft,
                    iconColor: tokens.blueIcon,
                    onTap: onCreateRoom,
                  ),
                ),
                Expanded(
                  child: _QuickActionItem(
                    label: 'Tham gia',
                    icon: Icons.videocam_outlined,
                    badgeColor: tokens.mintSoft,
                    iconColor: tokens.primary,
                    onTap: onJoinRoom,
                  ),
                ),
                Expanded(
                  child: _QuickActionItem(
                    label: 'Đặt lịch',
                    icon: Icons.calendar_today_outlined,
                    badgeColor: tokens.lavenderSoft,
                    iconColor: tokens.primary,
                    onTap: onSchedule,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickActionItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color badgeColor;
  final Color iconColor;
  final VoidCallback onTap;

  const _QuickActionItem({
    required this.label,
    required this.icon,
    required this.badgeColor,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: AppDimensions.quickActionIconSize,
              height: AppDimensions.quickActionIconSize,
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(height: AppDimensions.space8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.chip.copyWith(color: tokens.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeaturedUpcomingCard extends StatelessWidget {
  final Schedule schedule;
  final String statusLabel;
  final VoidCallback onTapCard;
  final VoidCallback onEnterRoom;

  const _FeaturedUpcomingCard({
    required this.schedule,
    required this.statusLabel,
    required this.onTapCard,
    required this.onEnterRoom,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final clock = ScheduleController.formatVietnamClock(schedule.startsAt);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTapCard,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tokens.featuredGradientStart,
                  tokens.featuredGradientEnd,
                ],
              ),
            ),
            child: Stack(
              children: [
                const Positioned.fill(
                  child: CustomPaint(painter: _FeaturedCardWavesPainter()),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppDimensions.space20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'CUỘC HỌP SẮP TỚI',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.overline.copyWith(
                                color: const Color(0xFFBDE6D3),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppDimensions.space8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.badgeGlass,
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusFull,
                              ),
                            ),
                            child: Text(
                              statusLabel,
                              style: AppTextStyles.caption.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppDimensions.space14),
                      Text(
                        schedule.title,
                        style: AppTextStyles.featuredTitle.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.space10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                size: 16,
                                color: Color(0xFFCDE7DA),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Bắt đầu $clock · Hôm nay',
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.body.copyWith(
                                    color: const Color(0xFFE1F2EA),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  schedule.joinCode,
                                  style: AppTextStyles.caption.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (schedule.hasPin) ...[
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.lock_outline_rounded,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppDimensions.space20),
                      Align(
                        alignment: Alignment.centerRight,
                        child: AppLightPillButton(
                          label: 'Vào phòng',
                          onPressed: onEnterRoom,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeaturedCardWavesPainter extends CustomPainter {
  const _FeaturedCardWavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final center = Offset(size.width * 0.92, size.height * 0.18);
    for (final radius in [64.0, 96.0, 128.0, 160.0]) {
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SectionHeading extends StatelessWidget {
  final String title;

  const _SectionHeading({required this.title});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Text(
      title,
      style: AppTextStyles.sectionTitle.copyWith(color: tokens.textPrimary),
    );
  }
}
