import 'package:flutter/material.dart';

import '../../../app/router/app_destination.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/widgets/app_navigation_drawer.dart';
import '../../../core/constants/app_constants.dart';
import '../data/settings_repository.dart';
import '../domain/app_color_theme.dart';
import '../domain/app_theme_preference.dart';
import '../state/settings_controller.dart';

/// Offline-first Settings screen for local appearance preferences, currency
/// rules, and on-device storage details.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.controller, this.repository});

  final SettingsController? controller;
  final SettingsRepository? repository;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SettingsController _controller =
      widget.controller ?? SettingsController(repository: widget.repository);

  void _handleDestinationSelected(AppDestination destination) {
    AppRoutes.navigateFromDrawer(
      context,
      destination: destination,
      currentDestination: AppDestination.settings,
    );
  }

  Future<void> _selectTheme(AppThemePreference preference) async {
    await _controller.setThemePreference(preference);
  }

  Future<void> _selectColorTheme(AppColorTheme colorTheme) async {
    await _controller.updateColorTheme(colorTheme);
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? child) {
        final AppThemePreference selected = _controller.themePreference;
        final AppColorTheme selectedColorTheme = _controller.colorTheme;

        return Scaffold(
          appBar: AppBar(
            leadingWidth: 64,
            leading: Builder(
              builder: (BuildContext context) => Center(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.menu, size: 20),
                    tooltip: 'Open navigation menu',
                    onPressed: () => Scaffold.of(context).openDrawer(),
                  ),
                ),
              ),
            ),
            title: const Text('Settings'),
          ),
          drawer: AppNavigationDrawer(
            selectedDestination: AppDestination.settings,
            onDestinationSelected: _handleDestinationSelected,
          ),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: <Widget>[
                Text(
                  'Appearance',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Choose how GroceryMate looks on this device.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (
                        int index = 0;
                        index < AppThemePreference.values.length;
                        index++
                      ) ...<Widget>[
                        if (index > 0)
                          const Divider(height: 1, indent: 16, endIndent: 16),
                        _ThemeOptionTile(
                          preference: AppThemePreference.values[index],
                          selected:
                              selected == AppThemePreference.values[index],
                          onTap: () =>
                              _selectTheme(AppThemePreference.values[index]),
                        ),
                      ],
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Color Theme',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Low-glare palettes designed for comfortable '
                              'reading.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _ColorThemeSwatchCard(
                              colorTheme: AppColorTheme.monochrome,
                              selected:
                                  selectedColorTheme ==
                                  AppColorTheme.monochrome,
                              onTap: () =>
                                  _selectColorTheme(AppColorTheme.monochrome),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: _ColorThemeSwatchCard(
                                    colorTheme: AppColorTheme.sageGreen,
                                    selected:
                                        selectedColorTheme ==
                                        AppColorTheme.sageGreen,
                                    onTap: () => _selectColorTheme(
                                      AppColorTheme.sageGreen,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _ColorThemeSwatchCard(
                                    colorTheme: AppColorTheme.slateBlue,
                                    selected:
                                        selectedColorTheme ==
                                        AppColorTheme.slateBlue,
                                    onTap: () => _selectColorTheme(
                                      AppColorTheme.slateBlue,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: _ColorThemeSwatchCard(
                                    colorTheme: AppColorTheme.eucalyptusTeal,
                                    selected:
                                        selectedColorTheme ==
                                        AppColorTheme.eucalyptusTeal,
                                    onTap: () => _selectColorTheme(
                                      AppColorTheme.eucalyptusTeal,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _ColorThemeSwatchCard(
                                    colorTheme: AppColorTheme.warmSand,
                                    selected:
                                        selectedColorTheme ==
                                        AppColorTheme.warmSand,
                                    onTap: () => _selectColorTheme(
                                      AppColorTheme.warmSand,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Currency & Calculation Rules',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                const Card(
                  child: Column(
                    children: <Widget>[
                      ListTile(
                        leading: Icon(Icons.payments_outlined),
                        title: Text('Currency'),
                        subtitle: Text('Philippine Peso (PHP / ₱)'),
                      ),
                      Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: Icon(Icons.calculate_outlined),
                        title: Text('Precision & Tracking'),
                        subtitle: Text(
                          'Offline integer-centavo calculations for Estimated '
                          'Spending and list budgets.',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'About & Local Storage',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                const Card(
                  child: Column(
                    children: <Widget>[
                      ListTile(
                        leading: Icon(Icons.shopping_cart_outlined),
                        title: Text(AppConstants.appName),
                        subtitle: Text(AppConstants.appTagline),
                      ),
                      Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: Icon(Icons.storage_outlined),
                        title: Text('Local SQLite Storage'),
                        subtitle: Text(
                          'Offline-first: all grocery lists, product catalog '
                          'entries, snapshots, and preferences stay on this '
                          'device with no cloud account required.',
                        ),
                      ),
                      Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: Icon(Icons.verified_user_outlined),
                        title: Text('Data Safety'),
                        subtitle: Text(
                          'Completed and archived lists remain read-only, and '
                          'catalog edits never overwrite historical item '
                          'snapshots.',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ColorThemeSwatchCard extends StatelessWidget {
  const _ColorThemeSwatchCard({
    required this.colorTheme,
    required this.selected,
    required this.onTap,
  });

  final AppColorTheme colorTheme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final Brightness brightness = theme.brightness;
    final Color swatchPrimary = colorTheme.primaryFor(brightness);
    final Color swatchSurface = colorTheme.surfaceFor(brightness);
    final Color checkColor =
        ThemeData.estimateBrightnessForColor(swatchPrimary) == Brightness.dark
        ? Colors.white
        : const Color(0xFF1A1E1C);

    return Semantics(
      selected: selected,
      button: true,
      label: '${colorTheme.label} color theme',
      child: Material(
        color: selected
            ? colors.primaryContainer.withValues(alpha: 0.45)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: Key('settings-color-theme-${colorTheme.storageValue}'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? swatchPrimary : colors.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: swatchSurface,
                    border: Border.all(color: swatchPrimary, width: 2),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: swatchPrimary,
                    ),
                    child: selected
                        ? Icon(
                            Icons.check,
                            key: Key(
                              'settings-color-theme-check-'
                              '${colorTheme.storageValue}',
                            ),
                            size: 16,
                            color: checkColor,
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    colorTheme.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.preference,
    required this.selected,
    required this.onTap,
  });

  final AppThemePreference preference;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Semantics(
      selected: selected,
      button: true,
      child: ListTile(
        key: Key('settings-theme-${preference.storageValue}'),
        leading: Icon(
          preference.icon,
          color: selected ? colors.primary : colors.onSurfaceVariant,
        ),
        title: Text(
          preference.label,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        subtitle: Text(preference.description),
        trailing: Icon(
          selected ? Icons.check_circle : Icons.radio_button_unchecked,
          key: Key('settings-theme-check-${preference.storageValue}'),
          color: selected ? colors.primary : colors.outline,
        ),
        onTap: onTap,
      ),
    );
  }
}
