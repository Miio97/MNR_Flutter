import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../controller/mock_meeting_controller.dart';
import '../../controller/schedule_controller.dart';
import '../../main.dart';
import '../../model/room.dart';
import '../../model/schedule.dart';
import '../components/app_button.dart';
import '../components/frosted_action_card.dart';
import '../components/room_type_selector.dart';
import '../screens/meeting_entry.dart';
import '../screens/meeting_screen.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'schedule_form_dialog.dart';

/// Mở Frosted Glass Action Card hiển thị chi tiết lịch họp (ẩn/hiện PIN qua `VIEW_ROOM_PIN`,
/// sao chép mã phòng, và Sửa / Hủy lịch khi đủ điều kiện).
Future<void> showScheduleDetailCard({
  required BuildContext context,
  required ScheduleController controller,
  required Schedule schedule,
}) {
  return showFrostedActionCard<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) =>
        _ScheduleDetailCard(controller: controller, schedule: schedule),
  );
}

class _ScheduleDetailCard extends StatefulWidget {
  final ScheduleController controller;
  final Schedule schedule;

  const _ScheduleDetailCard({required this.controller, required this.schedule});

  @override
  State<_ScheduleDetailCard> createState() => _ScheduleDetailCardState();
}

class _ScheduleDetailCardState extends State<_ScheduleDetailCard> {
  late Schedule _schedule;
  String? _fetchedPin;
  bool _pinVisible = false;
  bool _loadingPin = false;
  String? _pinError;
  String? _copiedNotice;
  bool _confirmingCancel = false;
  bool _cancelling = false;
  bool _openingRoom = false;
  String? _actionError;

  static RoomDemo _demoForRoomType(String? roomType) =>
      switch (RoomType.fromCode(roomType)) {
        RoomType.personal => RoomDemo.personal,
        RoomType.social => RoomDemo.four,
        RoomType.classroom => RoomDemo.lesson,
        RoomType.webinar => RoomDemo.talk,
        RoomType.meeting || RoomType.unknown => RoomDemo.team,
      };

  @override
  void initState() {
    super.initState();
    _schedule = widget.schedule;
  }

