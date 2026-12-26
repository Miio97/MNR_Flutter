import 'package:material_ui/material_ui.dart';

import '../../model/recording.dart';
import '../components/app_button.dart';
import '../components/frosted_action_card.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Hiển thị hộp thoại thông tin chi tiết của một bản ghi cuộc họp.
Future<void> showRecordingDetailsDialog({
  required BuildContext context,
  required RecordingModel recording,
  VoidCallback? onPlay,
}) {
  return showFrostedActionCard<void>(
    context: context,
    builder: (dialogContext) {
      final tokens = AppColors.of(dialogContext);
      final statusText = recording.isMissing
          ? 'File đã bị di chuyển hoặc không còn tồn tại'
          : recording.isCorrupted
          ? 'Video bị lỗi hoặc không được hỗ trợ'
          : 'Sẵn sàng phát';
      final statusColor = recording.isPlayable
          ? tokens.primary
          : AppColors.error;

      return FrostedActionCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: tokens.mintSoft,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusSmall,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.info_outline_rounded,
                    color: tokens.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: AppDimensions.space12),
                Expanded(
                  child: Text(
                    'Thông tin chi tiết',
                    style: AppTextStyles.sectionTitle.copyWith(
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: Icon(Icons.close_rounded, color: tokens.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.space14),
            Container(
              padding: const EdgeInsets.all(AppDimensions.space14),
              decoration: BoxDecoration(
                color: tokens.surfaceMuted.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
                border: Border.all(color: tokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DetailRow(label: 'Cuộc họp', value: recording.meetingName),
                  if (recording.meetingId != null &&
                      recording.meetingId!.isNotEmpty)
                    _DetailRow(
                      label: 'Mã phiên/phòng',
                      value: recording.meetingId!,
                    ),
                  _DetailRow(label: 'Tên tệp', value: recording.fileName),
                  _DetailRow(
                    label: 'Thời điểm ghi',
                    value: recording.formattedDateTime,
                  ),
                  _DetailRow(
                    label: 'Thời lượng',
                    value: recording.formattedDuration,
                  ),
                  _DetailRow(
                    label: 'Dung lượng',
                    value: recording.formattedFileSize,
                  ),
                  if (recording.resolutionLabel != null)
                    _DetailRow(
                      label: 'Khung hình',
                      value: recording.resolutionLabel!,
                    ),
                  _DetailRow(
                    label: 'Nguồn lưu trữ',
                    value: recording.isManaged
                        ? 'Thư viện riêng của ứng dụng'
                        : 'Video mở từ thiết bị (chỉ trong phiên)',
                  ),
                  _DetailRow(
                    label: 'Trạng thái',
                    value: statusText,
                    valueColor: statusColor,
                    isLast: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppDimensions.space16),
            if (recording.isPlayable && onPlay != null) ...[
              AppButton(
                label: 'Phát bản ghi',
                icon: Icons.play_arrow_rounded,
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  onPlay();
                },
              ),
              const SizedBox(height: AppDimensions.space10),
            ],
            AppButton(
              label: 'Đóng',
              secondary: true,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        ),
      );
    },
  );
}

/// Hiển thị hộp thoại xác nhận xóa bản ghi với hai nút `Hủy` và `Xóa`.
Future<bool> showDeleteRecordingConfirmDialog({
  required BuildContext context,
  required RecordingModel recording,
}) async {
  final confirmed = await showFrostedActionCard<bool>(
    context: context,
    builder: (dialogContext) {
      final tokens = AppColors.of(dialogContext);

      return FrostedActionCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusSmall,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.error,
                    size: 24,
                  ),
                ),
                const SizedBox(width: AppDimensions.space12),
                Expanded(
                  child: Text(
                    'Xóa bản ghi?',
                    style: AppTextStyles.sectionTitle.copyWith(
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.space12),
            Text(
              'Bạn sắp xóa bản ghi "${recording.meetingName}" (${recording.fileName}).',
              style: AppTextStyles.body.copyWith(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppDimensions.space8),
            Text(
              'Bản ghi sẽ được chuyển khỏi thư viện hiện tại vào thùng rác an toàn của ứng dụng và không còn hiển thị trong danh sách Bản ghi.',
              style: AppTextStyles.cardSubtitle.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: AppDimensions.space20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      foregroundColor: tokens.textPrimary,
                      side: BorderSide(color: tokens.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMedium,
                        ),
                      ),
                    ),
                    child: const Text('Hủy'),
                  ),
                ),
                const SizedBox(width: AppDimensions.space12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMedium,
                        ),
                      ),
                    ),
                    child: const Text('Xóa'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
  return confirmed == true;
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.isLast = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : AppDimensions.space10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: tokens.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: AppDimensions.space8),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.body.copyWith(
                fontSize: 13.5,
                color: valueColor ?? tokens.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
