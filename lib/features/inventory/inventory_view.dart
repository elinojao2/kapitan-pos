import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/inventory_types.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../repositories/inventory_repository.dart';
import '../../repositories/product_repository.dart';
import '../../shared/product_thumb.dart';
import 'adjust_stock_screen.dart';
import 'product_picker_screen.dart';
import 'receive_stock_screen.dart';
import 'stock_count_screen.dart';

/// Inventory home: stock levels with value, alerts (low / out / expiry) and
/// the full stock history.
class InventoryView extends ConsumerWidget {
  const InventoryView({super.key});

  Future<void> _adjustPick(BuildContext context) async {
    final m = await Navigator.of(context).push<SellableMatch>(MaterialPageRoute(
        builder: (_) => const ProductPickerScreen(title: 'Product to adjust')));
    if (m != null && context.mounted) {
      await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => AdjustStockScreen(product: m.product)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(children: [
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.move_to_inbox_outlined),
                label: const Text('Receive'),
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ReceiveStockScreen())),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.tune),
                label: const Text('Adjust'),
                onPressed: () => _adjustPick(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Count'),
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const StockCountScreen())),
              ),
            ),
          ]),
        ),
        const TabBar(tabs: [
          Tab(text: 'Stock'),
          Tab(text: 'Alerts'),
          Tab(text: 'History'),
        ]),
        const Expanded(
          child: TabBarView(children: [
            _StockTab(),
            _AlertsTab(),
            _HistoryTab(),
          ]),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- stock tab

class _StockTab extends ConsumerStatefulWidget {
  const _StockTab();

  @override
  ConsumerState<_StockTab> createState() => _StockTabState();
}

class _StockTabState extends ConsumerState<_StockTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider(ProductFilter(query: _query, limit: 1000)));
    final scheme = Theme.of(context).colorScheme;
    return Column(children: [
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
          data: (list) {
            if (list.isEmpty) {
              return const Center(child: Text('No products yet.'));
            }
            var value = 0;
            for (final p in list) {
              if (p.stockMilli > 0) value += (p.costCents * p.stockMilli + 500) ~/ 1000;
            }
            return Column(children: [
              Container(
                width: double.infinity,
                color: scheme.primaryContainer,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('${list.length} product(s)'),
                  Text('Value at cost: ${Money.format(value)}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.only(bottom: 110),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final p = list[i];
                    final level = StockRules.level(p);
                    final color = level == StockLevel.out
                        ? scheme.error
                        : level == StockLevel.low
                            ? Colors.orange.shade800
                            : null;
                    return ListTile(
                      leading: ProductThumb(name: p.name, imagePath: p.imagePath),
                      title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                          'Cost ${Money.format(p.costCents)} · Value ${Money.format(p.stockMilli > 0 ? (p.costCents * p.stockMilli + 500) ~/ 1000 : 0)}'),
                      trailing: Text(
                          '${Qty.format(p.stockMilli)} ${ProductUnits.abbr(p.unit)}',
                          style: TextStyle(fontWeight: FontWeight.w800, color: color)),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => AdjustStockScreen(product: p))),
                    );
                  },
                ),
              ),
            ]);
          },
        ),
      ),
    ]);
  }
}

// --------------------------------------------------------------- alerts tab

class _AlertsTab extends ConsumerWidget {
  const _AlertsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(productsProvider(const ProductFilter(limit: 20000)));
    final warn = ref.watch(prefsValueProvider).expiryWarnDays;
    final scheme = Theme.of(context).colorScheme;
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final fmt = DateFormat('MMM d, y');

