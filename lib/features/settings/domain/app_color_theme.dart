import 'package:flutter/material.dart';

/// Selectable Material 3 color palettes persisted locally in SQLite.
///
/// Defaults to the crisp high-contrast Monochrome palette while preserving
/// selectable eye-friendly tinted palettes for users who prefer softer hues.
enum AppColorTheme {
  monochrome,
  sageGreen,
  slateBlue,
  eucalyptusTeal,
  warmSand,
}

extension AppColorThemeX on AppColorTheme {
  String get storageValue => switch (this) {
    AppColorTheme.monochrome => 'monochrome',
    AppColorTheme.sageGreen => 'sage_green',
    AppColorTheme.slateBlue => 'slate_blue',
    AppColorTheme.eucalyptusTeal => 'eucalyptus_teal',
    AppColorTheme.warmSand => 'warm_sand',
  };

  String get label => switch (this) {
    AppColorTheme.monochrome => 'Monochrome',
    AppColorTheme.sageGreen => 'Sage Green',
    AppColorTheme.slateBlue => 'Slate Blue',
    AppColorTheme.eucalyptusTeal => 'Eucalyptus Teal',
    AppColorTheme.warmSand => 'Warm Sand',
  };

  Color get lightSeed => switch (this) {
    AppColorTheme.monochrome => const Color(0xFF111315),
    AppColorTheme.sageGreen => const Color(0xFF52796F),
    AppColorTheme.slateBlue => const Color(0xFF4A6FA5),
    AppColorTheme.eucalyptusTeal => const Color(0xFF3D7A74),
    AppColorTheme.warmSand => const Color(0xFF7A6C5D),
  };

  Color get lightSurface => switch (this) {
    AppColorTheme.monochrome => const Color(0xFFFFFFFF),
    AppColorTheme.sageGreen => const Color(0xFFF2F6F4),
    AppColorTheme.slateBlue => const Color(0xFFF1F4F8),
    AppColorTheme.eucalyptusTeal => const Color(0xFFEFF5F4),
    AppColorTheme.warmSand => const Color(0xFFF8F6F2),
  };

  Color get darkPrimary => switch (this) {
    AppColorTheme.monochrome => const Color(0xFFF3F4F6),
    AppColorTheme.sageGreen => const Color(0xFF84A98C),
    AppColorTheme.slateBlue => const Color(0xFF8FAFD9),
    AppColorTheme.eucalyptusTeal => const Color(0xFF7FB8B2),
    AppColorTheme.warmSand => const Color(0xFFB8A99A),
  };

  Color get darkSurface => switch (this) {
    AppColorTheme.monochrome => const Color(0xFF0F1114),
    AppColorTheme.sageGreen => const Color(0xFF1A1E1C),
    AppColorTheme.slateBlue => const Color(0xFF191C20),
    AppColorTheme.eucalyptusTeal => const Color(0xFF191E1D),
    AppColorTheme.warmSand => const Color(0xFF1F1D1A),
  };

  Color primaryFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkPrimary : lightSeed;

  Color surfaceFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkSurface : lightSurface;

  static AppColorTheme fromStorageValue(String? value) {
    return switch (value?.trim().toLowerCase()) {
      'sage_green' => AppColorTheme.sageGreen,
      'slate_blue' => AppColorTheme.slateBlue,
      'eucalyptus_teal' => AppColorTheme.eucalyptusTeal,
      'warm_sand' => AppColorTheme.warmSand,
      'monochrome' => AppColorTheme.monochrome,
      _ => AppColorTheme.monochrome,
    };
  }
}
