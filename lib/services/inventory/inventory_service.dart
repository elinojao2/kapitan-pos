import 'package:drift/drift.dart';

import '../../core/constants.dart';
import '../../core/inventory_types.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';

class InventoryException implements Exception {
  const InventoryException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// One line on the "Receive stock" screen.
class ReceiveLine {
  const ReceiveLine({
    required this.product,
    required this.qtyMilli,
    required this.unitCostCents,
    this.pack,
    this.expiry,
  });

  final Product product;

  /// Set when receiving cases/packs. Then [qtyMilli] counts packs and
  /// [unitCostCents] is the cost of ONE pack.
  final ProductPackaging? pack;
  final int qtyMilli;
  final int unitCostCents;
  final DateTime? expiry;

  int get perPackMilli => pack?.perPackMilli ?? 1000;

  /// Units added to stock, in the product's base unit.
  int get baseQtyMilli => qtyMilli * perPackMilli ~/ 1000;

  int get lineCostCents => (unitCostCents * qtyMilli + 500) ~/ 1000;

  /// Cost of one base unit (rounded half-up).
  int get costPerBaseCents =>
      (unitCostCents * 1000 + perPackMilli ~/ 2) ~/ perPackMilli;
}

/// Every stock change goes through here, inside ONE database transaction,
/// and leaves an inventory movement (and an audit log row) behind.
class InventoryService {
  InventoryService(this._db);
  final AppDatabase _db;

  Future<bool> _allowNegative() async {
    final row = await (_db.select(_db.appSettings)
          ..where((t) => t.settingKey.equals(SettingKeys.allowNegativeStock)))
        .getSingleOrNull();
    return row?.settingValue == 'true';
  }

  Future<Product> _product(int id) async {
    final p = await (_db.select(_db.products)..where((r) => r.id.equals(id)))
        .getSingleOrNull();
    if (p == null) throw const InventoryException('Product not found.');
    return p;
  }

  /// Records a delivery from a supplier.
  /// [updateCost]: also sets each product's cost price to this delivery's
  /// cost (last-cost method). The expiry date entered replaces the
  /// product's expiry date (batches are not tracked separately).
  Future<StockReceipt> receiveStock({
    required List<ReceiveLine> lines,
    String supplier = '',
    String reference = '',
    String note = '',
    bool updateCost = true,
    int? userId,
  }) {
    if (lines.isEmpty) {
      throw const InventoryException('Add at least one product to receive.');
    }
    for (final l in lines) {
      if (l.qtyMilli <= 0) {
        throw InventoryException('Quantity for "${l.product.name}" must be more than 0.');
      }
      if (l.unitCostCents < 0) {
        throw InventoryException('Cost for "${l.product.name}" cannot be negative.');
      }
    }
    return _db.transaction(() async {
      final total = lines.fold<int>(0, (s, l) => s + l.lineCostCents);
      final receiptId = await _db.into(_db.stockReceipts).insert(
            StockReceiptsCompanion.insert(
              supplierName: Value(supplier.trim()),
              referenceNo: Value(reference.trim()),
              note: Value(note.trim()),
              userId: Value(userId),
              totalCostCents: Value(total),
            ),
          );
      final from = [
        if (supplier.trim().isNotEmpty) 'from ${supplier.trim()}',
        if (reference.trim().isNotEmpty) 'ref ${reference.trim()}',
      ].join(' ');

      for (final l in lines) {
        // Fresh row each time: the same product may appear twice
        // (for example singles and a case).
        final p = await _product(l.product.id);
        if (p.isArchived) {
          throw InventoryException('"${p.name}" is archived. Restore it first.');
        }
        final before = p.stockMilli;
        final after = before + l.baseQtyMilli;
        await _db.into(_db.stockReceiptItems).insert(StockReceiptItemsCompanion.insert(
              receiptId: receiptId,
              productId: p.id,
              productName: p.name,
              packName: Value(l.pack?.name ?? ''),
              qtyMilli: l.qtyMilli,
              baseQtyMilli: l.baseQtyMilli,
              unitCostCents: l.unitCostCents,
              lineCostCents: l.lineCostCents,
              expirationDate: Value(l.expiry),
            ));
        await (_db.update(_db.products)..where((r) => r.id.equals(p.id))).write(
            ProductsCompanion(
          stockMilli: Value(after),
          costCents: (updateCost && l.unitCostCents > 0)
              ? Value(l.costPerBaseCents)
              : const Value.absent(),
          expirationDate:
              l.expiry != null ? Value(l.expiry) : const Value.absent(),
          updatedAt: Value(DateTime.now()),
        ));
        await _db.into(_db.inventoryMovements).insert(
              InventoryMovementsCompanion.insert(
                productId: p.id,
                type: MovementTypes.received,
                qtyMilli: l.baseQtyMilli,
                previousMilli: before,
                newMilli: after,
                userId: Value(userId),
                reason: Value(
                    'Received${from.isEmpty ? '' : ' $from'}${l.pack == null ? '' : ' (${Qty.format(l.qtyMilli)} x ${l.pack!.name})'}'),
                receiptId: Value(receiptId),
              ),
            );
      }
      await _db.into(_db.auditLogs).insert(AuditLogsCompanion.insert(
            action: 'stock_received',
            userId: Value(userId),
            details: Value('receipt #$receiptId, ${lines.length} line(s), ${total}c'),
          ));
      return (_db.select(_db.stockReceipts)..where((r) => r.id.equals(receiptId)))
          .getSingle();
    });
  }