  Future<void> _togglePinVisibility() async {
    if (_loadingPin || !_schedule.hasPin) return;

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
      final pin = await widget.controller.viewRoomPin(_schedule.joinCode);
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

  Future<void> _openRoom() async {
    if (_openingRoom || _cancelling) return;
    setState(() {
      _openingRoom = true;
      _actionError = null;
    });

    try {
      var pin = _fetchedPin ?? '';
      if (_schedule.hasPin && pin.isEmpty) {
        pin = await widget.controller.viewRoomPin(_schedule.joinCode);
        if (!mounted) return;
        _fetchedPin = pin;
      }

      final room = await widget.controller.openSchedule(
        joinCode: _schedule.joinCode,
        pin: pin,
      );
      if (!mounted) return;

      final session = SessionScope.of(context);
      final scope = context.dependOnInheritedWidgetOfExactType<HomeScope>();
      final selfDisplayName = scope?.account.displayName;
      final navigator = Navigator.of(context);
      final hostContext = navigator.context;
      navigator.pop();
      if (session.signal.connected && scope != null && hostContext.mounted) {
        await openRealScheduledRoomFlow(
          hostContext,
          room: room,
          pin: pin.isNotEmpty ? pin : null,
        );
        return;
      }
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => MeetingScreen(
            demo: _demoForRoomType(room.roomType),
            host: true,
            roomTitle: room.name,
            joinCode: room.joinCode,
            selfDisplayName: selfDisplayName,
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _openingRoom = false;
        _actionError = ScheduleController.messageForError(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _openingRoom = false;
        _actionError = 'Không thể mở phòng họp. Vui lòng thử lại.';
      });
    }
  }

  Future<void> _openEdit() async {
    final navigator = Navigator.of(context);
    final hostContext = navigator.context;
    navigator.pop();

    final updated = await showScheduleFormCard(
      context: hostContext,
      controller: widget.controller,
      editingSchedule: _schedule,
    );
    if (updated != null && hostContext.mounted) {
      await showScheduleDetailCard(
        context: hostContext,
        controller: widget.controller,
        schedule: updated,
      );
    }
  }

  Future<void> _confirmAndCancel() async {
    if (_cancelling) return;
    setState(() {
      _cancelling = true;
      _actionError = null;
    });

    try {
      await widget.controller.cancelSchedule(joinCode: _schedule.joinCode);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Đã hủy lịch họp "${_schedule.title}"')),
        );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _cancelling = false;
        _confirmingCancel = false;
        _actionError = ScheduleController.messageForError(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cancelling = false;
        _confirmingCancel = false;
        _actionError = 'Không thể hủy lịch họp. Vui lòng thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final meta = RoomTypeMeta.fromCode(_schedule.roomType);
    final startClock = ScheduleController.formatVietnamClock(
      _schedule.startsAt,
    );
    final fullDate = ScheduleController.formatVietnamFullDate(
      _schedule.startsAt,
    );
    final statusLabel = widget.controller.statusLabelFor(_schedule);
    final canModify = widget.controller.canModify(_schedule);
    final pinText = !_schedule.hasPin
        ? 'Không có mã PIN'
        : _pinVisible
        ? (_fetchedPin != null && _fetchedPin!.isNotEmpty
              ? _fetchedPin!
              : 'Không có mã PIN')
        : '••••••';

    final subtleSurface = isDark
        ? tokens.surfaceMuted.withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.75);

    return FrostedActionCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: tên lịch họp + nút đóng
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _schedule.title,
                      style: AppTextStyles.featuredTitle.copyWith(
                        fontSize: 21,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.space8),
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
                        statusLabel,
                        style: AppTextStyles.caption.copyWith(
                          color: tokens.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppDimensions.space8),
              IconButton(
                tooltip: 'Đóng',
                onPressed: _cancelling || _openingRoom
                    ? null
                    : () => Navigator.of(context).pop(),
                style: IconButton.styleFrom(
                  backgroundColor: subtleSurface,
                  foregroundColor: tokens.textPrimary,
                  side: BorderSide(color: tokens.border),
                ),
                icon: const Icon(Icons.close_rounded, size: 19),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.space20),
          // Khối thông tin chi tiết (bỏ dòng Chủ phòng theo yêu cầu)
          _DetailRow(
            label: 'Thời gian',
            value: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Bắt đầu $startClock',
                  style: AppTextStyles.cardTitle.copyWith(
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Cửa sổ mở ${widget.controller.openWindowMinutes} phút',
                  style: AppTextStyles.caption.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space14),
          _DetailRow(
            label: 'Ngày',
            value: Text(
              fullDate,
              style: AppTextStyles.cardTitle.copyWith(
                color: tokens.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: AppDimensions.space14),
          _DetailRow(
            label: 'Loại phòng',
            value: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(meta.icon, size: 18, color: meta.color),
                const SizedBox(width: 6),
                Text(
                  meta.label,
                  style: AppTextStyles.cardTitle.copyWith(
                    color: tokens.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space14),
          _DetailRow(
            label: 'Mã phòng',
            value: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _schedule.joinCode,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardTitle.copyWith(
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                _InlineActionIcon(
                  tooltip: 'Sao chép mã phòng',
                  icon: Icons.copy_rounded,
                  onTap: () => _copyText(_schedule.joinCode, 'mã phòng'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space14),
          // Dòng Mã PIN mặc định ẩn + nút con mắt kế bên cho phép xem mã PIN
          _DetailRow(
            label: 'Mã PIN',
            value: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  pinText,
                  style: AppTextStyles.cardTitle.copyWith(
                    color: _schedule.hasPin
                        ? tokens.textPrimary
                        : tokens.textSecondary,
                    letterSpacing: _schedule.hasPin ? 1.2 : 0,
                  ),
                ),
                if (_schedule.hasPin) ...[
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
                    _InlineActionIcon(
                      tooltip: _pinVisible ? 'Ẩn mã PIN' : 'Xem mã PIN',
                      icon: _pinVisible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      onTap: _togglePinVisibility,
                    ),
                  if (_pinVisible &&
                      _fetchedPin != null &&
                      _fetchedPin!.isNotEmpty)
                    _InlineActionIcon(
                      tooltip: 'Sao chép mã PIN',
                      icon: Icons.copy_rounded,
                      onTap: () => _copyText(_fetchedPin!, 'mã PIN'),
                    ),
                ],
              ],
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
          if (_actionError != null) ...[
            const SizedBox(height: AppDimensions.space12),
            Text(
              _actionError!,
              style: AppTextStyles.cardSubtitle.copyWith(
                color: AppColors.error,
              ),
            ),
          ],
          const SizedBox(height: AppDimensions.space20),
          Divider(height: 1, color: tokens.border),
          const SizedBox(height: AppDimensions.space14),
          AppButton(
            label: 'Vào phòng',
            icon: Icons.videocam_outlined,
            loading: _openingRoom,
            onPressed: _cancelling || _openingRoom ? null : _openRoom,
          ),
          if (canModify) ...[
            const SizedBox(height: AppDimensions.space12),
            if (_confirmingCancel)
              Container(
                padding: const EdgeInsets.all(AppDimensions.space12),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(
                    AppDimensions.radiusMedium,
                  ),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.28),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hủy lịch họp này?',
                      style: AppTextStyles.cardTitle.copyWith(
                        color: AppColors.error,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Thao tác này không thể hoàn tác sau khi máy chủ xác nhận.',
                      style: AppTextStyles.caption.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.space12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _cancelling
                                ? null
                                : () =>
                                      setState(() => _confirmingCancel = false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: tokens.textPrimary,
                              side: BorderSide(color: tokens.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Quay lại'),
                          ),
                        ),
                        const SizedBox(width: AppDimensions.space10),
                        Expanded(
                          child: FilledButton(
                            onPressed: _cancelling ? null : _confirmAndCancel,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.error,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: _cancelling
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Xác nhận hủy'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _openingRoom ? null : _openEdit,
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Sửa lịch'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tokens.primary,
                        backgroundColor: subtleSurface,
                        side: BorderSide(color: tokens.border),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppDimensions.space10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _openingRoom
                          ? null
                          : () => setState(() => _confirmingCancel = true),
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      label: const Text('Hủy lịch'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        backgroundColor: AppColors.error.withValues(
                          alpha: 0.06,
                        ),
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
              ),
          ],
        ],
      ),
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

class _InlineActionIcon extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  const _InlineActionIcon({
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
