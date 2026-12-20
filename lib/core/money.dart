import 'package:intl/intl.dart';

/// All money in KAPITAN POS is stored as integer centavos (₱1.00 == 100).
/// Never use double for money math.
class Money {
  Money._();

  static final NumberFormat _pesos = NumberFormat('#,##0');

  /// 12345 -> "₱123.45"
  static String format(int centavos, {String symbol = '₱'}) {
    final negative = centavos < 0;
    final abs = centavos.abs();
    // Integer math only: no floating-point rounding anywhere.
    final pesos = _pesos.format(abs ~/ 100);
    final cents = (abs % 100).toString().padLeft(2, '0');
    return '${negative ? '-' : ''}$symbol$pesos.$cents';
  }

  /// Printer-safe variant (many thermal printers cannot print ₱).
  static String formatPlain(int centavos) => format(centavos, symbol: 'PHP ');

  /// Parses user input like "12", "12.5", "1,234.50" into centavos.
  /// Returns null if invalid or negative.
  static int? parse(String input) {
    final cleaned = input.trim().replaceAll(',', '').replaceAll('₱', '');
    if (cleaned.isEmpty) return null;
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(cleaned);
    if (match == null) return null;
    final pesos = int.parse(match.group(1)!);
    final frac = (match.group(2) ?? '').padRight(2, '0');
    return pesos * 100 + int.parse(frac.isEmpty ? '0' : frac);
  }
}
