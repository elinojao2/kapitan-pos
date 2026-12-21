import 'package:flutter/material.dart';

import '../../core/quantity.dart';

/// Asks for a quantity. Whole-number units reject decimals; weight and
/// volume units accept up to 3 decimals. Returns milli-units or null.
Future<int?> askQuantity(
  BuildContext context, {
  required String title,
  required String unit,
  int? initialMilli,
}) {
  return showDialog<int>(
    context: context,
    builder: (_) => _QtyDialog(title: title, unit: unit, initialMilli: initialMilli),
  );
}

class _QtyDialog extends StatefulWidget {
  const _QtyDialog({required this.title, required this.unit, this.initialMilli});
  final String title, unit;
  final int? initialMilli;

  @override
  State<_QtyDialog> createState() => _QtyDialogState();
}

class _QtyDialogState extends State<_QtyDialog> {
  late final TextEditingController _c;
  String? _error;

  bool get _decimal => ProductUnits.allowsDecimal(widget.unit);

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(
        text: widget.initialMilli == null ? '' : Qty.format(widget.initialMilli!));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() {
    final q = Qty.parse(_c.text, allowDecimal: _decimal);
    if (q == null || q <= 0) {
      setState(() => _error = _decimal
          ? 'Enter a quantity like 1 or 0.5'
          : 'Enter a whole number like 1, 2 or 12');
      return;
    }
    Navigator.of(context).pop(q);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _c,
        autofocus: true,
        keyboardType: TextInputType.numberWithOptions(decimal: _decimal),
        decoration: InputDecoration(
            labelText: 'Quantity (${ProductUnits.abbr(widget.unit)})',
            errorText: _error),
        onSubmitted: (_) => _ok(),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _ok, child: const Text('OK')),
      ],
    );
  }
}