  /// Changes stock by [qtyMilli] (positive adds, negative removes) and logs
  /// why. Damaged / lost / expired / supplier-return can only remove stock;
  /// customer-return can only add it; manual adjustment needs a reason.
  Future<InventoryMovement> adjust({
    required int productId,
    required String type,
    required int qtyMilli,
    String reason = '',
    int? userId,
  }) {
    if (!MovementTypes.adjustable.contains(type)) {
      throw const InventoryException('That adjustment type is not allowed here.');
    }
    if (qtyMilli == 0) {
      throw const InventoryException('Quantity must be more than 0.');
    }
    final dir = MovementTypes.direction(type);
    if (dir < 0 && qtyMilli > 0) {
      throw InventoryException('${MovementTypes.label(type)} can only remove stock.');
    }
    if (dir > 0 && qtyMilli < 0) {
      throw InventoryException('${MovementTypes.label(type)} can only add stock.');
    }
    if (type == MovementTypes.manual && reason.trim().isEmpty) {
      throw const InventoryException('Please write a reason for a manual adjustment.');
    }
    return _db.transaction(() async {
      final p = await _product(productId);
      final before = p.stockMilli;
      final after = before + qtyMilli;
      if (after < 0 && !await _allowNegative()) {
        throw InventoryException(
            'Not enough stock. "${p.name}" has only ${Qty.format(before)}.');
      }
      await (_db.update(_db.products)..where((r) => r.id.equals(p.id))).write(
          ProductsCompanion(
              stockMilli: Value(after), updatedAt: Value(DateTime.now())));
      final id = await _db.into(_db.inventoryMovements).insert(
            InventoryMovementsCompanion.insert(
              productId: p.id,
              type: type,
              qtyMilli: qtyMilli,
              previousMilli: before,
              newMilli: after,
              userId: Value(userId),
              reason: Value(reason.trim()),
            ),
          );
      await _db.into(_db.auditLogs).insert(AuditLogsCompanion.insert(
            action: 'stock_adjusted',
            userId: Value(userId),
            details: Value('${p.name}: ${MovementTypes.label(type)} '
                '${Qty.format(qtyMilli)} (${Qty.format(before)} -> ${Qty.format(after)})'),
          ));
      return (_db.select(_db.inventoryMovements)..where((m) => m.id.equals(id)))
          .getSingle();
    });
  }

  /// Applies a physical stock count. [counted] maps product id -> counted
  /// quantity. Only products whose count differs from the system number get
  /// a correction. Returns how many products were corrected.
  Future<int> applyCount(Map<int, int> counted, {int? userId, String note = ''}) {
    for (final e in counted.entries) {
      if (e.value < 0) {
        throw const InventoryException('A counted quantity cannot be negative.');
      }
    }
    return _db.transaction(() async {
      var changed = 0;
      for (final e in counted.entries) {
        final p = await _product(e.key);
        final before = p.stockMilli;
        if (before == e.value) continue;
        await (_db.update(_db.products)..where((r) => r.id.equals(p.id))).write(
            ProductsCompanion(
                stockMilli: Value(e.value), updatedAt: Value(DateTime.now())));
        await _db.into(_db.inventoryMovements).insert(
              InventoryMovementsCompanion.insert(
                productId: p.id,
                type: MovementTypes.countCorrection,
                qtyMilli: e.value - before,
                previousMilli: before,
                newMilli: e.value,
                userId: Value(userId),
                reason: Value(note.trim().isEmpty ? 'Stock count' : 'Stock count: ${note.trim()}'),
              ),
            );
        changed++;
      }
      await _db.into(_db.auditLogs).insert(AuditLogsCompanion.insert(
            action: 'stock_count_applied',
            userId: Value(userId),
            details: Value('$changed correction(s) from ${counted.length} counted'),
          ));
      return changed;
    });
  }
}
