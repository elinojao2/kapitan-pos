import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../repositories/product_repository.dart';
import '../../shared/product_thumb.dart';
import '../products/product_form_screen.dart';
import '../scanner/scanner_screen.dart';
import 'cart_panel.dart';
import 'pos_actions.dart';

/// The cashier screen: product catalog + cart.
class PosView extends ConsumerStatefulWidget {
  const PosView({super.key});

  @override
  ConsumerState<PosView> createState() => _PosViewState();
}

class _PosViewState extends ConsumerState<PosView> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  String _query = '';
  int? _categoryId;

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Enter pressed: this is how external (Bluetooth/USB/HID keyboard-mode)
  /// scanners deliver a barcode. An exact barcode/SKU match goes straight to
  /// the cart; otherwise the text just filters the list.
  Future<void> _submit(String text) async {
    final code = text.trim();
    if (code.isEmpty) return;
    final m = await ref.read(productRepositoryProvider).findSellableMatch(code);
    if (!mounted) return;
    if (m != null) {
      await addProductToCart(context, ref, m.product, pack: m.pack);
      _search.clear();
      setState(() => _query = '');
    } else {
      final results = await ref
          .read(productRepositoryProvider)
          .watch(ProductFilter(query: code, limit: 1))
          .first;
      if (!mounted) return;
      if (results.isEmpty) {
        final add = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Product not found.'),
            content: Text('Nothing matches "$code".'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Add New Product')),
            ],
          ),
        );
        if (add == true && mounted) {
          await Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ProductFormScreen(initialBarcode: code)));
        }
      }
    }
    if (mounted) _focus.requestFocus();
  }

  void _openCamera() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ScannerScreen.product(
        onProduct: (m) => addProductToCart(context, ref, m.product, pack: m.pack, snack: false),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 840;
    final cart = ref.watch(cartProvider);
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const <ProductCategory>[];
    final products = ref.watch(productsProvider(
        ProductFilter(query: _query, categoryId: _categoryId, limit: 200)));
    final scheme = Theme.of(context).colorScheme;

    final catalog = Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _search,
              focusNode: _focus,
              decoration: InputDecoration(
                hintText: 'Search or scan barcode',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        }),
              ),
              textInputAction: TextInputAction.search,
              onChanged: (v) => setState(() => _query = v),
              onSubmitted: _submit,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Scan with camera',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _openCamera,
          ),
        ]),
      ),
      SizedBox(
        height: 46,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: const Text('All'),
                selected: _categoryId == null,
                onSelected: (_) => setState(() => _categoryId = null),
              ),
            ),
            for (final c in cats)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(c.name),
                  selected: _categoryId == c.id,
                  onSelected: (_) => setState(() => _categoryId = c.id),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: products.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: Text('Could not load products.')),
          data: (list) {
            if (list.isEmpty) {
              return Center(
                child: Text(_query.isEmpty && _categoryId == null
                    ? 'No products yet.\nAdd products in the Products menu.'
                    : 'No products match.',
                    textAlign: TextAlign.center),
              );
            }
            final inCart = {for (final l in cart.lines) l.productId: l.qtyMilli};
            return GridView.builder(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 110),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 170,
                  mainAxisExtent: 170,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final p = list[i];
                final out = p.stockMilli <= 0 && !ref.read(prefsValueProvider).allowNegativeStock;
                final qty = inCart[p.id];
                return Opacity(
                  opacity: out ? 0.45 : 1,
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => addProductToCart(context, ref, p, askPack: true),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              ProductThumb(name: p.name, imagePath: p.imagePath, size: 44),
                              const Spacer(),
                              if (qty != null)
                                CircleAvatar(
                                  radius: 14,
                                  backgroundColor: scheme.secondary,
                                  child: Text(Qty.format(qty),
                                      style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.black)),
                                ),
                            ]),
                            const SizedBox(height: 6),
                            Expanded(
                              child: Text(p.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            Text(Money.format(p.sellCents),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: scheme.primary)),
                            Text(out ? 'Out of stock' : '${Qty.format(p.stockMilli)} ${ProductUnits.abbr(p.unit)} left',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: out ? scheme.error : scheme.outline)),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ]);

    if (wide) {
      return Row(children: [
        Expanded(child: catalog),
        const VerticalDivider(width: 1),
        const SizedBox(width: 420, child: CartPanel()),
      ]);
    }

    // Phone: catalog with a cart bar at the bottom.
    return Column(children: [
      Expanded(child: catalog),
      Material(
        elevation: 8,
        color: scheme.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(58),
                  backgroundColor: scheme.secondary,
                  foregroundColor: Colors.black),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const Scaffold(body: SafeArea(child: CartPanel(showClose: true))))),
              child: Row(children: [
                Badge(
                  isLabelVisible: !cart.isEmpty,
                  label: Text('${cart.itemCount}'),
                  child: const Icon(Icons.shopping_cart_outlined),
                ),
                const SizedBox(width: 12),
                const Text('View cart'),
                const Spacer(),
                Text(Money.format(cart.totalCents),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}
