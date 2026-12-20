import 'package:flutter_test/flutter_test.dart';
import 'package:kapitan_pos/core/money.dart';

void main() {
  group('Money.format', () {
    test('formats centavos as pesos', () {
      expect(Money.format(0), '₱0.00');
      expect(Money.format(5), '₱0.05');
      expect(Money.format(12345), '₱123.45');
      expect(Money.format(125000000), '₱1,250,000.00');
    });
    test('formats negatives', () {
      expect(Money.format(-150), '-₱1.50');
    });
    test('printer-safe format avoids the peso sign', () {
      expect(Money.formatPlain(24400), 'PHP 244.00');
    });
  });

  group('Money.parse', () {
    test('parses whole and decimal amounts exactly', () {
      expect(Money.parse('12'), 1200);
      expect(Money.parse('12.5'), 1250);
      expect(Money.parse('12.05'), 1205);
      expect(Money.parse('1,234.50'), 123450);
      expect(Money.parse('₱20'), 2000);
    });
    test('rejects invalid input', () {
      expect(Money.parse(''), isNull);
      expect(Money.parse('abc'), isNull);
      expect(Money.parse('-5'), isNull);
      expect(Money.parse('1.234'), isNull);
    });
  });
}
