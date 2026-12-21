import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapitan_pos/core/constants.dart';
import 'package:kapitan_pos/core/quantity.dart';
import 'package:kapitan_pos/database/app_database.dart';
import 'package:kapitan_pos/repositories/held_repository.dart';
import 'package:kapitan_pos/repositories/product_repository.dart';
import 'package:kapitan_pos/repositories/sales_repository.dart';
import 'package:kapitan_pos/services/pos/cart.dart';
import 'package:kapitan_pos/services/pos/checkout_service.dart';
import 'package:kapitan_pos/services/pos/receipt_builder.dart';

void main() {
  late AppDatabase db;
  late ProductRepository products;
  late CheckoutService checkout;
  late SalesRepository sales;
  var n = 0;
  String txn() => 'txn-${n++}';

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    products = ProductRepository(db);
    checkout = CheckoutService(db);
    sales = SalesRepository(db);
    n = 0;
  });

  tearDown(() => db.close());

  Future<Product> coke({int stock = 10, String? barcode = '4800001'}) =>
      products.create(ProductInput(
        name: 'Coca-Cola 1.5L',
        barcode: barcode,
        sellCents: 7500,
        costCents: 6000,
        stockMilli: stock * 1000,
        unit: 'Bottle',
      ));

  CheckoutRequest req(Cart cart,
          {String method = 'Cash', int received = 100000, String? id}) =>
      CheckoutRequest(
        txnUuid: id ?? txn(),
        cart: cart,
        paymentMethod: method,
        receivedCents: received,
        cashierId: null,
        cashierName: 'Admin',
      );

  group('Qty', () {
    test('format and parse use exact integers', () {
      expect(Qty.format(2000), '2');
      expect(Qty.format(1500), '1.5');
      expect(Qty.format(250), '0.25');
      expect(Qty.parse('2'), 2000);
      expect(Qty.parse('1.25'), 1250);
      expect(Qty.parse('1.5', allowDecimal: false), isNull);
      expect(Qty.parse('abc'), isNull);
      expect(Qty.parse('-1'), isNull);
    });
    test('only weight and volume units allow decimals', () {
      expect(ProductUnits.allowsDecimal('Kilogram'), isTrue);
      expect(ProductUnits.allowsDecimal('Piece'), isFalse);
    });
  });

  group('Cart maths', () {
    test('line price x quantity, with fixed and percent discounts', () async {
      final p = await coke();
      var line = Cart.lineFor(p, 2000); // 2 x 75.00
      expect(line.grossCents, 15000);
      line = line.copyWith(discount: const Discount.percent(1000)); // 10%
      expect(line.discountCents, 1500);
      expect(line.netCents, 13500);
      line = line.copyWith(discount: const Discount.fixed(99999));
      expect(line.discountCents, 15000, reason: 'never more than the line');
    });

    test('decimal quantities round half-up to the centavo', () async {
      final rice = await products.create(const ProductInput(
          name: 'Rice', sellCents: 5500, costCents: 4000, unit: 'Kilogram', stockMilli: 50000));
      final line = Cart.lineFor(rice, 1500); // 1.5 kg x 55.00
      expect(line.grossCents, 8250);
      expect(Cart.lineFor(rice, 333).grossCents, 1832); // 18.315 rounds half-up to 18.32
    });

    test('whole-sale discount applies after line discounts', () async {
      final p = await coke();
      final cart = Cart(
        lines: [Cart.lineFor(p, 2000).copyWith(discount: const Discount.fixed(1000))],
        discount: const Discount.percent(1000),
      );
      expect(cart.subtotalCents, 15000);
      expect(cart.lineDiscountsCents, 1000);
      expect(cart.cartDiscountCents, 1400); // 10% of 14000
      expect(cart.totalCents, 12600);
      expect(cart.totalDiscountCents, 2400);
    });

    test('a cart survives being held and restored as JSON', () async {
      final p = await coke();
      final cart = Cart(
          lines: [Cart.lineFor(p, 3000).copyWith(discount: const Discount.fixed(500))],
          discount: const Discount.percent(500));
      final back = Cart.fromJsonString(cart.toJsonString());
      expect(back.totalCents, cart.totalCents);
      expect(back.lines.single.qtyMilli, 3000);
    });
  });

  group('Products', () {
    test('creating with stock records an initial-stock movement', () async {
      final p = await coke(stock: 12);
      final m = await db.select(db.inventoryMovements).get();
      expect(m.single.type, 'initial_stock');
      expect(m.single.newMilli, 12000);
      expect(p.stockMilli, 12000);
    });

    test('duplicate barcodes are rejected', () async {
      await coke();
      expect(
        () => products.create(const ProductInput(
            name: 'Other', sellCents: 100, barcode: '4800001')),
        throwsA(isA<DuplicateBarcodeException>()),
      );
    });

    test('products without a barcode can coexist', () async {
      await products.create(const ProductInput(name: 'A', sellCents: 100));
      await products.create(const ProductInput(name: 'B', sellCents: 100));
      expect((await db.select(db.products).get()).length, 2);
    });

    test('editing keeps its own barcode; stock edit logs an adjustment', () async {
      final p = await coke(stock: 10);
      final updated = await products.update(
        p.id,
        const ProductInput(
            name: 'Coke', sellCents: 8000, barcode: '4800001', stockMilli: 7000),
      );
      expect(updated.sellCents, 8000);
      final moves = await (db.select(db.inventoryMovements)
            ..where((m) => m.type.equals('manual_adjustment')))
          .get();
      expect(moves.single.qtyMilli, -3000);
    });

    test('findSellable matches barcode or SKU and skips archived', () async {
      final p = await products.create(
          const ProductInput(name: 'Noodles', sellCents: 1800, barcode: '999', sku: 'LM-1'));
      expect((await products.findSellable('999'))?.id, p.id);
      expect((await products.findSellable('LM-1'))?.id, p.id);
      await products.setArchived(p.id, true);
      expect(await products.findSellable('999'), isNull);
    });

    test('default categories are seeded once', () async {
      final cats = await db.select(db.productCategories).get();
      // The seed runs on a freshly created database.
      expect(cats.length, AppDatabase.defaultCategories.length);
    });
  });

  group('Checkout', () {
    test('cash sale: totals, change, stock deducted, movement logged', () async {
      final p = await coke(stock: 10);
      final cart = Cart(lines: [Cart.lineFor(p, 2000)]);
      final sale = await checkout.checkout(req(cart, received: 20000));

      expect(sale.totalCents, 15000);
      expect(sale.changeCents, 5000);
      expect(sale.receiptNo, 'KP-000001');

      final after = await products.getById(p.id);
      expect(after!.stockMilli, 8000);

      final move = await (db.select(db.inventoryMovements)
            ..where((m) => m.type.equals('sale')))
          .getSingle();
      expect(move.qtyMilli, -2000);
      expect(move.previousMilli, 10000);
      expect(move.newMilli, 8000);
      expect(move.saleId, sale.id);
    });

    test('receipt numbers are sequential', () async {
      final p = await coke(stock: 10);
      final cart = Cart(lines: [Cart.lineFor(p, 1000)]);
      final a = await checkout.checkout(req(cart));
      final b = await checkout.checkout(req(cart));
      expect([a.receiptNo, b.receiptNo], ['KP-000001', 'KP-000002']);
    });

    test('the same transaction id never creates a second sale', () async {
      final p = await coke(stock: 10);
      final cart = Cart(lines: [Cart.lineFor(p, 1000)]);
      final a = await checkout.checkout(req(cart, id: 'same'));
      final b = await checkout.checkout(req(cart, id: 'same'));
      expect(b.id, a.id);
      expect((await db.select(db.sales).get()).length, 1);
      expect((await products.getById(p.id))!.stockMilli, 9000,
          reason: 'stock deducted only once');
    });

    test('insufficient payment is refused and nothing is saved', () async {
      final p = await coke();
      final cart = Cart(lines: [Cart.lineFor(p, 1000)]);
      await expectLater(checkout.checkout(req(cart, received: 5000)),
          throwsA(isA<CheckoutException>()));
      expect(await db.select(db.sales).get(), isEmpty);
      expect((await products.getById(p.id))!.stockMilli, 10000);
    });

    test('insufficient stock is refused; no partial deduction (atomic)', () async {
      final a = await coke(stock: 10);
      final b = await products.create(const ProductInput(
          name: 'Noodles', sellCents: 1800, costCents: 1400, stockMilli: 2000, barcode: '777'));
      final cart = Cart(lines: [Cart.lineFor(a, 3000), Cart.lineFor(b, 5000)]);
      await expectLater(checkout.checkout(req(cart)), throwsA(isA<CheckoutException>()));
      expect((await products.getById(a.id))!.stockMilli, 10000);
      expect((await products.getById(b.id))!.stockMilli, 2000);
      expect(await db.select(db.sales).get(), isEmpty);
      expect(await db.select(db.saleItems).get(), isEmpty);
    });

    test('negative stock only when the owner allows it', () async {
      final p = await coke(stock: 1);
      final cart = Cart(lines: [Cart.lineFor(p, 3000)]);
      await expectLater(checkout.checkout(req(cart)), throwsA(isA<CheckoutException>()));
      await db.into(db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
              settingKey: SettingKeys.allowNegativeStock, settingValue: 'true'));
      await checkout.checkout(req(cart));
      expect((await products.getById(p.id))!.stockMilli, -2000);
    });

    test('an empty cart cannot be charged', () async {
      await expectLater(
          checkout.checkout(req(const Cart())), throwsA(isA<CheckoutException>()));
    });

    test('e-payments are recorded as exact amount, no change', () async {
      final p = await coke();
      final sale = await checkout.checkout(
          req(Cart(lines: [Cart.lineFor(p, 1000)]), method: 'GCash', received: 0));
      expect(sale.paymentMethod, 'GCash');
      expect(sale.receivedCents, 7500);
      expect(sale.changeCents, 0);
    });

    test('old sales keep their price and cost after the product changes', () async {
      final p = await coke();
      final sale = await checkout.checkout(req(Cart(lines: [Cart.lineFor(p, 2000)])));
      await products.update(
        p.id,
        const ProductInput(
            name: 'Coke NEW', sellCents: 9900, costCents: 8800, barcode: '4800001', stockMilli: 8000),
      );
      final data = await sales.getWithItems(sale.id);
      final item = data!.items.single;
      expect(item.productName, 'Coca-Cola 1.5L');
      expect(item.unitPriceCents, 7500);
      expect(item.unitCostCents, 6000);
      expect(item.lineCostCents, 12000);
    });
  });

  group('Held transactions', () {
    test('hold then resume returns the same cart and removes the hold', () async {
      final p = await coke();
      final held = HeldRepository(db);
      final cart = Cart(lines: [Cart.lineFor(p, 2000)]);
      final id = await held.hold(cart, label: 'Aling Nena');
      final back = await held.resume(id);
      expect(back!.totalCents, cart.totalCents);
      expect(await db.select(db.heldTransactions).get(), isEmpty);
      expect(await held.resume(id), isNull);
    });
  });

  group('Receipt', () {
    test('fits 58 mm and 80 mm paper and shows key facts', () async {
      final p = await coke(stock: 20);
      final sale = await checkout.checkout(req(
          Cart(lines: [Cart.lineFor(p, 2000)], discount: const Discount.fixed(500)),
          received: 20000));
      final data = (await sales.getWithItems(sale.id))!;
      for (final w in [32, 48]) {
        final text = ReceiptBuilder.build(data, null, width: w);
        for (final line in text.split('\n')) {
          expect(line.length <= w, isTrue, reason: 'line too long for $w: "$line"');
        }
        expect(text, contains('KP-000001'));
        expect(text, contains('TOTAL:'));
        expect(text, contains('Powered by KAPITAN POS'));
        expect(text, contains('145.00'));
        expect(text, contains('55.00'), reason: 'change from 200.00');
        expect(text, contains('Change:'));
      }
    });
  });

  group('Dashboard numbers come from real rows', () {
    test('sales, profit, stock levels and payment breakdown', () async {
      final p = await coke(stock: 10);
      await products.create(const ProductInput(
          name: 'Empty', sellCents: 500, stockMilli: 0, barcode: '1'));
      await products.create(const ProductInput(
          name: 'Low', sellCents: 500, stockMilli: 2000, minStockMilli: 3000, barcode: '2'));
      await checkout.checkout(req(Cart(lines: [Cart.lineFor(p, 2000)])));
      await checkout.checkout(
          req(Cart(lines: [Cart.lineFor(p, 1000)]), method: 'GCash'));

      final now = DateTime.now();
      final s = await sales.statsFor(DateTime(now.year, now.month, now.day));
      expect(s.salesCents, 22500);
      expect(s.transactions, 2);
      expect(s.costCents, 18000);
      expect(s.grossProfitCents, 4500);
      expect(s.outOfStockCount, 1);
      expect(s.lowStockCount, 1);
      expect(s.paymentBreakdown['Cash'], 15000);
      expect(s.paymentBreakdown['GCash'], 7500);
      expect(s.topProducts.first.$1, 'Coca-Cola 1.5L');
      expect(s.last7Days.last, 22500);
    });

    test('an empty store reports zeros, not fake data', () async {
      final now = DateTime.now();
      final s = await sales.statsFor(DateTime(now.year, now.month, now.day));
      expect(s.salesCents, 0);
      expect(s.transactions, 0);
      expect(s.topProducts, isEmpty);
    });
  });

  group('Migration v1 -> v2', () {
    test('keeps existing users and adds the new tables', () async {
      final old = AppDatabase(NativeDatabase.memory(setup: (raw) {
        raw.execute('''
          CREATE TABLE users (
            id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
            username TEXT NOT NULL UNIQUE,
            display_name TEXT NOT NULL,
            role TEXT NOT NULL,
            pin_hash TEXT NOT NULL,
            pin_salt TEXT NOT NULL,
            pin_iterations INTEGER NOT NULL,
            failed_attempts INTEGER NOT NULL DEFAULT 0,
            locked_until INTEGER NULL,
            is_active INTEGER NOT NULL DEFAULT 1,
            permissions_json TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
            last_login_at INTEGER NULL
          )''');
        raw.execute('''
          CREATE TABLE audit_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
            user_id INTEGER NULL,
            action TEXT NOT NULL,
            details TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
          )''');
        raw.execute(
            "INSERT INTO users (username, display_name, role, pin_hash, pin_salt, pin_iterations) VALUES ('owner','Natoy','owner','h','s',1000)");
        raw.execute('PRAGMA user_version = 1');
      }));
      addTearDown(old.close);

      final users = await old.select(old.users).get();
      expect(users.single.displayName, 'Natoy');
      expect((await old.select(old.productCategories).get()).length, 16);
      final id = await old.into(old.products).insert(
          ProductsCompanion.insert(name: 'Test', sellCents: 100));
      expect(id, greaterThan(0));
    });
  });
}
