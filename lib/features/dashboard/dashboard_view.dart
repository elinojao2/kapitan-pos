import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../repositories/sales_repository.dart';
import '../assistant/assistant_sheet.dart';
import '../shell/nav_items.dart';

/// Every number here is calculated from real database rows.
/// Expenses, credit (utang) and net profit appear in Stage 5.
class DashboardView extends ConsumerWidget {
  const DashboardView({super.key, required this.onOpen});
  final ValueChanged<NavItem> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProfileProvider).valueOrNull;
    final user = ref.watch(sessionProvider).user;
    final stats = ref.watch(dashboardProvider).valueOrNull;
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

    Widget tile(String label, String value, IconData icon, {Color? color, VoidCallback? onTap}) =>
        Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(children: [
                    Icon(icon, size: 20, color: color ?? scheme.primary),
                    const SizedBox(width: 6),
                    Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
                  ]),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
          ),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: scheme.surfaceContainerHighest,
                backgroundImage: logo != null ? FileImage(File(logo)) : null,
                child: logo == null ? const Icon(Icons.storefront, size: 30) : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(store?.storeName ?? AppInfo.name,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  Text('Logged in: ${user?.displayName ?? ''}'),
                  Text(DateFormat('EEEE, MMMM d, y').format(DateTime.now()),
                      style: TextStyle(color: scheme.outline)),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        if (stats == null)
          const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()))
        else ...[
          const Text("Today",
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: MediaQuery.of(context).size.width > 700 ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.9,
            children: [
              tile("Today's sales", Money.format(stats.salesCents), Icons.payments,
                  onTap: () => onOpen(NavItem.salesHistory)),
              tile('Transactions', '${stats.transactions}', Icons.receipt_long,
                  onTap: () => onOpen(NavItem.salesHistory)),
              tile('Gross profit', Money.format(stats.grossProfitCents), Icons.trending_up,
                  color: Colors.green.shade700),
              tile('Inventory value (at cost)', Money.format(stats.inventoryValueCents),
                  Icons.warehouse_outlined,
                  onTap: () => onOpen(NavItem.inventory)),
              tile('Products', '${stats.productCount}', Icons.inventory_2_outlined,
                  onTap: () => onOpen(NavItem.products)),
              tile('Units in stock', Qty.format(stats.inventoryQtyMilli), Icons.stacked_bar_chart,
                  onTap: () => onOpen(NavItem.inventory)),
              tile('Low stock', '${stats.lowStockCount}', Icons.warning_amber_rounded,
                  color: Colors.orange.shade800, onTap: () => onOpen(NavItem.inventory)),
              tile('Out of stock', '${stats.outOfStockCount}', Icons.remove_shopping_cart_outlined,
                  color: scheme.error, onTap: () => onOpen(NavItem.inventory)),
              tile('Expiring soon', '${stats.expiringCount}', Icons.hourglass_bottom,
                  color: Colors.deepOrange.shade700, onTap: () => onOpen(NavItem.inventory)),
              tile('Expired in stock', '${stats.expiredCount}', Icons.event_busy,
                  color: scheme.error, onTap: () => onOpen(NavItem.inventory)),
            ],
          ),
          const SizedBox(height: 16),
          _WeekChart(values: stats.last7Days),
          const SizedBox(height: 16),
          _Breakdown(stats: stats),
        ],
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
        const SizedBox(height: 10),
        const Text(
            'Expenses, utang and net profit are added in Stage 5. '
            '"Gross profit" = sales minus the cost of the items sold.',
            style: TextStyle(fontSize: 12)),
      ],
    );
  }
}

class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.values});
  final List<int> values;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxV = values.fold<int>(0, (m, v) => v > m ? v : m);
    final today = DateTime.now();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Sales, last 7 days',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          SizedBox(
            height: 130,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < values.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        if (values[i] > 0)
                          Text(Money.format(values[i], symbol: '').replaceAll('.00', ''),
                              style: const TextStyle(fontSize: 9)),
                        const SizedBox(height: 2),
                        Container(
                          height: maxV == 0 ? 2 : (4 + 86 * values[i] / maxV),
                          decoration: BoxDecoration(
                            color: i == values.length - 1 ? scheme.secondary : scheme.primary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                            DateFormat('E').format(
                                DateTime(today.year, today.month, today.day - (6 - i))),
                            style: const TextStyle(fontSize: 10)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.stats});
  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final pay = stats.paymentBreakdown.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Payment methods today',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          if (pay.isEmpty) const Text('No sales yet today.'),
          for (final e in pay)
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(e.key),
              Text(Money.format(e.value), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          const Divider(height: 24),
          const Text('Best sellers today', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          if (stats.topProducts.isEmpty) const Text('No sales yet today.'),
          for (final t in stats.topProducts)
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Expanded(child: Text(t.$1, overflow: TextOverflow.ellipsis)),
              Text('× ${Qty.format(t.$2)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
        ]),
      ),
    );
  }
}
