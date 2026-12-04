import 'package:flutter/material.dart';

import '../../../app/router/app_destination.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/widgets/app_navigation_drawer.dart';
import '../../../core/constants/app_constants.dart';
import '../data/settings_repository.dart';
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
    Navigator.of(context).pop();
    if (destination == AppDestination.groceryLists) {
      Navigator.of(context).pushNamed(AppRoutes.groceryLists);
      return;
    }
    if (destination == AppDestination.settings) return;
    Navigator.of(context).pushNamed(destination.route);
  }

  Future<void> _selectTheme(AppThemePreference preference) async {
    await _controller.setThemePreference(preference);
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

        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          drawer: AppNavigationDrawer(
            selectedDestination: AppDestination.settings,
            onDestinationSelected: _handleDestinationSelected,
          ),
          body: ListView(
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
                        selected: selected == AppThemePreference.values[index],
                        onTap: () =>
                            _selectTheme(AppThemePreference.values[index]),
                      ),
                    ],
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
        );
      },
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
    final ColorScheme colors = Theme.of(context).colorScheme;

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
          style: TextStyle(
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
