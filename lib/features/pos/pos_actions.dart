import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../services/pos/cart_notifier.dart';
import 'qty_dialog.dart';

/// Adds a product to the cart (asking for a quantity first for weight and
/// volume units). Returns the message shown to the cashier.
Future<String> addProductToCart(
  BuildContext context,
  WidgetRef ref,
  Product p, {
  bool snack = true,
}) async {
  var qty = Qty.one;
  if (ProductUnits.allowsDecimal(p.unit)) {
    final q = await askQuantity(context,
        title: p.name, unit: p.unit, initialMilli: Qty.one);
    if (q == null) return 'Cancelled';
    qty = q;
  }
  final prefs = ref.read(prefsValueProvider);
  final r = ref
      .read(cartProvider.notifier)
      .add(p, qtyMilli: qty, allowNegative: prefs.allowNegativeStock);
  final String msg;
  switch (r) {
    case AddResult.added:
      msg = 'Added: ${p.name}';
    case AddResult.increased:
      msg = 'More added: ${p.name}';
    case AddResult.outOfStock:
      msg = '${p.name} is out of stock.';
    case AddResult.notEnoughStock:
      msg = 'Not enough stock for ${p.name} (${Qty.format(p.stockMilli)} left).';
  }
  if (r == AddResult.added || r == AddResult.increased) {
    if (prefs.scanVibrate) HapticFeedback.lightImpact();
  }
  if (snack && context.mounted) {
    final m = ScaffoldMessenger.of(context);
    m.clearSnackBars();
    m.showSnackBar(SnackBar(
        content: Text(msg), duration: const Duration(milliseconds: 900)));
  }
  return msg;
}
