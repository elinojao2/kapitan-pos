import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapitan_pos/core/constants.dart';
import 'package:kapitan_pos/core/inventory_types.dart';
import 'package:kapitan_pos/database/app_database.dart';
import 'package:kapitan_pos/repositories/inventory_repository.dart';
import 'package:kapitan_pos/repositories/product_repository.dart';
import 'package:kapitan_pos/repositories/sales_repository.dart';
import 'package:kapitan_pos/services/inventory/inventory_service.dart';
import 'package:kapitan_pos/services/pos/cart.dart';
import 'package:kapitan_pos/services/pos/checkout_service.dart';

void main() {
  late AppDatabase db;
  late ProductRepository products;
  late InventoryService inv;
  late CheckoutService checkout;
  var n = 0;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    products = ProductRepository(db);
    inv = InventoryService(db);
    checkout = CheckoutService(db);
    n = 0;
  });
  tearDown(() => db.close());

  Future<Product> coke({int stock = 48, String? barcode = '4800001'}) =>
      products.create(ProductInput(
        name: 'Coke 1L',
        barcode: barcode,
        sellCents: 3000,
        costCents: 2500,
        stockMilli: stock * 1000,
        unit: 'Bottle',
      ));

  Future<ProductPackaging> caseOf24(Product p, {String? barcode = '9900001'}) =>
      products.createPackaging(
          p.id,
          PackagingInput(
              name: 'Case of 24',
              perPackMilli: 24000,
              sellCents: 69000,
              barcode: barcode));

  CheckoutRequest req(Cart cart, {int received = 1000000}) => CheckoutRequest(
        txnUuid: 'txn-${n++}',
        cart: cart,
        paymentMethod: 'Cash',
        receivedCents: received,
        cashierId: null,
        cashierName: 'Admin',
      );

  Future<Product> fresh(Product p) async => (await products.getById(p.id))!;

  group('StockRules', () {
    late Product base;
    setUp(() async {
      base = await products.create(const ProductInput(name: 'x', sellCents: 100));
    });
    Product mk(int stock, int min, DateTime? exp) => base.copyWith(
        stockMilli: stock, minStockMilli: min, expirationDate: Value(exp));

    test('out, low and ok', () {
      expect(StockRules.level(mk(0, 5000, null)), StockLevel.out);
      expect(StockRules.level(mk(5000, 5000, null)), StockLevel.low);
      expect(StockRules.level(mk(5001, 5000, null)), StockLevel.ok);
      expect(StockRules.level(mk(1000, 0, null)), StockLevel.ok);
    });

    test('expiry: today is still "soon", yesterday is expired', () {
      final today = DateTime(2026, 6, 15);
      expect(StockRules.expiry(mk(1, 0, DateTime(2026, 6, 14)), today, 30),
          ExpiryState.expired);
      expect(StockRules.expiry(mk(1, 0, DateTime(2026, 6, 15)), today, 30),
          ExpiryState.soon);
      expect(StockRules.expiry(mk(1, 0, DateTime(2026, 7, 15)), today, 30),
          ExpiryState.soon);
      expect(StockRules.expiry(mk(1, 0, DateTime(2026, 7, 16)), today, 30),
          ExpiryState.ok);
      expect(StockRules.expiry(mk(1, 0, null), today, 30), ExpiryState.none);
    });
  });

  group('Receiving stock', () {
    test('adds stock, updates cost, writes receipt, item and movement', () async {
      final p = await coke(stock: 10);
      final r = await inv.receiveStock(
        lines: [ReceiveLine(product: p, qtyMilli: 5000, unitCostCents: 2600)],
        supplier: 'Mang Tonyo',
        reference: 'DR-1',
      );
      final after = await fresh(p);
      expect(after.stockMilli, 15000);
      expect(after.costCents, 2600);
      expect(r.totalCostCents, 13000);
      final items = await db.select(db.stockReceiptItems).get();
      expect(items.single.baseQtyMilli, 5000);
      final m = (await db.select(db.inventoryMovements).get())
          .where((x) => x.type == MovementTypes.received)
          .single;
      expect(m.qtyMilli, 5000);
      expect(m.previousMilli, 10000);
      expect(m.newMilli, 15000);
      expect(m.receiptId, r.id);
    });

    test('receiving a case converts to base units and per-unit cost', () async {
      final p = await coke(stock: 0);
      final k = await caseOf24(p);
      await inv.receiveStock(
          lines: [ReceiveLine(product: p, pack: k, qtyMilli: 2000, unitCostCents: 57600)]);
      final after = await fresh(p);
      expect(after.stockMilli, 48000, reason: '2 cases x 24');
      expect(after.costCents, 2400, reason: '576.00 / 24 = 24.00 each');
    });

    test('updateCost false keeps the old cost; expiry replaces', () async {
      final p = await coke(stock: 1);
      final d = DateTime(2027, 1, 31);
      await inv.receiveStock(
        lines: [ReceiveLine(product: p, qtyMilli: 1000, unitCostCents: 9999, expiry: d)],
        updateCost: false,
      );
      final after = await fresh(p);
      expect(after.costCents, 2500);
      expect(after.expirationDate, d);
    });

    test('empty receipt is refused', () async {
      expect(() => inv.receiveStock(lines: const []),
          throwsA(isA<InventoryException>()));
    });
  });

  group('Adjustments', () {
    test('damaged removes stock and keeps a movement', () async {
      final p = await coke(stock: 10);
      final m = await inv.adjust(
          productId: p.id, type: MovementTypes.damaged, qtyMilli: -2000, reason: 'dropped');
      expect(m.previousMilli, 10000);
      expect(m.newMilli, 8000);
      expect((await fresh(p)).stockMilli, 8000);
    });

    test('direction rules are enforced', () async {
      final p = await coke(stock: 10);
      expect(() => inv.adjust(productId: p.id, type: MovementTypes.damaged, qtyMilli: 1000),
          throwsA(isA<InventoryException>()));
      expect(() => inv.adjust(productId: p.id, type: MovementTypes.customerReturn, qtyMilli: -1000),
          throwsA(isA<InventoryException>()));
      expect(() => inv.adjust(productId: p.id, type: MovementTypes.sale, qtyMilli: -1000),
          throwsA(isA<InventoryException>()), reason: 'sale is not adjustable by hand');
    });

    test('manual adjustment needs a reason', () async {
      final p = await coke(stock: 10);
      expect(() => inv.adjust(productId: p.id, type: MovementTypes.manual, qtyMilli: 1000),
          throwsA(isA<InventoryException>()));
      await inv.adjust(
          productId: p.id, type: MovementTypes.manual, qtyMilli: 1000, reason: 'found one');
      expect((await fresh(p)).stockMilli, 11000);
    });

    test('negative stock is blocked unless the setting allows it', () async {
      final p = await coke(stock: 1);
      expect(() => inv.adjust(productId: p.id, type: MovementTypes.lost, qtyMilli: -2000),
          throwsA(isA<InventoryException>()));
      expect((await fresh(p)).stockMilli, 1000, reason: 'nothing changed');
      await db.into(db.appSettings).insertOnConflictUpdate(AppSettingsCompanion.insert(
          settingKey: SettingKeys.allowNegativeStock, settingValue: 'true'));
      await inv.adjust(productId: p.id, type: MovementTypes.lost, qtyMilli: -2000);
      expect((await fresh(p)).stockMilli, -1000);
    });
  });

  group('Stock count', () {
    test('only differences get a correction', () async {
      final a = await coke(stock: 10);
      final b = await products.create(
          const ProductInput(name: 'Noodles', sellCents: 1500, stockMilli: 5000));
      final changed = await inv.applyCount({a.id: 10000, b.id: 4000});
      expect(changed, 1);
      expect((await fresh(b)).stockMilli, 4000);
      final moves = (await db.select(db.inventoryMovements).get())
          .where((m) => m.type == MovementTypes.countCorrection)
          .toList();
      expect(moves.single.qtyMilli, -1000);
    });

    test('negative counts are refused', () async {
      final a = await coke(stock: 10);
      expect(() => inv.applyCount({a.id: -1}), throwsA(isA<InventoryException>()));
    });
  });

  group('Packages', () {
    test('selling 1 case deducts 24 bottles and snapshots the pack', () async {
      final p = await coke(stock: 48);
      final k = await caseOf24(p);
      final cart = Cart(lines: [Cart.lineFor(p, 1000, pack: k)]);
      expect(cart.lines.single.grossCents, 69000);
      final sale = await checkout.checkout(req(cart));
      expect((await fresh(p)).stockMilli, 24000);
      final item = (await db.select(db.saleItems).get()).single;
      expect(item.saleId, sale.id);
      expect(item.packName, 'Case of 24');
      expect(item.baseQtyMilli, 24000);
      final m = (await db.select(db.inventoryMovements).get())
          .where((x) => x.type == MovementTypes.sale)
          .single;
      expect(m.qtyMilli, -24000);
    });

    test('singles and a case of the same product share one stock pool', () async {
      final p = await coke(stock: 30);
      final k = await caseOf24(p);
      final cart = Cart(lines: [
        Cart.lineFor(p, 1000, pack: k),
        Cart.lineFor(p, 7000),
      ]);
      // 24 + 7 = 31 > 30
      expect(() => checkout.checkout(req(cart)), throwsA(anything));
      expect((await fresh(p)).stockMilli, 30000, reason: 'rolled back');
      final ok = Cart(lines: [Cart.lineFor(p, 1000, pack: k), Cart.lineFor(p, 6000)]);
      await checkout.checkout(req(ok));
      expect((await fresh(p)).stockMilli, 0);
    });

    test('cart lines are keyed per product and package', () async {
      final p = await coke(stock: 100);
      final k = await caseOf24(p);
      final single = Cart.lineFor(p, 1000);
      final pack = Cart.lineFor(p, 1000, pack: k);
      expect(single.key, isNot(pack.key));
      expect(Cart(lines: [single, pack]).baseQtyFor(p.id), 25000);
    });

    test('a package barcode finds the product and the pack', () async {
      final p = await coke();
      final k = await caseOf24(p);
      final m = await products.findSellableMatch('9900001');
      expect(m!.product.id, p.id);
      expect(m.pack!.id, k.id);
      final single = await products.findSellableMatch('4800001');
      expect(single!.pack, isNull);
      expect(await products.findSellableMatch('0000'), isNull);
    });

    test('a barcode cannot be used by a product and a package', () async {
      final p = await coke();
      await caseOf24(p);
      expect(() => products.create(const ProductInput(
              name: 'Other', sellCents: 100, barcode: '9900001')),
          throwsA(isA<DuplicateBarcodeException>()));
      expect(() => products.createPackaging(
              p.id,
              const PackagingInput(
                  name: 'Pack of 6', perPackMilli: 6000, sellCents: 1, barcode: '4800001')),
          throwsA(isA<DuplicateBarcodeException>()));
    });

    test('archived packages are not sellable by barcode', () async {
      final p = await coke();
      final k = await caseOf24(p);
      await products.setPackagingArchived(k.id, true);
      expect(await products.findSellableMatch('9900001'), isNull);
    });
  });

  group('Dashboard expiry counts', () {
    test('counts soon and expired, only for products with stock', () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      Future<void> add(String name, int stock, DateTime? exp) async {
        await products.create(ProductInput(
            name: name, sellCents: 100, stockMilli: stock, expirationDate: exp));
      }

      await add('expired', 1000, today.subtract(const Duration(days: 3)));
      await add('expired no stock', 0, today.subtract(const Duration(days: 3)));
      await add('soon', 1000, today.add(const Duration(days: 10)));
      await add('later', 1000, today.add(const Duration(days: 200)));
      await add('none', 1000, null);
      final s = await SalesRepository(db).statsFor(today, expiryWarnDays: 30);
      expect(s.expiredCount, 1);
      expect(s.expiringCount, 1);
    });
  });

  group('History query', () {
    test('filters by type and shows newest first', () async {
      final p = await coke(stock: 10);
      await inv.adjust(productId: p.id, type: MovementTypes.lost, qtyMilli: -1000);
      await inv.adjust(productId: p.id, type: MovementTypes.damaged, qtyMilli: -1000);
      final repo = InventoryRepository(db);
      final all = await repo.watchMovements(const MovementFilter()).first;
      expect(all.first.movement.type, MovementTypes.damaged);
      final lost = await repo
          .watchMovements(const MovementFilter(type: MovementTypes.lost))
          .first;
      expect(lost.length, 1);
    });
  });

  group('Migration to v3', () {
    test('v2 database keeps its rows and gets the new columns and tables', () async {
      final old = AppDatabase(NativeDatabase.memory(setup: (raw) {
        raw.execute('CREATE TABLE products (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, name TEXT NOT NULL, sku TEXT NULL, sell_cents INTEGER NOT NULL)');
        raw.execute('CREATE TABLE sales (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, created_at INTEGER NOT NULL DEFAULT 0)');
        raw.execute('CREATE TABLE sale_items (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, sale_id INTEGER NOT NULL, product_id INTEGER NOT NULL)');
        raw.execute('CREATE TABLE inventory_movements (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, product_id INTEGER NOT NULL, created_at INTEGER NOT NULL DEFAULT 0)');
        raw.execute('CREATE TABLE audit_logs (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, created_at INTEGER NOT NULL DEFAULT 0)');
        raw.execute("INSERT INTO products (name, sell_cents) VALUES ('Old item', 500)");
        raw.execute('INSERT INTO sale_items (sale_id, product_id) VALUES (1, 1)');
        raw.execute('PRAGMA user_version = 2');
      }));
      addTearDown(old.close);

      Future<Set<String>> cols(String t) async => (await old
              .customSelect('PRAGMA table_info($t)')
              .get())
          .map((r) => r.read<String>('name'))
          .toSet();

      expect(await cols('sale_items'),
          containsAll(['pack_name', 'packaging_id', 'base_qty_milli']));
      expect(await cols('inventory_movements'), contains('receipt_id'));
      for (final t in ['product_packagings', 'stock_receipts', 'stock_receipt_items']) {
        expect(await cols(t), isNotEmpty, reason: t);
      }
      final row = await old.customSelect('SELECT pack_name, base_qty_milli FROM sale_items').getSingle();
      expect(row.read<String>('pack_name'), '');
      expect(row.read<int>('base_qty_milli'), 0);
    });
  });
}
