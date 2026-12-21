import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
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
  ProductPackaging? pack,

  /// Tapping a product that has packages asks "single or case?". A barcode
  /// scan already knows what it hit, so it passes false.
  bool askPack = false,
}) async {
  if (pack == null && askPack) {
    final packs = await ref.read(productRepositoryProvider).packagingsFor(p.id);
    if (packs.isNotEmpty) {
      if (!context.mounted) return 'Cancelled';
      final choice = await _choosePack(context, p, packs);
      if (choice == null) return 'Cancelled';
      pack = choice.pack;
    }
  }
  var qty = Qty.one;
  if (pack == null && ProductUnits.allowsDecimal(p.unit)) {
    if (!context.mounted) return 'Cancelled';
    final q = await askQuantity(context,
        title: p.name, unit: p.unit, initialMilli: Qty.one);
    if (q == null) return 'Cancelled';
    qty = q;
  }
  final prefs = ref.read(prefsValueProvider);
  final r = ref
      .read(cartProvider.notifier)
      .add(p, pack: pack, qtyMilli: qty, allowNegative: prefs.allowNegativeStock);
  final String msg;
  switch (r) {
    case AddResult.added:
      msg = 'Added: ${pack == null ? p.name : '${p.name} (${pack.name})'}';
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

class _PackChoice {
  const _PackChoice(this.pack);
  final ProductPackaging? pack;
}

Future<_PackChoice?> _choosePack(
    BuildContext context, Product p, List<ProductPackaging> packs) {
  return showModalBottomSheet<_PackChoice>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(p.name,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        ListTile(
          leading: const Icon(Icons.looks_one_outlined),
          title: Text('Single ${p.unit.toLowerCase()}'),
          trailing: Text(Money.format(p.sellCents),
              style: const TextStyle(fontWeight: FontWeight.w800)),
          onTap: () => Navigator.pop(ctx, const _PackChoice(null)),
        ),
        for (final k in packs)
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(k.name),
            subtitle: Text('${Qty.format(k.perPackMilli)} ${p.unit.toLowerCase()}(s)'),
            trailing: Text(Money.format(k.sellCents),
                style: const TextStyle(fontWeight: FontWeight.w800)),
            onTap: () => Navigator.pop(ctx, _PackChoice(k)),
          ),
      ]),
    ),
  );
}
