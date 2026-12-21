import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/quantity.dart';
import '../../database/app_database.dart';
import 'cart.dart';

/// Result of adding something to the cart, so the UI can say what happened.
enum AddResult { added, increased, outOfStock, notEnoughStock }

class CartNotifier extends Notifier<Cart> {
  @override
  Cart build() => const Cart();

  /// Adds one [qtyMilli] of [p] (default: 1 whole unit). Adding the same
  /// product again increases its quantity. [allowNegative] mirrors the store
  /// setting; checkout re-checks stock inside the transaction anyway.
  AddResult add(Product p, {int qtyMilli = Qty.one, bool allowNegative = false}) {
    final i = state.lines.indexWhere((l) => l.productId == p.id);
    final already = i >= 0 ? state.lines[i].qtyMilli : 0;
    if (!allowNegative) {
      if (p.stockMilli <= 0) return AddResult.outOfStock;
      if (already + qtyMilli > p.stockMilli) return AddResult.notEnoughStock;
    }
    if (i >= 0) {
      final lines = [...state.lines];
      lines[i] = lines[i].copyWith(qtyMilli: already + qtyMilli);
      state = state.copyWith(lines: lines);
      return AddResult.increased;
    }
    state = state.copyWith(lines: [...state.lines, Cart.lineFor(p, qtyMilli)]);
    return AddResult.added;
  }

  /// Returns false if the quantity is invalid or above stock.
  bool setQty(int productId, int qtyMilli, {bool allowNegative = false}) {
    if (qtyMilli <= 0) return false;
    final i = state.lines.indexWhere((l) => l.productId == productId);
    if (i < 0) return false;
    final line = state.lines[i];
    if (!allowNegative && qtyMilli > line.stockMilli) return false;
    final lines = [...state.lines];
    lines[i] = line.copyWith(qtyMilli: qtyMilli);
    state = state.copyWith(lines: lines);
    return true;
  }

  void remove(int productId) => state = state.copyWith(
      lines: state.lines.where((l) => l.productId != productId).toList());

  void setLineDiscount(int productId, Discount? d) {
    final lines = [
      for (final l in state.lines)
        if (l.productId == productId)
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
