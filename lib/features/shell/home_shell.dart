import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/providers.dart';
import '../assistant/assistant_sheet.dart';
import '../dashboard/dashboard_view.dart';
import '../inventory/inventory_view.dart';
import '../pos/pos_view.dart';
import '../products/products_view.dart';
import '../sales/sales_history_view.dart';
import '../scanner/scan_lookup_view.dart';
import '../settings/about_view.dart';
import '../settings/settings_view.dart';
import 'coming_soon_view.dart';
import 'nav_items.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  NavItem _selected = NavItem.dashboard;

  void _open(NavItem item) => setState(() => _selected = item);

  Widget _body() {
    switch (_selected) {
      case NavItem.dashboard:
        return DashboardView(onOpen: _open);
      case NavItem.newSale:
        return const PosView();
      case NavItem.scanner:
        return const ScanLookupView();
      case NavItem.products:
        return const ProductsView();
      case NavItem.inventory:
        return const InventoryView();
      case NavItem.salesHistory:
        return const SalesHistoryView();
      case NavItem.settings:
        return const SettingsView();
      case NavItem.about:
        return const AboutView();
      default:
        return ComingSoonView(item: _selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsValueProvider);
    final store = ref.watch(storeProfileProvider).valueOrNull;
    final user = ref.watch(sessionProvider).user;
    final logo = store?.logoPath;

    return PopScope(
      canPop: _selected == NavItem.dashboard,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _open(NavItem.dashboard);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_selected.label),
          actions: [
            if (prefs.assistantEnabled)
              IconButton(
                tooltip: 'Ask Kapitan Natoy',
                icon: const CircleAvatar(
                  radius: 14,
                  backgroundImage: AssetImage(Assets.natoy),
                ),
                onPressed: () => showAssistantSheet(context),
              ),
            IconButton(
              tooltip: 'Lock',
              icon: const Icon(Icons.lock_outline),
              onPressed: () => ref.read(sessionProvider.notifier).lock(),
            ),
          ],
        ),
        drawer: Drawer(
          child: SafeArea(
            child: Column(children: [
              UserAccountsDrawerHeader(
                decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary),
                currentAccountPicture: CircleAvatar(
                  backgroundColor: Colors.white,
                  backgroundImage: logo != null
                      ? FileImage(File(logo)) as ImageProvider
                      : const AssetImage(Assets.logo),
                ),
                accountName: Text(store?.storeName ?? AppInfo.name,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                accountEmail: Text(user?.displayName ?? ''),
              ),
              Expanded(
                child: ListView(padding: EdgeInsets.zero, children: [
                  for (final item in NavItem.values)
                    ListTile(
                      leading: Icon(item.icon),
                      title: Text(item.label),
                      selected: item == _selected,
                      trailing: item.isBuilt
                          ? null
                          : Text('Stage ${item.stage}',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(context).colorScheme.outline)),
                      onTap: () {
                        Navigator.of(context).pop(); // close drawer
                        _open(item);
                      },
                    ),
                ]),
              ),
            ]),
          ),
        ),
        body: Stack(children: [
          Positioned.fill(child: _body()),
          if (prefs.floatingAssistant && _selected != NavItem.newSale)
            Positioned(
              right: 16,
              bottom: 16,
              child: Tooltip(
                message: 'Ask Kapitan Natoy',
                child: GestureDetector(
                  onTap: () => showAssistantSheet(context),
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Theme.of(context).colorScheme.secondary,
                          width: 3),
                      boxShadow: const [
                        BoxShadow(blurRadius: 6, color: Colors.black26)
                      ],
                      image: const DecorationImage(
                          image: AssetImage(Assets.natoy), fit: BoxFit.cover),
                    ),
                  ),
                ),
              ),
            ),
        ]),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: _selected == NavItem.newSale
            ? null
            : FloatingActionButton.extended(
                onPressed: () => _open(NavItem.newSale),
                icon: const Icon(Icons.point_of_sale),
                label: const Text('New Sale',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
      ),
    );
  }
}
