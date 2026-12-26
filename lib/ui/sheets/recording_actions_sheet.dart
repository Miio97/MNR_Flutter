import 'package:material_ui/material_ui.dart';

import '../../model/recording.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Lựa chọn thao tác từ menu ba chấm của một bản ghi.
enum RecordingMenuAction { play, details, share, delete }

/// Hiển thị bảng trượt (Bottom Sheet) các thao tác cho bản ghi được chọn.
Future<RecordingMenuAction?> showRecordingActionsSheet({
  required BuildContext context,
  required RecordingModel recording,
}) {
  return showModalBottomSheet<RecordingMenuAction>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final tokens = AppColors.of(sheetContext);
      final canDelete = recording.canDelete;

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.screenPadding,
            AppDimensions.space12,
            AppDimensions.screenPadding,
            AppDimensions.space20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.space16),
              Text(
                recording.meetingName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.sectionTitle.copyWith(
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: AppDimensions.space4),
              Text(
                '${recording.formattedDateTime} · ${recording.formattedDuration} · ${recording.formattedFileSize}',
                style: AppTextStyles.cardSubtitle.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: AppDimensions.space14),
              _ActionSheetTile(
                icon: Icons.play_circle_outline_rounded,
                title: 'Phát bản ghi',
                subtitle: 'Mở trình phát video toàn tính năng',
                iconColor: tokens.primary,
                iconBackground: tokens.mintSoft,
                onTap: () =>
                    Navigator.of(sheetContext).pop(RecordingMenuAction.play),
              ),
              const SizedBox(height: AppDimensions.space8),
              _ActionSheetTile(
                icon: Icons.info_outline_rounded,
                title: 'Thông tin chi tiết',
                subtitle: 'Xem tên tệp, dung lượng, thời lượng và nguồn lưu',
                iconColor: tokens.blueIcon,
                iconBackground: tokens.blueSoft,
                onTap: () =>
                    Navigator.of(sheetContext).pop(RecordingMenuAction.details),
              ),
              const SizedBox(height: AppDimensions.space8),
              _ActionSheetTile(
                icon: Icons.share_outlined,
                title: 'Chia sẻ',
                subtitle: 'Gửi tệp video qua ứng dụng khác trên thiết bị',
                iconColor: tokens.primary,
                iconBackground: tokens.lavenderSoft,
                onTap: () =>
                    Navigator.of(sheetContext).pop(RecordingMenuAction.share),
              ),
              const SizedBox(height: AppDimensions.space8),
              _ActionSheetTile(
                icon: Icons.delete_outline_rounded,
                title: 'Xóa bản ghi',
                subtitle: canDelete
                    ? 'Chuyển bản ghi khỏi thư viện vào thùng rác an toàn'
                    : 'Không áp dụng cho video gốc mở từ bên ngoài',
                iconColor: canDelete ? AppColors.error : tokens.textSecondary,
                iconBackground: canDelete
                    ? AppColors.error.withValues(alpha: 0.12)
                    : tokens.surfaceMuted,
                titleColor: canDelete ? AppColors.error : tokens.textSecondary,
                enabled: canDelete,
                onTap: canDelete
                    ? () =>
                          Navigator.of(sheetContext)
                              .pop(RecordingMenuAction.delete)
                    : null,
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _ActionSheetTile extends StatelessWidget {
  const _ActionSheetTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.iconColor,
    required this.iconBackground,
    required this.onTap,
    this.titleColor,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color iconColor;
  final Color iconBackground;
  final Color? titleColor;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);

    return Opacity(
      opacity: enabled ? 1.0 : 0.6,
      child: Material(
        color: tokens.surfaceMuted.withValues(alpha: 0.6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          side: BorderSide(color: tokens.border),
        ),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.space12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusSmall,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: iconColor, size: 21),
                ),
                const SizedBox(width: AppDimensions.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTextStyles.cardTitle.copyWith(
                          color: titleColor ?? tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTextStyles.caption.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (enabled)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: tokens.textSecondary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
