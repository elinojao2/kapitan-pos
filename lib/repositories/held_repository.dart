import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../services/pos/cart.dart';

class HeldRepository {
  HeldRepository(this._db);
  final AppDatabase _db;

  Stream<List<HeldTransaction>> watch() => (_db.select(_db.heldTransactions)
        ..orderBy([(h) => OrderingTerm.desc(h.createdAt)]))
      .watch();

  Future<int> hold(Cart cart, {String label = '', int? userId}) =>
      _db.into(_db.heldTransactions).insert(HeldTransactionsCompanion.insert(
            cartJson: cart.toJsonString(),
            label: Value(label),
            userId: Value(userId),
          ));

  /// Removes the held cart and returns it, atomically.
  Future<Cart?> resume(int id) => _db.transaction(() async {
        final row = await (_db.select(_db.heldTransactions)
              ..where((h) => h.id.equals(id)))
            .getSingleOrNull();
        if (row == null) return null;
        await (_db.delete(_db.heldTransactions)..where((h) => h.id.equals(id))).go();
        return Cart.fromJsonString(row.cartJson);
      });

  Future<void> discard(int id) =>
      (_db.delete(_db.heldTransactions)..where((h) => h.id.equals(id))).go();
}
