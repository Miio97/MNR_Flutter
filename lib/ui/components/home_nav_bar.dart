import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

class HomeNavBar extends StatelessWidget {
  const HomeNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  static const _tabs = [
    (label: 'Trang chủ', icon: Icon(Icons.home_outlined)),
    (label: 'Bản ghi', icon: Icon(Icons.smart_display_outlined)),
    (label: 'Khám phá', icon: _SparkleIcon()),
    (label: 'Lịch họp', icon: Icon(Icons.calendar_today_outlined)),
    (label: 'Cài đặt', icon: Icon(Icons.tune_rounded)),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final margin = MediaQuery.sizeOf(context).width < 360
        ? AppDimensions.space8
        : AppDimensions.navBarHorizontalMargin;
    return SafeArea(
      top: false,
      child: Container(
        height: AppDimensions.navBarHeight,
        margin: EdgeInsets.fromLTRB(
          margin,
          0,
          margin,
          AppDimensions.navBarBottomMargin,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        decoration: BoxDecoration(
          color: colors.navBackground,
          borderRadius: BorderRadius.circular(AppDimensions.radiusNavPill),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2E0B2A1E),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Chừa vùng chạm 48 dp cho mỗi biểu tượng khi màn hình hẹp.
            final width = constraints.maxWidth;
            final extra = (width - minTouchTarget * _tabs.length).clamp(
              0.0,
              56.0,
            );
            final base = (width - extra) / _tabs.length;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: i == currentIndex ? 1.0 : 0.0),
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, _) => Expanded(
                      flex: (base + extra * progress).ceil(),
                      child: _NavButton(
                        label: _tabs[i].label,
                        icon: _tabs[i].icon,
                        selected: i == currentIndex,
                        progress: progress,
                        onTap: () => onTap(i),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.progress,
    required this.onTap,
  });

  final String label;
  final Widget icon;
  final bool selected;
  final double progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    final foreground = Color.lerp(
      AppColors.navInactiveForeground,
      AppColors.navActiveForeground,
      progress,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: AppColors.navIndicator.withValues(alpha: progress),
        animationDuration: Duration.zero,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTheme(
                data: IconThemeData(size: 21, color: foreground),
                child: icon,
              ),
              if (progress > 0) Flexible(child: _buildLabel()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLabel() {
    return ClipRect(
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: progress,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              label,
              maxLines: 1,
              style: AppTextStyles.navLabel.copyWith(
                color: AppColors.navActiveForeground.withValues(
                  alpha: progress,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SparkleIcon extends StatelessWidget {
  const _SparkleIcon();

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return CustomPaint(
      size: Size.square(theme.size!),
      painter: _SparklePainter(theme.color!),
    );
  }
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final path = Path()
      ..moveTo(12, 1.5)
      ..lineTo(14.8, 9.2)
      ..lineTo(22.5, 12)
      ..lineTo(14.8, 14.8)
      ..lineTo(12, 22.5)
      ..lineTo(9.2, 14.8)
      ..lineTo(1.5, 12)
      ..lineTo(9.2, 9.2)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparklePainter oldDelegate) => oldDelegate.color != color;
}
