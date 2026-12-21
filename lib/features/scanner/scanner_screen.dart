import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/providers.dart';
import '../../repositories/product_repository.dart';
import '../products/product_form_screen.dart';

enum ScanMode { rawCode, product }

/// Camera barcode scanner.
///
/// * [ScannerScreen.rawCode]: closes and returns the scanned text (used by
///   the product form's barcode field).
/// * [ScannerScreen.product]: looks the code up. Found -> [onProduct] is
///   called and its returned message is shown. Not found -> the
///   "Product not found." dialog with the four required options.
class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen.rawCode({super.key})
      : mode = ScanMode.rawCode,
        onProduct = null;

  const ScannerScreen.product({super.key, required this.onProduct})
      : mode = ScanMode.product;

  final ScanMode mode;

  /// Returns a short status message for the cashier.
  final Future<String> Function(SellableMatch match)? onProduct;

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.qrCode,
    ],
    detectionSpeed: DetectionSpeed.normal,
  );

  bool _continuous = false;
  bool _handling = false;
  String? _lastCode;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? _status;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _feedback() {
    final prefs = ref.read(prefsValueProvider);
    if (prefs.scanSound) SystemSound.play(SystemSoundType.click);
    if (prefs.scanVibrate) HapticFeedback.mediumImpact();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handling) return;
    final code = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .where((c) => c.trim().isNotEmpty)
        .firstOrNull;
    if (code == null) return;
    // Ignore the same barcode seen again within 1.5 s (camera sees it on
    // every frame), so one scan = one item.
    final now = DateTime.now();
    if (code == _lastCode && now.difference(_lastAt) < const Duration(milliseconds: 1500)) {
      return;
    }
    _lastCode = code;
    _lastAt = now;
    await _handle(code.trim());
  }

  Future<void> _handle(String code) async {
    if (_handling) return;
    _handling = true;
    try {
      _feedback();
      if (widget.mode == ScanMode.rawCode) {
        if (mounted) Navigator.of(context).pop(code);
        return;
      }
      final match = await ref.read(productRepositoryProvider).findSellableMatch(code);
      if (!mounted) return;
      if (match != null) {
        final msg = await widget.onProduct!(match);
        if (!mounted) return;
        if (_continuous) {
          setState(() => _status = msg);
        } else {
          Navigator.of(context).pop();
        }
        return;
      }
      await _unknown(code);
    } finally {
      _handling = false;
      _lastAt = DateTime.now();
    }
  }

  Future<void> _unknown(String code) async {
    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Product not found.'),
        content: Text('No product has the barcode\n$code'),
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          FilledButton.icon(
            icon: const Icon(Icons.add_box_outlined),
            label: const Text('Add New Product'),
            onPressed: () => Navigator.pop(ctx, 'add'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scan Again'),
            onPressed: () => Navigator.pop(ctx, 'again'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.keyboard_outlined),
            label: const Text('Enter Barcode Manually'),
            onPressed: () => Navigator.pop(ctx, 'manual'),
          ),
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('Cancel')),
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'add':
        final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
            builder: (_) => ProductFormScreen(initialBarcode: code)));
        if (!mounted) return;
        if (saved == true) {
          final p = await ref.read(productRepositoryProvider).findSellableMatch(code);
          if (p != null && mounted) {
            final msg = await widget.onProduct!(p);
            if (mounted) setState(() => _status = msg);
          }
        }
      case 'manual':
        await _manualEntry();
      case 'cancel':
        Navigator.of(context).pop();
      default:
        break; // scan again: just keep scanning
    }
  }

  Future<void> _manualEntry() async {
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter barcode'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Barcode or SKU'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('OK')),
        ],
      ),
    );
    c.dispose();
    if (code != null && code.trim().isNotEmpty && mounted) {
      _handling = false;
      await _handle(code.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.mode == ScanMode.product;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(product ? 'Scan product' : 'Scan barcode'),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (_, s, __) => IconButton(
              tooltip: 'Flashlight',
              icon: Icon(s.torchState == TorchState.on ? Icons.flash_on : Icons.flash_off),
              onPressed: s.torchState == TorchState.unavailable
                  ? null
                  : () => _controller.toggleTorch(),
            ),
          ),
          IconButton(
            tooltip: 'Type barcode',
            icon: const Icon(Icons.keyboard_outlined),
            onPressed: _manualEntry,
          ),
        ],
      ),
      body: Stack(children: [
        MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          errorBuilder: (context, error, child) {
            final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.no_photography_outlined, color: Colors.white, size: 56),
                  const SizedBox(height: 12),
                  Text(
                    denied
                        ? 'Camera permission was denied.\nAllow Camera for KAPITAN POS in your phone Settings, or type the barcode instead.'
                        : 'The camera could not start.\nYou can still type the barcode.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                  if (!denied) ...[
                    const SizedBox(height: 8),
                    // The real reason, so a failure can be diagnosed.
                    Text(
                      'Reason: ${error.errorCode.name}'
                      '${(error.errorDetails?.message ?? '').isEmpty ? '' : '\n${error.errorDetails!.message}'}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    icon: const Icon(Icons.keyboard_outlined),
                    label: const Text('Enter barcode manually'),
                    onPressed: _manualEntry,
                  ),
                ]),
              ),
            );
          },
        ),
        Center(
          child: Container(
            width: 280,
            height: 160,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.orangeAccent, width: 3),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            color: Colors.black87,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (_status != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_status!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.greenAccent,
                            fontSize: 16,
                            fontWeight: FontWeight.w700)),
                  ),
                if (product)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Keep scanning (continuous)',
                        style: TextStyle(color: Colors.white)),
                    value: _continuous,
                    onChanged: (v) => setState(() => _continuous = v),
                  )
                else
                  const Text('Point the camera at the barcode',
                      style: TextStyle(color: Colors.white70)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
