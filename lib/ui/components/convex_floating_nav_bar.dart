import 'dart:math' as math;

import 'package:convex_navigation_bar/convex_navigation_bar.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Mục điều hướng trên thanh đáy Convex.
@immutable
final class ConvexNavDestination {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const ConvexNavDestination({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

/// Thanh điều hướng đáy dạng viên thuốc nổi dùng `ConvexAppBar` (`convex_navigation_bar`).
class ConvexFloatingNavBar extends StatelessWidget {
  final TabController controller;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<ConvexNavDestination> destinations;

  const ConvexFloatingNavBar({
    super.key,
    required this.controller,
    required this.currentIndex,
    required this.onTap,
    required this.destinations,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final media = MediaQuery.of(context);
    final animation = controller.animation;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.navBarHorizontalMargin,
          0,
          AppDimensions.navBarHorizontalMargin,
          AppDimensions.navBarBottomMargin,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final pillWidth = constraints.maxWidth;
            final barMedia = media.copyWith(
              size: Size(pillWidth, media.size.height),
              padding: media.padding.copyWith(bottom: 0),
            );

            Widget buildBar(double animatedIndex) {
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Đổ bóng mềm cho thanh viên thuốc nổi.
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusNavPill,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x2E0B2A1E),
                            blurRadius: 20,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ClipPath(
                    clipper: _FloatingConvexPillClipper(
                      radius: AppDimensions.radiusNavPill,
                      activeIndex: animatedIndex,
                      itemCount: destinations.length,
                    ),
                    child: MediaQuery(
                      data: barMedia,
                      child: ConvexAppBar.builder(
                        controller: controller,
                        count: destinations.length,
                        initialActiveIndex: currentIndex,
                        disableDefaultTabController: true,
                        backgroundColor: tokens.navBackground,
                        height: AppDimensions.navBarHeight,
                        curveSize: 66,
                        top: -14,
                        elevation: 0,
                        curve: Curves.easeOutCubic,
                        onTap: onTap,
                        itemBuilder: _FloatingConvexTabBuilder(
                          destinations: destinations,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }

            if (animation == null) {
              return buildBar(currentIndex.toDouble());
            }
            return AnimatedBuilder(
              animation: animation,
              builder: (context, _) => buildBar(animation.value),
            );
          },
        ),
      ),
    );
  }
}

class _FloatingConvexTabBuilder extends DelegateBuilder {
  final List<ConvexNavDestination> destinations;

  _FloatingConvexTabBuilder({required this.destinations});

  @override
  Widget build(BuildContext context, int index, bool active) {
    final item = destinations[index];
    if (active) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 6),
          Icon(item.activeIcon, size: 22, color: AppColors.navActiveForeground),
          const SizedBox(height: 5),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.navLabel.copyWith(
              color: AppColors.navActiveForeground,
            ),
          ),
        ],
      );
    }

    return Center(
      child: Icon(item.icon, size: 22, color: AppColors.navInactiveForeground),
    );
  }

  @override
  bool fixed() => false;
}

/// Bo tròn 4 góc dạng viên thuốc đồng thời mở khung phía trên tab đang chọn
/// để phần nhô lồi của `ConvexAppBar` hiển thị mượt không bị cắt góc.
class _FloatingConvexPillClipper extends CustomClipper<Path> {
  final double radius;
  final double activeIndex;
  final int itemCount;

  const _FloatingConvexPillClipper({
    required this.radius,
    required this.activeIndex,
    required this.itemCount,
  });

  @override
  Path getClip(Size size) {
    final pillPath = Path()
      ..addRRect(
        RRect.fromLTRBR(0, 0, size.width, size.height, Radius.circular(radius)),
      );

    if (itemCount <= 0 || size.width <= 0) return pillPath;

    final tabWidth = size.width / itemCount;
    final centerX = (activeIndex + 0.5) * tabWidth;
    final bumpHalf = math.max(tabWidth * 0.65, 44.0);

    final bumpWindow = Path()
      ..addRect(
        Rect.fromLTRB(
          math.max(0, centerX - bumpHalf),
          -40,
          math.min(size.width, centerX + bumpHalf),
          size.height * 0.5,
        ),
      );

    final outerBounds = Path()
      ..addRRect(
        RRect.fromLTRBR(
          0,
          -40,
          size.width,
          size.height,
          Radius.circular(radius),
        ),
      );

    final clippedBump = Path.combine(
      PathOperation.intersect,
      bumpWindow,
      outerBounds,
    );

    return Path.combine(PathOperation.union, pillPath, clippedBump);
  }

  @override
  bool shouldReclip(covariant _FloatingConvexPillClipper oldClipper) {
    return oldClipper.activeIndex != activeIndex ||
        oldClipper.radius != radius ||
        oldClipper.itemCount != itemCount;
  }
}
