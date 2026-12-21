import 'package:drift/drift.dart';
import 'package:flutter/material.dart' show ThemeMode;

import '../core/constants.dart';
import '../database/app_database.dart';

/// Immutable snapshot of user preferences, with safe defaults.
class AppPrefs {
  const AppPrefs(this._values);
  final Map<String, String> _values;

  static const AppPrefs defaults = AppPrefs({});

  String get themeMode => _values[SettingKeys.themeMode] ?? 'system';
  String get textScale => _values[SettingKeys.textScale] ?? 'normal';
  bool get assistantEnabled => _values[SettingKeys.assistantEnabled] != 'false';
  bool get floatingAssistant =>
      assistantEnabled && _values[SettingKeys.floatingAssistant] != 'false';
  int get autoLockMinutes =>
      int.tryParse(_values[SettingKeys.autoLockMinutes] ?? '') ?? 5;

  /// Off by default: a sale can never push stock below zero.
  bool get allowNegativeStock =>
      _values[SettingKeys.allowNegativeStock] == 'true';
  int get expiryWarnDays =>
      int.tryParse(_values[SettingKeys.expiryWarnDays] ?? '') ?? 30;
  bool get allowDiscounts => _values[SettingKeys.allowDiscounts] != 'false';
  bool get scanSound => _values[SettingKeys.scanSound] != 'false';
  bool get scanVibrate => _values[SettingKeys.scanVibrate] != 'false';

  double get textScaleFactor {
    switch (textScale) {
      case 'small':
        return 0.9;
      case 'large':
        return 1.2;
      default:
        return 1.0;
    }
  }

  ThemeMode get flutterThemeMode {
    switch (themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }
}

class SettingsRepository {
  SettingsRepository(this._db);
  final AppDatabase _db;

  Stream<AppPrefs> watch() => _db.select(_db.appSettings).watch().map(
        (rows) => AppPrefs({for (final r in rows) r.settingKey: r.settingValue}),
      );

  Future<String?> get(String key) async {
    final row = await (_db.select(_db.appSettings)
          ..where((t) => t.settingKey.equals(key)))
        .getSingleOrNull();
    return row?.settingValue;
  }

  Future<void> set(String key, String value) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
          AppSettingsCompanion.insert(settingKey: key, settingValue: value));
}
