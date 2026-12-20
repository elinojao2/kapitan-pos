import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants.dart';
import '../../core/providers.dart';
import '../../database/app_database.dart';
import '../../services/authentication/auth_service.dart';
import '../../shared/pin_pad.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  List<AppUser> _users = const [];
  AppUser? _selected;
  String _pin = '';
  bool _busy = false;
  String? _message;
  DateTime? _lockedUntil;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    final users = await ref.read(authServiceProvider).activeUsers();
    if (!mounted) return;
    setState(() {
      _users = users;
      _selected = users.isNotEmpty ? users.first : null;
      _applyExistingLock();
    });
  }

  void _applyExistingLock() {
    final until = _selected?.lockedUntil;
    if (until != null && until.isAfter(DateTime.now())) {
      _startLock(until);
    }
  }

  void _startLock(DateTime until) {
    _lockedUntil = until;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (DateTime.now().isAfter(until)) {
        _ticker?.cancel();
        setState(() {
          _lockedUntil = null;
          _message = null;
        });
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _submit() async {
    final user = _selected;
    if (user == null || _busy || _lockedUntil != null) return;
    if (_pin.length < 4) {
      setState(() => _message = 'Enter your 4 to 6 digit PIN.');
      return;
    }
    setState(() => _busy = true);
    final result = await ref.read(authServiceProvider).login(user.id, _pin);
    if (!mounted) return;
    switch (result.status) {
      case LoginStatus.success:
        ref.read(sessionProvider.notifier).login(result.user!);
        return; // gate swaps to the main shell
      case LoginStatus.wrongPin:
        setState(() {
          _busy = false;
          _pin = '';
          _message =
              'Wrong PIN. ${result.attemptsLeft} attempt(s) left before a 5-minute lock.';
        });
      case LoginStatus.locked:
        setState(() {
          _busy = false;
          _pin = '';
          _message = 'Too many attempts. Please wait.';
          _startLock(result.lockedUntil!);
        });
      case LoginStatus.inactive:
      case LoginStatus.notFound:
        setState(() {
          _busy = false;
          _pin = '';
          _message = 'This account is not available.';
        });
    }
  }

  String _lockText() {
    final left = _lockedUntil!.difference(DateTime.now());
    final m = left.inMinutes;
    final s = left.inSeconds % 60;
    return 'Locked. Try again in $m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(storeProfileProvider).valueOrNull;
    final locked = _lockedUntil != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(Assets.logo, height: 110),
                const SizedBox(height: 8),
                Text(store?.storeName ?? AppInfo.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800)),
                Text(DateFormat('EEEE, MMMM d, y').format(DateTime.now())),
                const SizedBox(height: 16),
                if (_users.length > 1)
                  DropdownButton<AppUser>(
                    value: _selected,
                    items: [
                      for (final u in _users)
                        DropdownMenuItem(value: u, child: Text(u.displayName))
                    ],
                    onChanged: _busy
                        ? null
                        : (u) => setState(() {
                              _selected = u;
                              _pin = '';
                              _message = null;
                              _ticker?.cancel();
                              _lockedUntil = null;
                              _applyExistingLock();
                            }),
                  )
                else if (_selected != null)
                  Text('Hello, ${_selected!.displayName}',
                      style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 12),
                PinPad(
                  pin: _pin,
                  enabled: !_busy && !locked,
                  onChanged: (v) => setState(() {
                    _pin = v;
                    if (!locked) _message = null;
                  }),
                  onSubmit: _submit,
                ),
                const SizedBox(height: 12),
                if (locked)
                  Text(_lockText(),
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w600))
                else if (_message != null)
                  Text(_message!,
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.error)),
                const SizedBox(height: 12),
                SizedBox(
                  width: 280,
                  child: FilledButton(
                    onPressed: (_busy || locked) ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5))
                        : const Text('Unlock'),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Forgot your PIN? Ask the store owner (administrator).',
                    style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
