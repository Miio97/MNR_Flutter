import 'package:material_ui/material_ui.dart';

import '../../api/notification_api.dart';
import '../../controller/notification_controller.dart';
import '../../main.dart';
import '../../model/schedule.dart';
import '../components/notification_item.dart';
import '../dialogs/notification_detail_dialog.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'meeting_entry.dart';

/// Màn hình Thông báo (Hộp thư) với thanh lọc 6 mục (`Tất cả` + 5 loại hệ thống),
/// chia nhóm `Hôm nay` / `Trước đó`, phân trang `before`, đọc / xóa và trạng thái tải / trống / lỗi.
class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  NotificationKind? _selectedFilter;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      HomeScope.of(context).notification.loadMore();
    }
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Schedule? _findMatchedSchedule(InboxItem item, HomeScope scope) {
    final code = item.joinCode?.trim().toUpperCase();
    if (code == null || code.isEmpty) return null;
    for (final meeting in scope.schedule.allMeetings) {
      if (meeting.joinCode.trim().toUpperCase() == code) {
        return meeting;
      }
    }
    return null;
  }

  /// Kiểm tra cuộc họp có đang diễn ra hay không (trong danh sách phòng đang hoạt động
  /// hoặc đang nằm trong cửa sổ mở của lịch hẹn).
  bool _isMeetingLive(InboxItem item, HomeScope scope, Schedule? matched) {
    final code = item.joinCode?.trim().toUpperCase();
    if (code != null && code.isNotEmpty) {
      final inActiveRoom = scope.home.activeRooms.any(
        (room) => room.code.trim().toUpperCase() == code && !room.isClosed,
      );
      if (inActiveRoom) return true;
    }
    if (matched != null && scope.schedule.isInOpenWindow(matched)) {
      return true;
    }
    return false;
  }

  Future<void> _enterWaitingRoom(InboxItem item, HomeScope scope) async {
    final matched = _findMatchedSchedule(item, scope);
    await scope.notification.markAsRead(item);
    if (!mounted) return;
    await _openLobby(item, matched);
  }

  Future<void> _openLobby(InboxItem item, Schedule? matched) async {
    final session = SessionScope.of(context);
    if (session.signedIn && item.invitationId != null) {
      // A private room may be absent from the public catalog.
      await openRealJoinFlow(
        context,
        initialCode: item.joinCode,
        invitationId: item.invitationId,
        autoLookup: true,
      );
      return;
    }
    await openMeetingLobby(
      context,
      initialCode: item.joinCode,
      schedule: matched,
    );
  }

  Future<void> _respondInvitation(
    InboxItem item,
    HomeScope scope, {
    required bool accept,
  }) async {
    await scope.notification.respondToInvitation(item, accept: accept);
    if (!mounted) return;
    _showToast(
      accept ? 'Đã đồng ý tham gia cuộc họp.' : 'Đã từ chối lời mời cuộc họp.',
    );

    if (accept) {
      final matched = _findMatchedSchedule(item, scope);
      final hasInvitation =
          item.invitationId != null && SessionScope.of(context).signedIn;
      if (hasInvitation || _isMeetingLive(item, scope, matched)) {
        await _openLobby(item, matched);
      }
    }
  }

  Future<void> _deleteItem(InboxItem item, HomeScope scope) async {
    final ok = await scope.notification.deleteItem(item);
    if (!mounted) return;
    _showToast(
      ok
          ? 'Đã xóa thông báo.'
          : NotificationController.messageForError(
              scope.notification.error ?? const Object(),
            ),
    );
  }

  Future<void> _openDetail(InboxItem item, HomeScope scope) async {
    await scope.notification.markAsRead(item);
    if (!mounted) return;
    final matched = _findMatchedSchedule(item, scope);
    await showNotificationDetailCard(
      context: context,
      notificationController: scope.notification,
      scheduleController: scope.schedule,
      item: item,
      matchedSchedule: matched,
      onRespondInvitation: (accept) =>
          _respondInvitation(item, scope, accept: accept),
      onEnterWaitingRoom: () => _enterWaitingRoom(item, scope),
      onDelete: () => _deleteItem(item, scope),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final scope = HomeScope.of(context);
    final merged = Listenable.merge([
      scope.notification,
      scope.schedule,
      scope.home,
    ]);

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: merged,
          builder: (context, _) {
            final controller = scope.notification;
            final filtered = controller.filteredItems(_selectedFilter);
            final grouped = controller.groupByDay(filtered);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Thanh tiêu đề Thông báo: nút quay lại + thao tác đánh dấu đã đọc tất cả
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.screenPadding,
                    AppDimensions.space10,
                    AppDimensions.screenPadding,
                    AppDimensions.space10,
                  ),
                  child: Row(
                    children: [
                      Material(
                        color: tokens.surface,
                        shape: CircleBorder(
                          side: BorderSide(color: tokens.border),
                        ),
                        child: InkWell(
                          onTap: () => Navigator.of(context).maybePop(),
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 16,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.space12),
                      Expanded(
                        child: Text(
                          'Thông báo',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.sectionTitle.copyWith(
                            fontSize: 20,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: controller.hasUnread
                            ? () async {
                                final ok = await controller.markAllAsRead();
                                if (mounted) {
                                  _showToast(
                                    ok
                                        ? 'Đã đánh dấu đã đọc tất cả thông báo.'
                                        : 'Không thể cập nhật trạng thái đã đọc.',
                                  );
                                }
                              }
                            : null,
                        icon: const Icon(Icons.done_all_rounded, size: 17),
                        label: const Text('Đánh dấu đã đọc'),
                        style: TextButton.styleFrom(
                          foregroundColor: tokens.primary,
                          disabledForegroundColor: tokens.textSecondary
                              .withValues(alpha: 0.45),
                          textStyle: AppTextStyles.chip.copyWith(fontSize: 13),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: tokens.border),
                // Nội dung chính có kéo để làm mới
                Expanded(
                  child: RefreshIndicator(
                    color: tokens.primary,
                    onRefresh: () => controller.refresh(),
                    child: ListView(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.screenPadding,
                        AppDimensions.space16,
                        AppDimensions.screenPadding,
                        AppDimensions.space32,
                      ),
                      children: [
                        Text(
                          'Tất cả thông báo',
                          style: AppTextStyles.pageTitle.copyWith(
                            fontSize: 24,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppDimensions.space4),
                        Text(
                          'Cập nhật cuộc họp, lời mời và hoạt động hệ thống',
                          style: AppTextStyles.body.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppDimensions.space14),
                        // Ô báo số thông báo chưa đọc
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.space14,
                            vertical: AppDimensions.space12,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.surfaceMuted,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusMedium,
                            ),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Row(
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Icon(
                                    Icons.notifications_none_rounded,
                                    size: 20,
                                    color: tokens.textPrimary,
                                  ),
                                  if (controller.hasUnread)
                                    Positioned(
                                      right: 0,
                                      top: 0,
                                      child: Container(
                                        width: 7,
                                        height: 7,
                                        decoration: const BoxDecoration(
                                          color: AppColors.notificationDot,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: AppDimensions.space10),
                              Expanded(
                                child: Text(
                                  controller.hasUnread
                                      ? 'Bạn có ${controller.unreadCount} thông báo chưa đọc'
                                      : 'Bạn đã đọc tất cả thông báo',
                                  style: AppTextStyles.body.copyWith(
                                    color: tokens.textPrimary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppDimensions.space14),
                        // Thanh lọc ngang 6 chip: Tất cả + 5 loại hệ thống
                        _FilterChipsRow(
                          selected: _selectedFilter,
                          controller: controller,
                          onSelect: (kind) =>
                              setState(() => _selectedFilter = kind),
                        ),
                        const SizedBox(height: AppDimensions.space20),
                        // Trạng thái Đang tải / Lỗi / Trống / Danh sách chia Hôm nay & Trước đó
                        if (controller.loading && controller.items.isEmpty)
                          const _LoadingBox()
                        else if (controller.error != null &&
                            controller.items.isEmpty)
                          _ErrorBox(
                            message: NotificationController.messageForError(
                              controller.error!,
                            ),
                            onRetry: () => controller.refresh(),
                          )
                        else if (filtered.isEmpty)
                          _EmptyBox(filter: _selectedFilter)
                        else ...[
                          if (grouped.today.isNotEmpty) ...[
                            _GroupLabel(title: 'Hôm nay'),
                            const SizedBox(height: AppDimensions.space10),
                            for (var i = 0; i < grouped.today.length; i++) ...[
                              _buildCard(grouped.today[i], scope),
                              if (i < grouped.today.length - 1)
                                const SizedBox(height: AppDimensions.cardGap),
                            ],
                          ],
                          if (grouped.today.isNotEmpty &&
                              grouped.earlier.isNotEmpty)
                            const SizedBox(height: AppDimensions.space20),
                          if (grouped.earlier.isNotEmpty) ...[
                            _GroupLabel(title: 'Trước đó'),
                            const SizedBox(height: AppDimensions.space10),
                            for (
                              var i = 0;
                              i < grouped.earlier.length;
                              i++
                            ) ...[
                              _buildCard(grouped.earlier[i], scope),
                              if (i < grouped.earlier.length - 1)
                                const SizedBox(height: AppDimensions.cardGap),
                            ],
                          ],
                          if (controller.loadingMore) ...[
                            const SizedBox(height: AppDimensions.space16),
                            Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: tokens.primary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildCard(InboxItem item, HomeScope scope) {
    final matched = _findMatchedSchedule(item, scope);
    final countdown = matched != null
        ? scope.schedule.statusLabelFor(matched)
        : null;
    return NotificationItemCard(
      item: item,
      matchedSchedule: matched,
      reminderCountdownLabel: countdown,
      invitationStatus: scope.notification.invitationStatusOf(item.id),
      onTap: () => _openDetail(item, scope),
      onDelete: () => _deleteItem(item, scope),
      onAcceptInvitation: item.category == NotificationKind.invitation
          ? () => _respondInvitation(item, scope, accept: true)
          : null,
      onRejectInvitation: item.category == NotificationKind.invitation
          ? () => _respondInvitation(item, scope, accept: false)
          : null,
      onJoinMeeting:
          item.category == NotificationKind.reminder &&
              !item.isScheduleRescheduled
          ? () => _enterWaitingRoom(item, scope)
          : null,
    );
  }
}

class _FilterChipsRow extends StatelessWidget {
  final NotificationKind? selected;
  final NotificationController controller;
  final ValueChanged<NotificationKind?> onSelect;

  const _FilterChipsRow({
    required this.selected,
    required this.controller,
    required this.onSelect,
  });

  static IconData _iconFor(NotificationKind kind) => switch (kind) {
    NotificationKind.invitation => Icons.mail_outline_rounded,
    NotificationKind.reminder => Icons.schedule_rounded,
    NotificationKind.booking => Icons.calendar_month_outlined,
    NotificationKind.security => Icons.shield_outlined,
    NotificationKind.support => Icons.support_agent_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final total = controller.countForFilter(null);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FilterPill(
            label: total > 0 ? 'Tất cả · $total' : 'Tất cả',
            selected: selected == null,
            onTap: () => onSelect(null),
          ),
          for (final kind in NotificationKind.values) ...[
            const SizedBox(width: AppDimensions.space8),
            _FilterPill(
              icon: _iconFor(kind),
              label: kind.label,
              selected: selected == kind,
              onTap: () => onSelect(kind),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Material(
      color: selected ? tokens.primary : tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
        side: BorderSide(color: selected ? tokens.primary : tokens.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 16,
                  color: selected ? Colors.white : tokens.textSecondary,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: AppTextStyles.chip.copyWith(
                  fontSize: 13,
                  color: selected ? Colors.white : tokens.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  final String title;

  const _GroupLabel({required this.title});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Text(
      title,
      style: AppTextStyles.cardTitle.copyWith(
        color: tokens.textSecondary,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _LoadingBox extends StatelessWidget {
  const _LoadingBox();

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        children: [
          CircularProgressIndicator(strokeWidth: 2.5, color: tokens.primary),
          const SizedBox(height: AppDimensions.space14),
          Text(
            'Đang tải hộp thư thông báo...',
            style: AppTextStyles.body.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _EmptyBox extends StatelessWidget {
  final NotificationKind? filter;

  const _EmptyBox({required this.filter});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final label = filter == null
        ? 'Chưa có thông báo nào'
        : 'Chưa có thông báo mục ${filter!.label}';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: tokens.mintSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.notifications_none_rounded,
              size: 26,
              color: tokens.primary,
            ),
          ),
          const SizedBox(height: AppDimensions.space12),
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppTextStyles.cardTitle.copyWith(color: tokens.textPrimary),
          ),
          const SizedBox(height: AppDimensions.space4),
          Text(
            'Các cập nhật lời mời, nhắc lịch và hệ thống sẽ hiển thị tại đây.',
            textAlign: TextAlign.center,
            style: AppTextStyles.cardSubtitle.copyWith(
              color: tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorBox({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space20),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          const Icon(Icons.wifi_off_rounded, size: 32, color: AppColors.error),
          const SizedBox(height: AppDimensions.space10),
          Text(
            'Không thể tải thông báo',
            style: AppTextStyles.cardTitle.copyWith(color: tokens.textPrimary),
          ),
          const SizedBox(height: AppDimensions.space4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.cardSubtitle.copyWith(
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: AppDimensions.space14),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Thử lại'),
            style: FilledButton.styleFrom(
              backgroundColor: tokens.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
