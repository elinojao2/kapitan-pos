import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants.dart';
import '../../core/providers.dart';
import '../assistant/assistant_sheet.dart';
import '../shell/nav_items.dart';

/// Stage 1 dashboard: store identity and quick actions.
/// Sales/profit/inventory statistics are NOT shown yet because there is no
/// sales data until Stage 2. No fake numbers.
class DashboardView extends ConsumerWidget {
  const DashboardView({super.key, required this.onOpen});
  final ValueChanged<NavItem> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProfileProvider).valueOrNull;
    final user = ref.watch(sessionProvider).user;
    final scheme = Theme.of(context).colorScheme;
    final logo = store?.logoPath;

    final actions = <(String, IconData, VoidCallback)>[
      ('New Sale', Icons.point_of_sale, () => onOpen(NavItem.newSale)),
      ('Scan Product', Icons.qr_code_scanner, () => onOpen(NavItem.scanner)),
      ('Add Product', Icons.add_box_outlined, () => onOpen(NavItem.products)),
      ('Add Stock', Icons.playlist_add, () => onOpen(NavItem.inventory)),
      ('Record Utang', Icons.edit_note, () => onOpen(NavItem.utang)),
      ('Record Expense', Icons.payments_outlined, () => onOpen(NavItem.expenses)),
      ('Print Report', Icons.print_outlined, () => onOpen(NavItem.reports)),
      ('Ask Kapitan Natoy', Icons.support_agent, () => showAssistantSheet(context)),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: scheme.surfaceContainerHighest,
                backgroundImage:
                    logo != null ? FileImage(File(logo)) : null,
                child: logo == null ? const Icon(Icons.storefront, size: 32) : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(store?.storeName ?? AppInfo.name,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800)),
                    Text('${store?.storeType ?? ''}'),
                    Text('Logged in: ${user?.displayName ?? ''}'),
                    Text(DateFormat('EEEE, MMMM d, y').format(DateTime.now()),
                        style: TextStyle(color: scheme.outline)),
                  ],
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: scheme.secondaryContainer,
          child: const Padding(
            padding: EdgeInsets.all(14),
            child: Text(
              'Sales, profit, inventory and utang numbers will appear here '
              'once the selling and inventory stages are built. '
              'They will always come from your real records.',
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text('Quick actions',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: MediaQuery.of(context).size.width > 600 ? 4 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.9,
          children: [
            for (final a in actions)
              FilledButton.tonalIcon(
                onPressed: a.$3,
                icon: Icon(a.$2),
                label: Text(a.$1, textAlign: TextAlign.center),
              ),
          ],
        ),
      ],
    );
  }
}
