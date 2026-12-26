import 'package:material_ui/material_ui.dart';

/// Bảng màu thống nhất của Mini Meeting Room (hợp nhất nhánh Auth và Trang chủ Sáng/Tối).
abstract final class AppColors {
  // Hằng số màu gốc dùng chung (Auth & Light palette)
  static const Color primary = Color(0xFF087557);
  static const Color ink = Color(0xFF101827);
  static const Color muted = Color(0xFF596575);
  static const Color mint = Color(0xFFD4FAE8);
  static const Color border = Color(0xFFE0E7E8);
  static const Color background = Color(0xFFF5F9F8);
  static const Color error = Color(0xFFB4232D);

  // Light palette mở rộng cho Trang chủ & 5 tab
  static const Color primaryDark = Color(0xFF194B3A);
  static const Color primaryDeep = Color(0xFF0E3B2C);
  static const Color primaryMid = Color(0xFF1B5D46);

  static const Color lightBackground = background;
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceMuted = Color(0xFFEDF5F1);
  static const Color lightBorder = border;
  static const Color lightMintSoft = mint;
  static const Color lightMintBorder = Color(0xFFB5E7CE);
  static const Color lightBlueSoft = Color(0xFFDCEEFF);
  static const Color lightBlueIcon = Color(0xFF2B6CA3);
  static const Color lightLavenderSoft = Color(0xFFECE6F8);
  static const Color lightTextPrimary = ink;
  static const Color lightTextSecondary = muted;

  // Dark palette
  static const Color darkPrimary = Color(0xFF28B981);
  static const Color darkPrimaryDark = Color(0xFF15382B);
  static const Color darkPrimaryDeep = Color(0xFF0B291F);
  static const Color darkPrimaryMid = Color(0xFF184A38);

  static const Color darkBackground = Color(0xFF0D1714);
  static const Color darkSurface = Color(0xFF15241F);
  static const Color darkSurfaceMuted = Color(0xFF1D312A);
  static const Color darkBorder = Color(0xFF264037);
  static const Color darkMintSoft = Color(0xFF1A3A2E);
  static const Color darkMintBorder = Color(0xFF285947);
  static const Color darkBlueSoft = Color(0xFF1A3247);
  static const Color darkBlueIcon = Color(0xFF7CC0F7);
  static const Color darkLavenderSoft = Color(0xFF29243D);
  static const Color darkTextPrimary = Color(0xFFECF6F1);
  static const Color darkTextSecondary = Color(0xFF9AB3A8);

  // Semantic accents
  static const Color notificationDot = Color(0xFFEF4444);
  static const Color pillButtonOnDark = Color(0xFFD2E2DA);
  static const Color pillButtonTextOnDark = Color(0xFF102A20);
  static const Color navActiveForeground = Color(0xFFFFFFFF);
  static const Color navIndicator = Color(0xFF467A67);
  static const Color navInactiveForeground = Color(0xFFC5DBD0);
  static const Color badgeGlass = Color(0x33FFFFFF);
  static const Color warningAmber = Color(0xFFF59E0B);

  static AppColorTokens of(BuildContext context) {
    return Theme.of(context).extension<AppColorTokens>() ??
        AppColorTokens.light;
  }
}

/// Bộ token màu tự động đổi theo giao diện Sáng / Tối.
@immutable
final class AppColorTokens extends ThemeExtension<AppColorTokens> {
  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color primary;
  final Color primaryDark;
  final Color featuredGradientStart;
  final Color featuredGradientEnd;
  final Color mintSoft;
  final Color mintBorder;
  final Color blueSoft;
  final Color blueIcon;
  final Color lavenderSoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color navBackground;

  const AppColorTokens({
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.primary,
    required this.primaryDark,
    required this.featuredGradientStart,
    required this.featuredGradientEnd,
    required this.mintSoft,
    required this.mintBorder,
    required this.blueSoft,
    required this.blueIcon,
    required this.lavenderSoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.navBackground,
  });

