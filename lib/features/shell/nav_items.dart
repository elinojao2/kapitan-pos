import 'package:flutter/material.dart';

/// The 17 main menu entries from the spec.
/// [stage] is the build stage in which the screen becomes functional
/// (0 = already working in the current build).
enum NavItem {
  dashboard('Dashboard', Icons.dashboard_outlined, 0),
  newSale('New Sale', Icons.point_of_sale, 2),
  scanner('Barcode Scanner', Icons.qr_code_scanner, 2),
  products('Products', Icons.inventory_2_outlined, 2),
  inventory('Inventory', Icons.warehouse_outlined, 3),
  salesHistory('Sales History', Icons.receipt_long_outlined, 2),
  utang('Utang / Credit', Icons.account_balance_wallet_outlined, 5),
  customers('Customers', Icons.people_outline, 5),
  expenses('Expenses', Icons.payments_outlined, 5),
  suppliers('Suppliers', Icons.local_shipping_outlined, 5),
  reports('Reports', Icons.bar_chart, 5),
  assistant('Kapitan Natoy AI Assistant', Icons.support_agent, 6),
  printer('Bluetooth Printer', Icons.print_outlined, 4),
  backup('Backup and Restore', Icons.backup_outlined, 7),
  users('User Management', Icons.manage_accounts_outlined, 7),
  settings('Settings', Icons.settings_outlined, 0),
  about('About KAPITAN POS', Icons.info_outline, 0);

  const NavItem(this.label, this.icon, this.stage);
  final String label;
  final IconData icon;
  final int stage;

  bool get isBuilt => stage == 0;
}
