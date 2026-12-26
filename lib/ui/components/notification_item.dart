import 'package:material_ui/material_ui.dart';

import '../../api/notification_api.dart';
import '../../controller/notification_controller.dart';
import '../../controller/schedule_controller.dart';
import '../../model/schedule.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Siêu dữ liệu hiển thị (icon, màu sắc, nhãn) cho 5 loại thông báo của hệ thống.
@immutable
final class NotificationKindStyle {
  final IconData icon;
  final Color iconColor;
  final Color badgeBgLight;
  final Color badgeBgDark;

  const NotificationKindStyle({
    required this.icon,
    required this.iconColor,
    required this.badgeBgLight,
    required this.badgeBgDark,
  });

  static NotificationKindStyle of(InboxItem item) {
    if (item.isScheduleRescheduled) {
      return const NotificationKindStyle(
        icon: Icons.event_repeat_rounded,
        iconColor: AppColors.primary,
        badgeBgLight: Color(0xFFEDF5F1),
        badgeBgDark: Color(0xFF1D312A),
      );
    }
    return switch (item.category) {
      NotificationKind.invitation => const NotificationKindStyle(
        icon: Icons.mail_outline_rounded,
        iconColor: AppColors.primary,
        badgeBgLight: AppColors.lightMintSoft,
        badgeBgDark: AppColors.darkMintSoft,
      ),
      NotificationKind.reminder => const NotificationKindStyle(
        icon: Icons.schedule_rounded,
        iconColor: AppColors.primary,
        badgeBgLight: AppColors.lightMintSoft,
        badgeBgDark: AppColors.darkMintSoft,
      ),
      NotificationKind.booking => const NotificationKindStyle(
        icon: Icons.calendar_month_outlined,
        iconColor: AppColors.lightBlueIcon,
        badgeBgLight: AppColors.lightBlueSoft,
        badgeBgDark: AppColors.darkBlueSoft,
      ),
      NotificationKind.security => const NotificationKindStyle(
        icon: Icons.shield_outlined,
        iconColor: Color(0xFFB45309),
        badgeBgLight: Color(0xFFFEF3C7),
        badgeBgDark: Color(0xFF3B2E16),
      ),
      NotificationKind.support => const NotificationKindStyle(
        icon: Icons.support_agent_outlined,
        iconColor: Color(0xFF6D4CC9),
        badgeBgLight: AppColors.lightLavenderSoft,
        badgeBgDark: AppColors.darkLavenderSoft,
      ),
    };
  }
}

/// Định dạng thời gian tương đối hoặc ngày/giờ Việt Nam cho thông báo.
String formatNotificationTimestamp(DateTime createdUtc, {DateTime? nowUtc}) {
  final now = (nowUtc ?? DateTime.now().toUtc()).toUtc();
  final diff = now.difference(createdUtc);
  if (!diff.isNegative) {
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24 &&
        ScheduleController.formatVietnamDate(createdUtc) ==
            ScheduleController.formatVietnamDate(now)) {
      return '${diff.inHours} giờ trước';
    }
  }
  final clock = ScheduleController.formatVietnamClock(createdUtc);
  final date = ScheduleController.formatVietnamFullDate(createdUtc);
  return '$clock · $date';
}

/// Thẻ thông báo hỗ trợ đúng 5 loại (`INVITATION`, `REMINDER`, `BOOKING`, `SECURITY`, `SUPPORT`),
/// chấm đỏ chưa đọc góc phải, vuốt ngang để xóa và nút xóa gọn trên thẻ.
class NotificationItemCard extends StatelessWidget {
  final InboxItem item;
  final Schedule? matchedSchedule;
  final String? reminderCountdownLabel;
  final InvitationStatus invitationStatus;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback? onAcceptInvitation;
  final VoidCallback? onRejectInvitation;
  final VoidCallback? onJoinMeeting;