  static const AppColorTokens light = AppColorTokens(
    background: AppColors.lightBackground,
    surface: AppColors.lightSurface,
    surfaceMuted: AppColors.lightSurfaceMuted,
    border: AppColors.lightBorder,
    primary: AppColors.primary,
    primaryDark: AppColors.primaryDark,
    featuredGradientStart: AppColors.primaryDeep,
    featuredGradientEnd: AppColors.primaryMid,
    mintSoft: AppColors.lightMintSoft,
    mintBorder: AppColors.lightMintBorder,
    blueSoft: AppColors.lightBlueSoft,
    blueIcon: AppColors.lightBlueIcon,
    lavenderSoft: AppColors.lightLavenderSoft,
    textPrimary: AppColors.lightTextPrimary,
    textSecondary: AppColors.lightTextSecondary,
    navBackground: Color(0xFF205846),
  );

  static const AppColorTokens dark = AppColorTokens(
    background: AppColors.darkBackground,
    surface: AppColors.darkSurface,
    surfaceMuted: AppColors.darkSurfaceMuted,
    border: AppColors.darkBorder,
    primary: AppColors.darkPrimary,
    primaryDark: AppColors.darkPrimaryDark,
    featuredGradientStart: AppColors.darkPrimaryDeep,
    featuredGradientEnd: AppColors.darkPrimaryMid,
    mintSoft: AppColors.darkMintSoft,
    mintBorder: AppColors.darkMintBorder,
    blueSoft: AppColors.darkBlueSoft,
    blueIcon: AppColors.darkBlueIcon,
    lavenderSoft: AppColors.darkLavenderSoft,
    textPrimary: AppColors.darkTextPrimary,
    textSecondary: AppColors.darkTextSecondary,
    navBackground: AppColors.darkPrimaryDark,
  );

  @override
  AppColorTokens copyWith({
    Color? background,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? primary,
    Color? primaryDark,
    Color? featuredGradientStart,
    Color? featuredGradientEnd,
    Color? mintSoft,
    Color? mintBorder,
    Color? blueSoft,
    Color? blueIcon,
    Color? lavenderSoft,
    Color? textPrimary,
    Color? textSecondary,
    Color? navBackground,
  }) {
    return AppColorTokens(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      featuredGradientStart:
          featuredGradientStart ?? this.featuredGradientStart,
      featuredGradientEnd: featuredGradientEnd ?? this.featuredGradientEnd,
      mintSoft: mintSoft ?? this.mintSoft,
      mintBorder: mintBorder ?? this.mintBorder,
      blueSoft: blueSoft ?? this.blueSoft,
      blueIcon: blueIcon ?? this.blueIcon,
      lavenderSoft: lavenderSoft ?? this.lavenderSoft,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      navBackground: navBackground ?? this.navBackground,
    );
  }

  @override
  AppColorTokens lerp(
    covariant ThemeExtension<AppColorTokens>? other,
    double t,
  ) {
    if (other is! AppColorTokens) return this;
    return AppColorTokens(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t)!,
      featuredGradientStart: Color.lerp(
        featuredGradientStart,
        other.featuredGradientStart,
        t,
      )!,
      featuredGradientEnd: Color.lerp(
        featuredGradientEnd,
        other.featuredGradientEnd,
        t,
      )!,
      mintSoft: Color.lerp(mintSoft, other.mintSoft, t)!,
      mintBorder: Color.lerp(mintBorder, other.mintBorder, t)!,
      blueSoft: Color.lerp(blueSoft, other.blueSoft, t)!,
      blueIcon: Color.lerp(blueIcon, other.blueIcon, t)!,
      lavenderSoft: Color.lerp(lavenderSoft, other.lavenderSoft, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      navBackground: Color.lerp(navBackground, other.navBackground, t)!,
    );
  }
}

const canvas = Color(0xfff2f7f6),
    surface = Colors.white,
    line = Color(0xffd7e4e1),
    ink = Color(0xff142c31),
    muted = Color(0xff52676c),
    mint = Color(0xff006a50),
    primary = Color(0xff007858),
    tint = Color(0xffdaf6ea),
    pink = Color(0xffb3233b),
    gold = Color(0xff805008),
    warningTint = Color(0xfffff2d9),
    dangerTint = Color(0xffffe8eb),
    videoMint = Color(0xff52e8b3);
