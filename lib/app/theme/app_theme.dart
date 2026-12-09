import 'package:flutter/material.dart';

import '../../features/settings/domain/app_color_theme.dart';
import 'app_colors.dart';

/// Single source of truth for light and dark Material 3 styling across all
/// selectable color palettes.
class AppTheme {
  const AppTheme._();

  static ThemeData get light => lightFor(AppColorTheme.monochrome);
  static ThemeData get dark => darkFor(AppColorTheme.monochrome);

  static ThemeData lightFor(AppColorTheme colorTheme) =>
      _build(colorTheme, Brightness.light);

  static ThemeData darkFor(AppColorTheme colorTheme) =>
      _build(colorTheme, Brightness.dark);

  /// High-contrast dark hero surface used on overview banners (Home, Budget,
  /// Statistics) to mirror a clean monochrome modern dashboard aesthetic while
  /// harmonizing with every selectable palette.
  static Color heroSurface(ThemeData theme) {
    final bool isLight = theme.brightness == Brightness.light;
    if (theme.colorScheme.primary == AppColors.ink ||
        theme.colorScheme.primary == AppColorTheme.monochrome.darkPrimary) {
      return isLight ? AppColors.ink : const Color(0xFF1B1F27);
    }
    return isLight
        ? Color.alphaBlend(
            theme.colorScheme.primary.withValues(alpha: 0.22),
            const Color(0xFF111315),
          )
        : Color.alphaBlend(
            theme.colorScheme.primary.withValues(alpha: 0.14),
            const Color(0xFF191D22),
          );
  }

  static ThemeData _build(AppColorTheme colorTheme, Brightness brightness) {
    final bool isLight = brightness == Brightness.light;
    final bool isMonochrome = colorTheme == AppColorTheme.monochrome;
    final Color surface = colorTheme.surfaceFor(brightness);
    final Color primary = colorTheme.primaryFor(brightness);

    final ColorScheme colors = isMonochrome
        ? _monochromeColorScheme(brightness)
        : ColorScheme.fromSeed(
            seedColor: colorTheme.lightSeed,
            brightness: brightness,
            primary: primary,
            surface: surface,
          );

    final Color cardSurface = isMonochrome
        ? (isLight ? AppColors.surfaceSoftLight : AppColors.surfaceSoftDark)
        : (isLight
              ? Color.alphaBlend(
                  colors.primary.withValues(alpha: 0.035),
                  const Color(0xFFFAFBF9),
                )
              : colors.surfaceContainerLow);

    final Color borderColor = colors.outlineVariant.withValues(
      alpha: isLight ? 0.85 : 0.65,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: surface,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colors.onSurface,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: colors.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardSurface,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: borderColor),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: const StadiumBorder(),
          side: BorderSide(color: colors.outlineVariant),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 2,
        highlightElevation: 4,
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        shape: const CircleBorder(),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isLight
            ? colors.surfaceContainerLowest
            : colors.surfaceContainerLow,
        selectedColor: colors.primary,
        secondarySelectedColor: colors.primary,
        checkmarkColor: colors.onPrimary,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        labelStyle: TextStyle(
          color: colors.onSurface,
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
        secondaryLabelStyle: TextStyle(
          color: colors.onPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        shape: const StadiumBorder(),
        side: BorderSide(color: borderColor),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          ),
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: borderColor),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isLight
            ? colors.surfaceContainerLowest
            : colors.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant.withValues(alpha: 0.7),
        thickness: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: isMonochrome ? colors.primary : colors.primaryContainer,
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>((
          Set<WidgetState> states,
        ) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(
              color: isMonochrome
                  ? colors.onPrimary
                  : colors.onPrimaryContainer,
            );
          }
          return IconThemeData(color: colors.onSurfaceVariant);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((
          Set<WidgetState> states,
        ) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: isMonochrome
                  ? colors.onPrimary
                  : colors.onPrimaryContainer,
              fontWeight: FontWeight.w600,
            );
          }
          return TextStyle(
            color: colors.onSurface,
            fontWeight: FontWeight.w500,
          );
        }),
      ),
      visualDensity: VisualDensity.adaptivePlatformDensity,
    );
  }

  static ColorScheme _monochromeColorScheme(Brightness brightness) {
    if (brightness == Brightness.light) {
      return const ColorScheme(
        brightness: Brightness.light,
        primary: AppColors.ink,
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFE8EAEE),
        onPrimaryContainer: AppColors.ink,
        secondary: Color(0xFF374151),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFECEEF2),
        onSecondaryContainer: AppColors.ink,
        tertiary: Color(0xFF1D4ED8),
        onTertiary: Color(0xFFFFFFFF),
        tertiaryContainer: Color(0xFFE0ECFF),
        onTertiaryContainer: Color(0xFF1E3A8A),
        error: Color(0xFFDC2626),
        onError: Color(0xFFFFFFFF),
        errorContainer: Color(0xFFFEE2E2),
        onErrorContainer: Color(0xFF991B1B),
        surface: AppColors.canvasLight,
        onSurface: AppColors.ink,
        onSurfaceVariant: AppColors.mutedTextLight,
        outline: Color(0xFFD1D5DB),
        outlineVariant: AppColors.borderLight,
        shadow: Color(0xFF000000),
        scrim: Color(0xFF000000),
        inverseSurface: AppColors.ink,
        onInverseSurface: Color(0xFFFFFFFF),
        inversePrimary: Color(0xFFE5E7EB),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: AppColors.surfaceSoftLight,
        surfaceContainer: AppColors.surfaceMutedLight,
        surfaceContainerHigh: Color(0xFFE5E7EB),
        surfaceContainerHighest: Color(0xFFDDE0E6),
      );
    }

    return const ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFF3F4F6),
      onPrimary: AppColors.ink,
      primaryContainer: Color(0xFF2A2F38),
      onPrimaryContainer: Color(0xFFF3F4F6),
      secondary: Color(0xFFD1D5DB),
      onSecondary: AppColors.ink,
      secondaryContainer: Color(0xFF252A33),
      onSecondaryContainer: Color(0xFFE5E7EB),
      tertiary: Color(0xFF93C5FD),
      onTertiary: Color(0xFF0F172A),
      tertiaryContainer: Color(0xFF1E3A5F),
      onTertiaryContainer: Color(0xFFDBEAFE),
      error: Color(0xFFF87171),
      onError: Color(0xFF450A0A),
      errorContainer: Color(0xFF5C1D24),
      onErrorContainer: Color(0xFFFECACA),
      surface: AppColors.canvasDark,
      onSurface: Color(0xFFF3F4F6),
      onSurfaceVariant: AppColors.mutedTextDark,
      outline: Color(0xFF4B5563),
      outlineVariant: AppColors.borderDark,
      shadow: Color(0xFF000000),
      scrim: Color(0xFF000000),
      inverseSurface: Color(0xFFF3F4F6),
      onInverseSurface: AppColors.ink,
      inversePrimary: AppColors.ink,
      surfaceContainerLowest: Color(0xFF14171C),
      surfaceContainerLow: AppColors.surfaceSoftDark,
      surfaceContainer: AppColors.surfaceMutedDark,
      surfaceContainerHigh: Color(0xFF2C313B),
      surfaceContainerHighest: Color(0xFF353B47),
    );
  }
}
