import '../../../core/utils/php_currency_formatter.dart';

/// Binary arithmetic operators supported by [QuickCalculatorEngine].
enum QuickCalculatorOperator { add, subtract, multiply, divide }

extension QuickCalculatorOperatorX on QuickCalculatorOperator {
  String get symbol => switch (this) {
    QuickCalculatorOperator.add => '+',
    QuickCalculatorOperator.subtract => '−',
    QuickCalculatorOperator.multiply => '×',
    QuickCalculatorOperator.divide => '÷',
  };
}

/// Offline PHP integer-centavo calculator state machine.
///
/// All arithmetic uses scaled integers / [BigInt] rounded half-up to the
/// nearest centavo — never floating-point (`double`) money math.
class QuickCalculatorEngine {
  static const int maxWholeDigits = 9;
  static const int maxDecimalDigits = 2;
  static final BigInt _maxCentavos = BigInt.from(
    99999999999,
  ); // ₱999,999,999.99

  String _input = '0';
  int? _accumulatorCentavos;
  QuickCalculatorOperator? _pendingOperator;
  bool _awaitingSecondOperand = false;
  bool _justEvaluated = false;
  String? _errorMessage;

  String? get errorMessage => _errorMessage;
  bool get hasError => _errorMessage != null;
  QuickCalculatorOperator? get pendingOperator => _pendingOperator;

  /// Current numeric display value in integer centavos (or `null` on error).
  int? get displayCentavos {
    if (hasError) return null;
    if (_awaitingSecondOperand && _accumulatorCentavos != null) {
      return _accumulatorCentavos!;
    }
    return _parseInputToCentavos(_input);
  }

  /// Evaluated result in integer centavos if the user taps "Add to list" now,
  /// evaluating any typed second operand automatically.
  int? get effectiveResultCentavos {
    if (hasError) return null;
    if (_pendingOperator != null &&
        _accumulatorCentavos != null &&
        !_awaitingSecondOperand) {
      final int right = _parseInputToCentavos(_input);
      return _compute(_accumulatorCentavos!, _pendingOperator!, right);
    }
    return displayCentavos;
  }

  /// Only strictly positive PHP amounts without errors can be added as an
  /// item's estimated unit price.
  bool get canAddToList {
    final int? centavos = effectiveResultCentavos;
    return centavos != null && centavos > 0;
  }

  /// Primary formatted readout (e.g. `₱136.50` or active typed entry `₱12.5`).
  String get primaryDisplay {
    if (_errorMessage != null) return _errorMessage!;
    if (_awaitingSecondOperand && _accumulatorCentavos != null) {
      return PhpCurrencyFormatter.formatCentavos(_accumulatorCentavos!);
    }
    if (_justEvaluated) {
      return PhpCurrencyFormatter.formatCentavos(_parseInputToCentavos(_input));
    }
    final bool negative = _input.startsWith('-');
    final String unsigned = negative ? _input.substring(1) : _input;
    return '${negative ? '-' : ''}₱$unsigned';
  }

  /// Secondary expression line showing the left operand and active operator.
  String get expressionDisplay {
    if (hasError || _accumulatorCentavos == null || _pendingOperator == null) {
      return '';
    }
    final String left = PhpCurrencyFormatter.formatCentavos(
      _accumulatorCentavos!,
    );
    return '$left ${_pendingOperator!.symbol}';
  }

  void inputDigit(String digit) {
    assert(
      digit.length == 1 &&
          digit.codeUnitAt(0) >= 48 &&
          digit.codeUnitAt(0) <= 57,
    );
    if (hasError) clear();

    if (_awaitingSecondOperand || _justEvaluated) {
      _input = digit;
      _awaitingSecondOperand = false;
      _justEvaluated = false;
      return;
    }

    final int dotIndex = _input.indexOf('.');
    if (dotIndex != -1) {
      final int decimals = _input.length - dotIndex - 1;
      if (decimals >= maxDecimalDigits) return;
      _input = '$_input$digit';
      return;
    }

    final String unsigned = _input.startsWith('-')
        ? _input.substring(1)
        : _input;
    if (unsigned == '0') {
      _input = _input.startsWith('-') ? '-$digit' : digit;
      return;
    }
    if (unsigned.length >= maxWholeDigits) return;
    _input = '$_input$digit';
  }

  void inputDecimalPoint() {
    if (hasError) clear();

    if (_awaitingSecondOperand || _justEvaluated) {
      _input = '0.';
      _awaitingSecondOperand = false;
      _justEvaluated = false;
      return;
    }
    if (_input.contains('.')) return;
    _input = '$_input.';
  }

