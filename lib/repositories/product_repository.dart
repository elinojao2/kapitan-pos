import 'package:drift/drift.dart';

import '../database/app_database.dart';

class DuplicateBarcodeException implements Exception {
  const DuplicateBarcodeException(this.barcode, this.productName);
  final String barcode;
  final String productName;
  @override
  String toString() =>
      'Barcode $barcode is already used by "$productName".';
}

class ProductInput {
  const ProductInput({
    required this.name,
    required this.sellCents,
    this.barcode,
    this.sku = '',
    this.categoryId,
    this.brand = '',
    this.description = '',
    this.imagePath,
    this.unit = 'Piece',
    this.costCents = 0,
    this.wholesaleCents,
    this.stockMilli = 0,
    this.minStockMilli = 0,
    this.expirationDate,
  });

  final String name;
  final int sellCents;
  final String? barcode;
  final String sku;
  final int? categoryId;
  final String brand, description;
  final String? imagePath;
  final String unit;
  final int costCents;
  final int? wholesaleCents;
  final int stockMilli, minStockMilli;
  final DateTime? expirationDate;

  String? get cleanBarcode {
    final b = barcode?.trim();
    return (b == null || b.isEmpty) ? null : b;
  }
}

/// Query used by the product list and the POS catalog.
class ProductFilter {
  const ProductFilter({
    this.query = '',
    this.categoryId,
    this.includeArchived = false,
    this.limit = 300,
  });
  final String query;
  final int? categoryId;
  final bool includeArchived;
  final int limit;

  @override
  bool operator ==(Object other) =>
      other is ProductFilter &&
      other.query == query &&
      other.categoryId == categoryId &&
      other.includeArchived == includeArchived &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(query, categoryId, includeArchived, limit);
}

class ProductRepository {
  ProductRepository(this._db);
  final AppDatabase _db;

  SimpleSelectStatement<$ProductsTable, Product> _filtered(ProductFilter f) {
    final q = _db.select(_db.products);
    q.where((p) {
      Expression<bool> cond = const Constant(true);
      if (!f.includeArchived) cond = cond & p.isArchived.equals(false);
      if (f.categoryId != null) cond = cond & p.categoryId.equals(f.categoryId!);
      final text = f.query.trim();
      if (text.isNotEmpty) {
        final like = '%$text%';
        cond = cond &
            (p.name.like(like) |
                p.barcode.like(like) |
                p.sku.like(like) |
                p.brand.like(like));
      }
      return cond;
    });
    q.orderBy([(p) => OrderingTerm.asc(p.name)]);
    q.limit(f.limit);
    return q;
  }

  Stream<List<Product>> watch(ProductFilter f) => _filtered(f).watch();

  Future<Product?> getById(int id) =>
      (_db.select(_db.products)..where((p) => p.id.equals(id))).getSingleOrNull();

  /// Exact barcode match (includes archived, so duplicates are detected).
  Future<Product?> findByBarcode(String barcode) => (_db.select(_db.products)
        ..where((p) => p.barcode.equals(barcode.trim())))
      .getSingleOrNull();

  /// For the cashier: exact barcode or SKU among products that can be sold.
  Future<Product?> findSellable(String code) async {
    final c = code.trim();
    if (c.isEmpty) return null;
    final byBarcode = await (_db.select(_db.products)
          ..where((p) => p.barcode.equals(c) & p.isArchived.equals(false)))
        .getSingleOrNull();
    if (byBarcode != null) return byBarcode;
    final bySku = await (_db.select(_db.products)
          ..where((p) => p.sku.equals(c) & p.isArchived.equals(false))
          ..limit(1))
        .get();
    return bySku.isEmpty ? null : bySku.first;
  }

  Future<void> _checkBarcode(String? barcode, {int? exceptId}) async {
    if (barcode == null) return;
    final existing = await findByBarcode(barcode);
    if (existing != null && existing.id != exceptId) {
      throw DuplicateBarcodeException(barcode, existing.name);
    }
  }

  ProductsCompanion _companion(ProductInput i) => ProductsCompanion(
        name: Value(i.name.trim()),
        barcode: Value(i.cleanBarcode),
        sku: Value(i.sku.trim()),
        categoryId: Value(i.categoryId),
        brand: Value(i.brand.trim()),
        description: Value(i.description.trim()),
        imagePath: Value(i.imagePath),
        unit: Value(i.unit),
        costCents: Value(i.costCents),
        sellCents: Value(i.sellCents),
        wholesaleCents: Value(i.wholesaleCents),
        stockMilli: Value(i.stockMilli),
        minStockMilli: Value(i.minStockMilli),
        expirationDate: Value(i.expirationDate),
      );

  /// Creates the product and, if it starts with stock, an "initial stock"
  /// movement, in one transaction.
  Future<Product> create(ProductInput input, {int? userId}) {
    return _db.transaction(() async {
      await _checkBarcode(input.cleanBarcode);
      final id = await _db.into(_db.products).insert(_companion(input));
      if (input.stockMilli != 0) {
        await _db.into(_db.inventoryMovements).insert(
              InventoryMovementsCompanion.insert(
                productId: id,
                type: 'initial_stock',
                qtyMilli: input.stockMilli,
                previousMilli: 0,
                newMilli: input.stockMilli,
                userId: Value(userId),
                reason: const Value('Initial stock'),
              ),
            );
      }
      return (await getById(id))!;
    });
  }

  /// Updates the product. If the stock number was changed in the form, the
  /// difference is recorded as a manual-adjustment movement (the full
  /// adjustment screen with reasons arrives in Stage 3).
  Future<Product> update(int id, ProductInput input, {int? userId}) {
    return _db.transaction(() async {
      final current = await getById(id);
      if (current == null) throw StateError('Product not found');
      await _checkBarcode(input.cleanBarcode, exceptId: id);
      await (_db.update(_db.products)..where((p) => p.id.equals(id))).write(
          _companion(input).copyWith(updatedAt: Value(DateTime.now())));
      if (input.stockMilli != current.stockMilli) {
        await _db.into(_db.inventoryMovements).insert(
              InventoryMovementsCompanion.insert(
                productId: id,
                type: 'manual_adjustment',
                qtyMilli: input.stockMilli - current.stockMilli,
                previousMilli: current.stockMilli,
                newMilli: input.stockMilli,
                userId: Value(userId),
                reason: const Value('Edited in product form'),
              ),
            );
      }
      return (await getById(id))!;
    });
  }

  /// Products with sales history are archived, never deleted.
  Future<void> setArchived(int id, bool archived) =>
      (_db.update(_db.products)..where((p) => p.id.equals(id))).write(
          ProductsCompanion(
              isArchived: Value(archived), updatedAt: Value(DateTime.now())));
}
