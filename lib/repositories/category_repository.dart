import 'package:drift/drift.dart';

import '../database/app_database.dart';

class DuplicateNameException implements Exception {
  const DuplicateNameException(this.message);
  final String message;
  @override
  String toString() => message;
}

class CategoryRepository {
  CategoryRepository(this._db);
  final AppDatabase _db;

  Stream<List<ProductCategory>> watch({bool includeArchived = false}) {
    final q = _db.select(_db.productCategories)
      ..orderBy([(c) => OrderingTerm.asc(c.name)]);
    if (!includeArchived) q.where((c) => c.isArchived.equals(false));
    return q.watch();
  }

  Future<ProductCategory> create(String name, int colorValue) async {
    final n = name.trim();
    if (n.isEmpty) throw const DuplicateNameException('Name is required.');
    final dup = await (_db.select(_db.productCategories)
          ..where((c) => c.name.lower().equals(n.toLowerCase())))
        .getSingleOrNull();
    if (dup != null) throw const DuplicateNameException('That category already exists.');
    final id = await _db.into(_db.productCategories).insert(
        ProductCategoriesCompanion.insert(name: n, colorValue: Value(colorValue)));
    return (_db.select(_db.productCategories)..where((c) => c.id.equals(id)))
        .getSingle();
  }

  Future<void> update(int id, String name, int colorValue) async {
    final n = name.trim();
    if (n.isEmpty) throw const DuplicateNameException('Name is required.');
    final dup = await (_db.select(_db.productCategories)
          ..where((c) => c.name.lower().equals(n.toLowerCase()) & c.id.equals(id).not()))
        .getSingleOrNull();
    if (dup != null) throw const DuplicateNameException('That category already exists.');
    await (_db.update(_db.productCategories)..where((c) => c.id.equals(id)))
        .write(ProductCategoriesCompanion(name: Value(n), colorValue: Value(colorValue)));
  }

  /// Categories are archived, never deleted, so old products keep their link.
  Future<void> setArchived(int id, bool archived) =>
      (_db.update(_db.productCategories)..where((c) => c.id.equals(id)))
          .write(ProductCategoriesCompanion(isArchived: Value(archived)));
}
