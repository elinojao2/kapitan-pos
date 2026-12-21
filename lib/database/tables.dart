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

// ---------------------------------------------------------------------------
// Stage 2: products, categories, sales
// ---------------------------------------------------------------------------

@DataClassName('ProductCategory')
class ProductCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60).unique()();
  IntColumn get colorValue => integer().withDefault(const Constant(0xFF0B47C9))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
}

/// Money columns are integer centavos. Quantity columns are integer
/// thousandths of a unit ("milli"): 1.5 kg == 1500. No floating point.
@DataClassName('Product')
class Products extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 160)();

  /// NULL when the product has no barcode. Unique when present.
  TextColumn get barcode => text().nullable().unique()();
  TextColumn get sku => text().withDefault(const Constant(''))();
  IntColumn get categoryId =>
      integer().nullable().references(ProductCategories, #id)();
  TextColumn get brand => text().withDefault(const Constant(''))();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get imagePath => text().nullable()();
  TextColumn get unit => text().withDefault(const Constant('Piece'))();
  IntColumn get costCents => integer().withDefault(const Constant(0))();
  IntColumn get sellCents => integer()();
  IntColumn get wholesaleCents => integer().nullable()();
  IntColumn get stockMilli => integer().withDefault(const Constant(0))();
  IntColumn get minStockMilli => integer().withDefault(const Constant(0))();
  DateTimeColumn get expirationDate => dateTime().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('Sale')
class Sales extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Sequential human receipt number, e.g. KP-000001.
  TextColumn get receiptNo => text().unique()();

  /// Random id created when the payment screen opens. Prevents a double tap
  /// or retry from creating the same sale twice.
  TextColumn get txnUuid => text().unique()();
  IntColumn get cashierId => integer().nullable().references(Users, #id)();
  TextColumn get cashierName => text().withDefault(const Constant(''))();
  IntColumn get subtotalCents => integer()();

  /// Line discounts + whole-sale discount.
  IntColumn get discountCents => integer().withDefault(const Constant(0))();
  IntColumn get totalCents => integer()();
  TextColumn get paymentMethod => text()();
  IntColumn get receivedCents => integer()();
  IntColumn get changeCents => integer().withDefault(const Constant(0))();

  /// completed | voided (voids/refunds arrive in a later stage as records,
  /// never as silent edits).
  TextColumn get status => text().withDefault(const Constant('completed'))();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('SaleItem')
class SaleItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get saleId => integer().references(Sales, #id)();
  IntColumn get productId => integer().references(Products, #id)();

  /// Snapshots: later edits to the product never change old sales.
  TextColumn get productName => text()();
  TextColumn get unit => text()();

  /// Quantity in the unit sold (packs if [packagingId] is set).
  IntColumn get qtyMilli => integer()();

  /// Stage 3: set when a case/pack was sold instead of single units.
  IntColumn get packagingId => integer().nullable()();
  TextColumn get packName => text().withDefault(const Constant(''))();

  /// Quantity taken from stock, in the product's base unit. 0 on rows
  /// created before Stage 3 (then it equals [qtyMilli]).
  IntColumn get baseQtyMilli => integer().withDefault(const Constant(0))();
  IntColumn get unitPriceCents => integer()();
  IntColumn get unitCostCents => integer()();
  IntColumn get discountCents => integer().withDefault(const Constant(0))();
  IntColumn get lineTotalCents => integer()();
  IntColumn get lineCostCents => integer()();
}

@DataClassName('InventoryMovement')
class InventoryMovements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId => integer().references(Products, #id)();

  /// initial_stock | sale | manual_adjustment (more types in Stage 3)
  TextColumn get type => text()();

  /// Signed change in milli-units.
  IntColumn get qtyMilli => integer()();
  IntColumn get previousMilli => integer()();
  IntColumn get newMilli => integer()();
  IntColumn get userId => integer().nullable().references(Users, #id)();
  TextColumn get reason => text().withDefault(const Constant(''))();
  IntColumn get saleId => integer().nullable().references(Sales, #id)();

  /// Stage 3: set for stock received from a supplier.
  IntColumn get receiptId => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('HeldTransaction')
class HeldTransactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get label => text().withDefault(const Constant(''))();
  TextColumn get cartJson => text()();
  IntColumn get userId => integer().nullable().references(Users, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

// ---------------------------------------------------------------------------
// Stage 3: packaging (case / pack) and stock receiving
// ---------------------------------------------------------------------------

/// A way to sell a product in a bigger unit, e.g. 1 Case = 24 bottles.
/// Selling 1 case takes [perPackMilli]/1000 base units out of stock.
@DataClassName('ProductPackaging')
class ProductPackagings extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId => integer().references(Products, #id)();

  /// Label, e.g. "Case of 24".
  TextColumn get name => text().withLength(min: 1, max: 60)();

  /// Whole-number unit: Case, Pack, Box, Dozen, ...
  TextColumn get unit => text().withDefault(const Constant('Case'))();

  /// Base units in one package, in milli-units (24 bottles -> 24000).
  IntColumn get perPackMilli => integer()();
  TextColumn get barcode => text().nullable().unique()();
  IntColumn get sellCents => integer()();

  /// Cost of one package. NULL = base cost x units in the package.
  IntColumn get costCents => integer().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
}

@DataClassName('StockReceipt')
class StockReceipts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get supplierName => text().withDefault(const Constant(''))();
  TextColumn get referenceNo => text().withDefault(const Constant(''))();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get userId => integer().nullable().references(Users, #id)();
  IntColumn get totalCostCents => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('StockReceiptItem')
class StockReceiptItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get receiptId => integer().references(StockReceipts, #id)();
  IntColumn get productId => integer().references(Products, #id)();
  TextColumn get productName => text()();
  TextColumn get packName => text().withDefault(const Constant(''))();

  /// Quantity in the unit received (packs if a package was chosen).
  IntColumn get qtyMilli => integer()();
  IntColumn get baseQtyMilli => integer()();

  /// Cost per unit received (per pack when a package was chosen).
  IntColumn get unitCostCents => integer()();
  IntColumn get lineCostCents => integer()();
  DateTimeColumn get expirationDate => dateTime().nullable()();
}
