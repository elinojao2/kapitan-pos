import 'package:drift/drift.dart';

import '../core/inventory_types.dart';
import '../database/app_database.dart';

class SaleWithItems {
  const SaleWithItems(this.sale, this.items);
  final Sale sale;
  final List<SaleItem> items;
}

class SalesFilter {
  const SalesFilter({this.query = '', this.from, this.to, this.paymentMethod, this.limit = 200});
  final String query;
  final DateTime? from;

  /// Exclusive upper bound.
  final DateTime? to;
  final String? paymentMethod;
  final int limit;

  @override
  bool operator ==(Object o) =>
      o is SalesFilter &&
      o.query == query &&
      o.from == from &&
      o.to == to &&
      o.paymentMethod == paymentMethod &&
      o.limit == limit;

  @override
  int get hashCode => Object.hash(query, from, to, paymentMethod, limit);
}

class DashboardStats {
  const DashboardStats({
    required this.salesCents,
    required this.transactions,
    required this.costCents,
    required this.productCount,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.expiringCount,
    required this.expiredCount,
    required this.inventoryValueCents,
    required this.inventoryQtyMilli,
    required this.paymentBreakdown,
    required this.topProducts,
    required this.last7Days,
  });

  final int salesCents, transactions, costCents;
  final int productCount, lowStockCount, outOfStockCount;
  final int expiringCount, expiredCount;
  final int inventoryValueCents, inventoryQtyMilli;

  /// method -> centavos (today)
  final Map<String, int> paymentBreakdown;

  /// (name, qtyMilli) best sellers today
  final List<(String, int)> topProducts;

  /// 7 daily totals, oldest first, ending today
  final List<int> last7Days;

  int get grossProfitCents => salesCents - costCents;
}

class SalesRepository {
  SalesRepository(this._db);
  final AppDatabase _db;

  Stream<List<Sale>> watch(SalesFilter f) {
    final q = _db.select(_db.sales);
    q.where((s) {
      Expression<bool> c = const Constant(true);
      if (f.from != null) c = c & s.createdAt.isBiggerOrEqualValue(f.from!);
      if (f.to != null) c = c & s.createdAt.isSmallerThanValue(f.to!);
      if (f.paymentMethod != null) c = c & s.paymentMethod.equals(f.paymentMethod!);
      final t = f.query.trim();
      if (t.isNotEmpty) c = c & (s.receiptNo.like('%$t%') | s.cashierName.like('%$t%'));
      return c;
    });
    q.orderBy([(s) => OrderingTerm.desc(s.createdAt), (s) => OrderingTerm.desc(s.id)]);
    q.limit(f.limit);
    return q.watch();
  }

  Future<SaleWithItems?> getWithItems(int saleId) async {
    final sale = await (_db.select(_db.sales)..where((s) => s.id.equals(saleId)))
        .getSingleOrNull();
    if (sale == null) return null;
    final items = await (_db.select(_db.saleItems)
          ..where((i) => i.saleId.equals(saleId))
          ..orderBy([(i) => OrderingTerm.asc(i.id)]))
        .get();
    return SaleWithItems(sale, items);
  }

  /// Everything the dashboard shows, from real rows. [dayStart] is local
  /// midnight of the day to report on.
  Future<DashboardStats> statsFor(DateTime dayStart, {int expiryWarnDays = 30}) async {
    final dayEnd = DateTime(dayStart.year, dayStart.month, dayStart.day + 1);

    final todaySales = await (_db.select(_db.sales)
          ..where((s) =>
              s.status.equals('completed') &
              s.createdAt.isBiggerOrEqualValue(dayStart) &
              s.createdAt.isSmallerThanValue(dayEnd)))
        .get();

    var salesCents = 0;
    final payments = <String, int>{};
    for (final s in todaySales) {
      salesCents += s.totalCents;
      payments[s.paymentMethod] = (payments[s.paymentMethod] ?? 0) + s.totalCents;
    }

    var costCents = 0;
    final qtyByName = <String, int>{};
    if (todaySales.isNotEmpty) {
      final ids = todaySales.map((s) => s.id).toList();
      final items = await (_db.select(_db.saleItems)
            ..where((i) => i.saleId.isIn(ids)))
          .get();
      for (final i in items) {
        costCents += i.lineCostCents;
        qtyByName[i.productName] = (qtyByName[i.productName] ?? 0) + i.qtyMilli;
      }
    }
    final top = qtyByName.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final products = await (_db.select(_db.products)
          ..where((p) => p.isArchived.equals(false)))
        .get();
    var low = 0, out = 0, invValue = 0, invQty = 0, soon = 0, expired = 0;
    for (final p in products) {
      switch (StockRules.level(p)) {
        case StockLevel.out:
          out++;
        case StockLevel.low:
          low++;
        case StockLevel.ok:
          break;
      }
      // Only products still on the shelf can be a problem when they expire.
      if (p.stockMilli > 0) {
        switch (StockRules.expiry(p, dayStart, expiryWarnDays)) {
          case ExpiryState.soon:
            soon++;
          case ExpiryState.expired:
            expired++;
          case ExpiryState.ok:
          case ExpiryState.none:
            break;
        }
      }
      if (p.stockMilli > 0) {
        invValue += (p.costCents * p.stockMilli + 500) ~/ 1000;
        invQty += p.stockMilli;
      }
    }

    final weekStart = DateTime(dayStart.year, dayStart.month, dayStart.day - 6);
    final weekSales = await (_db.select(_db.sales)
          ..where((s) =>
              s.status.equals('completed') &
              s.createdAt.isBiggerOrEqualValue(weekStart) &
              s.createdAt.isSmallerThanValue(dayEnd)))
        .get();
    final days = List<int>.filled(7, 0);
    for (final s in weekSales) {
      final d = DateTime(s.createdAt.year, s.createdAt.month, s.createdAt.day);
      final idx = d.difference(weekStart).inDays;
      if (idx >= 0 && idx < 7) days[idx] += s.totalCents;
    }

    return DashboardStats(
      salesCents: salesCents,
      transactions: todaySales.length,
      costCents: costCents,
      productCount: products.length,
      lowStockCount: low,
      outOfStockCount: out,
      expiringCount: soon,
      expiredCount: expired,
      inventoryValueCents: invValue,
      inventoryQtyMilli: invQty,
      paymentBreakdown: payments,
      topProducts: [for (final e in top.take(5)) (e.key, e.value)],
      last7Days: days,
    );
  }
}
