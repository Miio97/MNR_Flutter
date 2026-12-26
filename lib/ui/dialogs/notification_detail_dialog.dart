import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../api/notification_api.dart';
import '../../controller/notification_controller.dart';
import '../../controller/schedule_controller.dart';
import '../../model/schedule.dart';
import '../components/app_button.dart';
import '../components/frosted_action_card.dart';
import '../components/notification_item.dart';
import '../components/room_type_selector.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Mở Frosted Glass Action Card chi tiết thông báo tương ứng từng loại:
/// - `INVITATION`: bố cục giống Chi tiết lịch họp, bỏ Sửa/Hủy, thay bằng 2 nút `Đồng ý tham gia` / `Từ chối`.
/// - `REMINDER` (nhắc 10 phút): bố cục Chi tiết lịch họp chỉ có 1 nút `Vào phòng họp`.
/// - `REMINDER` / `BOOKING` (đổi lịch): hiển thị nhãn `Đã cập nhật lịch` + chi tiết cuộc họp đã thay đổi.
/// - `BOOKING` / `SECURITY` / `SUPPORT`: hiển thị chi tiết đầy đủ + nút xóa thông báo.
Future<void> showNotificationDetailCard({
  required BuildContext context,
  required NotificationController notificationController,
  required ScheduleController scheduleController,
  required InboxItem item,
  Schedule? matchedSchedule,
  required Future<void> Function(bool accept) onRespondInvitation,
  required VoidCallback onEnterWaitingRoom,
  required Future<void> Function() onDelete,
}) {
  return showFrostedActionCard<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _NotificationDetailCard(
      notificationController: notificationController,
      scheduleController: scheduleController,
      item: item,
      matchedSchedule: matchedSchedule,
      onRespondInvitation: onRespondInvitation,
      onEnterWaitingRoom: onEnterWaitingRoom,
      onDelete: onDelete,
    ),
  );
}

class _NotificationDetailCard extends StatefulWidget {
  final NotificationController notificationController;
  final ScheduleController scheduleController;
  final InboxItem item;
  final Schedule? matchedSchedule;
  final Future<void> Function(bool accept) onRespondInvitation;
  final VoidCallback onEnterWaitingRoom;
  final Future<void> Function() onDelete;

  const _NotificationDetailCard({
    required this.notificationController,
    required this.scheduleController,
    required this.item,
    required this.matchedSchedule,
    required this.onRespondInvitation,
    required this.onEnterWaitingRoom,
    required this.onDelete,
  });

  @override
  State<_NotificationDetailCard> createState() =>
      _NotificationDetailCardState();
}

class _NotificationDetailCardState extends State<_NotificationDetailCard> {
  String? _fetchedPin;
  bool _pinVisible = false;
  bool _loadingPin = false;
  String? _pinError;
  String? _copiedNotice;
  bool _busy = false;

