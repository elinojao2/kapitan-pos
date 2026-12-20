import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../repositories/audit_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/store_repository.dart';
import '../services/authentication/auth_service.dart';
import '../services/setup_service.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final auditRepositoryProvider =
    Provider((ref) => AuditRepository(ref.watch(databaseProvider)));
final storeRepositoryProvider =
    Provider((ref) => StoreRepository(ref.watch(databaseProvider)));
final settingsRepositoryProvider =
    Provider((ref) => SettingsRepository(ref.watch(databaseProvider)));

final authServiceProvider = Provider((ref) => AuthService(
      ref.watch(databaseProvider),
      ref.watch(auditRepositoryProvider),
    ));

final setupServiceProvider = Provider((ref) => SetupService(
      ref.watch(databaseProvider),
      ref.watch(storeRepositoryProvider),
      ref.watch(settingsRepositoryProvider),
      ref.watch(auditRepositoryProvider),
      ref.watch(authServiceProvider),
    ));

final storeProfileProvider = StreamProvider<StoreProfile?>(
    (ref) => ref.watch(storeRepositoryProvider).watch());

final prefsProvider = StreamProvider<AppPrefs>(
    (ref) => ref.watch(settingsRepositoryProvider).watch());

/// Preferences with safe defaults while loading.
final prefsValueProvider = Provider<AppPrefs>(
    (ref) => ref.watch(prefsProvider).valueOrNull ?? AppPrefs.defaults);

// ---------------------------------------------------------------------------
// Session (who is logged in) with automatic idle locking.
// ---------------------------------------------------------------------------

class SessionState {
  const SessionState({this.user});
  final AppUser? user;
  bool get isLoggedIn => user != null;
}

class SessionNotifier extends Notifier<SessionState> {
  Timer? _timer;
  DateTime _lastActivity = DateTime.now();

  @override
  SessionState build() {
    ref.onDispose(() => _timer?.cancel());
    return const SessionState();
  }

  void login(AppUser user) {
    _lastActivity = DateTime.now();
    state = SessionState(user: user);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => checkIdle());
  }

  void touch() => _lastActivity = DateTime.now();

  /// Locks the session if the user has been idle too long.
  /// Also called when the app returns from the background.
  void checkIdle() {
    if (!state.isLoggedIn) return;
    final minutes = ref.read(prefsValueProvider).autoLockMinutes;
    if (minutes <= 0) return; // 0 = never lock
    if (DateTime.now().difference(_lastActivity) >= Duration(minutes: minutes)) {
      lock();
    }
  }

  void lock() {
    _timer?.cancel();
    final user = state.user;
    state = const SessionState();
    if (user != null) {
      ref.read(auditRepositoryProvider).log('session_locked', userId: user.id);
    }
  }
}

final sessionProvider =
    NotifierProvider<SessionNotifier, SessionState>(SessionNotifier.new);
