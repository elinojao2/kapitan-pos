import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  StoreProfiles,
  Users,
  AppSettings,
  AuditLogs,
  ProductCategories,
  Products,
  Sales,
  SaleItems,
  InventoryMovements,
  HeldTransactions,
])
class AppDatabase extends _$AppDatabase {
  /// Production: opens the on-device SQLite file.
  /// Tests: pass `NativeDatabase.memory()`.
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'kapitan_pos'));

  /// Bump this and add a step in [migration] for every schema change.
  /// Never edit an old step - existing stores must upgrade without data loss.
  @override
  int get schemaVersion => 2;

  static const List<(String, int)> defaultCategories = [
    ('Beverages', 0xFF1E88E5),
    ('Snacks', 0xFFFB8C00),
    ('Rice', 0xFF8D6E63),
    ('Canned Goods', 0xFF6D4C41),
    ('Instant Noodles', 0xFFF4511E),
    ('Coffee', 0xFF5D4037),
    ('Milk', 0xFF90A4AE),
    ('Frozen Products', 0xFF00ACC1),
    ('Personal Care', 0xFF8E24AA),
    ('Household Supplies', 0xFF43A047),
    ('Condiments', 0xFFC0CA33),
    ('School Supplies', 0xFF3949AB),
    ('Bread', 0xFFFFB300),
    ('Cooking Ingredients', 0xFFE53935),
    ('Load and Services', 0xFF00897B),
    ('Other', 0xFF757575),
  ];

  Future<void> _seedCategories() async {
    final existing = await (select(productCategories)..limit(1)).get();
    if (existing.isNotEmpty) return;
    for (final c in defaultCategories) {
      await into(productCategories).insert(ProductCategoriesCompanion.insert(
          name: c.$1, colorValue: Value(c.$2)));
    }
  }

  Future<void> _createIndexes() async {
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_audit_created ON audit_logs (created_at)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_products_name ON products (name)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_products_sku ON products (sku)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_sales_created ON sales (created_at)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_sale_items_sale ON sale_items (sale_id)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_movements_product ON inventory_movements (product_id)');
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
          await _seedCategories();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // Order matters: parents before children (foreign keys).
            await m.createTable(productCategories);
            await m.createTable(products);
            await m.createTable(sales);
            await m.createTable(saleItems);
            await m.createTable(inventoryMovements);
            await m.createTable(heldTransactions);
            await _createIndexes();
            await _seedCategories();
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
