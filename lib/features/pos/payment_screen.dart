import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../services/pos/checkout_service.dart';
import 'receipt_screen.dart';

String _newTxnId() {
  final r = Random.secure();
  return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

/// Payment and change. One transaction id is created when this screen opens;
/// tapping "Complete sale" twice can never create two sales.
class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({super.key});

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  final String _txnId = _newTxnId();
  final _received = TextEditingController();
  String _method = PaymentMethods.cash;
  bool _busy = false;
  String? _error;

  static const _quick = [20, 50, 100, 200, 500, 1000];

  @override
  void dispose() {
    _received.dispose();
    super.dispose();
  }

  int get _receivedCents => Money.parse(_received.text) ?? 0;

  Future<void> _complete() async {
    if (_busy) return;
    final cart = ref.read(cartProvider);
    final isCash = _method == PaymentMethods.cash;
    if (isCash && _receivedCents < cart.totalCents) {
      setState(() => _error = 'The amount received is not enough.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final user = ref.read(sessionProvider).user;
    try {
      final sale = await ref.read(checkoutServiceProvider).checkout(CheckoutRequest(
            txnUuid: _txnId,
            cart: cart,
            paymentMethod: _method,
            receivedCents: isCash ? _receivedCents : cart.totalCents,
            cashierId: user?.id,
            cashierName: user?.displayName ?? '',
          ));
      ref.read(cartProvider.notifier).clear();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => ReceiptScreen(saleId: sale.id, justCompleted: true)));
    } on CheckoutException catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.message; });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not save the sale. Nothing was charged. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final total = cart.totalCents;
    final isCash = _method == PaymentMethods.cash;
    final change = _receivedCents - total;
    final scheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Payment')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              color: scheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(children: [
                  const Text('Amount to pay'),
                  Text(Money.format(total),
                      style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900)),
                  Text('${cart.itemCount} item(s)'),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in PaymentMethods.all)
                ChoiceChip(
                  label: Text(m),
                  selected: _method == m,
                  onSelected: _busy ? null : (_) => setState(() { _method = m; _error = null; }),
                ),
            ]),
            const SizedBox(height: 16),
            if (isCash) ...[
              TextField(
                controller: _received,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                decoration: const InputDecoration(labelText: 'Amount received', prefixText: '₱ '),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ActionChip(
                  label: const Text('Exact amount'),
                  onPressed: () => setState(() => _received.text =
                      Money.format(total, symbol: '').replaceAll(',', '')),
                ),
                for (final v in _quick)
                  ActionChip(
                    label: Text('₱${v >= 1000 ? '1,000' : v}'),
                    onPressed: () => setState(() => _received.text = '$v'),
                  ),
              ]),
              const SizedBox(height: 16),
              Card(
                color: change >= 0 && _receivedCents > 0
                    ? Colors.green.shade50
                    : scheme.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(change >= 0 || _receivedCents == 0 ? 'Change' : 'Still needed',
                        style: const TextStyle(fontSize: 18)),
                    Text(
                        _receivedCents == 0
                            ? '—'
                            : Money.format(change.abs()),
                        style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: change < 0 && _receivedCents > 0
                                ? scheme.error
                                : Colors.green.shade800)),
                  ]),
                ),
              ),
            ] else
              Card(
                color: scheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                      '$_method payments are recorded by hand. KAPITAN POS does not '
                      'check them with the bank or app. Confirm the payment arrived '
                      'on your own $_method account before completing the sale.'),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!,
                    style: TextStyle(color: scheme.error, fontWeight: FontWeight.w700)),
              ),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: _busy
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Icon(Icons.check_circle_outline),
              label: Text(isCash ? 'Complete sale' : 'I confirm payment received - Complete sale'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
              onPressed: _busy || cart.isEmpty ? null : _complete,
            ),
          ],
        ),
      ),
    );
  }
}
