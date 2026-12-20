import '../core/constants.dart';
import '../database/app_database.dart';
import '../repositories/audit_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/store_repository.dart';
import 'authentication/auth_service.dart';

/// First-time setup: creates the store profile and the owner account in ONE
/// transaction, so a crash can never leave a half-registered store.
class SetupService {
  SetupService(this._db, this._stores, this._settings, this._audit, this._auth);

  final AppDatabase _db;
  final StoreRepository _stores;
  final SettingsRepository _settings;
  final AuditRepository _audit;
  final AuthService _auth;

  Future<AppUser> completeSetup({
    required StoreInput store,
    required String ownerPin,
  }) async {
    // Slow PBKDF2 work happens before the transaction opens.
    final ownerCompanion = await _auth.buildUser(
      username: 'owner',
      displayName: store.ownerName.trim(),
      role: 'owner',
      pin: ownerPin,
    );

    return _db.transaction(() async {
      await _stores.create(store);
      final userId = await _db.into(_db.users).insert(ownerCompanion);
      await _settings.set(SettingKeys.setupCompleted, 'true');
      await _audit.log('store_registered',
          userId: userId, details: store.storeName.trim());
      return (_db.select(_db.users)..where((u) => u.id.equals(userId))).getSingle();
    });
  }
}
