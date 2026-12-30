import 'package:material_ui/material_ui.dart';

import '../theme/app_dimensions.dart';

class HomeHeroIllustration extends StatelessWidget {
  const HomeHeroIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          // Giữ cả ảnh trên điện thoại, cắt bớt nền trên màn hình rộng.
          final ratio = (width / 190).clamp(2986 / 1280, 3.2);
          final pixels = (width * MediaQuery.devicePixelRatioOf(context))
              .ceil();
          return Image.asset(
            'assets/images/home_banner.png',
            width: width,
            height: width / ratio,
            cacheWidth: pixels.clamp(1, 2986),
            fit: BoxFit.cover,
            alignment: const Alignment(0, 0.12),
            color: dark ? const Color(0x44091F1A) : null,
            colorBlendMode: BlendMode.srcATop,
            excludeFromSemantics: true,
          );
        },
      ),
    );
  }
}
