import 'package:drift/drift.dart';

import '../database/app_database.dart';

class MovementRow {
  const MovementRow(this.movement, this.productName, this.userName);
  final InventoryMovement movement;
  final String productName;
  final String userName;
}

class MovementFilter {
  const MovementFilter({this.query = '', this.type, this.productId, this.limit = 300});
  final String query;
  final String? type;
  final int? productId;
  final int limit;

  @override
  bool operator ==(Object other) =>
      other is MovementFilter &&
      other.query == query &&
      other.type == type &&
      other.productId == productId &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(query, type, productId, limit);
}

class InventoryRepository {
  InventoryRepository(this._db);
  final AppDatabase _db;

  /// Stock history, newest first, with the product and user names.
  Stream<List<MovementRow>> watchMovements(MovementFilter f) {
    final q = _db.select(_db.inventoryMovements).join([
      innerJoin(_db.products, _db.products.id.equalsExp(_db.inventoryMovements.productId)),
      leftOuterJoin(_db.users, _db.users.id.equalsExp(_db.inventoryMovements.userId)),
    ]);
    Expression<bool> cond = const Constant(true);
    if (f.type != null) cond = cond & _db.inventoryMovements.type.equals(f.type!);
    if (f.productId != null) {
      cond = cond & _db.inventoryMovements.productId.equals(f.productId!);
    }
    final t = f.query.trim();
    if (t.isNotEmpty) {
      cond = cond &
          (_db.products.name.like('%$t%') |
              _db.products.barcode.like('%$t%') |
              _db.inventoryMovements.reason.like('%$t%'));
    }
    q.where(cond);
    q.orderBy([
      OrderingTerm.desc(_db.inventoryMovements.createdAt),
      OrderingTerm.desc(_db.inventoryMovements.id),
    ]);
    q.limit(f.limit);
    return q.watch().map((rows) => [
          for (final r in rows)
            MovementRow(
              r.readTable(_db.inventoryMovements),
              r.readTable(_db.products).name,
              r.readTableOrNull(_db.users)?.displayName ?? '',
            )
        ]);
  }
}