  void selectOperator(QuickCalculatorOperator operator) {
    if (hasError) return;

    if (_pendingOperator != null && _awaitingSecondOperand) {
      _pendingOperator = operator;
      return;
    }

    final int current = _parseInputToCentavos(_input);
    if (_accumulatorCentavos != null && _pendingOperator != null) {
      final int? result = _compute(
        _accumulatorCentavos!,
        _pendingOperator!,
        current,
      );
      if (result == null) return;
      _accumulatorCentavos = result;
      _input = _formatCentavosToInput(result);
    } else {
      _accumulatorCentavos = current;
    }

    _pendingOperator = operator;
    _awaitingSecondOperand = true;
    _justEvaluated = false;
  }

  void evaluate() {
    if (hasError) return;
    if (_accumulatorCentavos == null || _pendingOperator == null) {
      final int current = _parseInputToCentavos(_input);
      _input = _formatCentavosToInput(current);
      _justEvaluated = true;
      return;
    }

    final int right = _awaitingSecondOperand
        ? _accumulatorCentavos!
        : _parseInputToCentavos(_input);
    final int? result = _compute(
      _accumulatorCentavos!,
      _pendingOperator!,
      right,
    );
    if (result == null) return;

    _input = _formatCentavosToInput(result);
    _accumulatorCentavos = null;
    _pendingOperator = null;
    _awaitingSecondOperand = false;
    _justEvaluated = true;
  }

  void backspace() {
    if (hasError) {
      clear();
      return;
    }
    if (_awaitingSecondOperand) {
      _pendingOperator = null;
      _awaitingSecondOperand = false;
      return;
    }
    if (_justEvaluated) {
      clear();
      return;
    }
    if (_input.length <= 1 || (_input.startsWith('-') && _input.length == 2)) {
      _input = '0';
      return;
    }
    _input = _input.substring(0, _input.length - 1);
    if (_input == '-' || _input == '-0') {
      _input = '0';
    }
  }

  void clear() {
    _input = '0';
    _accumulatorCentavos = null;
    _pendingOperator = null;
    _awaitingSecondOperand = false;
    _justEvaluated = false;
    _errorMessage = null;
  }

  int? _compute(
    int leftCentavos,
    QuickCalculatorOperator op,
    int rightCentavos,
  ) {
    final BigInt left = BigInt.from(leftCentavos);
    final BigInt right = BigInt.from(rightCentavos);
    late final BigInt result;

    switch (op) {
      case QuickCalculatorOperator.add:
        result = left + right;
      case QuickCalculatorOperator.subtract:
        result = left - right;
      case QuickCalculatorOperator.multiply:
        final BigInt product = left * right;
        final bool negative = product.isNegative;
        final BigInt rounded =
            (product.abs() + BigInt.from(50)) ~/ BigInt.from(100);
        result = negative ? -rounded : rounded;
      case QuickCalculatorOperator.divide:
        if (right == BigInt.zero) {
          _errorMessage = 'Cannot divide by zero';
          _accumulatorCentavos = null;
          _pendingOperator = null;
          _awaitingSecondOperand = false;
          _justEvaluated = false;
          return null;
        }
        final bool negative = left.isNegative != right.isNegative;
        final BigInt scaledNumerator = left.abs() * BigInt.from(100);
        final BigInt denom = right.abs();
        final BigInt rounded =
            (scaledNumerator + (denom ~/ BigInt.two)) ~/ denom;
        result = negative ? -rounded : rounded;
    }

    if (result.abs() > _maxCentavos) {
      _errorMessage = 'Amount too large';
      _accumulatorCentavos = null;
      _pendingOperator = null;
      _awaitingSecondOperand = false;
      _justEvaluated = false;
      return null;
    }

    return result.toInt();
  }

  static int _parseInputToCentavos(String raw) {
    final bool negative = raw.startsWith('-');
    final String unsigned = negative ? raw.substring(1) : raw;
    final List<String> parts = unsigned.split('.');
    final String wholePart = parts[0].isEmpty ? '0' : parts[0];
    final String decimalPart = parts.length > 1 ? parts[1] : '';
    final int pesos = int.tryParse(wholePart) ?? 0;
    final int centavos = decimalPart.isEmpty
        ? 0
        : int.tryParse(decimalPart.padRight(2, '0').substring(0, 2)) ?? 0;
    final int total = pesos * 100 + centavos;
    return negative ? -total : total;
  }

  static String _formatCentavosToInput(int centavos) {
    final bool negative = centavos < 0;
    final int absolute = centavos.abs();
    final int pesos = absolute ~/ 100;
    final int remainder = absolute % 100;
    final String prefix = negative && absolute > 0 ? '-' : '';
    if (remainder == 0) {
      return '$prefix$pesos';
    }
    return '$prefix$pesos.${remainder.toString().padLeft(2, '0')}';
  }
}
