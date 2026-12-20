import 'package:drift/drift.dart';

import '../database/app_database.dart';

class AuditRepository {
  AuditRepository(this._db);
  final AppDatabase _db;

  /// Never put PINs, passwords or full customer data in [details].
  Future<void> log(String action, {int? userId, String details = ''}) =>
      _db.into(_db.auditLogs).insert(AuditLogsCompanion.insert(
            action: action,
            userId: userId == null ? const Value.absent() : Value(userId),
            details: Value(details),
          ));
}
