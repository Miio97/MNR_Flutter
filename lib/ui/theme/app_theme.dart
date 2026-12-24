import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_dimensions.dart';
import 'app_text_styles.dart';
export 'app_colors.dart';
export 'app_dimensions.dart';
export 'app_text_styles.dart';

/// Chủ đề Sáng và Tối thống nhất theo thiết kế Mini Meeting Room (font Plus Jakarta Sans).
abstract final class AppTheme {
  static const String fontFamily = 'Plus Jakarta Sans';

  static ThemeData get light =>
      _build(brightness: Brightness.light, tokens: AppColorTokens.light);

  static ThemeData get dark =>
      _build(brightness: Brightness.dark, tokens: AppColorTokens.dark);

  static ThemeData _build({
    required Brightness brightness,
    required AppColorTokens tokens,
  }) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: tokens.primary,
      brightness: brightness,
      primary: tokens.primary,
      surface: tokens.surface,
      error: AppColors.error,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.background,
      extensions: <ThemeExtension<dynamic>>[tokens],
      dividerColor: tokens.border,
      textTheme: TextTheme(
        headlineMedium: AppTextStyles.pageTitle.copyWith(
          color: tokens.textPrimary,
        ),
        titleLarge: AppTextStyles.sectionTitle.copyWith(
          color: tokens.textPrimary,
        ),
        titleMedium: AppTextStyles.cardTitle.copyWith(
          color: tokens.textPrimary,
        ),
        bodyMedium: AppTextStyles.body.copyWith(color: tokens.textSecondary),
        bodySmall: AppTextStyles.cardSubtitle.copyWith(
          color: tokens.textSecondary,
        ),
        labelLarge: AppTextStyles.button,
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
          side: BorderSide(color: tokens.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surface,
        hintStyle: AppTextStyles.body.copyWith(color: tokens.textSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.space16,
          vertical: AppDimensions.space14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          borderSide: BorderSide(color: tokens.primary, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? tokens.surfaceMuted : AppColors.primaryDark,
        contentTextStyle: AppTextStyles.body.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusSmall),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppDimensions.radiusLarge),
          ),
        ),
      ),
    );
  }
}

ThemeData meetingTheme() => ThemeData(
  brightness: Brightness.light,
  fontFamily: 'Be Vietnam Pro',
  scaffoldBackgroundColor: canvas,
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: primary,
        brightness: Brightness.light,
      ).copyWith(
        primary: primary,
        surface: surface,
        onSurface: ink,
        onSurfaceVariant: muted,
        onPrimary: surface,
        secondaryContainer: tint,
        onSecondaryContainer: mint,
      ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: surface,
    isDense: true,
    contentPadding: const EdgeInsets.all(14),
    hintStyle: type(14, muted),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(controlRadius),
      borderSide: const BorderSide(color: line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(controlRadius),
      borderSide: const BorderSide(color: mint),
    ),
  ),
);
