import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../repositories/product_repository.dart';
import '../../services/inventory/inventory_service.dart';

/// Physical stock count. Type what you counted; only the differences are
/// applied, each as a "Stock count correction" in the history.
class StockCountScreen extends ConsumerStatefulWidget {
  const StockCountScreen({super.key});

  @override
  ConsumerState<StockCountScreen> createState() => _StockCountScreenState();
}

class _StockCountScreenState extends ConsumerState<StockCountScreen> {
  final Map<int, int> _counted = {};
  final _note = TextEditingController();
  String _query = '';
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    if (_busy || _counted.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apply stock count?'),
        content: Text(
            'Stock for ${_counted.length} product(s) will be set to the counted numbers. '
            'Each change is saved in the stock history.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apply')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final n = await ref.read(inventoryServiceProvider).applyCount(_counted,
          userId: ref.read(sessionProvider).user?.id, note: _note.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(n == 0 ? 'Everything matched. No changes.' : '$n correction(s) saved.')));
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not save the count. Nothing was changed.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider(ProductFilter(query: _query, limit: 500)));
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Stock count')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(
                hintText: 'Search product', prefixIcon: Icon(Icons.search), isDense: true),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: products.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const Center(child: Text('Could not load products.')),
            data: (list) => ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final p = list[i];
                final decimal = ProductUnits.allowsDecimal(p.unit);
                final c = _counted[p.id];
                final diff = c == null ? null : c - p.stockMilli;
                return ListTile(
                  title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                      'System: ${Qty.format(p.stockMilli)} ${ProductUnits.abbr(p.unit)}'
                      '${diff == null || diff == 0 ? '' : '   Difference: ${diff > 0 ? '+' : ''}${Qty.format(diff)}'}',
                      style: TextStyle(
                          color: diff == null || diff == 0 ? null : (diff < 0 ? scheme.error : Colors.green.shade700))),
                  trailing: SizedBox(
                    width: 96,
                    child: TextFormField(
                      key: ValueKey('count-${p.id}'),
                      initialValue: c == null ? '' : Qty.format(c),
                      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(hintText: 'Counted', isDense: true),
                      onChanged: (v) {
                        final q = Qty.parse(v, allowDecimal: decimal);
                        setState(() {
                          if (v.trim().isEmpty || q == null) {
                            _counted.remove(p.id);
                          } else {
                            _counted[p.id] = q;
                          }
                        });
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: _note,
                decoration: const InputDecoration(
                    labelText: 'Count note (optional)', isDense: true),
              ),
              const SizedBox(height: 8),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: (_busy || _counted.isEmpty) ? null : _apply,
                child: Text(_counted.isEmpty
                    ? 'Enter counted quantities'
                    : 'Apply count (${_counted.length} product(s))'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
