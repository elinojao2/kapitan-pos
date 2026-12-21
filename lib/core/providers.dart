import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../repositories/audit_repository.dart';
import '../repositories/category_repository.dart';
import '../repositories/held_repository.dart';
import '../repositories/inventory_repository.dart';
import '../services/inventory/inventory_service.dart';
import '../repositories/product_repository.dart';
import '../repositories/sales_repository.dart';
import '../services/pos/cart.dart';
import '../services/pos/cart_notifier.dart';
import '../services/pos/checkout_service.dart';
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

final categoryRepositoryProvider =
    Provider((ref) => CategoryRepository(ref.watch(databaseProvider)));
final productRepositoryProvider =
    Provider((ref) => ProductRepository(ref.watch(databaseProvider)));
final salesRepositoryProvider =
    Provider((ref) => SalesRepository(ref.watch(databaseProvider)));
final heldRepositoryProvider =
    Provider((ref) => HeldRepository(ref.watch(databaseProvider)));
final inventoryRepositoryProvider =
    Provider((ref) => InventoryRepository(ref.watch(databaseProvider)));
final inventoryServiceProvider =
    Provider((ref) => InventoryService(ref.watch(databaseProvider)));

final movementsProvider = StreamProvider.family<List<MovementRow>, MovementFilter>(
    (ref, f) => ref.watch(inventoryRepositoryProvider).watchMovements(f));

final checkoutServiceProvider =
    Provider((ref) => CheckoutService(ref.watch(databaseProvider)));

final categoriesProvider = StreamProvider<List<ProductCategory>>(
    (ref) => ref.watch(categoryRepositoryProvider).watch());

/// Includes archived categories (needed so an old product keeps showing its
/// category in the edit form).
final allCategoriesProvider = StreamProvider<List<ProductCategory>>(
    (ref) => ref.watch(categoryRepositoryProvider).watch(includeArchived: true));

final productsProvider = StreamProvider.family<List<Product>, ProductFilter>(
    (ref, f) => ref.watch(productRepositoryProvider).watch(f));

final salesListProvider = StreamProvider.family<List<Sale>, SalesFilter>(
    (ref, f) => ref.watch(salesRepositoryProvider).watch(f));

final heldProvider = StreamProvider<List<HeldTransaction>>(
    (ref) => ref.watch(heldRepositoryProvider).watch());

final cartProvider = NotifierProvider<CartNotifier, Cart>(CartNotifier.new);

/// Recomputed whenever a sale is saved (the Sales table changes) so the
/// dashboard is always live.
final dashboardProvider = StreamProvider<DashboardStats>((ref) {
  final db = ref.watch(databaseProvider);
  final repo = ref.watch(salesRepositoryProvider);
  final warnDays = ref.watch(prefsValueProvider).expiryWarnDays;
  Future<DashboardStats> load() {
    final n = DateTime.now();
    return repo.statsFor(DateTime(n.year, n.month, n.day), expiryWarnDays: warnDays);
  }

  final changes = db.tableUpdates(TableUpdateQuery.onAllTables(
      [db.sales, db.products, db.saleItems]));
  return (() async* {
    yield await load();
    await for (final _ in changes) {
      yield await load();
    }
  })();
});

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
