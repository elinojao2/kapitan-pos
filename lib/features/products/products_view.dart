import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../repositories/product_repository.dart';
import '../../shared/product_thumb.dart';
import 'categories_screen.dart';
import 'product_form_screen.dart';

class ProductsView extends ConsumerStatefulWidget {
  const ProductsView({super.key});

  @override
  ConsumerState<ProductsView> createState() => _ProductsViewState();
}

class _ProductsViewState extends ConsumerState<ProductsView> {
  String _query = '';
  int? _categoryId;
  bool _showArchived = false;

  void _open(Product? p, {Product? duplicateOf}) => Navigator.of(context).push(
      MaterialPageRoute(
          builder: (_) => ProductFormScreen(product: p, duplicateOf: duplicateOf)));

  @override
  Widget build(BuildContext context) {
    final filter = ProductFilter(
        query: _query, categoryId: _categoryId, includeArchived: _showArchived);
    final products = ref.watch(productsProvider(filter));
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const <ProductCategory>[];
    final scheme = Theme.of(context).colorScheme;

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(children: [
          Expanded(
            child: TextField(
              decoration: const InputDecoration(
                  hintText: 'Search name, barcode, SKU or brand',
                  prefixIcon: Icon(Icons.search),
                  isDense: true),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: 'Categories',
            icon: const Icon(Icons.category_outlined),
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CategoriesScreen())),
          ),
          const SizedBox(width: 4),
          IconButton.filled(
            tooltip: 'Add product',
            icon: const Icon(Icons.add),
            onPressed: () => _open(null),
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
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: FilterChip(
                label: const Text('Archived'),
                selected: _showArchived,
                onSelected: (v) => setState(() => _showArchived = v),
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
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.inventory_2_outlined, size: 56, color: scheme.outline),
                    const SizedBox(height: 8),
                    Text(_query.isEmpty && _categoryId == null
                        ? 'No products yet.'
                        : 'No products match.'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Add product'),
                      onPressed: () => _open(null),
                    ),
                  ]),
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.only(bottom: 110),
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final p = list[i];
                final out = p.stockMilli <= 0;
                final low = !out && p.minStockMilli > 0 && p.stockMilli <= p.minStockMilli;
                return ListTile(
                  leading: ProductThumb(name: p.name, imagePath: p.imagePath),
                  title: Text(p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          decoration: p.isArchived ? TextDecoration.lineThrough : null)),
                  subtitle: Text(
                      '${Money.format(p.sellCents)}  ·  ${p.barcode ?? 'no barcode'}'),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${Qty.format(p.stockMilli)} ${ProductUnits.abbr(p.unit)}',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: out
                                  ? scheme.error
                                  : low
                                      ? Colors.orange.shade800
                                      : null)),
                      if (p.isArchived)
                        const Text('Archived', style: TextStyle(fontSize: 11))
                      else if (out)
                        Text('Out of stock',
                            style: TextStyle(fontSize: 11, color: scheme.error))
                      else if (low)
                        Text('Low stock',
                            style: TextStyle(fontSize: 11, color: Colors.orange.shade800)),
                    ],
                  ),
                  onTap: () => _open(p),
                  onLongPress: () => _open(null, duplicateOf: p),
                );
              },
            );
          },
        ),
      ),
    ]);
  }
}
