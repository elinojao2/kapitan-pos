import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../repositories/product_repository.dart';
import '../../shared/product_thumb.dart';
import '../../utilities/logo_storage.dart';
import '../scanner/scanner_screen.dart';
import 'packaging_screen.dart';

/// Add / edit / duplicate a product. Pops with `true` when saved.
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen(
      {super.key, this.product, this.initialBarcode, this.duplicateOf});
  final Product? product;
  final String? initialBarcode;
  final Product? duplicateOf;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _barcode, _sku, _brand, _desc;
  late final TextEditingController _cost, _sell, _wholesale, _stock, _minStock;
  int? _categoryId;
  String _unit = 'Piece';
  DateTime? _expiry;
  String? _imagePath;
  String? _originalImage;
  String? _barcodeError;
  bool _busy = false;

  Product? get _editing => widget.product;

  static String _m(int c) => Money.format(c, symbol: '').replaceAll(',', '');

  @override
  void initState() {
    super.initState();
    final src = widget.product ?? widget.duplicateOf;
    final dup = widget.duplicateOf != null;
    _name = TextEditingController(text: src == null ? '' : dup ? '${src.name} (copy)' : src.name);
    _barcode = TextEditingController(
        text: dup ? '' : (src?.barcode ?? widget.initialBarcode ?? ''));
    _sku = TextEditingController(text: dup ? '' : (src?.sku ?? ''));
    _brand = TextEditingController(text: src?.brand ?? '');
    _desc = TextEditingController(text: src?.description ?? '');
    _cost = TextEditingController(text: src == null ? '' : _m(src.costCents));
    _sell = TextEditingController(text: src == null ? '' : _m(src.sellCents));
    _wholesale = TextEditingController(
        text: src?.wholesaleCents == null ? '' : _m(src!.wholesaleCents!));
    _stock = TextEditingController(
        text: (src == null || dup) ? '' : Qty.format(src.stockMilli));
    _minStock = TextEditingController(
        text: src == null ? '' : Qty.format(src.minStockMilli));
    _categoryId = src?.categoryId;
    _unit = src?.unit ?? 'Piece';
    _expiry = src?.expirationDate;
    _imagePath = dup ? null : src?.imagePath;
    _originalImage = _editing?.imagePath;
  }

  @override
  void dispose() {
    for (final c in [_name, _barcode, _sku, _brand, _desc, _cost, _sell, _wholesale, _stock, _minStock]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _decimal => ProductUnits.allowsDecimal(_unit);

  String? _moneyReq(String? v, String label) {
    final c = Money.parse(v ?? '');
    if (c == null) return 'Enter $label like 25 or 25.50';
    return null;
  }

  String? _qtyOpt(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    return Qty.parse(v, allowDecimal: _decimal) == null
        ? (_decimal ? 'Use a number like 10 or 2.5' : 'Use a whole number')
        : null;
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const ScannerScreen.rawCode()));
    if (code != null && mounted) {
      setState(() {
        _barcode.text = code;
        _barcodeError = null;
      });
    }
  }

  Future<void> _pickImage() async {
    try {
      final p = await LogoStorage.pickAndSaveTo(
          folder: 'product_images', prefix: 'product');
      if (p != null) setState(() => _imagePath = p);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open your photos.')));
      }
    }
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _expiry ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 15),
    );
    if (d != null) setState(() => _expiry = d);
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _barcodeError = null);
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    final user = ref.read(sessionProvider).user;
    final wholesale = Money.parse(_wholesale.text);
    final input = ProductInput(
      name: _name.text,
      barcode: _barcode.text,
      sku: _sku.text,
      categoryId: _categoryId,
      brand: _brand.text,
      description: _desc.text,
      imagePath: _imagePath,
      unit: _unit,
      costCents: Money.parse(_cost.text.isEmpty ? '0' : _cost.text) ?? 0,
      sellCents: Money.parse(_sell.text)!,
      wholesaleCents: _wholesale.text.trim().isEmpty ? null : wholesale,
      // Editing never changes stock: it goes through Inventory so every
      // change has a type, a reason and a history row.
      stockMilli: _editing != null
          ? ((await ref.read(productRepositoryProvider).getById(_editing!.id))?.stockMilli ??
              _editing!.stockMilli)
          : (Qty.parse(_stock.text.isEmpty ? '0' : _stock.text, allowDecimal: _decimal) ?? 0),
      minStockMilli: Qty.parse(_minStock.text.isEmpty ? '0' : _minStock.text, allowDecimal: _decimal) ?? 0,
      expirationDate: _expiry,
    );
    try {
      final repo = ref.read(productRepositoryProvider);
      final Product saved = _editing == null
          ? await repo.create(input, userId: user?.id)
          : await repo.update(_editing!.id, input, userId: user?.id);
      await ref.read(auditRepositoryProvider).log(
          _editing == null ? 'product_created' : 'product_updated',
          userId: user?.id,
          details: saved.name);
      if (_originalImage != null && _originalImage != _imagePath) {
        await LogoStorage.deleteFile(_originalImage);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on DuplicateBarcodeException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _barcodeError = e.toString();
        });
        _form.currentState?.validate();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not save. Please try again.')));
      }
    }
  }

  Future<void> _toggleArchive() async {
    final p = _editing!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p.isArchived ? 'Restore product?' : 'Archive product?'),
        content: Text(p.isArchived
            ? '${p.name} will be sellable again.'
            : '${p.name} will be hidden from selling. Past sales keep their records.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text(p.isArchived ? 'Restore' : 'Archive')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(productRepositoryProvider).setArchived(p.id, !p.isArchived);
    await ref.read(auditRepositoryProvider).log(
        p.isArchived ? 'product_restored' : 'product_archived',
        userId: ref.read(sessionProvider).user?.id,
        details: p.name);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final cats = ref.watch(allCategoriesProvider).valueOrNull ?? const <ProductCategory>[];
    final gap = const SizedBox(height: 14);
    final catIds = cats.map((c) => c.id).toSet();
    final catValue = catIds.contains(_categoryId) ? _categoryId : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing == null
            ? (widget.duplicateOf == null ? 'Add Product' : 'Duplicate Product')
            : 'Edit Product'),
        actions: [
          if (_editing != null)
            IconButton(
              tooltip: _editing!.isArchived ? 'Restore' : 'Archive',
              icon: Icon(_editing!.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
              onPressed: _toggleArchive,
            ),
          TextButton(
            onPressed: _busy ? null : _save,
            child: const Text('SAVE',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: Column(children: [
                ProductThumb(name: _name.text, imagePath: _imagePath, size: 96),
                Wrap(spacing: 8, children: [
                  TextButton.icon(
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(_imagePath == null ? 'Add photo' : 'Change photo'),
                    onPressed: _pickImage,
                  ),
                  if (_imagePath != null)
                    TextButton.icon(
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Remove'),
                      onPressed: () => setState(() => _imagePath = null),
                    ),
                ]),
              ]),
            ),
            gap,
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Product name *'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Product name is required.' : null,
            ),
            gap,
            TextFormField(
              controller: _barcode,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(
                labelText: 'Barcode (optional)',
                suffixIcon: IconButton(
                    tooltip: 'Scan barcode',
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: _scan),
              ),
              validator: (_) => _barcodeError,
              onChanged: (_) {
                if (_barcodeError != null) setState(() => _barcodeError = null);
              },
            ),
            gap,
            TextFormField(
              controller: _sku,
              decoration: const InputDecoration(labelText: 'SKU / product code'),
            ),
            gap,
            DropdownButtonFormField<int?>(
              key: ValueKey('cat-${cats.length}'),
              initialValue: catValue,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('No category')),
                for (final c in cats)
                  DropdownMenuItem<int?>(
                      value: c.id,
                      child: Text(c.isArchived ? '${c.name} (archived)' : c.name)),
              ],
              onChanged: (v) => _categoryId = v,
            ),
            gap,
            TextFormField(
              controller: _brand,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Brand'),
            ),
            gap,
            TextFormField(
              controller: _desc,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            gap,
            DropdownButtonFormField<String>(
              initialValue: _unit,
              decoration: const InputDecoration(labelText: 'Unit of measurement'),
              items: [
                for (final u in ProductUnits.all)
                  DropdownMenuItem(value: u, child: Text(u))
              ],
              onChanged: (v) => setState(() => _unit = v ?? _unit),
            ),
            if (_decimal)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('This unit can be sold in fractions (for example 0.5 kg).',
                    style: TextStyle(fontSize: 12)),
              ),
            gap,
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: TextFormField(
                  controller: _cost,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Cost price', prefixText: '₱ '),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? null : _moneyReq(v, 'cost'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _sell,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Selling price *', prefixText: '₱ '),
                  validator: (v) {
                    final e = _moneyReq(v, 'price');
                    if (e != null) return e;
                    return Money.parse(v!)! <= 0 ? 'Price must be above 0' : null;
                  },
                ),
              ),
            ]),
            gap,
            TextFormField(
              controller: _wholesale,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Wholesale price (optional)', prefixText: '₱ '),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? null : _moneyReq(v, 'price'),
            ),
            gap,
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: TextFormField(
                  controller: _stock,
                  readOnly: _editing != null,
                  keyboardType: TextInputType.numberWithOptions(decimal: _decimal),
                  decoration: InputDecoration(
                      labelText: 'Stock on hand (${ProductUnits.abbr(_unit)})',
                      helperText: _editing != null ? 'Change it in Inventory' : null,
                      suffixIcon: _editing != null ? const Icon(Icons.lock_outline, size: 18) : null),
                  validator: _qtyOpt,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _minStock,
                  keyboardType: TextInputType.numberWithOptions(decimal: _decimal),
                  decoration: const InputDecoration(labelText: 'Low-stock level'),
                  validator: _qtyOpt,
                ),
              ),
            ]),
            if (_editing != null) ...[
              gap,
              OutlinedButton.icon(
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('Packages (case, pack...)'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => PackagingScreen(product: _editing!))),
              ),
            ],
            gap,
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.event_outlined),
                  label: Text(_expiry == null
                      ? 'Expiration date (optional)'
                      : 'Expires ${_expiry!.year}-${_expiry!.month.toString().padLeft(2, '0')}-${_expiry!.day.toString().padLeft(2, '0')}'),
                  onPressed: _pickExpiry,
                ),
              ),
              if (_expiry != null)
                IconButton(
                    tooltip: 'Clear date',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => _expiry = null)),
            ]),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 22, height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Text('Save product'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
