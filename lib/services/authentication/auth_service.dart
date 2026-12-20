import 'package:drift/drift.dart';

import '../../database/app_database.dart';
import '../../repositories/audit_repository.dart';
import 'pin_hasher.dart';

enum LoginStatus { success, wrongPin, locked, inactive, notFound }

class LoginResult {
  const LoginResult(this.status, {this.user, this.attemptsLeft, this.lockedUntil});
  final LoginStatus status;
  final AppUser? user;
  final int? attemptsLeft;
  final DateTime? lockedUntil;
}

class AuthService {
  AuthService(this._db, this._audit, {DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final AppDatabase _db;
  final AuditRepository _audit;
  final DateTime Function() _now;

  static const int maxFailedAttempts = 5;
  static const Duration lockDuration = Duration(minutes: 5);

  /// 4 to 6 digits.
  static String? validatePin(String pin) {
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      return 'PIN must be 4 to 6 digits.';
    }
    return null;
  }

  Future<List<AppUser>> activeUsers() => (_db.select(_db.users)
        ..where((u) => u.isActive.equals(true))
        ..orderBy([(u) => OrderingTerm.asc(u.id)]))
      .get();

  /// Computes the hash material (call BEFORE opening a DB transaction so the
  /// slow hashing does not hold the transaction open).
  Future<UsersCompanion> buildUser({
    required String username,
    required String displayName,
    required String role,
    required String pin,
  }) async {
    final error = validatePin(pin);
    if (error != null) throw ArgumentError(error);
    final salt = PinHasher.newSalt();
    final hash = await PinHasher.hash(pin, salt, PinHasher.defaultIterations);
    return UsersCompanion.insert(
      username: username,
      displayName: displayName,
      role: role,
      pinHash: hash,
      pinSalt: salt,
      pinIterations: PinHasher.defaultIterations,
    );
  }

  Future<LoginResult> login(int userId, String pin) async {
    final user = await (_db.select(_db.users)..where((u) => u.id.equals(userId)))
        .getSingleOrNull();
    if (user == null) return const LoginResult(LoginStatus.notFound);
    if (!user.isActive) return const LoginResult(LoginStatus.inactive);

    final now = _now();
    final lockedUntil = user.lockedUntil;
    if (lockedUntil != null && lockedUntil.isAfter(now)) {
      return LoginResult(LoginStatus.locked, lockedUntil: lockedUntil);
    }

    final ok = await PinHasher.verify(
        pin, user.pinSalt, user.pinIterations, user.pinHash);

    if (ok) {
      await (_db.update(_db.users)..where((u) => u.id.equals(userId))).write(
        UsersCompanion(
          failedAttempts: const Value(0),
          lockedUntil: const Value(null),
          lastLoginAt: Value(now),
        ),
      );
      await _audit.log('login_success', userId: userId);
      return LoginResult(LoginStatus.success, user: user);
    }

    final attempts = user.failedAttempts + 1;
    if (attempts >= maxFailedAttempts) {
      final until = now.add(lockDuration);
      await (_db.update(_db.users)..where((u) => u.id.equals(userId))).write(
        UsersCompanion(failedAttempts: const Value(0), lockedUntil: Value(until)),
      );
      await _audit.log('login_locked',
          userId: userId, details: 'Too many failed PIN attempts');
      return LoginResult(LoginStatus.locked, lockedUntil: until);
    }
    await (_db.update(_db.users)..where((u) => u.id.equals(userId)))
        .write(UsersCompanion(failedAttempts: Value(attempts)));
    await _audit.log('login_failed', userId: userId);
    return LoginResult(LoginStatus.wrongPin,
        attemptsLeft: maxFailedAttempts - attempts);
  }

  /// Returns null on success, or a user-friendly error message.
  Future<String?> changePin(int userId, String oldPin, String newPin) async {
    final err = validatePin(newPin);
    if (err != null) return err;
    final user = await (_db.select(_db.users)..where((u) => u.id.equals(userId)))
        .getSingleOrNull();
    if (user == null) return 'Account not found.';
    final ok = await PinHasher.verify(
        oldPin, user.pinSalt, user.pinIterations, user.pinHash);
    if (!ok) return 'Current PIN is incorrect.';
    final salt = PinHasher.newSalt();
    final hash = await PinHasher.hash(newPin, salt, PinHasher.defaultIterations);
    await (_db.update(_db.users)..where((u) => u.id.equals(userId))).write(
      UsersCompanion(
        pinHash: Value(hash),
        pinSalt: Value(salt),
        pinIterations: const Value(PinHasher.defaultIterations),
        failedAttempts: const Value(0),
        lockedUntil: const Value(null),
      ),
    );
    await _audit.log('pin_changed', userId: userId);
    return null;
  }
}
