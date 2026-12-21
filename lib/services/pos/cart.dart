import 'dart:convert';

import '../../database/app_database.dart';

enum DiscountType { fixed, percent }

/// A discount. [value] is centavos for [DiscountType.fixed] and basis points
/// (1% == 100) for [DiscountType.percent], so everything stays integer.
class Discount {
  const Discount(this.type, this.value);
  final DiscountType type;
  final int value;

  const Discount.fixed(int centavos) : this(DiscountType.fixed, centavos);
  const Discount.percent(int basisPoints)
      : this(DiscountType.percent, basisPoints);

  /// Discount in centavos for an amount of [base] centavos. Never negative,
  /// never more than [base].
  int amountFor(int base) {
    if (base <= 0 || value <= 0) return 0;
    final d = type == DiscountType.fixed ? value : (base * value + 5000) ~/ 10000;
    return d > base ? base : d;
  }

  Map<String, dynamic> toJson() => {'t': type.name, 'v': value};

  static Discount? fromJson(Object? j) {
    if (j is! Map) return null;
    final type = j['t'] == 'percent' ? DiscountType.percent : DiscountType.fixed;
    final v = j['v'];
    return v is int ? Discount(type, v) : null;
  }
}

class CartLine {
  const CartLine({
    required this.productId,
    required this.name,
    required this.unit,
    required this.unitPriceCents,
    required this.unitCostCents,
    required this.qtyMilli,
    required this.stockMilli,
    this.barcode,
    this.discount,
  });

  final int productId;
  final String name;
  final String unit;
  final String? barcode;
  final int unitPriceCents;
  final int unitCostCents;
  final int qtyMilli;

  /// Stock when the item was added (for the quantity limit in the UI).
  /// The real check happens again, inside the transaction, at checkout.
  final int stockMilli;
  final Discount? discount;

  /// price x qty, rounded half-up to the centavo.
  int get grossCents => (unitPriceCents * qtyMilli + 500) ~/ 1000;
  int get discountCents => discount?.amountFor(grossCents) ?? 0;
  int get netCents => grossCents - discountCents;
  int get costCents => (unitCostCents * qtyMilli + 500) ~/ 1000;

  CartLine copyWith({int? qtyMilli, Discount? discount, bool clearDiscount = false}) =>
      CartLine(
        productId: productId,
        name: name,
        unit: unit,
        barcode: barcode,
        unitPriceCents: unitPriceCents,
        unitCostCents: unitCostCents,
        qtyMilli: qtyMilli ?? this.qtyMilli,
        stockMilli: stockMilli,
        discount: clearDiscount ? null : (discount ?? this.discount),
      );

  Map<String, dynamic> toJson() => {
        'pid': productId,
        'name': name,
        'unit': unit,
        'bc': barcode,
        'price': unitPriceCents,
        'cost': unitCostCents,
        'qty': qtyMilli,
        'stock': stockMilli,
        'disc': discount?.toJson(),
      };

  static CartLine fromJson(Map<String, dynamic> j) => CartLine(
        productId: j['pid'] as int,
        name: j['name'] as String,
        unit: j['unit'] as String,
        barcode: j['bc'] as String?,
        unitPriceCents: j['price'] as int,
        unitCostCents: j['cost'] as int,
        qtyMilli: j['qty'] as int,
        stockMilli: j['stock'] as int,
        discount: Discount.fromJson(j['disc']),
      );
}

class Cart {
  const Cart({this.lines = const [], this.discount});
  final List<CartLine> lines;

  /// Whole-sale discount, applied after line discounts.
  final Discount? discount;

  bool get isEmpty => lines.isEmpty;
  int get itemCount => lines.length;

  int get subtotalCents => lines.fold(0, (s, l) => s + l.grossCents);
  int get lineDiscountsCents => lines.fold(0, (s, l) => s + l.discountCents);
  int get afterLineDiscountsCents => subtotalCents - lineDiscountsCents;
  int get cartDiscountCents =>
      discount?.amountFor(afterLineDiscountsCents) ?? 0;
  int get totalDiscountCents => lineDiscountsCents + cartDiscountCents;
  int get totalCents => afterLineDiscountsCents - cartDiscountCents;

  Cart copyWith(
          {List<CartLine>? lines, Discount? discount, bool clearDiscount = false}) =>
      Cart(
        lines: lines ?? this.lines,
        discount: clearDiscount ? null : (discount ?? this.discount),
      );

  String toJsonString() => jsonEncode({
        'lines': [for (final l in lines) l.toJson()],
        'disc': discount?.toJson(),
      });

  static Cart fromJsonString(String s) {
    final j = jsonDecode(s) as Map<String, dynamic>;
    return Cart(
      lines: [
        for (final l in (j['lines'] as List))
          CartLine.fromJson(l as Map<String, dynamic>)
      ],
      discount: Discount.fromJson(j['disc']),
    );
  }

  /// Builds a fresh line from a product row.
  static CartLine lineFor(Product p, int qtyMilli) => CartLine(
        productId: p.id,
        name: p.name,
        unit: p.unit,
        barcode: p.barcode,
        unitPriceCents: p.sellCents,
        unitCostCents: p.costCents,
        qtyMilli: qtyMilli,
        stockMilli: p.stockMilli,
      );
}
