import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'meeting_icons.dart';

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
        disabledForegroundColor: loading ? foreground : tokens.textSecondary,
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
            Icon(
              icon,
              color: onPressed == null ? tokens.textSecondary : foreground,
              size: 19,
            ),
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

Widget glyph(String key, [double size = 18, Color color = ink]) =>
    SizedBox.square(
      dimension: size,
      child: MeetingIcon(key, color: color),
    );

Widget action(
  String text,
  VoidCallback? tap, {
  String? icon,
  Color fill = surface,
  Color color = ink,
  double size = 14,
}) {
  return TextButton(
    onPressed: tap,
    style: TextButton.styleFrom(
      backgroundColor: fill,
      disabledBackgroundColor: line,
      foregroundColor: color,
      disabledForegroundColor: muted,
      minimumSize: const Size.square(minTouchTarget),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(controlRadius),
        side: BorderSide(color: fill == surface ? line : Colors.transparent),
      ),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (icon != null) glyph(icon, 16, tap == null ? muted : color),
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}
