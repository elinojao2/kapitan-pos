import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../repositories/product_repository.dart';
import '../../shared/product_thumb.dart';
import '../pos/pos_actions.dart';
import '../products/product_form_screen.dart';
import 'scanner_screen.dart';

/// "Barcode Scanner" menu page: scan or type a code to see the product.
class ScanLookupView extends ConsumerStatefulWidget {
  const ScanLookupView({super.key});

  @override
  ConsumerState<ScanLookupView> createState() => _ScanLookupViewState();
}

class _ScanLookupViewState extends ConsumerState<ScanLookupView> {
  SellableMatch? _found;
  final _manual = TextEditingController();

  @override
  void dispose() {
    _manual.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ScannerScreen.product(onProduct: (m) async {
        if (mounted) setState(() => _found = m);
        return 'Found: ${m.product.name}';
      }),
    ));
  }

  Future<void> _lookup(String code) async {
    final p = await ref.read(productRepositoryProvider).findSellableMatch(code);
    if (!mounted) return;
    if (p == null) {
      setState(() => _found = null);
      final add = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Product not found.'),
          content: Text('No product has the barcode\n${code.trim()}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add New Product')),
          ],
        ),
      );
      if (add == true && mounted) {
        await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ProductFormScreen(initialBarcode: code.trim())));
      }
      return;
    }
    setState(() => _found = p);
  }

  @override
  Widget build(BuildContext context) {
    final match = _found;
    final p = match?.product;
    final pack = match?.pack;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        FilledButton.icon(
          icon: const Icon(Icons.qr_code_scanner, size: 28),
          label: const Text('Open camera scanner'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
          onPressed: _scan,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _manual,
          decoration: InputDecoration(
            labelText: 'Type or scan with an external scanner',
            suffixIcon: IconButton(
              icon: const Icon(Icons.search),
              onPressed: () {
                if (_manual.text.trim().isNotEmpty) _lookup(_manual.text);
              },
            ),
          ),
          onSubmitted: (v) {
            if (v.trim().isNotEmpty) _lookup(v);
            _manual.clear();
          },
        ),
        const SizedBox(height: 20),
        if (p != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  ProductThumb(name: p.name, imagePath: p.imagePath, size: 64),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.name,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      Text(pack == null ? (p.barcode ?? 'no barcode') : '${pack.name} · ${pack.barcode ?? ''}'),
                    ]),
                  ),
                ]),
                const SizedBox(height: 12),
                Text(Money.format(pack?.sellCents ?? p.sellCents),
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                Text('In stock: ${Qty.format(p.stockMilli)} ${ProductUnits.abbr(p.unit)}'),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.add_shopping_cart),
                      label: const Text('Add to cart'),
                      onPressed: () => addProductToCart(context, ref, p,
                          pack: pack, askPack: pack == null),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ProductFormScreen(product: p))),
                    ),
                  ),
                ]),
              ]),
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Scan a barcode to see the product, its price and its stock.',
                textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
