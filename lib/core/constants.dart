class AppInfo {
  AppInfo._();
  static const String name = 'KAPITAN POS';
  static const String tagline = 'Your Smart Sari-Sari Store Assistant';
  static const String assistantName = 'Kapitan Natoy';
  static const String assistantRole = 'Your Offline POS Assistant';
  static const String version = '0.3.0';
  static const String stage = 'Stage 3 - Inventory';
}

class Assets {
  Assets._();
  static const String logo = 'assets/images/kapitan_pos_logo.png';
  // Replace this file to change the official Kapitan Natoy photo.
  static const String natoy = 'assets/images/kapitan_natoy.png';
}

class StoreTypes {
  StoreTypes._();
  static const List<String> all = [
    'Sari-Sari Store',
    'Mini Grocery',
    'Convenience Store',
    'Retail Store',
    'Wholesale Store',
    'Food Store',
    'Other',
  ];
}

class AppLanguages {
  AppLanguages._();
  static const Map<String, String> all = {
    'en': 'English',
    'tl': 'Filipino / Tagalog',
    'ceb': 'Cebuano / Bisaya',
  };

  /// Welcome messages exactly as specified for Kapitan Natoy.
  static const Map<String, String> natoyWelcome = {
    'tl':
        'Hello! Ako si Kapitan Natoy, ang iyong KAPITAN POS Assistant. Paano kita matutulungan ngayon?',
    'en':
        "Hello! I'm Kapitan Natoy, your KAPITAN POS Assistant. How can I help you today?",
    'ceb':
        'Maayong adlaw! Ako si Kapitan Natoy, ang imong KAPITAN POS Assistant. Unsa akong ikatabang nimo karon?',
  };
}

class SettingKeys {
  SettingKeys._();
  static const String setupCompleted = 'setup_completed';
  static const String themeMode = 'theme_mode'; // system|light|dark
  static const String textScale = 'text_scale'; // small|normal|large
  static const String assistantEnabled = 'assistant_enabled';
  static const String floatingAssistant = 'floating_assistant';
  static const String autoLockMinutes = 'auto_lock_minutes';
  static const String allowNegativeStock = 'allow_negative_stock';
  static const String allowDiscounts = 'allow_discounts';
  static const String scanSound = 'scan_sound';
  static const String scanVibrate = 'scan_vibrate';
  static const String receiptSeq = 'receipt_seq';
  static const String expiryWarnDays = 'expiry_warn_days';
}
