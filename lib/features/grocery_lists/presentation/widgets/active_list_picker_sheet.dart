import 'package:flutter/material.dart';

import '../../../../core/utils/php_currency_formatter.dart';
import '../../domain/grocery_list.dart';

/// Outcome returned by [ActiveListPickerSheet].
sealed class ActiveListPickResult {
  const ActiveListPickResult();
}

final class ActiveListSelected extends ActiveListPickResult {
  const ActiveListSelected(this.list);

  final GroceryList list;
}

final class CreateNewActiveListRequested extends ActiveListPickResult {
  const CreateNewActiveListRequested();
}

final class KeepInCatalogOnly extends ActiveListPickResult {
  const KeepInCatalogOnly();
}

/// Reusable Material 3 bottom sheet for picking an **Active** grocery list
/// (strictly excluding read-only Completed and Archived lists) or creating a
/// new Active list on the spot.
class ActiveListPickerSheet extends StatelessWidget {
  const ActiveListPickerSheet({
    super.key,
    required this.activeLists,
    required this.title,
    this.subtitle,
    this.secondaryActionLabel,
  });

  final List<GroceryList> activeLists;
  final String title;
  final String? subtitle;
  final String? secondaryActionLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final List<GroceryList> eligibleLists = activeLists
        .where((GroceryList list) => list.status == GroceryListStatus.active)
        .toList(growable: false);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (eligibleLists.isEmpty)
              Container(
                key: const Key('active-list-picker-empty'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Text(
                  'You have no active grocery lists right now. Create a new '
                  'active list to add this item.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: eligibleLists.length,
                  separatorBuilder: (BuildContext context, int index) =>
                      const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final GroceryList list = eligibleLists[index];
                    return ListTile(
                      key: Key('active-list-option-${list.id}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: colors.primaryContainer,
                        foregroundColor: colors.onPrimaryContainer,
                        child: const Icon(Icons.list_alt_outlined),
                      ),
                      title: Text(
                        list.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${list.itemCount} '
                        '${list.itemCount == 1 ? 'item' : 'items'} · '
                        'Estimated Spending: '
                        '${PhpCurrencyFormatter.formatCentavos(list.estimatedTotalCentavos)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () =>
                          Navigator.of(context).pop(ActiveListSelected(list)),
                    );
                  },
                ),
              ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              key: const Key('active-list-create-new-button'),
              onPressed: () =>
                  Navigator.of(context)
                      .pop(const CreateNewActiveListRequested()),
              icon: const Icon(Icons.add),
              label: const Text('Create new list'),
            ),
            if (secondaryActionLabel != null) ...<Widget>[
              const SizedBox(height: 8),
              TextButton(
                key: const Key('active-list-secondary-button'),
                onPressed: () =>
                    Navigator.of(context).pop(const KeepInCatalogOnly()),
                child: Text(secondaryActionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