  const NotificationItemCard({
    super.key,
    required this.item,
    this.matchedSchedule,
    this.reminderCountdownLabel,
    this.invitationStatus = InvitationStatus.pending,
    required this.onTap,
    required this.onDelete,
    this.onAcceptInvitation,
    this.onRejectInvitation,
    this.onJoinMeeting,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final style = NotificationKindStyle.of(item);

    final isUnreadInvite =
        !item.read && item.category == NotificationKind.invitation;
    final cardBg = isUnreadInvite
        ? (isDark
              ? tokens.mintSoft.withValues(alpha: 0.55)
              : const Color(0xFFEBF9F2))
        : tokens.surface;
    final cardBorder = isUnreadInvite ? tokens.mintBorder : tokens.border;

    final title = _resolveTitle();
    final timeText = formatNotificationTimestamp(item.createdAtUtc);

    return Dismissible(
      key: ValueKey('inbox-dismiss-${item.id}-${item.joinCode ?? ''}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.space20),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: isDark ? 0.25 : 0.12),
          borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline_rounded, color: AppColors.error),
            SizedBox(width: 6),
            Text(
              'Xóa',
              style: TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      child: Material(
        color: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
          side: BorderSide(color: cardBorder),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.space14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Biểu tượng phân loại
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: AppDimensions.iconTileSize,
                      height: AppDimensions.iconTileSize,
                      decoration: BoxDecoration(
                        color: isDark ? style.badgeBgDark : style.badgeBgLight,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMedium,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(style.icon, color: style.iconColor, size: 22),
                    ),
                    if (item.category == NotificationKind.invitation)
                      Positioned(
                        right: -3,
                        bottom: -3,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: tokens.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: cardBg, width: 2),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.videocam_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: AppDimensions.space12),
                // Nội dung + hành động theo loại
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Badge nhắc trước 10 phút cho REMINDER sắp bắt đầu
                      if (item.category == NotificationKind.reminder &&
                          !item.isScheduleRescheduled) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF423015)
                                : const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusFull,
                            ),
                          ),
                          child: Text(
                            'Sắp bắt đầu · ${reminderCountdownLabel ?? 'Còn 10 phút'}',
                            style: AppTextStyles.caption.copyWith(
                              color: isDark
                                  ? const Color(0xFFFCD34D)
                                  : const Color(0xFFB45309),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppDimensions.space8),
                      ],
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.cardTitle.copyWith(
                          color: tokens.textPrimary,
                          fontWeight: item.read
                              ? FontWeight.w600
                              : FontWeight.w700,
                        ),
                      ),
                      if (item.detail.trim().isNotEmpty) ...[
                        const SizedBox(height: AppDimensions.space4),
                        Text(
                          item.detail.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.cardSubtitle.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppDimensions.space6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            timeText,
                            style: AppTextStyles.caption.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                          if (item.joinCode != null &&
                              item.joinCode!.trim().isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.surfaceMuted,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                item.joinCode!,
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 11,
                                  color: tokens.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                      ..._buildActionArea(context, tokens),
                    ],
                  ),
                ),
                const SizedBox(width: AppDimensions.space6),
                // Chấm đỏ chưa đọc góc phải + nút xóa gọn
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (!item.read)
                      Container(
                        key: ValueKey('inbox-unread-dot-${item.id}'),
                        width: 9,
                        height: 9,
                        margin: const EdgeInsets.only(top: 3, right: 4),
                        decoration: const BoxDecoration(
                          color: AppColors.notificationDot,
                          shape: BoxShape.circle,
                        ),
                      )
                    else
                      const SizedBox(height: 12),
                    const SizedBox(height: 6),
                    Tooltip(
                      message: 'Xóa thông báo',
                      child: InkWell(
                        key: ValueKey('inbox-delete-${item.id}'),
                        onTap: onDelete,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _resolveTitle() {
    if (item.category == NotificationKind.reminder &&
        !item.isScheduleRescheduled &&
        matchedSchedule != null) {
      return 'Cuộc họp: "${matchedSchedule!.title}"';
    }
    return item.defaultTitle;
  }

  List<Widget> _buildActionArea(BuildContext context, AppColorTokens tokens) {
    // 1. Thẻ Lời mời: Đồng ý tham gia / Từ chối -> đổi ngay thành Đã đồng ý / Đã từ chối
    if (item.category == NotificationKind.invitation) {
      return [
        const SizedBox(height: AppDimensions.space12),
        if (invitationStatus == InvitationStatus.pending)
          Wrap(
            spacing: AppDimensions.space8,
            runSpacing: AppDimensions.space8,
            children: [
              FilledButton.icon(
                onPressed: onAcceptInvitation,
                icon: const Icon(Icons.event_available_outlined, size: 16),
                label: const Text(
                  'Đồng ý tham gia',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  textStyle: AppTextStyles.chip.copyWith(fontSize: 12.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusSmall,
                    ),
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: onRejectInvitation,
                style: OutlinedButton.styleFrom(
                  foregroundColor: tokens.textPrimary,
                  backgroundColor: tokens.surface,
                  side: BorderSide(color: tokens.border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  textStyle: AppTextStyles.chip.copyWith(fontSize: 12.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusSmall,
                    ),
                  ),
                ),
                child: const Text('Từ chối'),
              ),
            ],
          )
        else
          _StatusPill(
            label: invitationStatus == InvitationStatus.accepted
                ? 'Đã đồng ý'
                : 'Đã từ chối',
            positive: invitationStatus == InvitationStatus.accepted,
          ),
      ];
    }

    // 2. Thẻ Nhắc lịch / Đặt lịch bị thay đổi thời gian -> nhãn "Đã cập nhật lịch"
    if (item.isScheduleRescheduled) {
      return [
        const SizedBox(height: AppDimensions.space10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: tokens.surfaceMuted,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            'Đã cập nhật lịch',
            style: AppTextStyles.caption.copyWith(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ];
    }

    // 3. Thẻ Nhắc lịch trước 10 phút -> nút Vào phòng họp
    if (item.category == NotificationKind.reminder && onJoinMeeting != null) {
      return [
        const SizedBox(height: AppDimensions.space12),
        FilledButton.icon(
          onPressed: onJoinMeeting,
          icon: const Icon(Icons.videocam_outlined, size: 17),
          label: const Text(
            'Vào phòng họp',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          style: FilledButton.styleFrom(
            backgroundColor: tokens.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            textStyle: AppTextStyles.chip.copyWith(fontSize: 12.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDimensions.radiusSmall),
            ),
          ),
        ),
      ];
    }

    return const [];
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final bool positive;

  const _StatusPill({required this.label, required this.positive});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: positive ? tokens.mintSoft : tokens.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: positive ? tokens.mintBorder : tokens.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            positive
                ? Icons.check_circle_outline_rounded
                : Icons.cancel_outlined,
            size: 15,
            color: positive ? tokens.primary : tokens.textSecondary,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              color: positive ? tokens.primary : tokens.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
