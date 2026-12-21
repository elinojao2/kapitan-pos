import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../repositories/product_repository.dart';
import '../scanner/scanner_screen.dart';

const List<String> _packUnits = ['Case', 'Pack', 'Box', 'Dozen', 'Tray', 'Bag'];

/// Sell a product by the case, pack or box too. Example:
/// 1 Case = 24 bottles, ₱720, own barcode. Selling 1 case takes 24 bottles
/// out of stock.
class PackagingScreen extends ConsumerWidget {
  const PackagingScreen({super.key, required this.product});
  final Product product;

  Future<void> _edit(BuildContext context, WidgetRef ref, ProductPackaging? k) async {
    final name = TextEditingController(text: k?.name ?? '');
    final per = TextEditingController(text: k == null ? '' : Qty.format(k.perPackMilli));
    final sell = TextEditingController(
        text: k == null ? '' : Money.format(k.sellCents, symbol: '').replaceAll(',', ''));
    final cost = TextEditingController(
        text: k?.costCents == null ? '' : Money.format(k!.costCents!, symbol: '').replaceAll(',', ''));
    final barcode = TextEditingController(text: k?.barcode ?? '');
    var unit = k?.unit ?? 'Case';
    String? error;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(k == null ? 'Add package' : 'Edit package'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                    labelText: 'Name', hintText: 'e.g. Case of 24'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: unit,
                decoration: const InputDecoration(labelText: 'Package type'),
                items: [for (final u in _packUnits) DropdownMenuItem(value: u, child: Text(u))],
                onChanged: (v) => unit = v ?? unit,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: per,
                keyboardType: TextInputType.numberWithOptions(
                    decimal: ProductUnits.allowsDecimal(product.unit)),
                decoration: InputDecoration(
                    labelText: 'How many ${product.unit.toLowerCase()}(s) inside?'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: sell,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Selling price', prefixText: '₱ '),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: cost,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'Cost per package (optional)',
                    prefixText: '₱ ',
                    helperText: 'Empty = unit cost × units inside'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: barcode,
                decoration: InputDecoration(
                  labelText: 'Package barcode (optional)',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: () async {
                      final c = await Navigator.of(ctx).push<String>(MaterialPageRoute(
                          builder: (_) => const ScannerScreen.rawCode()));
                      if (c != null) setS(() => barcode.text = c);
                    },
                  ),
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final perMilli = Qty.parse(per.text,
                    allowDecimal: ProductUnits.allowsDecimal(product.unit));
                final sellC = Money.parse(sell.text);
                final costC = cost.text.trim().isEmpty ? null : Money.parse(cost.text);
                if (name.text.trim().isEmpty) {
                  setS(() => error = 'Give the package a name.');
                  return;
                }
                if (perMilli == null || perMilli <= 0) {
                  setS(() => error = 'Enter how many units are inside.');
                  return;
                }
                if (sellC == null || sellC <= 0) {
                  setS(() => error = 'Enter a selling price above 0.');
                  return;
                }
                if (cost.text.trim().isNotEmpty && costC == null) {
                  setS(() => error = 'Check the cost.');
                  return;
                }
                final input = PackagingInput(
                  name: name.text,
                  unit: unit,
                  perPackMilli: perMilli,
                  sellCents: sellC,
                  costCents: costC,
                  barcode: barcode.text,
                );
                try {
                  final repo = ref.read(productRepositoryProvider);
                  if (k == null) {
                    await repo.createPackaging(product.id, input);
                  } else {
                    await repo.updatePackaging(k.id, input);
                  }
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on DuplicateBarcodeException catch (e) {
                  setS(() => error = e.toString());
                } catch (_) {
                  setS(() => error = 'Could not save. Please try again.');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    for (final c in [name, per, sell, cost, barcode]) {
      c.dispose();
    }
    if (saved == true) {
      await ref.read(auditRepositoryProvider).log(
          k == null ? 'package_created' : 'package_updated',
          userId: ref.read(sessionProvider).user?.id,
          details: product.name);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packs = ref.watch(_packagingsProvider(product.id)).valueOrNull ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Packages (case, pack...)')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref, null),
        icon: const Icon(Icons.add),
        label: const Text('Add package'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
                '${product.name}\nSingle ${product.unit.toLowerCase()}: ${Money.format(product.sellCents)}\n\n'
                'Add a package to sell this product by the case or pack. '
                'Selling one package takes all the units inside it out of stock.'),
          ),
          if (packs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No packages yet.', textAlign: TextAlign.center),
            ),
          for (final k in packs)
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(k.name,
                  style: TextStyle(
                      decoration: k.isArchived ? TextDecoration.lineThrough : null)),
              subtitle: Text(
                  '${Qty.format(k.perPackMilli)} ${product.unit.toLowerCase()}(s) per ${k.unit.toLowerCase()} · ${Money.format(k.sellCents)}'
                  '${k.barcode == null ? '' : '\nBarcode ${k.barcode}'}'
                  '${k.isArchived ? '\nArchived' : ''}'),
              isThreeLine: k.barcode != null || k.isArchived,
              onTap: () => _edit(context, ref, k),
              trailing: IconButton(
                tooltip: k.isArchived ? 'Restore' : 'Archive',
                icon: Icon(k.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
                onPressed: () =>
                    ref.read(productRepositoryProvider).setPackagingArchived(k.id, !k.isArchived),
              ),
            ),
        ],
      ),
    );
  }
}

final _packagingsProvider = StreamProvider.family<List<ProductPackaging>, int>(
    (ref, id) => ref.watch(productRepositoryProvider).watchPackagings(id));
