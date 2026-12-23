import 'package:material_ui/material_ui.dart';

import '../../controller/schedule_controller.dart';
import '../../model/schedule.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Thẻ hiển thị lịch hẹn thật từ model `Schedule` (chỉ có giờ bắt đầu theo `docs/api/schedule.md`).
class ScheduleCard extends StatelessWidget {
  final Schedule schedule;
  final String? dayLabel;
  final IconData icon;
  final VoidCallback? onTap;

  const ScheduleCard({
    super.key,
    required this.schedule,
    this.dayLabel,
    this.icon = Icons.schedule_rounded,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final clock = ScheduleController.formatVietnamClock(schedule.startsAt);
    final dateText =
        dayLabel ?? ScheduleController.formatVietnamDayMonth(schedule.startsAt);

    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        side: BorderSide(color: tokens.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.space14),
          child: Row(
            children: [
              Container(
                width: AppDimensions.iconTileSize,
                height: AppDimensions.iconTileSize,
                decoration: BoxDecoration(
                  color: tokens.mintSoft,
                  borderRadius: BorderRadius.circular(
                    AppDimensions.radiusMedium,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: tokens.primary, size: 23),
              ),
              const SizedBox(width: AppDimensions.space14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            schedule.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.cardTitle.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        if (schedule.hasPin) ...[
                          const SizedBox(width: AppDimensions.space6),
                          Tooltip(
                            message: 'Yêu cầu mã PIN',
                            child: Icon(
                              Icons.pin_outlined,
                              size: 16,
                              color: tokens.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppDimensions.space4),
                    Text(
                      '$dateText · Bắt đầu $clock',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cardSubtitle.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.space6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        schedule.joinCode,
                        style: AppTextStyles.caption.copyWith(
                          color: tokens.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppDimensions.space8),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: tokens.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