  Future<void> _togglePin(Schedule schedule) async {
    if (_loadingPin || !schedule.hasPin) return;
    if (_pinVisible) {
      setState(() => _pinVisible = false);
      return;
    }
    if (_fetchedPin != null) {
      setState(() => _pinVisible = true);
      return;
    }
    setState(() {
      _loadingPin = true;
      _pinError = null;
    });
    try {
      final pin = await widget.scheduleController.viewRoomPin(
        schedule.joinCode,
      );
      if (!mounted) return;
      setState(() {
        _fetchedPin = pin;
        _pinVisible = true;
        _loadingPin = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingPin = false;
        _pinError = ScheduleController.messageForError(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingPin = false;
        _pinError = 'Không thể tải mã PIN. Vui lòng thử lại.';
      });
    }
  }

  Future<void> _copyText(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    setState(() => _copiedNotice = 'Đã sao chép $label');
  }

  Future<void> _handleRespond(bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    Navigator.of(context).pop();
    await widget.onRespondInvitation(accept);
  }

  Future<void> _handleDelete() async {
    if (_busy) return;
    setState(() => _busy = true);
    Navigator.of(context).pop();
    await widget.onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final item = widget.item;
    final schedule = widget.matchedSchedule;
    final style = NotificationKindStyle.of(item);

    final subtleSurface = isDark
        ? tokens.surfaceMuted.withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.78);

    final isInvitation = item.category == NotificationKind.invitation;
    final isReminder = item.category == NotificationKind.reminder;
    final isRescheduled = item.isScheduleRescheduled;
    final hasMeetingSection =
        isInvitation ||
        isReminder ||
        schedule != null ||
        (item.joinCode != null && item.joinCode!.trim().isNotEmpty);

    return ListenableBuilder(
      listenable: widget.notificationController,
      builder: (context, _) {
        final inviteStatus = widget.notificationController.invitationStatusOf(
          item.id,
        );
        final roomCode = schedule?.joinCode ?? item.joinCode;
        final meta = RoomTypeMeta.fromCode(schedule?.roomType);
        final startTime = schedule?.startsAt ?? item.scheduledStartUtc;

        return FrostedActionCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isDark ? style.badgeBgDark : style.badgeBgLight,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Icon(style.icon, color: style.iconColor, size: 22),
                  ),
                  const SizedBox(width: AppDimensions.space12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.category.label.toUpperCase(),
                          style: AppTextStyles.overline.copyWith(
                            color: tokens.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          schedule?.title ?? item.defaultTitle,
                          style: AppTextStyles.featuredTitle.copyWith(
                            fontSize: 20,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppDimensions.space8),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: subtleSurface,
                      foregroundColor: tokens.textPrimary,
                      side: BorderSide(color: tokens.border),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                ],
              ),
              // Nhãn trạng thái đầu thẻ
              if (isRescheduled) ...[
                const SizedBox(height: AppDimensions.space10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.mintSoft,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusFull,
                    ),
                  ),
                  child: Text(
                    'Đã cập nhật lịch',
                    style: AppTextStyles.caption.copyWith(
                      color: tokens.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ] else if (isReminder && schedule != null) ...[
                const SizedBox(height: AppDimensions.space10),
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
                    'Sắp bắt đầu · ${widget.scheduleController.statusLabelFor(schedule)}',
                    style: AppTextStyles.caption.copyWith(
                      color: isDark
                          ? const Color(0xFFFCD34D)
                          : const Color(0xFFB45309),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              if (item.detail.trim().isNotEmpty) ...[
                const SizedBox(height: AppDimensions.space14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppDimensions.space12),
                  decoration: BoxDecoration(
                    color: subtleSurface,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusMedium,
                    ),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Text(
                    item.detail.trim(),
                    style: AppTextStyles.body.copyWith(
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppDimensions.space16),
              // Bảng thông tin chi tiết cuộc họp / thông báo
              if (hasMeetingSection) ...[
                if (startTime != null) ...[
                  _DetailRow(
                    label: 'Thời gian',
                    value: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Bắt đầu ${ScheduleController.formatVietnamClock(startTime)}',
                          style: AppTextStyles.cardTitle.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Cửa sổ mở ${widget.scheduleController.openWindowMinutes} phút',
                          style: AppTextStyles.caption.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimensions.space12),
                  _DetailRow(
                    label: 'Ngày',
                    value: Text(
                      ScheduleController.formatVietnamFullDate(startTime),
                      style: AppTextStyles.cardTitle.copyWith(
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppDimensions.space12),
                ],
                if (schedule != null) ...[
                  _DetailRow(
                    label: 'Loại phòng',
                    value: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(meta.icon, size: 18, color: meta.color),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            meta.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.cardTitle.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimensions.space12),
                ],
                if (roomCode != null && roomCode.trim().isNotEmpty) ...[
                  _DetailRow(
                    label: 'Mã phòng',
                    value: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            roomCode,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.cardTitle.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        _IconBtn(
                          tooltip: 'Sao chép mã phòng',
                          icon: Icons.copy_rounded,
                          onTap: () => _copyText(roomCode, 'mã phòng'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimensions.space12),
                ],
                if (schedule != null) ...[
                  _DetailRow(
                    label: 'Mã PIN',
                    value: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            !schedule.hasPin
                                ? 'Không có mã PIN'
                                : _pinVisible
                                ? (_fetchedPin != null &&
                                          _fetchedPin!.isNotEmpty
                                      ? _fetchedPin!
                                      : 'Không có mã PIN')
                                : '••••••',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.cardTitle.copyWith(
                              color: schedule.hasPin
                                  ? tokens.textPrimary
                                  : tokens.textSecondary,
                              letterSpacing: schedule.hasPin ? 1.2 : 0,
                            ),
                          ),
                        ),
                        if (schedule.hasPin) ...[
                          const SizedBox(width: 4),
                          if (_loadingPin)
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: tokens.primary,
                                ),
                              ),
                            )
                          else
                            _IconBtn(
                              tooltip: _pinVisible ? 'Ẩn mã PIN' : 'Xem mã PIN',
                              icon: _pinVisible
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              onTap: () => _togglePin(schedule),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimensions.space12),
                ],
              ],
              _DetailRow(
                label: 'Nhận lúc',
                value: Text(
                  formatNotificationTimestamp(item.createdAtUtc),
                  style: AppTextStyles.cardSubtitle.copyWith(
                    color: tokens.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_pinError != null) ...[
                const SizedBox(height: AppDimensions.space8),
                Text(
                  _pinError!,
                  style: AppTextStyles.caption.copyWith(color: AppColors.error),
                ),
              ],
              if (_copiedNotice != null) ...[
                const SizedBox(height: AppDimensions.space8),
                Text(
                  _copiedNotice!,
                  style: AppTextStyles.caption.copyWith(
                    color: tokens.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: AppDimensions.space20),
              Divider(height: 1, color: tokens.border),
              const SizedBox(height: AppDimensions.space14),
              // Vùng hành động cuối thẻ theo đúng từng loại
              if (isInvitation) ...[
                if (inviteStatus == InvitationStatus.pending)
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy ? null : () => _handleRespond(true),
                          icon: const Icon(
                            Icons.event_available_outlined,
                            size: 17,
                          ),
                          label: const Text(
                            'Đồng ý tham gia',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: tokens.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.space10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : () => _handleRespond(false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: tokens.textPrimary,
                            backgroundColor: subtleSurface,
                            side: BorderSide(color: tokens.border),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text('Từ chối'),
                        ),
                      ),
                    ],
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: inviteStatus == InvitationStatus.accepted
                          ? tokens.mintSoft
                          : tokens.surfaceMuted,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: inviteStatus == InvitationStatus.accepted
                            ? tokens.mintBorder
                            : tokens.border,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      inviteStatus == InvitationStatus.accepted
                          ? 'Đã đồng ý tham gia cuộc họp'
                          : 'Đã từ chối lời mời',
                      style: AppTextStyles.chip.copyWith(
                        color: inviteStatus == InvitationStatus.accepted
                            ? tokens.primary
                            : tokens.textSecondary,
                      ),
                    ),
                  ),
                if (inviteStatus == InvitationStatus.accepted &&
                    item.invitationId != null &&
                    item.joinCode != null) ...[
                  const SizedBox(height: AppDimensions.space10),
                  AppButton(
                    label: 'Vào phòng họp',
                    icon: Icons.videocam_outlined,
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onEnterWaitingRoom();
                    },
                  ),
                ],
              ] else if (isReminder && !isRescheduled) ...[
                // Thẻ nhắc lịch 10 phút: chỉ có duy nhất 1 nút Vào phòng họp -> Phòng chờ
                AppButton(
                  label: 'Vào phòng họp',
                  icon: Icons.videocam_outlined,
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onEnterWaitingRoom();
                  },
                ),
              ] else ...[
                // Đổi lịch / Đặt lịch / Bảo mật / Hỗ trợ
                if (roomCode != null && roomCode.trim().isNotEmpty) ...[
                  AppButton(
                    label: 'Vào phòng họp',
                    icon: Icons.videocam_outlined,
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onEnterWaitingRoom();
                    },
                  ),
                  const SizedBox(height: AppDimensions.space10),
                ],
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _handleDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Xóa thông báo'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      backgroundColor: AppColors.error.withValues(alpha: 0.06),
                      side: BorderSide(
                        color: AppColors.error.withValues(alpha: 0.3),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final Widget value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: AppTextStyles.body.copyWith(color: tokens.textSecondary),
        ),
        const SizedBox(width: AppDimensions.space12),
        Expanded(
          child: Align(alignment: Alignment.centerRight, child: value),
        ),
      ],
    );
  }
}

class _IconBtn extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  const _IconBtn({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: 18, color: tokens.primary),
        ),
      ),
    );
  }
}