    return products.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text('Could not load products.')),
      data: (list) {
        final out = list.where((p) => StockRules.level(p) == StockLevel.out).toList();
        final low = list.where((p) => StockRules.level(p) == StockLevel.low).toList();
        final expired = list
            .where((p) => p.stockMilli > 0 && StockRules.expiry(p, today, warn) == ExpiryState.expired)
            .toList();
        final soon = list
            .where((p) => p.stockMilli > 0 && StockRules.expiry(p, today, warn) == ExpiryState.soon)
            .toList()
          ..sort((a, b) => a.expirationDate!.compareTo(b.expirationDate!));

        if (out.isEmpty && low.isEmpty && expired.isEmpty && soon.isEmpty) {
          return const Center(
              child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('All good. Nothing is low, out of stock or about to expire.',
                textAlign: TextAlign.center),
          ));
        }

        Widget section(String title, Color color, List<Product> items,
                String Function(Product) trailing) =>
            items.isEmpty
                ? const SizedBox.shrink()
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                      child: Text('$title (${items.length})',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15, color: color)),
                    ),
                    for (final p in items)
                      ListTile(
                        dense: true,
                        title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Text(trailing(p),
                            style: TextStyle(fontWeight: FontWeight.w700, color: color)),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => AdjustStockScreen(
                                product: p,
                                initialType: StockRules.expiry(p, today, warn) ==
                                        ExpiryState.expired
                                    ? MovementTypes.expired
                                    : null))),
                      ),
                  ]);

        return ListView(padding: const EdgeInsets.only(bottom: 110), children: [
          section('Expired, still in stock', scheme.error, expired,
              (p) => '${fmt.format(p.expirationDate!)} · ${Qty.format(p.stockMilli)} ${ProductUnits.abbr(p.unit)}'),
          section('Expiring within $warn days', Colors.deepOrange.shade700, soon,
              (p) => '${fmt.format(p.expirationDate!)} · ${Qty.format(p.stockMilli)} ${ProductUnits.abbr(p.unit)}'),
          section('Out of stock', scheme.error, out, (p) => '0 ${ProductUnits.abbr(p.unit)}'),
          section('Low stock', Colors.orange.shade800, low,
              (p) => '${Qty.format(p.stockMilli)} / min ${Qty.format(p.minStockMilli)}'),
        ]);
      },
    );
  }
}

// -------------------------------------------------------------- history tab

class _HistoryTab extends ConsumerStatefulWidget {
  const _HistoryTab();

  @override
  ConsumerState<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends ConsumerState<_HistoryTab> {
  String _query = '';
  String? _type;

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(movementsProvider(MovementFilter(query: _query, type: _type)));
    final scheme = Theme.of(context).colorScheme;
    final fmt = DateFormat('MMM d, h:mm a');
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: TextField(
          decoration: const InputDecoration(
              hintText: 'Search product or reason',
              prefixIcon: Icon(Icons.search),
              isDense: true),
          onChanged: (v) => setState(() => _query = v),
        ),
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
                selected: _type == null,
                onSelected: (_) => setState(() => _type = null),
              ),
            ),
            for (final t in MovementTypes.labels.keys)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(MovementTypes.label(t)),
                  selected: _type == t,
                  onSelected: (_) => setState(() => _type = t),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: rows.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: Text('Could not load history.')),
          data: (list) => list.isEmpty
              ? const Center(child: Text('No stock movements yet.'))
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 110),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = list[i];
                    final m = r.movement;
                    final plus = m.qtyMilli > 0;
                    return ListTile(
                      dense: true,
                      title: Text(r.productName,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                          '${MovementTypes.label(m.type)} · ${fmt.format(m.createdAt)}'
                          '${r.userName.isEmpty ? '' : ' · ${r.userName}'}'
                          '${m.reason.isEmpty ? '' : '\n${m.reason}'}'),
                      isThreeLine: m.reason.isNotEmpty,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${plus ? '+' : ''}${Qty.format(m.qtyMilli)}',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  color: plus ? Colors.green.shade700 : scheme.error)),
                          Text('${Qty.format(m.previousMilli)} → ${Qty.format(m.newMilli)}',
                              style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    ]);
  }
}
