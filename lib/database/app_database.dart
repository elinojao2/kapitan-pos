import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [StoreProfiles, Users, AppSettings, AuditLogs])
class AppDatabase extends _$AppDatabase {
  /// Production: opens the on-device SQLite file.
  /// Tests: pass `NativeDatabase.memory()`.
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'kapitan_pos'));

  /// Bump this and add a step in [migration] for every schema change.
  /// Never edit an old step - existing stores must upgrade without data loss.
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_audit_created ON audit_logs (created_at)');
        },
        onUpgrade: (m, from, to) async {
          // Stage 2+ migrations go here (from < 2, from < 3, ...).
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
