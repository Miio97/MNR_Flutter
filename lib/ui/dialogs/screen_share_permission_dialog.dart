import 'package:material_ui/material_ui.dart';

import '../components/frosted_action_card.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Hộp thoại xác nhận quyền riêng tư của giao diện trước MỖI lần bắt đầu chia sẻ màn hình.
///
/// Trả về `true` nếu người dùng đồng ý tiếp tục sang hộp thoại cấp quyền hệ thống Android,
/// hoặc `false` nếu người dùng hủy.
Future<bool> showScreenSharePermissionDialog(
  BuildContext context, {
  required bool appOnly,
  required bool shareAudio,
  String? activePresenterName,
}) async {
  final approved = await showFrostedActionCard<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _ScreenSharePermissionCard(
      appOnly: appOnly,
      shareAudio: shareAudio,
      activePresenterName: activePresenterName,
    ),
  );
  return approved == true;
}

class _ScreenSharePermissionCard extends StatelessWidget {
  const _ScreenSharePermissionCard({
    required this.appOnly,
    required this.shareAudio,
    this.activePresenterName,
  });

  final bool appOnly;
  final bool shareAudio;
  final String? activePresenterName;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtleSurface = isDark
        ? tokens.surfaceMuted.withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.8);

    return FrostedActionCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tokens.mintSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.screen_share_outlined,
                  color: tokens.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: AppDimensions.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'QUYỀN CHIA SẺ MÀN HÌNH',
                      style: AppTextStyles.overline.copyWith(
                        color: tokens.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Xác nhận trước khi chia sẻ',
                      style: AppTextStyles.featuredTitle.copyWith(
                        fontSize: 20,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Đóng',
                onPressed: () => Navigator.of(context).pop(false),
                style: IconButton.styleFrom(
                  backgroundColor: subtleSurface,
                  foregroundColor: tokens.textPrimary,
                  side: BorderSide(color: tokens.border),
                ),
                icon: const Icon(Icons.close_rounded, size: 19),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.space14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppDimensions.space12),
            decoration: BoxDecoration(
              color: subtleSurface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PermissionInfoRow(
                  icon: appOnly ? Icons.apps_rounded : Icons.smartphone_rounded,
                  label: 'Phạm vi',
                  value: appOnly ? 'Chỉ một ứng dụng' : 'Toàn bộ màn hình',
                ),
                const SizedBox(height: AppDimensions.space10),
                _PermissionInfoRow(
                  icon: shareAudio
                      ? Icons.volume_up_outlined
                      : Icons.volume_off_outlined,
                  label: 'Âm thanh',
                  value: shareAudio
                      ? 'Có chia sẻ âm thanh hệ thống'
                      : 'Không chia sẻ âm thanh',
                ),
              ],
            ),
          ),
          if (activePresenterName != null &&
              activePresenterName!.trim().isNotEmpty) ...[
            const SizedBox(height: AppDimensions.space12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppDimensions.space12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF423015)
                    : const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: isDark
                        ? const Color(0xFFFCD34D)
                        : const Color(0xFFB45309),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$activePresenterName đang chia sẻ màn hình. Nếu tiếp tục, máy chủ có thể từ chối hoặc thay thế phiên trình chiếu hiện tại.',
                      style: AppTextStyles.caption.copyWith(
                        color: isDark
                            ? const Color(0xFFFDE68A)
                            : const Color(0xFF92400E),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppDimensions.space12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppDimensions.space12),
            decoration: BoxDecoration(
              color: tokens.mintSoft,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
              border: Border.all(color: tokens.mintBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.privacy_tip_outlined,
                  size: 18,
                  color: tokens.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Thông báo, mật khẩu hoặc tin nhắn có thể xuất hiện trước cả phòng. '
                    '${shareAudio ? "Âm thanh có thể bao gồm cả ứng dụng khác đang phát, kể cả khi chỉ chia sẻ hình ảnh một ứng dụng. Một số ứng dụng chặn thu âm. " : ""}'
                    'Quyền này chỉ áp dụng cho một lần chia sẻ.',
                    style: AppTextStyles.caption.copyWith(
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tokens.textPrimary,
                    backgroundColor: subtleSurface,
                    side: BorderSide(color: tokens.border),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('Hủy'),
                ),
              ),
              const SizedBox(width: AppDimensions.space10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Cho phép & tiếp tục',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PermissionInfoRow extends StatelessWidget {
  const _PermissionInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: tokens.primary),
        const SizedBox(width: 8),
        Text(
          label,
          style: AppTextStyles.cardSubtitle.copyWith(
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.cardTitle.copyWith(
              fontSize: 13.5,
              color: tokens.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
