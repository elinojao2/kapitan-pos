import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/inventory_types.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../services/inventory/inventory_service.dart';

/// Remove or add stock with a reason: damaged, lost, expired, returns,
/// or a manual correction. Every change is logged.
class AdjustStockScreen extends ConsumerStatefulWidget {
  const AdjustStockScreen({super.key, required this.product, this.initialType});
  final Product product;
  final String? initialType;

  @override
  ConsumerState<AdjustStockScreen> createState() => _AdjustStockScreenState();
}

class _AdjustStockScreenState extends ConsumerState<AdjustStockScreen> {
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  late String _type = widget.initialType ?? MovementTypes.damaged;
  bool _increase = true; // only used for manual adjustment
  bool _busy = false;
  String? _error;

  bool get _decimal => ProductUnits.allowsDecimal(widget.product.unit);

  int get _sign {
    final d = MovementTypes.direction(_type);
    return d != 0 ? d : (_increase ? 1 : -1);
  }

  int? get _qtyMilli => Qty.parse(_qty.text, allowDecimal: _decimal);

  @override
  void dispose() {
    _qty.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final q = _qtyMilli;
    if (q == null || q <= 0) {
      setState(() => _error = _decimal
          ? 'Enter a quantity like 1 or 0.5'
          : 'Enter a whole number like 1, 2 or 12');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(inventoryServiceProvider).adjust(
            productId: widget.product.id,
            type: _type,
            qtyMilli: q * _sign,
            reason: _reason.text,
            userId: ref.read(sessionProvider).user?.id,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Stock updated.')));
      Navigator.of(context).pop(true);
    } on InventoryException catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.message; });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not save. Nothing was changed.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final scheme = Theme.of(context).colorScheme;
    final q = _qtyMilli;
    final preview = (q == null || q <= 0) ? null : p.stockMilli + q * _sign;
    return Scaffold(
      appBar: AppBar(title: const Text('Adjust stock')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(p.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text('On hand now: ${Qty.format(p.stockMilli)} ${ProductUnits.abbr(p.unit)}'),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Reason type'),
            items: [
              for (final t in MovementTypes.adjustable)
                DropdownMenuItem(value: t, child: Text(MovementTypes.label(t)))
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          if (_type == MovementTypes.manual) ...[
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Add stock'), icon: Icon(Icons.add)),
                ButtonSegment(value: false, label: Text('Remove stock'), icon: Icon(Icons.remove)),
              ],
              selected: {_increase},
              onSelectionChanged: (s) => setState(() => _increase = s.first),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _qty,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(decimal: _decimal),
            decoration: InputDecoration(
                labelText: 'Quantity (${ProductUnits.abbr(p.unit)})'),
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            decoration: InputDecoration(
              labelText: _type == MovementTypes.manual
                  ? 'Reason (required)'
                  : 'Note (optional)',
            ),
          ),
          const SizedBox(height: 16),
          if (preview != null)
            Card(
              color: preview < 0 ? scheme.errorContainer : scheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('Stock will become'),
                  Text('${Qty.format(p.stockMilli)}  →  ${Qty.format(preview)}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                ]),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!,
                  style: TextStyle(color: scheme.error, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 22, height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('Save adjustment'),
          ),
        ],
      ),
    );
  }
}
