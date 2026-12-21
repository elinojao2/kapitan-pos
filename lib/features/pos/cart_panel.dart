import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../services/pos/cart.dart';
import 'payment_screen.dart';
import 'qty_dialog.dart';

/// The shopping cart: lines, discounts, hold/resume and the Charge button.
class CartPanel extends ConsumerWidget {
  const CartPanel({super.key, this.showClose = false});
  final bool showClose;

  Future<void> _discountDialog(
    BuildContext context, {
    required String title,
    required int baseCents,
    required Discount? current,
    required void Function(Discount?) onApply,
  }) async {
    final c = TextEditingController(
        text: current == null
            ? ''
            : current.type == DiscountType.fixed
                ? Money.format(current.value, symbol: '').replaceAll(',', '')
                : Money.format(current.value, symbol: '').replaceAll(',', ''));
    var type = current?.type ?? DiscountType.fixed;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(title),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<DiscountType>(
              segments: const [
                ButtonSegment(value: DiscountType.fixed, label: Text('Peso ₱')),
                ButtonSegment(value: DiscountType.percent, label: Text('Percent %')),
              ],
              selected: {type},
              onSelectionChanged: (s) => setS(() => type = s.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: type == DiscountType.fixed ? 'Amount off (₱)' : 'Percent off (%)',
                errorText: error,
              ),
            ),
            const SizedBox(height: 6),
            Text('Applies to ${Money.format(baseCents)}',
                style: const TextStyle(fontSize: 12)),
          ]),
          actions: [
            if (current != null)
              TextButton(
                onPressed: () {
                  onApply(null);
                  Navigator.pop(ctx);
                },
                child: const Text('Remove'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                // Money.parse gives centavos for pesos, and basis points for
                // percent (10 -> 1000 = 10.00%).
                final v = Money.parse(c.text);
                if (v == null || v <= 0) {
                  setS(() => error = 'Enter a number above 0');
                  return;
                }
                if (type == DiscountType.percent && v > 10000) {
                  setS(() => error = 'Percent cannot be above 100');
                  return;
                }
                if (type == DiscountType.fixed && v > baseCents) {
                  setS(() => error = 'More than the amount');
                  return;
                }
                onApply(Discount(type, v));
                Navigator.pop(ctx);
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    c.dispose();
  }

  Future<void> _hold(BuildContext context, WidgetRef ref) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hold this transaction'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(
              labelText: 'Name or note (optional)', hintText: 'e.g. Aling Nena'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hold')),
        ],
      ),
    );
    final label = c.text.trim();
    c.dispose();
    if (ok != true) return;
    final cart = ref.read(cartProvider);
    await ref.read(heldRepositoryProvider).hold(cart,
        label: label, userId: ref.read(sessionProvider).user?.id);
    ref.read(cartProvider.notifier).clear();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Transaction held.')));
    }
  }

  Future<void> _resume(BuildContext context, WidgetRef ref) async {
    if (!ref.read(cartProvider).isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Hold or clear the current cart first.')));
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Consumer(builder: (ctx, ref, _) {
        final held = ref.watch(heldProvider).valueOrNull ?? const [];
        if (held.isEmpty) {
          return const SizedBox(
              height: 160, child: Center(child: Text('No held transactions.')));
        }
        return ListView(shrinkWrap: true, children: [
          for (final h in held)
            Builder(builder: (_) {
              final cart = Cart.fromJsonString(h.cartJson);
              return ListTile(
                leading: const Icon(Icons.pause_circle_outline),
                title: Text(h.label.isEmpty ? 'Held #${h.id}' : h.label),
                subtitle: Text(
                    '${cart.itemCount} item(s) · ${Money.format(cart.totalCents)} · ${h.createdAt.hour.toString().padLeft(2, '0')}:${h.createdAt.minute.toString().padLeft(2, '0')}'),
                trailing: IconButton(
                  tooltip: 'Discard',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => ref.read(heldRepositoryProvider).discard(h.id),
                ),
                onTap: () async {
                  final restored = await ref.read(heldRepositoryProvider).resume(h.id);
                  if (restored != null) {
                    ref.read(cartProvider.notifier).replace(restored);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              );
            }),
        ]);
      }),
    );
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear the cart?'),
        content: const Text('All items in this transaction will be removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok == true) ref.read(cartProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final prefs = ref.watch(prefsValueProvider);
    final notifier = ref.read(cartProvider.notifier);
    final held = ref.watch(heldProvider).valueOrNull ?? const [];
    final scheme = Theme.of(context).colorScheme;

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
        child: Row(children: [
          if (showClose)
            IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).pop()),
          const Expanded(
              child: Text('Cart',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          TextButton.icon(
            icon: Badge(
                isLabelVisible: held.isNotEmpty,
                label: Text('${held.length}'),
                child: const Icon(Icons.history)),
            label: const Text('Resume'),
            onPressed: () => _resume(context, ref),
          ),
          TextButton.icon(
            icon: const Icon(Icons.pause_circle_outline),
            label: const Text('Hold'),
            onPressed: cart.isEmpty ? null : () => _hold(context, ref),
          ),
          IconButton(
            tooltip: 'Clear cart',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: cart.isEmpty ? null : () => _clear(context, ref),
          ),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: cart.isEmpty
            ? const Center(child: Text('Cart is empty.\nTap a product or scan a barcode.',
                textAlign: TextAlign.center))
            : ListView.separated(
                itemCount: cart.lines.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final l = cart.lines[i];
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(l.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${Money.format(l.unitPriceCents)} / ${ProductUnits.abbr(l.unit)}',
                              style: TextStyle(fontSize: 12, color: scheme.outline)),
                          if (l.discountCents > 0)
                            Text('Discount -${Money.format(l.discountCents)}',
                                style: TextStyle(fontSize: 12, color: Colors.green.shade700)),
                          if (prefs.allowDiscounts)
                            InkWell(
                              onTap: () => _discountDialog(context,
                                  title: 'Discount: ${l.name}',
                                  baseCents: l.grossCents,
                                  current: l.discount,
                                  onApply: (d) => notifier.setLineDiscount(l.productId, d)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Text(l.discount == null ? 'Add discount' : 'Edit discount',
                                    style: TextStyle(fontSize: 12, color: scheme.primary)),
                              ),
                            ),
                        ]),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () {
                          final step = ProductUnits.allowsDecimal(l.unit) ? 500 : Qty.one;
                          if (l.qtyMilli - step > 0) {
                            notifier.setQty(l.productId, l.qtyMilli - step,
                                allowNegative: prefs.allowNegativeStock);
                          } else {
                            notifier.remove(l.productId);
                          }
                        },
                      ),
                      InkWell(
                        onTap: () async {
                          final q = await askQuantity(context,
                              title: l.name, unit: l.unit, initialMilli: l.qtyMilli);
                          if (q == null) return;
                          final ok = notifier.setQty(l.productId, q,
                              allowNegative: prefs.allowNegativeStock);
                          if (!ok && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text('Only ${Qty.format(l.stockMilli)} in stock.')));
                          }
                        },
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 40),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                          decoration: BoxDecoration(
                              border: Border.all(color: scheme.outlineVariant),
                              borderRadius: BorderRadius.circular(8)),
                          child: Text(Qty.format(l.qtyMilli),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () {
                          final step = ProductUnits.allowsDecimal(l.unit) ? 500 : Qty.one;
                          final ok = notifier.setQty(l.productId, l.qtyMilli + step,
                              allowNegative: prefs.allowNegativeStock);
                          if (!ok) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text('Only ${Qty.format(l.stockMilli)} in stock.')));
                          }
                        },
                      ),
                      SizedBox(
                        width: 84,
                        child: Text(Money.format(l.netCents),
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close),
                        onPressed: () => notifier.remove(l.productId),
                      ),
                    ]),
                  );
                },
              ),
      ),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Column(children: [
          _row('Subtotal', Money.format(cart.subtotalCents)),
          if (cart.lineDiscountsCents > 0)
            _row('Item discounts', '-${Money.format(cart.lineDiscountsCents)}'),
          if (cart.cartDiscountCents > 0)
            _row('Sale discount', '-${Money.format(cart.cartDiscountCents)}'),
          if (prefs.allowDiscounts && !cart.isEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.percent, size: 18),
                label: Text(cart.discount == null ? 'Discount on whole sale' : 'Edit sale discount'),
                onPressed: () => _discountDialog(context,
                    title: 'Discount on whole sale',
                    baseCents: cart.afterLineDiscountsCents,
                    current: cart.discount,
                    onApply: notifier.setCartDiscount),
              ),
            ),
          _row('TOTAL', Money.format(cart.totalCents), big: true),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            icon: const Icon(Icons.payments_outlined),
            label: Text(cart.isEmpty ? 'Charge' : 'Charge ${Money.format(cart.totalCents)}'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
            onPressed: cart.isEmpty
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PaymentScreen())),
          ),
        ),
      ),
    ]);
  }

  Widget _row(String l, String r, {bool big = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(l, style: TextStyle(fontSize: big ? 18 : 14, fontWeight: big ? FontWeight.w800 : null)),
          Text(r, style: TextStyle(fontSize: big ? 22 : 14, fontWeight: big ? FontWeight.w900 : null)),
        ]),
      );
}
