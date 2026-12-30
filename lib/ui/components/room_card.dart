import 'package:material_ui/material_ui.dart';

import '../../controller/schedule_controller.dart';
import '../../model/room.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Thẻ hiển thị phòng thật từ `RoomInfo` (đang hoạt động hoặc gần đây) kèm mã mời `MMR-...`.
class RoomCard extends StatelessWidget {
  final RoomInfo room;
  final bool isHost;
  final bool isCleaning;
  final VoidCallback? onTap;

  const RoomCard({
    super.key,
    required this.room,
    this.isHost = false,
    this.isCleaning = false,
    this.onTap,
  });

  /// Theo docs/api/room.md: không hiển thị `capacity == 0` như phòng hết chỗ.
  String get _summary {
    if (isCleaning) {
      return 'Đang dọn phiên · Chờ hoàn tất';
    }
    if (room.isClosed) {
      final timestamp = room.recentAt ?? room.createdAt;
      final dateText = ScheduleController.formatVietnamDayMonth(timestamp);
      return 'Đã đóng · ${room.people} thành viên · $dateText';
    }
    if (room.capacity > 0) {
      return 'Đang diễn ra · ${room.people}/${room.capacity} thành viên';
    }
    return 'Đang diễn ra · ${room.people} thành viên';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final effectiveOnTap = isCleaning ? null : onTap;

    return Opacity(
      opacity: isCleaning ? 0.65 : 1.0,
      child: Material(
        color: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
          side: BorderSide(color: tokens.border),
        ),
        child: InkWell(
          onTap: effectiveOnTap,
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
                  child: Icon(
                    isCleaning
                        ? Icons.hourglass_top_rounded
                        : room.isClosed
                        ? Icons.history_rounded
                        : Icons.videocam_outlined,
                    color: tokens.primary,
                    size: 24,
                  ),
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
                              room.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.cardTitle.copyWith(
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                          if (room.locked) ...[
                            const SizedBox(width: AppDimensions.space6),
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 15,
                              color: tokens.textSecondary,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppDimensions.space4),
                      Text(
                        _summary,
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
                          room.code,
                          style: AppTextStyles.caption.copyWith(
                            color: tokens.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (effectiveOnTap != null && !room.isClosed) ...[
                  const SizedBox(width: AppDimensions.space8),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: tokens.textSecondary,
                  ),
                ] else if (effectiveOnTap != null && isHost) ...[
                  const SizedBox(width: AppDimensions.space8),
                  Tooltip(
                    message: 'Mở lại phòng',
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: tokens.mintSoft,
                      foregroundColor: tokens.primary,
                      child: const Icon(Icons.arrow_forward_rounded, size: 21),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
