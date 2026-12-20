import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapitan_pos/core/constants.dart';
import 'package:kapitan_pos/database/app_database.dart';
import 'package:kapitan_pos/repositories/audit_repository.dart';
import 'package:kapitan_pos/repositories/settings_repository.dart';
import 'package:kapitan_pos/repositories/store_repository.dart';
import 'package:kapitan_pos/services/authentication/auth_service.dart';
import 'package:kapitan_pos/services/authentication/pin_hasher.dart';
import 'package:kapitan_pos/services/setup_service.dart';

void main() {
  late AppDatabase db;
  late DateTime now;
  late AuthService auth;
  late SetupService setup;
  late StoreRepository stores;
  late SettingsRepository settings;

  const store = StoreInput(
    storeName: "Nat's Sari-Sari Store",
    ownerName: 'Natoy',
    storeType: 'Sari-Sari Store',
    municipality: 'Arakan',
    province: 'Cotabato',
    mobile: '09123456789',
  );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime(2026, 12, 20, 10, 0);
    final audit = AuditRepository(db);
    auth = AuthService(db, audit, clock: () => now);
    stores = StoreRepository(db);
    settings = SettingsRepository(db);
    setup = SetupService(db, stores, settings, audit, auth);
  });

  tearDown(() => db.close());

  group('PIN hashing', () {
    test('same pin+salt is deterministic, different salt differs', () {
      final s1 = PinHasher.newSalt();
      final s2 = PinHasher.newSalt();
      expect(hashSyncForTest('1234', s1, 1000), hashSyncForTest('1234', s1, 1000));
      expect(hashSyncForTest('1234', s1, 1000), isNot(hashSyncForTest('1234', s2, 1000)));
      expect(hashSyncForTest('1234', s1, 1000), isNot(hashSyncForTest('1235', s1, 1000)));
    });

    test('produces a 32-byte derived key', () {
      final h = hashSyncForTest('1234', PinHasher.newSalt(), 10);
      // 32 bytes -> 44 chars of base64
      expect(h.length, 44);
    });
  });

  group('Setup', () {
    test('creates store, owner, setting and audit entry together', () async {
      final user = await setup.completeSetup(store: store, ownerPin: '1234');
      expect(user.role, 'owner');
      expect((await stores.get())!.storeName, "Nat's Sari-Sari Store");
      expect(await settings.get(SettingKeys.setupCompleted), 'true');
      expect(await db.select(db.auditLogs).get(), isNotEmpty);
    });

    test('never stores the PIN in plaintext', () async {
      final user = await setup.completeSetup(store: store, ownerPin: '4821');
      expect(user.pinHash, isNot(contains('4821')));
      expect(user.pinSalt, isNotEmpty);
      expect(user.pinIterations, greaterThan(1000));
    });

    test('an invalid PIN creates nothing (no half-registered store)', () async {
      await expectLater(
          setup.completeSetup(store: store, ownerPin: '12'), throwsArgumentError);
      expect(await stores.get(), isNull);
      expect(await db.select(db.users).get(), isEmpty);
    });
  });

  group('Login', () {
    late AppUser owner;
    setUp(() async {
      owner = await setup.completeSetup(store: store, ownerPin: '1234');
    });

    test('correct PIN succeeds and resets failures', () async {
      final r = await auth.login(owner.id, '1234');
      expect(r.status, LoginStatus.success);
    });

    test('wrong PIN reports attempts left', () async {
      final r = await auth.login(owner.id, '0000');
      expect(r.status, LoginStatus.wrongPin);
      expect(r.attemptsLeft, AuthService.maxFailedAttempts - 1);
    });

    test('locks after too many failures, even for the correct PIN', () async {
      for (var i = 0; i < AuthService.maxFailedAttempts; i++) {
        await auth.login(owner.id, '0000');
      }
      final locked = await auth.login(owner.id, '1234');
      expect(locked.status, LoginStatus.locked);
    });

    test('lock expires after the lock duration', () async {
      for (var i = 0; i < AuthService.maxFailedAttempts; i++) {
        await auth.login(owner.id, '0000');
      }
      now = now.add(AuthService.lockDuration + const Duration(seconds: 1));
      final r = await auth.login(owner.id, '1234');
      expect(r.status, LoginStatus.success);
    });

    test('change PIN requires the old PIN and works afterwards', () async {
      expect(await auth.changePin(owner.id, '9999', '5678'),
          'Current PIN is incorrect.');
      expect(await auth.changePin(owner.id, '1234', 'abc'), isNotNull);
      expect(await auth.changePin(owner.id, '1234', '5678'), isNull);
      expect((await auth.login(owner.id, '1234')).status, LoginStatus.wrongPin);
      expect((await auth.login(owner.id, '5678')).status, LoginStatus.success);
    });
  });

  group('Store profile', () {
    test('edits persist', () async {
      await setup.completeSetup(store: store, ownerPin: '1234');
      final p = (await stores.get())!;
      await stores.update(
        p.id,
        const StoreInput(
          storeName: 'Natoy Mini Grocery',
          ownerName: 'Natoy',
          storeType: 'Mini Grocery',
          mobile: '09999999999',
        ),
      );
      final updated = (await stores.get())!;
      expect(updated.storeName, 'Natoy Mini Grocery');
      expect(updated.storeType, 'Mini Grocery');
      expect(updated.mobile, '09999999999');
    });
  });
}
