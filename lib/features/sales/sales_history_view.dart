import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../repositories/sales_repository.dart';
import '../../services/pos/checkout_service.dart';
import '../pos/receipt_screen.dart';

class SalesHistoryView extends ConsumerStatefulWidget {
  const SalesHistoryView({super.key});

  @override
  ConsumerState<SalesHistoryView> createState() => _SalesHistoryViewState();
}

class _SalesHistoryViewState extends ConsumerState<SalesHistoryView> {
  String _query = '';
  String _range = 'today'; // today | 7d | all
  String? _method;

  DateTime? get _from {
    final n = DateTime.now();
    switch (_range) {
      case 'today':
        return DateTime(n.year, n.month, n.day);
      case '7d':
        return DateTime(n.year, n.month, n.day - 6);
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = SalesFilter(query: _query, from: _from, paymentMethod: _method);
    final sales = ref.watch(salesListProvider(filter));
    final scheme = Theme.of(context).colorScheme;

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: TextField(
          decoration: const InputDecoration(
              hintText: 'Search receipt number or cashier',
              prefixIcon: Icon(Icons.search),
              isDense: true),
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      SizedBox(
        height: 46,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            for (final r in const [('today', 'Today'), ('7d', 'Last 7 days'), ('all', 'All time')])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(r.$2),
                  selected: _range == r.$1,
                  onSelected: (_) => setState(() => _range = r.$1),
                ),
              ),
            const SizedBox(width: 8),
            for (final m in PaymentMethods.all)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: Text(m),
                  selected: _method == m,
                  onSelected: (v) => setState(() => _method = v ? m : null),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: sales.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: Text('Could not load sales.')),
          data: (list) {
            if (list.isEmpty) {
              return const Center(child: Text('No sales found.'));
            }
            final total = list
                .where((s) => s.status == 'completed')
                .fold<int>(0, (a, s) => a + s.totalCents);
            return Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('${list.length} sale(s)'),
                  Text('Total ${Money.format(total)}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.only(bottom: 110),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final s = list[i];
                    final t = s.createdAt;
                    final when =
                        '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}  '
                        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: scheme.primaryContainer,
                        child: Icon(Icons.receipt_long, color: scheme.onPrimaryContainer),
                      ),
                      title: Text(s.receiptNo,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('$when · ${s.paymentMethod}'
                          '${s.cashierName.isEmpty ? '' : ' · ${s.cashierName}'}'),
                      trailing: Text(Money.format(s.totalCents),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ReceiptScreen(saleId: s.id))),
                    );
                  },
                ),
              ),
            ]);
          },
        ),
      ),
    ]);
  }
}
