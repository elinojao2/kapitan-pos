/// Quantities are integer thousandths ("milli"): 1.5 kg == 1500.
class Qty {
  Qty._();

  static const int one = 1000;

  /// 2000 -> "2", 1500 -> "1.5", 250 -> "0.25", -500 -> "-0.5"
  static String format(int milli) {
    final neg = milli < 0;
    final a = milli.abs();
    final whole = a ~/ 1000;
    final frac = a % 1000;
    final sign = neg ? '-' : '';
    if (frac == 0) return '$sign$whole';
    final f = frac.toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '');
    return '$sign$whole.$f';
  }

  /// "2" -> 2000, "1.25" -> 1250. Null if invalid. Rejects decimals unless
  /// [allowDecimal].
  static int? parse(String input, {bool allowDecimal = true}) {
    final s = input.trim();
    if (s.isEmpty) return null;
    final m = RegExp(r'^(\d+)(?:\.(\d{1,3}))?$').firstMatch(s);
    if (m == null) return null;
    if (m.group(2) != null && !allowDecimal) return null;
    final whole = int.parse(m.group(1)!);
    final frac = (m.group(2) ?? '').padRight(3, '0');
    return whole * 1000 + (frac.isEmpty ? 0 : int.parse(frac));
  }
}

class ProductUnits {
  ProductUnits._();

  static const List<String> all = [
    'Piece',
    'Pack',
    'Sachet',
    'Bottle',
    'Can',
    'Box',
    'Bag',
    'Tray',
    'Kilogram',
    'Gram',
    'Liter',
    'Milliliter',
    'Dozen',
    'Case',
  ];

  static const Set<String> _decimal = {
    'Kilogram',
    'Gram',
    'Liter',
    'Milliliter'
  };

  /// Weight and volume units may be sold in fractions.
  static bool allowsDecimal(String unit) => _decimal.contains(unit);

  static const Map<String, String> short = {
    'Piece': 'pc',
    'Pack': 'pack',
    'Sachet': 'sachet',
    'Bottle': 'btl',
    'Can': 'can',
    'Box': 'box',
    'Bag': 'bag',
    'Tray': 'tray',
    'Kilogram': 'kg',
    'Gram': 'g',
    'Liter': 'L',
    'Milliliter': 'mL',
    'Dozen': 'dz',
    'Case': 'case',
  };

  static String abbr(String unit) => short[unit] ?? unit;
}
