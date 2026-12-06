import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/grocery_lists/domain/quick_calculator_engine.dart';

void _type(QuickCalculatorEngine engine, String sequence) {
  for (final String ch in sequence.split('')) {
    switch (ch) {
      case '.':
        engine.inputDecimalPoint();
      case '+':
        engine.selectOperator(QuickCalculatorOperator.add);
      case '-':
        engine.selectOperator(QuickCalculatorOperator.subtract);
      case '*':
        engine.selectOperator(QuickCalculatorOperator.multiply);
      case '/':
        engine.selectOperator(QuickCalculatorOperator.divide);
      case '=':
        engine.evaluate();
      case 'C':
        engine.clear();
      case '<':
        engine.backspace();
      default:
        engine.inputDigit(ch);
    }
  }
}

void main() {
  group('QuickCalculatorEngine', () {
    test('starts at zero with Add to list disabled', () {
      final QuickCalculatorEngine engine = QuickCalculatorEngine();

      expect(engine.primaryDisplay, '₱0');
      expect(engine.expressionDisplay, isEmpty);
      expect(engine.displayCentavos, 0);
      expect(engine.effectiveResultCentavos, 0);
      expect(engine.canAddToList, isFalse);
      expect(engine.hasError, isFalse);
    });

    test('parses digits, decimal point, and caps decimal places at 2', () {
      final QuickCalculatorEngine engine = QuickCalculatorEngine();

      _type(engine, '.5');
      expect(engine.primaryDisplay, '₱0.5');
      expect(engine.displayCentavos, 50);
      expect(engine.canAddToList, isTrue);

      _type(engine, 'C12.3456');
      expect(engine.primaryDisplay, '₱12.34');
      expect(engine.displayCentavos, 1234);

      _type(engine, '<');
      expect(engine.primaryDisplay, '₱12.3');
      expect(engine.displayCentavos, 1230);
    });

    test('adds and subtracts in exact integer centavos', () {
      final QuickCalculatorEngine engine = QuickCalculatorEngine();

      _type(engine, '12.10+0.20=');
      expect(engine.displayCentavos, 1230);
      expect(engine.primaryDisplay, '₱12.30');
      expect(engine.canAddToList, isTrue);

      // Negative result disables Add to list.
      _type(engine, 'C10-25.50=');
      expect(engine.displayCentavos, -1550);
      expect(engine.primaryDisplay, '-₱15.50');
      expect(engine.canAddToList, isFalse);
    });

    test('multiplies and rounds half-up in pure integer math', () {
      final QuickCalculatorEngine engine = QuickCalculatorEngine();

      _type(engine, '3*45.50=');
      expect(engine.displayCentavos, 13650);
      expect(engine.primaryDisplay, '₱136.50');

      _type(engine, 'C1.5*33.33=');
      expect(engine.displayCentavos, 5000);
      expect(engine.primaryDisplay, '₱50.00');

      _type(engine, 'C0.5*0.01=');
      expect(engine.displayCentavos, 1);
      expect(engine.primaryDisplay, '₱0.01');
    });

    test(
      'divides with half-up centavo rounding and guards division by zero',
      () {
        final QuickCalculatorEngine engine = QuickCalculatorEngine();

        _type(engine, '100/3=');
        expect(engine.displayCentavos, 3333);
        expect(engine.primaryDisplay, '₱33.33');

        _type(engine, 'C200/3=');
        expect(engine.displayCentavos, 6667);
        expect(engine.primaryDisplay, '₱66.67');

        _type(engine, 'C50/0=');
        expect(engine.hasError, isTrue);
        expect(engine.errorMessage, 'Cannot divide by zero');
        expect(engine.canAddToList, isFalse);

        // Typing a new digit recovers cleanly from error state.
        _type(engine, '45');
        expect(engine.hasError, isFalse);
        expect(engine.displayCentavos, 4500);
        expect(engine.canAddToList, isTrue);
      },
    );

    test('supports chained operations, operator replacement, and immediate effective result', () {
      final QuickCalculatorEngine engine = QuickCalculatorEngine();

      // Chained: 120 + 80 * 2 = 400
      _type(engine, '120+80*2=');
      expect(engine.displayCentavos, 40000);
      expect(engine.primaryDisplay, '₱400.00');

      // Replacing pending operator before second operand.
      _type(engine, 'C50+-20=');
      expect(engine.displayCentavos, 3000);

      // Effective result evaluates typed second operand even before pressing '='.
      _type(engine, 'C3*45.50');
      expect(engine.effectiveResultCentavos, 13650);
      expect(engine.canAddToList, isTrue);
    });

    test('guards overflow above maximum supported PHP amount', () {
      final QuickCalculatorEngine engine = QuickCalculatorEngine();

      _type(engine, '999999999*999=');
      expect(engine.hasError, isTrue);
      expect(engine.errorMessage, 'Amount too large');
      expect(engine.canAddToList, isFalse);
    });
  });
}
