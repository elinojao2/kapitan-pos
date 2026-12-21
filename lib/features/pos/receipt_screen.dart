import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../repositories/sales_repository.dart';
import '../../services/pos/receipt_builder.dart';

/// Receipt preview, used right after a sale and from Sales History.
class ReceiptScreen extends ConsumerStatefulWidget {
  const ReceiptScreen({super.key, required this.saleId, this.justCompleted = false});
  final int saleId;
  final bool justCompleted;

  @override
  ConsumerState<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends ConsumerState<ReceiptScreen> {
  late final Future<SaleWithItems?> _future =
      ref.read(salesRepositoryProvider).getWithItems(widget.saleId);
  int _width = 32; // 32 = 58 mm paper, 48 = 80 mm paper

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(storeProfileProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.justCompleted ? 'Sale completed' : 'Receipt'),
        automaticallyImplyLeading: !widget.justCompleted,
      ),
      body: FutureBuilder<SaleWithItems?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snap.data;
          if (data == null) return const Center(child: Text('Receipt not found.'));
          final text = ReceiptBuilder.build(data, store, width: _width);
          return Column(children: [
            if (widget.justCompleted)
              Container(
                width: double.infinity,
                color: Colors.green.shade600,
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  const Icon(Icons.check_circle, color: Colors.white, size: 36),
                  Text('Saved as ${data.sale.receiptNo}',
                      style: const TextStyle(
                          color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  if (data.sale.paymentMethod == 'Cash')
                    Text('Change: ${ReceiptBuilder.changeText(data.sale)}',
                        style: const TextStyle(color: Colors.white, fontSize: 16)),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 32, label: Text('58 mm paper')),
                  ButtonSegment(value: 48, label: Text('80 mm paper')),
                ],
                selected: {_width},
                onSelectionChanged: (s) => setState(() => _width = s.first),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                scrollDirection: Axis.vertical,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    color: Colors.white,
                    child: Text(text,
                        style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            height: 1.25,
                            color: Colors.black)),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(children: [
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.copy),
                        label: const Text('Copy text'),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: text));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Receipt copied.')));
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: OutlinedButton(
                        onPressed: null,
                        child: Text('Print (Bluetooth: Stage 4)'),
                      ),
                    ),
                  ]),
                  if (widget.justCompleted) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.point_of_sale),
                        label: const Text('New sale'),
                        onPressed: () =>
                            Navigator.of(context).popUntil((r) => r.isFirst),
                      ),
                    ),
                  ],
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
