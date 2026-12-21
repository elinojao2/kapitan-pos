import '../database/app_database.dart';

/// Every kind of stock change. Stored as text in inventory_movements.type.
class MovementTypes {
  MovementTypes._();
  static const String initial = 'initial_stock';
  static const String received = 'stock_received';
  static const String sale = 'sale';
  static const String customerReturn = 'customer_return';
  static const String supplierReturn = 'supplier_return';
  static const String damaged = 'damaged';
  static const String lost = 'lost';
  static const String expired = 'expired';
  static const String manual = 'manual_adjustment';
  static const String countCorrection = 'stock_count';
  static const String refund = 'refund';

  static const Map<String, String> labels = {
    initial: 'Initial stock',
    received: 'Stock received',
    sale: 'Sale',
    customerReturn: 'Customer return',
    supplierReturn: 'Supplier return',
    damaged: 'Damaged',
    lost: 'Lost',
    expired: 'Expired',
    manual: 'Manual adjustment',
    countCorrection: 'Stock count correction',
    refund: 'Refund',
  };

  static String label(String type) => labels[type] ?? type;

  /// Types the user can pick on the Adjust Stock screen.
  static const List<String> adjustable = [
    damaged,
    lost,
    expired,
    customerReturn,
    supplierReturn,
    manual,
  ];

  /// -1 = always removes stock, +1 = always adds stock, 0 = user chooses.
  static int direction(String type) {
    switch (type) {
      case damaged:
      case lost:
      case expired:
      case supplierReturn:
        return -1;
      case customerReturn:
        return 1;
      default:
        return 0;
    }
  }
}

enum StockLevel { ok, low, out }

enum ExpiryState { none, ok, soon, expired }

/// One definition of "low", "out" and "expiring" used by the dashboard,
/// the inventory alerts and the product list, so they always agree.
class StockRules {
  StockRules._();

  static StockLevel level(Product p) {
    if (p.stockMilli <= 0) return StockLevel.out;
    if (p.minStockMilli > 0 && p.stockMilli <= p.minStockMilli) return StockLevel.low;
    return StockLevel.ok;
  }

  /// [today] is local midnight. A product expiring today still counts as
  /// "soon", not expired, until the day is over.
  static ExpiryState expiry(Product p, DateTime today, int warnDays) {
    final e = p.expirationDate;
    if (e == null) return ExpiryState.none;
    final day = DateTime(e.year, e.month, e.day);
    if (day.isBefore(today)) return ExpiryState.expired;
    final limit = DateTime(today.year, today.month, today.day + warnDays);
    if (!day.isAfter(limit)) return ExpiryState.soon;
    return ExpiryState.ok;
  }
}
