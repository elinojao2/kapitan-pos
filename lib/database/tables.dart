import 'package:drift/drift.dart';

/// One row: the store profile created by the first-time wizard.
@DataClassName('StoreProfile')
class StoreProfiles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get storeName => text().withLength(min: 1, max: 120)();
  TextColumn get ownerName => text().withLength(min: 1, max: 120)();
  TextColumn get storeType => text()();
  TextColumn get logoPath => text().nullable()();
  TextColumn get houseNumber => text().withDefault(const Constant(''))();
  TextColumn get street => text().withDefault(const Constant(''))();
  TextColumn get barangay => text().withDefault(const Constant(''))();
  TextColumn get municipality => text().withDefault(const Constant(''))();
  TextColumn get province => text().withDefault(const Constant(''))();
  TextColumn get zipCode => text().withDefault(const Constant(''))();
  TextColumn get mobile => text().withDefault(const Constant(''))();
  TextColumn get altContact => text().withDefault(const Constant(''))();
  TextColumn get email => text().withDefault(const Constant(''))();
  TextColumn get businessRegNo => text().withDefault(const Constant(''))();
  TextColumn get tin => text().withDefault(const Constant(''))();
  TextColumn get openingTime => text().withDefault(const Constant('08:00'))();
  TextColumn get closingTime => text().withDefault(const Constant('20:00'))();
  TextColumn get receiptHeader => text().withDefault(const Constant(''))();
  TextColumn get receiptFooter => text()
      .withDefault(const Constant('Thank you for shopping!\nCome again!'))();
  TextColumn get language => text().withDefault(const Constant('en'))();
  TextColumn get currency => text().withDefault(const Constant('PHP'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

/// Local accounts. PINs are never stored in plaintext: only a salted
/// PBKDF2-HMAC-SHA256 hash.
@DataClassName('AppUser')
class Users extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get username => text().withLength(min: 1, max: 40).unique()();
  TextColumn get displayName => text().withLength(min: 1, max: 80)();

  /// owner | cashier | inventory_staff
  TextColumn get role => text()();
  TextColumn get pinHash => text()();
  TextColumn get pinSalt => text()();
  IntColumn get pinIterations => integer()();
  IntColumn get failedAttempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get lockedUntil => dateTime().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  /// Owner-customizable permission overrides (JSON). Used from Stage 7.
  TextColumn get permissionsJson => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastLoginAt => dateTime().nullable()();
}

@DataClassName('AppSetting')
class AppSettings extends Table {
  TextColumn get settingKey => text()();
  TextColumn get settingValue => text()();

  @override
  Set<Column> get primaryKey => {settingKey};
}

@DataClassName('AuditLog')
class AuditLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get userId => integer().nullable().references(Users, #id)();
  TextColumn get action => text()();
  TextColumn get details => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
