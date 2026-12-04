/// Integer-only Philippine Peso (`PHP`) formatting and parsing helpers.
///
/// All monetary calculations in GroceryMate use integer centavos (`int`) to
/// avoid floating-point rounding drift.
abstract final class PhpCurrencyFormatter {
  /// Formats integer PHP centavos as `₱0.00` without floating-point math.
  static String formatCentavos(int centavos) {
    final bool isNegative = centavos < 0;
    final int absolute = centavos.abs();
    final int pesos = absolute ~/ 100;
    final int remainder = absolute % 100;
    final String paddedCentavos = remainder.toString().padLeft(2, '0');
    return '${isNegative ? '-' : ''}₱$pesos.$paddedCentavos';
  }

  /// Parses a user-entered peso amount (such as `"1500"`, `"1,500.5"`, or
  /// `"1500.50"`) directly into non-negative integer centavos using integer
  /// math only.
  ///
  /// Returns `null` when [raw] is blank. Throws [FormatException] when the
  /// input is negative, non-numeric, or has more than 2 decimal places.
  static int? parseNonNegativeCentavos(String raw) {
    final String clean = raw.replaceAll(',', '').trim();
    if (clean.isEmpty) return null;
    if (clean.startsWith('-')) {
      throw const FormatException('Amount must be zero or more.');
    }

    final String unsigned = clean.startsWith('+') ? clean.substring(1) : clean;
    final List<String> parts = unsigned.split('.');
    if (parts.length > 2) {
      throw const FormatException('Enter a valid amount.');
    }

    final String pesoPart = parts[0].isEmpty ? '0' : parts[0];
    final String centavoPart = parts.length == 2 ? parts[1] : '';
    if (!_digitsOnly.hasMatch(pesoPart) ||
        (centavoPart.isNotEmpty && !_digitsOnly.hasMatch(centavoPart))) {
      throw const FormatException('Enter a valid amount.');
    }
    if (centavoPart.length > 2) {
      throw const FormatException('Use up to 2 decimal places.');
    }

    final int? pesos = int.tryParse(pesoPart);
    if (pesos == null || pesos > 1000000000) {
      throw const FormatException('Enter a valid amount.');
    }
    final int centavos = centavoPart.isEmpty
        ? 0
        : int.parse(centavoPart.padRight(2, '0'));
    return pesos * 100 + centavos;
  }

  /// Formats integer centavos as a plain decimal string (e.g. `1500.00`) for
  /// pre-filling text inputs without floating-point math.
  static String formatEditableCentavos(int centavos) {
    final int absolute = centavos.abs();
    final int pesos = absolute ~/ 100;
    final int remainder = absolute % 100;
    return '$pesos.${remainder.toString().padLeft(2, '0')}';
  }

  static final RegExp _digitsOnly = RegExp(r'^\d+$');
}
