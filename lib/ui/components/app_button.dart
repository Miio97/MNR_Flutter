import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Nút chính / nút phụ toàn chiều rộng dùng chung cho cả Auth và các màn hình chính.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.secondary = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool secondary;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final compact = MediaQuery.sizeOf(context).width < 360;
    final foreground = secondary ? tokens.primary : Colors.white;
    final background = secondary ? tokens.surface : tokens.primary;

    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: Size(double.infinity, compact ? 46 : 52),
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: compact ? 10 : 14,
        ),
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: loading ? background : null,
        disabledForegroundColor: loading ? foreground : null,
        elevation: 0,
        textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(
          fontSize: compact ? 13.5 : 14.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        ),
        side: secondary ? BorderSide(color: tokens.border) : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading)
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: foreground,
              ),
            )
          else if (icon != null)
            Icon(icon, color: foreground, size: 19),
          if (loading || icon != null) const SizedBox(width: 8),
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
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
