import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../shared/store_form.dart';
import '../../utilities/logo_storage.dart';

/// Edit every store field entered during setup. Changes flow to receipts and
/// reports automatically because they read the same profile row.
class StoreProfileScreen extends ConsumerStatefulWidget {
  const StoreProfileScreen({super.key});

  @override
  ConsumerState<StoreProfileScreen> createState() => _StoreProfileScreenState();
}

class _StoreProfileScreenState extends ConsumerState<StoreProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  StoreFormController? _c;
  String? _originalLogo;
  int? _id;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await ref.read(storeRepositoryProvider).get();
    if (!mounted || p == null) return;
    setState(() {
      _id = p.id;
      _originalLogo = p.logoPath;
      _c = StoreFormController(p);
    });
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _c == null || _id == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref.read(storeRepositoryProvider).update(_id!, _c!.toInput());
      final user = ref.read(sessionProvider).user;
      await ref
          .read(auditRepositoryProvider)
          .log('store_profile_updated', userId: user?.id);
      // Only now is it safe to delete the replaced/removed logo file.
      if (_originalLogo != null && _originalLogo != _c!.logoPath) {
        await LogoStorage.deleteFile(_originalLogo);
      }
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Store profile saved.')));
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save. Please try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      appBar: AppBar(title: const Text('Store Profile'), actions: [
        TextButton(
          onPressed: _saving ? null : _save,
          child: const Text('SAVE',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ),
      ]),
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  _h('Store'),
                  StoreIdentitySection(c: c),
                  _h('Owner & contact'),
                  OwnerContactSection(c: c),
                  _h('Address'),
                  AddressSection(c: c),
                  _h('Hours, receipts & business details'),
                  HoursReceiptSection(c: c),
                  const SizedBox(height: 20),
                  FilledButton(
                      onPressed: _saving ? null : _save,
                      child: const Text('Save changes')),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _h(String t) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 12),
        child: Text(t,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      );
}
