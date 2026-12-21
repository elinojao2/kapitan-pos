import 'package:drift/drift.dart';

import '../../core/constants.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import 'cart.dart';

class CheckoutException implements Exception {
  const CheckoutException(this.message);
  final String message;
  @override
  String toString() => message;
}

class PaymentMethods {
  PaymentMethods._();
  static const String cash = 'Cash';
  static const String gcash = 'GCash';
  static const String maya = 'Maya';
  static const String bank = 'Bank Transfer';
  static const String other = 'Other';
  static const List<String> all = [cash, gcash, maya, bank, other];

  /// Everything except cash is recorded manually and never verified.
  static bool isManual(String m) => m != cash;
}

class CheckoutRequest {
  const CheckoutRequest({
    required this.txnUuid,
    required this.cart,
    required this.paymentMethod,
    required this.receivedCents,
    required this.cashierId,
    required this.cashierName,
  });

  final String txnUuid;
  final Cart cart;
  final String paymentMethod;
  final int receivedCents;
  final int? cashierId;
  final String cashierName;
}

/// Completes a sale. Everything happens in ONE database transaction:
/// stock check, stock deduction, movements, receipt number, sale rows.
/// If anything fails, nothing is saved. Calling it twice with the same
/// [CheckoutRequest.txnUuid] returns the first sale (no duplicate).
class CheckoutService {
  CheckoutService(this._db);
  final AppDatabase _db;

  Future<Sale> checkout(CheckoutRequest req) {
    return _db.transaction(() async {
      final existing = await (_db.select(_db.sales)
            ..where((s) => s.txnUuid.equals(req.txnUuid)))
          .getSingleOrNull();
      if (existing != null) return existing;

      final cart = req.cart;
      if (cart.isEmpty) throw const CheckoutException('The cart is empty.');
      final total = cart.totalCents;

      int received = req.receivedCents;
      int change = 0;
      if (req.paymentMethod == PaymentMethods.cash) {
        if (received < total) {
          throw const CheckoutException('The amount received is not enough.');
        }
        change = received - total;
      } else {
        received = total; // manual electronic payment: exact amount
      }

      final allowNegative = (await _setting(SettingKeys.allowNegativeStock)) == 'true';

      // 1) Validate and prepare every line against the CURRENT database rows.
      final prepared = <_PreparedLine>[];
      for (final line in cart.lines) {
        final p = await (_db.select(_db.products)
              ..where((r) => r.id.equals(line.productId)))
            .getSingleOrNull();
        if (p == null || p.isArchived) {
          throw CheckoutException('"${line.name}" is no longer available.');
        }
        if (line.qtyMilli <= 0) {
          throw CheckoutException('Quantity for "${line.name}" must be more than 0.');
        }
        final newStock = p.stockMilli - line.qtyMilli;
        if (newStock < 0 && !allowNegative) {
          throw CheckoutException(
              'Not enough stock for "${p.name}". Only ${Qty.format(p.stockMilli)} left.');
        }
        prepared.add(_PreparedLine(line, p, newStock));
      }

      // 2) Sequential receipt number (inside the transaction: no gaps/dupes).
      final seq = (int.tryParse(await _setting(SettingKeys.receiptSeq) ?? '') ?? 0) + 1;
      await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
              settingKey: SettingKeys.receiptSeq, settingValue: '$seq'));
      final receiptNo = 'KP-${seq.toString().padLeft(6, '0')}';

      // 3) The sale.
      final saleId = await _db.into(_db.sales).insert(SalesCompanion.insert(
            receiptNo: receiptNo,
            txnUuid: req.txnUuid,
            cashierId: Value(req.cashierId),
            cashierName: Value(req.cashierName),
            subtotalCents: cart.subtotalCents,
            discountCents: Value(cart.totalDiscountCents),
            totalCents: total,
            paymentMethod: req.paymentMethod,
            receivedCents: received,
            changeCents: Value(change),
          ));

      // 4) Items, stock deduction and movements.
      for (final pl in prepared) {
        final line = pl.line;
        final p = pl.product;
        // Cost comes from the product row NOW and is frozen in the sale item,
        // so later cost changes never rewrite old profit.
        final unitCost = p.costCents;
        final lineCost = (unitCost * line.qtyMilli + 500) ~/ 1000;
        await _db.into(_db.saleItems).insert(SaleItemsCompanion.insert(
              saleId: saleId,
              productId: p.id,
              productName: p.name,
              unit: p.unit,
              qtyMilli: line.qtyMilli,
              unitPriceCents: line.unitPriceCents,
              unitCostCents: unitCost,
              discountCents: Value(line.discountCents),
              lineTotalCents: line.netCents,
              lineCostCents: lineCost,
            ));
        await (_db.update(_db.products)..where((r) => r.id.equals(p.id))).write(
            ProductsCompanion(
                stockMilli: Value(pl.newStock),
                updatedAt: Value(DateTime.now())));
        await _db.into(_db.inventoryMovements).insert(
              InventoryMovementsCompanion.insert(
                productId: p.id,
                type: 'sale',
                qtyMilli: -line.qtyMilli,
                previousMilli: p.stockMilli,
                newMilli: pl.newStock,
                userId: Value(req.cashierId),
                reason: Value('Sale $receiptNo'),
                saleId: Value(saleId),
              ),
            );
      }

      await _db.into(_db.auditLogs).insert(AuditLogsCompanion.insert(
            action: 'sale_completed',
            userId: Value(req.cashierId),
            details: Value('$receiptNo ${req.paymentMethod} ${cart.totalCents}c'),
          ));

      return (_db.select(_db.sales)..where((s) => s.id.equals(saleId))).getSingle();
    });
  }

  Future<String?> _setting(String key) async {
    final row = await (_db.select(_db.appSettings)
          ..where((t) => t.settingKey.equals(key)))
        .getSingleOrNull();
    return row?.settingValue;
  }
}

class _PreparedLine {
  const _PreparedLine(this.line, this.product, this.newStock);
  final CartLine line;
  final Product product;
  final int newStock;
}
