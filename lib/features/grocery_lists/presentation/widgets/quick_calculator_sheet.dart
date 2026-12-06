import 'package:flutter/material.dart';

import '../../../../core/utils/php_currency_formatter.dart';
import '../../domain/quick_calculator_engine.dart';

/// Material 3 offline PHP Quick Calculator bottom sheet using pure integer
/// centavo math with an optional handoff to add the result as a custom item.
class QuickCalculatorSheet extends StatefulWidget {
  const QuickCalculatorSheet({super.key});

  @override
  State<QuickCalculatorSheet> createState() => _QuickCalculatorSheetState();
}

class _QuickCalculatorSheetState extends State<QuickCalculatorSheet> {
  final QuickCalculatorEngine _engine = QuickCalculatorEngine();

  void _press(VoidCallback action) {
    setState(action);
  }

  void _addToList() {
    final int? centavos = _engine.effectiveResultCentavos;
    if (centavos == null || centavos <= 0) return;
    Navigator.of(context).pop<int>(centavos);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final bool canAdd = _engine.canAddToList;
    final int? effectiveCentavos = _engine.effectiveResultCentavos;
    final String addLabel = canAdd && effectiveCentavos != null
        ? 'Add ${PhpCurrencyFormatter.formatCentavos(effectiveCentavos)} to list'
        : 'Add to list';

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          key: const Key('quick-calculator-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.calculate_outlined, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Quick Calculate (PHP)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close calculator',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _engine.hasError
                      ? colors.error
                      : colors.outlineVariant,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  SizedBox(
                    height: 20,
                    child: Text(
                      _engine.expressionDisplay,
                      key: const Key('quick-calc-expression'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      _engine.primaryDisplay,
                      key: const Key('quick-calc-display'),
                      maxLines: 1,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: _engine.hasError
                            ? colors.error
                            : colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _buildKeypadRow(<Widget>[
              _CalcKeyButton(
                buttonKey: const Key('quick-calc-clear'),
                label: 'C',
                isSecondary: true,
                onPressed: () => _press(_engine.clear),
              ),
              _CalcKeyButton(
                buttonKey: const Key('quick-calc-backspace'),
                icon: Icons.backspace_outlined,
                tooltip: 'Backspace',
                isSecondary: true,
                onPressed: () => _press(_engine.backspace),
              ),
              _CalcKeyButton(
                buttonKey: const Key('quick-calc-op-divide'),
                label: '÷',
                isOperator: true,
                isActiveOperator:
                    _engine.pendingOperator == QuickCalculatorOperator.divide,
                onPressed: () => _press(
                  () => _engine.selectOperator(QuickCalculatorOperator.divide),
                ),
              ),
              _CalcKeyButton(
                buttonKey: const Key('quick-calc-op-multiply'),
                label: '×',
                isOperator: true,
                isActiveOperator:
                    _engine.pendingOperator == QuickCalculatorOperator.multiply,
                onPressed: () => _press(
                  () =>
                      _engine.selectOperator(QuickCalculatorOperator.multiply),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            _buildKeypadRow(<Widget>[
              _digitButton('7'),
              _digitButton('8'),
              _digitButton('9'),
              _CalcKeyButton(
                buttonKey: const Key('quick-calc-op-subtract'),
                label: '−',
                isOperator: true,
                isActiveOperator:
                    _engine.pendingOperator == QuickCalculatorOperator.subtract,
                onPressed: () => _press(
                  () =>
                      _engine.selectOperator(QuickCalculatorOperator.subtract),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            _buildKeypadRow(<Widget>[
              _digitButton('4'),
              _digitButton('5'),
              _digitButton('6'),
              _CalcKeyButton(
                buttonKey: const Key('quick-calc-op-add'),
                label: '+',
                isOperator: true,
                isActiveOperator:
                    _engine.pendingOperator == QuickCalculatorOperator.add,
                onPressed: () => _press(
                  () => _engine.selectOperator(QuickCalculatorOperator.add),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            _buildKeypadRow(<Widget>[
              _digitButton('1'),
              _digitButton('2'),
              _digitButton('3'),
              _CalcKeyButton(
                buttonKey: const Key('quick-calc-equals'),
                label: '=',
                isPrimary: true,
                onPressed: () => _press(_engine.evaluate),
              ),
            ]),
            const SizedBox(height: 8),
            _buildKeypadRow(<Widget>[
              Expanded(
                flex: 2,
                child: _CalcKeyButton(
                  buttonKey: const Key('quick-calc-digit-0'),
                  label: '0',
                  expanded: false,
                  onPressed: () => _press(() => _engine.inputDigit('0')),
                ),
              ),
              const SizedBox(width: 8),
              _CalcKeyButton(
                buttonKey: const Key('quick-calc-decimal'),
                label: '.',
                onPressed: () => _press(_engine.inputDecimalPoint),
              ),
              const SizedBox(width: 8),
              const Expanded(child: SizedBox.shrink()),
            ], useAutoSpacing: false),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('quick-calc-add-to-list-button'),
              onPressed: canAdd ? _addToList : null,
              icon: const Icon(Icons.add_shopping_cart),
              label: Text(addLabel),
            ),
          ],
        ),
      ),
    );
  }

  Widget _digitButton(String digit) {
    return _CalcKeyButton(
      buttonKey: Key('quick-calc-digit-$digit'),
      label: digit,
      onPressed: () => _press(() => _engine.inputDigit(digit)),
    );
  }

  Widget _buildKeypadRow(List<Widget> children, {bool useAutoSpacing = true}) {
    if (!useAutoSpacing) {
      return Row(children: children);
    }
    return Row(
      children: <Widget>[
        for (int index = 0; index < children.length; index++) ...<Widget>[
          if (index > 0) const SizedBox(width: 8),
          children[index],
        ],
      ],
    );
  }
}

class _CalcKeyButton extends StatelessWidget {
  const _CalcKeyButton({
    required this.buttonKey,
    this.label,
    this.icon,
    this.tooltip,
    this.isOperator = false,
    this.isActiveOperator = false,
    this.isSecondary = false,
    this.isPrimary = false,
    this.expanded = true,
    required this.onPressed,
  });

  final Key buttonKey;
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final bool isOperator;
  final bool isActiveOperator;
  final bool isSecondary;
  final bool isPrimary;
  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    final Color background;
    final Color foreground;
    if (isPrimary || isActiveOperator) {
      background = colors.primary;
      foreground = colors.onPrimary;
    } else if (isOperator) {
      background = colors.primaryContainer;
      foreground = colors.onPrimaryContainer;
    } else if (isSecondary) {
      background = colors.secondaryContainer;
      foreground = colors.onSecondaryContainer;
    } else {
      background = colors.surfaceContainerHigh;
      foreground = colors.onSurface;
    }

    final Widget button = SizedBox(
      height: 52,
      child: FilledButton.tonal(
        key: buttonKey,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: onPressed,
        child: icon != null
            ? Semantics(label: tooltip, child: Icon(icon, size: 22))
            : Text(
                label ?? '',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );

    return expanded ? Expanded(child: button) : button;
  }
}
