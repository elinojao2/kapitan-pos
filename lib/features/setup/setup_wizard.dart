import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/providers.dart';
import '../../services/authentication/auth_service.dart';
import '../../shared/pin_pad.dart';
import '../../shared/store_form.dart';

/// First-time store registration. Fully offline: no account, no email
/// verification.
class SetupWizard extends ConsumerStatefulWidget {
  const SetupWizard({super.key});

  @override
  ConsumerState<SetupWizard> createState() => _SetupWizardState();
}

class _SetupWizardState extends ConsumerState<SetupWizard> {
  final _form = StoreFormController();
  final _keys = List.generate(4, (_) => GlobalKey<FormState>());
  int _step = 0;
  bool _saving = false;
  String _pin = '';
  String _pin2 = '';
  bool _confirmingPin = false;
  String? _pinError;

  static const _titles = [
    'Your store',
    'Owner & contact',
    'Store address',
    'Hours & receipts',
    'Create your PIN',
  ];

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  void _next() {
    if (_step < 4) {
      if (!(_keys[_step].currentState?.validate() ?? false)) return;
      setState(() => _step++);
    }
  }

  void _back() {
    if (_step == 4 && _confirmingPin) {
      setState(() {
        _confirmingPin = false;
        _pin2 = '';
        _pinError = null;
      });
    } else if (_step > 0) {
      setState(() => _step--);
    }
  }

  Future<void> _submitPin() async {
    if (_saving) return; // prevents double submission
    if (!_confirmingPin) {
      final err = AuthService.validatePin(_pin);
      if (err != null) {
        setState(() => _pinError = err);
        return;
      }
      setState(() {
        _confirmingPin = true;
        _pinError = null;
      });
      return;
    }
    if (_pin2 != _pin) {
      setState(() {
        _pinError = 'PINs do not match. Try again.';
        _pin2 = '';
      });
      return;
    }
    setState(() => _saving = true);
    try {
      final user = await ref
          .read(setupServiceProvider)
          .completeSetup(store: _form.toInput(), ownerPin: _pin);
      // The store profile stream now emits, which swaps this screen out.
      ref.read(sessionProvider.notifier).login(user);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _pinError = 'Could not save your store. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _step == 4;
    return Scaffold(
      appBar: AppBar(
        title: Text('Setup ${_step + 1}/5 - ${_titles[_step]}'),
        automaticallyImplyLeading: false,
        leading: _step > 0 && !_saving
            ? IconButton(
                icon: const Icon(Icons.arrow_back), onPressed: _back)
            : null,
      ),
      body: SafeArea(
        child: Column(
          children: [
            LinearProgressIndicator(value: (_step + 1) / 5),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: _buildStep(),
                  ),
                ),
              ),
            ),
            if (!last)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                      onPressed: _next, child: const Text('Next')),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case 0:
        return Form(
          key: _keys[0],
          child: Column(children: [
            Image.asset(Assets.logo, height: 120),
            const SizedBox(height: 8),
            const Text('Welcome to ${AppInfo.name}',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const Text('Set up your store. This works fully offline.',
                textAlign: TextAlign.center),
            const SizedBox(height: 20),
            StoreIdentitySection(c: _form),
          ]),
        );
      case 1:
        return Form(key: _keys[1], child: OwnerContactSection(c: _form));
      case 2:
        return Form(key: _keys[2], child: AddressSection(c: _form));
      case 3:
        return Form(key: _keys[3], child: HoursReceiptSection(c: _form));
      default:
        return _pinStep();
    }
  }

  Widget _pinStep() {
    final current = _confirmingPin ? _pin2 : _pin;
    return Column(children: [
      const Icon(Icons.lock_outline, size: 40),
      const SizedBox(height: 8),
      Text(
        _confirmingPin ? 'Confirm your PIN' : 'Choose a 4 to 6 digit owner PIN',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      const Text(
        'You will use this PIN to open KAPITAN POS. '
        'Keep it safe: it is stored only on this phone, as a secure hash. '
        'Forgotten PINs cannot be recovered by email.',
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 20),
      PinPad(
        pin: current,
        enabled: !_saving,
        onChanged: (v) => setState(() {
          _pinError = null;
          if (_confirmingPin) {
            _pin2 = v;
          } else {
            _pin = v;
          }
        }),
        onSubmit: _submitPin,
      ),
      if (_pinError != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(_pinError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ),
      const SizedBox(height: 16),
      if (_saving)
        const CircularProgressIndicator()
      else
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _submitPin,
            child: Text(_confirmingPin ? 'Finish setup' : 'Continue'),
          ),
        ),
    ]);
  }
}
