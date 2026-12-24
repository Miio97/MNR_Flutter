import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';

/// Hiển thị một Action Card nổi giữa màn hình theo phong cách kính mờ (Frosted Glass).
Future<T?> showFrostedActionCard<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0x52091E16),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (dialogContext, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: 10 * curved.value,
          sigmaY: 10 * curved.value,
        ),
        child: FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

/// Khung thẻ kính mờ (Frosted Glass) tự cuộn và tránh bàn phím.
class FrostedActionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const FrostedActionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppDimensions.space20),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = AppColors.of(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    final glassFill = isDark
        ? tokens.surface.withValues(alpha: 0.86)
        : Colors.white.withValues(alpha: 0.84);
    final glassBorder = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.78);

    return AnimatedPadding(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      padding: EdgeInsets.fromLTRB(
        AppDimensions.space20,
        AppDimensions.space24,
        AppDimensions.space20,
        AppDimensions.space24 + viewInsets.bottom,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 440, maxHeight: maxHeight),
          child: Material(
            type: MaterialType.transparency,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: glassFill,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: glassBorder, width: 1.25),
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? const Color(0x66000000)
                            : const Color(0x260E3B2C),
                        blurRadius: 32,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(padding: padding, child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
