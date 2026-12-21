import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../repositories/product_repository.dart';
import '../../shared/product_thumb.dart';
import '../scanner/scanner_screen.dart';

/// Pick a product by searching, typing/scanning a barcode, or the camera.
/// Pops with a [SellableMatch] (a package barcode also returns its package).
class ProductPickerScreen extends ConsumerStatefulWidget {
  const ProductPickerScreen({super.key, this.title = 'Choose product'});
  final String title;

  @override
  ConsumerState<ProductPickerScreen> createState() => _ProductPickerScreenState();
}

class _ProductPickerScreenState extends ConsumerState<ProductPickerScreen> {
  final _c = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _byCode(String code) async {
    final m = await ref.read(productRepositoryProvider).findSellableMatch(code);
    if (!mounted) return;
    if (m != null) {
      Navigator.of(context).pop(m);
    } else if (code.trim().isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No product with code "${code.trim()}".')));
    }
  }

  Future<void> _camera() async {
    final code = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const ScannerScreen.rawCode()));
    if (code != null) await _byCode(code);
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(productsProvider(ProductFilter(query: _query, limit: 100)));
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _c,
                autofocus: true,
                decoration: const InputDecoration(
                    hintText: 'Search or scan barcode',
                    prefixIcon: Icon(Icons.search),
                    isDense: true),
                onChanged: (v) => setState(() => _query = v),
                onSubmitted: (v) {
                  if (v.trim().isNotEmpty) _byCode(v);
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
                tooltip: 'Scan with camera',
                icon: const Icon(Icons.qr_code_scanner),
                onPressed: _camera),
          ]),
        ),
        Expanded(
          child: results.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const Center(child: Text('Could not load products.')),
            data: (list) => list.isEmpty
                ? const Center(child: Text('No products found.'))
                : ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final p = list[i];
                      return ListTile(
                        leading: ProductThumb(name: p.name, imagePath: p.imagePath),
                        title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                            '${Money.format(p.sellCents)} · stock ${Qty.format(p.stockMilli)} ${ProductUnits.abbr(p.unit)}'),
                        onTap: () => Navigator.of(context).pop(SellableMatch(p, null)),
                      );
                    },
                  ),
          ),
        ),
      ]),
    );
  }
}
