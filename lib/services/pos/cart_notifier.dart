import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/quantity.dart';
import '../../database/app_database.dart';
import 'cart.dart';

/// Result of adding something to the cart, so the UI can say what happened.
enum AddResult { added, increased, outOfStock, notEnoughStock }

class CartNotifier extends Notifier<Cart> {
  @override
  Cart build() => const Cart();

  /// Adds [qtyMilli] of [p] (or of one of its packages [pack]). Adding the
  /// same product/package again increases its quantity. Stock is counted in
  /// base units across ALL lines of the product, so 2 cases + 5 singles can
  /// never exceed what is on the shelf. [allowNegative] mirrors the store
  /// setting; checkout re-checks stock inside the transaction anyway.
  AddResult add(Product p,
      {ProductPackaging? pack,
      int qtyMilli = Qty.one,
      bool allowNegative = false}) {
    final fresh = Cart.lineFor(p, qtyMilli, pack: pack);
    if (!allowNegative) {
      if (p.stockMilli <= 0) return AddResult.outOfStock;
      if (state.baseQtyFor(p.id) + fresh.baseQtyMilli > p.stockMilli) {
        return AddResult.notEnoughStock;
      }
    }
    final i = state.lines.indexWhere((l) => l.key == fresh.key);
    if (i >= 0) {
      final lines = [...state.lines];
      lines[i] = lines[i].copyWith(qtyMilli: lines[i].qtyMilli + qtyMilli);
      state = state.copyWith(lines: lines);
      return AddResult.increased;
    }
    state = state.copyWith(lines: [...state.lines, fresh]);
    return AddResult.added;
  }

  /// Returns false if the quantity is invalid or above stock.
  bool setQty(String key, int qtyMilli, {bool allowNegative = false}) {
    if (qtyMilli <= 0) return false;
    final i = state.lines.indexWhere((l) => l.key == key);
    if (i < 0) return false;
    final line = state.lines[i];
    final updated = line.copyWith(qtyMilli: qtyMilli);
    if (!allowNegative) {
      final others = state.baseQtyFor(line.productId) - line.baseQtyMilli;
      if (others + updated.baseQtyMilli > line.stockMilli) return false;
    }
    final lines = [...state.lines];
    lines[i] = updated;
    state = state.copyWith(lines: lines);
    return true;
  }

  void remove(String key) => state =
      state.copyWith(lines: state.lines.where((l) => l.key != key).toList());

  void setLineDiscount(String key, Discount? d) {
    final lines = [
      for (final l in state.lines)
        if (l.key == key)
          (d == null ? l.copyWith(clearDiscount: true) : l.copyWith(discount: d))
        else
          l
    ];
    state = state.copyWith(lines: lines);
  }

  void setCartDiscount(Discount? d) => state =
      d == null ? state.copyWith(clearDiscount: true) : state.copyWith(discount: d);

  void replace(Cart cart) => state = cart;
  void clear() => state = const Cart();
}
