import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Nút chính toàn chiều rộng (Áp dụng, Đặt lịch họp) theo tông xanh chuẩn.
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return SizedBox(
      width: double.infinity,
      height: AppDimensions.primaryButtonHeight,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: tokens.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          ),
          textStyle: AppTextStyles.button,
        ),
        child: icon == null
            ? Text(label)
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18),
                  const SizedBox(width: AppDimensions.space8),
                  Text(label),
                ],
              ),
      ),
    );
  }
}

/// Nút dạng viên thuốc đặt trên thẻ nổi bật nền tối (ví dụ: Vào phòng).
class AppLightPillButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const AppLightPillButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.pillButtonOnDark,
        foregroundColor: AppColors.pillButtonTextOnDark,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        ),
        textStyle: AppTextStyles.button.copyWith(fontSize: 14),
      ),
      child: Text(label),
    );
  }
}
