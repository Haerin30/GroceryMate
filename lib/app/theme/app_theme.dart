import 'package:flutter/material.dart';

import '../../features/settings/domain/app_color_theme.dart';

/// Single source of truth for light and dark Material 3 styling across all
/// selectable eye-friendly color palettes.
class AppTheme {
  const AppTheme._();

  static ThemeData get light => lightFor(AppColorTheme.sageGreen);
  static ThemeData get dark => darkFor(AppColorTheme.sageGreen);

  static ThemeData lightFor(AppColorTheme colorTheme) =>
      _build(colorTheme, Brightness.light);

  static ThemeData darkFor(AppColorTheme colorTheme) =>
      _build(colorTheme, Brightness.dark);

  static ThemeData _build(AppColorTheme colorTheme, Brightness brightness) {
    final bool isLight = brightness == Brightness.light;
    final Color surface = colorTheme.surfaceFor(brightness);
    final Color primary = colorTheme.primaryFor(brightness);
    final ColorScheme colors = ColorScheme.fromSeed(
      seedColor: colorTheme.lightSeed,
      brightness: brightness,
      primary: primary,
      surface: surface,
    );

    final Color cardSurface = isLight
        ? Color.alphaBlend(
            colors.primary.withValues(alpha: 0.03),
            const Color(0xFFFCFCFA),
          )
        : colors.surfaceContainerLow;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: surface,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: surface,
        foregroundColor: colors.onSurface,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: colors.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardSurface,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      chipTheme: ChipThemeData(
        labelStyle: TextStyle(color: colors.onSurfaceVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: colors.outlineVariant),
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: surface,
        indicatorColor: colors.primaryContainer,
      ),
      visualDensity: VisualDensity.adaptivePlatformDensity,
    );
  }
}
