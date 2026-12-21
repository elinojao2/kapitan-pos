import 'package:drift/drift.dart';

import '../../core/constants.dart';
import '../../core/inventory_types.dart';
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

      // 1) Validate every line against the CURRENT database rows. Stock is
      //    checked per product across all of its lines (singles + packs).
      final products = <int, Product>{};
      final needed = <int, int>{}; // base units per product
      final prepared = <_PreparedLine>[];
      for (final line in cart.lines) {
        var p = products[line.productId];
        if (p == null) {
          p = await (_db.select(_db.products)
                ..where((r) => r.id.equals(line.productId)))
              .getSingleOrNull();
          if (p == null || p.isArchived) {
            throw CheckoutException('"${line.name}" is no longer available.');
          }
          products[p.id] = p;
        }
        if (line.qtyMilli <= 0) {
          throw CheckoutException('Quantity for "${line.name}" must be more than 0.');
        }
        ProductPackaging? pack;
        if (line.packagingId != null) {
          pack = await (_db.select(_db.productPackagings)
                ..where((k) => k.id.equals(line.packagingId!)))
              .getSingleOrNull();
          if (pack == null || pack.isArchived || pack.productId != p.id) {
            throw CheckoutException('The package for "${line.name}" is no longer available.');
          }
        }
        // The pack size comes from the database, not from the cart.
        final perPack = pack?.perPackMilli ?? 1000;
        final base = line.qtyMilli * perPack ~/ 1000;
        needed[p.id] = (needed[p.id] ?? 0) + base;
        prepared.add(_PreparedLine(line, p, pack, base));
      }
      for (final e in needed.entries) {
        final p = products[e.key]!;
        if (p.stockMilli - e.value < 0 && !allowNegative) {
          throw CheckoutException(
              'Not enough stock for "${p.name}". Only ${Qty.format(p.stockMilli)} left.');
        }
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

      // 4) Items, stock deduction and movements (one movement per line).
      final stockNow = {for (final e in products.entries) e.key: e.value.stockMilli};
      for (final pl in prepared) {
        final line = pl.line;
        final p = pl.product;
        final pack = pl.pack;
        // Cost comes from the database NOW and is frozen in the sale item,
        // so later cost changes never rewrite old profit.
        final unitCost = pack == null
            ? p.costCents
            : (pack.costCents ?? (p.costCents * pack.perPackMilli + 500) ~/ 1000);
        final lineCost = (unitCost * line.qtyMilli + 500) ~/ 1000;
        await _db.into(_db.saleItems).insert(SaleItemsCompanion.insert(
              saleId: saleId,
              productId: p.id,
              productName: p.name,
              unit: pack?.unit ?? p.unit,
              qtyMilli: line.qtyMilli,
              packagingId: Value(pack?.id),
              packName: Value(pack?.name ?? ''),
              baseQtyMilli: Value(pl.baseQty),
              unitPriceCents: line.unitPriceCents,
              unitCostCents: unitCost,
              discountCents: Value(line.discountCents),
              lineTotalCents: line.netCents,
              lineCostCents: lineCost,
            ));
        final before = stockNow[p.id]!;
        final after = before - pl.baseQty;
        stockNow[p.id] = after;
        await (_db.update(_db.products)..where((r) => r.id.equals(p.id))).write(
            ProductsCompanion(
                stockMilli: Value(after), updatedAt: Value(DateTime.now())));
        await _db.into(_db.inventoryMovements).insert(
              InventoryMovementsCompanion.insert(
                productId: p.id,
                type: MovementTypes.sale,
                qtyMilli: -pl.baseQty,
                previousMilli: before,
                newMilli: after,
                userId: Value(req.cashierId),
                reason: Value(pack == null
                    ? 'Sale $receiptNo'
                    : 'Sale $receiptNo (${Qty.format(line.qtyMilli)} x ${pack.name})'),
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
  const _PreparedLine(this.line, this.product, this.pack, this.baseQty);
  final CartLine line;
  final Product product;
  final ProductPackaging? pack;

  /// Base units taken from stock by this line.
  final int baseQty;
}
