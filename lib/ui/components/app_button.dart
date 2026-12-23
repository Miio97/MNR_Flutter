import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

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
    final compact = MediaQuery.sizeOf(context).width < 360;
    final foreground = secondary ? AppColors.primary : Colors.white;
    final background = secondary ? Colors.white : AppColors.primary;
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
        textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(
          fontSize: compact ? 13.5 : 14.5,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: secondary ? const BorderSide(color: AppColors.border) : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading)
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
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
