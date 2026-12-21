import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../repositories/product_repository.dart';
import '../../services/inventory/inventory_service.dart';
import 'product_picker_screen.dart';

/// Record a delivery: who it came from, what arrived, at what cost.
class ReceiveStockScreen extends ConsumerStatefulWidget {
  const ReceiveStockScreen({super.key});

  @override
  ConsumerState<ReceiveStockScreen> createState() => _ReceiveStockScreenState();
}

class _Row {
  _Row(this.product, this.pack)
      : qty = TextEditingController(text: '1'),
        cost = TextEditingController(
            text: _fmt(pack?.costCents ?? product.costCents * (pack?.perPackMilli ?? 1000) ~/ 1000));
  final Product product;
  final ProductPackaging? pack;
  final TextEditingController qty;
  final TextEditingController cost;
  DateTime? expiry;

  static String _fmt(int cents) =>
      cents <= 0 ? '' : Money.format(cents, symbol: '').replaceAll(',', '');

  bool get decimal => pack == null && ProductUnits.allowsDecimal(product.unit);
  String get unitLabel => pack == null ? ProductUnits.abbr(product.unit) : pack!.unit.toLowerCase();

  void dispose() {
    qty.dispose();
    cost.dispose();
  }
}

class _ReceiveStockScreenState extends ConsumerState<ReceiveStockScreen> {
  final _supplier = TextEditingController();
  final _reference = TextEditingController();
  final _note = TextEditingController();
  final List<_Row> _rows = [];
  bool _updateCost = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _supplier.dispose();
    _reference.dispose();
    _note.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    final m = await Navigator.of(context).push<SellableMatch>(MaterialPageRoute(
        builder: (_) => const ProductPickerScreen(title: 'Add product to receive')));
    if (m == null || !mounted) return;
    ProductPackaging? pack = m.pack;
    if (pack == null) {
      final packs = await ref.read(productRepositoryProvider).packagingsFor(m.product.id);
      if (packs.isNotEmpty && mounted) {
        pack = await showModalBottomSheet<ProductPackaging?>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => ListView(shrinkWrap: true, children: [
            ListTile(
              title: Text('Single ${m.product.unit.toLowerCase()}'),
              subtitle: const Text('Receive in single units'),
              onTap: () => Navigator.pop(ctx, null),
            ),
            for (final k in packs)
              ListTile(
                title: Text('${k.name} (${Qty.format(k.perPackMilli)} per ${k.unit.toLowerCase()})'),
                subtitle: const Text('Receive whole cases / packs'),
                onTap: () => Navigator.pop(ctx, k),
              ),
          ]),
        );
      }
    }
    if (!mounted) return;
    setState(() => _rows.add(_Row(m.product, pack)));
  }

  Future<void> _pickExpiry(_Row r) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: r.expiry ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 15),
    );
    if (d != null) setState(() => r.expiry = d);
  }

  Future<void> _save() async {
    if (_busy) return;
    final lines = <ReceiveLine>[];
    for (final r in _rows) {
      final q = Qty.parse(r.qty.text, allowDecimal: r.decimal);
      if (q == null || q <= 0) {
        setState(() => _error = 'Check the quantity for "${r.product.name}".');
        return;
      }
      final c = r.cost.text.trim().isEmpty ? 0 : Money.parse(r.cost.text);
      if (c == null) {
        setState(() => _error = 'Check the cost for "${r.product.name}".');
        return;
      }
      lines.add(ReceiveLine(
          product: r.product, pack: r.pack, qtyMilli: q, unitCostCents: c, expiry: r.expiry));
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(inventoryServiceProvider).receiveStock(
            lines: lines,
            supplier: _supplier.text,
            reference: _reference.text,
            note: _note.text,
            updateCost: _updateCost,
            userId: ref.read(sessionProvider).user?.id,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Stock received: ${lines.length} item(s).')));
      Navigator.of(context).pop(true);
    } on InventoryException catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.message; });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not save. Nothing was changed. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Receive stock')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _supplier,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Supplier (optional)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reference,
            decoration: const InputDecoration(labelText: 'Delivery / invoice no. (optional)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          const SizedBox(height: 16),
          Row(children: [
            const Expanded(
                child: Text('Items received',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            FilledButton.icon(
                icon: const Icon(Icons.add), label: const Text('Add item'), onPressed: _add),
          ]),
          const SizedBox(height: 8),
          if (_rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No items yet. Tap "Add item" to search or scan a product.',
                  textAlign: TextAlign.center),
            ),
          for (var i = 0; i < _rows.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                          _rows[i].pack == null
                              ? _rows[i].product.name
                              : '${_rows[i].product.name} (${_rows[i].pack!.name})',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _rows.removeAt(i).dispose()),
                    ),
                  ]),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: TextField(
                        controller: _rows[i].qty,
                        keyboardType: TextInputType.numberWithOptions(decimal: _rows[i].decimal),
                        decoration: InputDecoration(
                            labelText: 'Quantity (${_rows[i].unitLabel})'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _rows[i].cost,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                            labelText: 'Cost per ${_rows[i].unitLabel}',
                            prefixText: '₱ '),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: Text(_rows[i].expiry == null
                          ? 'Expiry date (optional)'
                          : '${_rows[i].expiry!.year}-${_rows[i].expiry!.month.toString().padLeft(2, '0')}-${_rows[i].expiry!.day.toString().padLeft(2, '0')}'),
                      onPressed: () => _pickExpiry(_rows[i]),
                    ),
                    if (_rows[i].expiry != null)
                      IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() => _rows[i].expiry = null)),
                  ]),
                  if (_rows[i].pack != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                          'Adds ${Qty.format((Qty.parse(_rows[i].qty.text, allowDecimal: false) ?? 0) * _rows[i].pack!.perPackMilli ~/ 1000)} '
                          '${ProductUnits.abbr(_rows[i].product.unit)} to stock',
                          style: TextStyle(fontSize: 12, color: scheme.outline)),
                    ),
                ]),
              ),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Update the product cost price'),
            subtitle: const Text('Uses this delivery\'s cost (latest cost)'),
            value: _updateCost,
            onChanged: (v) => setState(() => _updateCost = v),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_error!,
                  style: TextStyle(color: scheme.error, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: _busy
                ? const SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Icon(Icons.check),
            label: const Text('Save received stock'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
            onPressed: (_busy || _rows.isEmpty) ? null : _save,
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
