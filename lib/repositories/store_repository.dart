import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Plain input object shared by the setup wizard and Settings > Store Profile.
class StoreInput {
  const StoreInput({
    required this.storeName,
    required this.ownerName,
    required this.storeType,
    this.logoPath,
    this.houseNumber = '',
    this.street = '',
    this.barangay = '',
    this.municipality = '',
    this.province = '',
    this.zipCode = '',
    this.mobile = '',
    this.altContact = '',
    this.email = '',
    this.businessRegNo = '',
    this.tin = '',
    this.openingTime = '08:00',
    this.closingTime = '20:00',
    this.receiptHeader = '',
    this.receiptFooter = 'Thank you for shopping!\nCome again!',
    this.language = 'en',
    this.currency = 'PHP',
  });

  final String storeName, ownerName, storeType;
  final String? logoPath;
  final String houseNumber, street, barangay, municipality, province, zipCode;
  final String mobile, altContact, email, businessRegNo, tin;
  final String openingTime, closingTime, receiptHeader, receiptFooter;
  final String language, currency;

  StoreProfilesCompanion toCompanion() => StoreProfilesCompanion(
        storeName: Value(storeName.trim()),
        ownerName: Value(ownerName.trim()),
        storeType: Value(storeType),
        logoPath: Value(logoPath),
        houseNumber: Value(houseNumber.trim()),
        street: Value(street.trim()),
        barangay: Value(barangay.trim()),
        municipality: Value(municipality.trim()),
        province: Value(province.trim()),
        zipCode: Value(zipCode.trim()),
        mobile: Value(mobile.trim()),
        altContact: Value(altContact.trim()),
        email: Value(email.trim()),
        businessRegNo: Value(businessRegNo.trim()),
        tin: Value(tin.trim()),
        openingTime: Value(openingTime),
        closingTime: Value(closingTime),
        receiptHeader: Value(receiptHeader.trim()),
        receiptFooter: Value(receiptFooter.trim()),
        language: Value(language),
        currency: Value(currency),
      );
}

class StoreRepository {
  StoreRepository(this._db);
  final AppDatabase _db;

  Stream<StoreProfile?> watch() =>
      (_db.select(_db.storeProfiles)..limit(1)).watchSingleOrNull();

  Future<StoreProfile?> get() =>
      (_db.select(_db.storeProfiles)..limit(1)).getSingleOrNull();

  /// Used inside the setup transaction.
  Future<int> create(StoreInput input) =>
      _db.into(_db.storeProfiles).insert(input.toCompanion());

  Future<void> update(int id, StoreInput input) async {
    final companion = input
        .toCompanion()
        .copyWith(updatedAt: Value(DateTime.now()));
    await (_db.update(_db.storeProfiles)..where((t) => t.id.equals(id)))
        .write(companion);
  }
}
