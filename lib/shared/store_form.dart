import 'dart:io';

import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../database/app_database.dart';
import '../repositories/store_repository.dart';
import '../utilities/logo_storage.dart';

/// Holds all store-profile form state. Shared by the setup wizard (split into
/// steps) and Settings > Store Profile (one long form).
class StoreFormController extends ChangeNotifier {
  StoreFormController([StoreProfile? p])
      : storeName = TextEditingController(text: p?.storeName ?? ''),
        ownerName = TextEditingController(text: p?.ownerName ?? ''),
        houseNumber = TextEditingController(text: p?.houseNumber ?? ''),
        street = TextEditingController(text: p?.street ?? ''),
        barangay = TextEditingController(text: p?.barangay ?? ''),
        municipality = TextEditingController(text: p?.municipality ?? ''),
        province = TextEditingController(text: p?.province ?? ''),
        zipCode = TextEditingController(text: p?.zipCode ?? ''),
        mobile = TextEditingController(text: p?.mobile ?? ''),
        altContact = TextEditingController(text: p?.altContact ?? ''),
        email = TextEditingController(text: p?.email ?? ''),
        businessRegNo = TextEditingController(text: p?.businessRegNo ?? ''),
        tin = TextEditingController(text: p?.tin ?? ''),
        receiptHeader = TextEditingController(text: p?.receiptHeader ?? ''),
        receiptFooter = TextEditingController(
            text: p?.receiptFooter ?? 'Thank you for shopping!\nCome again!'),
        storeType = p?.storeType ?? StoreTypes.all.first,
        logoPath = p?.logoPath,
        openingTime = p?.openingTime ?? '08:00',
        closingTime = p?.closingTime ?? '20:00',
        language = p?.language ?? 'en',
        currency = p?.currency ?? 'PHP';

  final TextEditingController storeName,
      ownerName,
      houseNumber,
      street,
      barangay,
      municipality,
      province,
      zipCode,
      mobile,
      altContact,
      email,
      businessRegNo,
      tin,
      receiptHeader,
      receiptFooter;

  String storeType;
  String? logoPath;
  String openingTime, closingTime, language, currency;

  void setStoreType(String v) {
    storeType = v;
    notifyListeners();
  }

  void setLogo(String? v) {
    logoPath = v;
    notifyListeners();
  }

  void setOpening(String v) {
    openingTime = v;
    notifyListeners();
  }

  void setClosing(String v) {
    closingTime = v;
    notifyListeners();
  }

  void setLanguage(String v) {
    language = v;
    notifyListeners();
  }

  StoreInput toInput() => StoreInput(
        storeName: storeName.text,
        ownerName: ownerName.text,
        storeType: storeType,
        logoPath: logoPath,
        houseNumber: houseNumber.text,
        street: street.text,
        barangay: barangay.text,
        municipality: municipality.text,
        province: province.text,
        zipCode: zipCode.text,
        mobile: mobile.text,
        altContact: altContact.text,
        email: email.text,
        businessRegNo: businessRegNo.text,
        tin: tin.text,
        openingTime: openingTime,
        closingTime: closingTime,
        receiptHeader: receiptHeader.text,
        receiptFooter: receiptFooter.text,
        language: language,
        currency: currency,
      );

  @override
  void dispose() {
    for (final c in [
      storeName, ownerName, houseNumber, street, barangay, municipality,
      province, zipCode, mobile, altContact, email, businessRegNo, tin,
      receiptHeader, receiptFooter,
    ]) {
      c.dispose();
    }
    super.dispose();
  }
}

class Validators {
  Validators._();
  static String? notEmpty(String? v, [String label = 'This field']) =>
      (v == null || v.trim().isEmpty) ? '$label is required.' : null;

  static String? mobile(String? v) {
    if (v == null || v.trim().isEmpty) return 'Mobile number is required.';
    final digits = v.replaceAll(RegExp(r'[\s\-()+]'), '');
    if (!RegExp(r'^\d{10,13}$').hasMatch(digits)) {
      return 'Enter a valid mobile number (e.g. 09123456789).';
    }
    return null;
  }

  static String? optionalPhone(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final digits = v.replaceAll(RegExp(r'[\s\-()+]'), '');
    return RegExp(r'^\d{7,13}$').hasMatch(digits)
        ? null
        : 'Enter a valid phone number.';
  }

  static String? optionalEmail(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())
        ? null
        : 'Enter a valid email address.';
  }

  static String? optionalZip(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    return RegExp(r'^\d{4}$').hasMatch(v.trim()) ? null : 'ZIP code is 4 digits.';
  }
}

Widget _gap() => const SizedBox(height: 14);

/// Section 1: store identity.
class StoreIdentitySection extends StatelessWidget {
  const StoreIdentitySection({super.key, required this.c});
  final StoreFormController c;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Column(
        children: [
          LogoPickerField(controller: c),
          _gap(),
          TextFormField(
            controller: c.storeName,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Store name *'),
            validator: (v) => Validators.notEmpty(v, 'Store name'),
          ),
          _gap(),
          DropdownButtonFormField<String>(
            initialValue: c.storeType,
            decoration: const InputDecoration(labelText: 'Store type'),
            items: [
              for (final t in StoreTypes.all)
                DropdownMenuItem(value: t, child: Text(t))
            ],
            onChanged: (v) => c.setStoreType(v ?? c.storeType),
          ),
        ],
      ),
    );
  }
}

/// Section 2: owner and contact.
class OwnerContactSection extends StatelessWidget {
  const OwnerContactSection({super.key, required this.c});
  final StoreFormController c;

  @override
  Widget build(BuildContext context) => Column(children: [
        TextFormField(
          controller: c.ownerName,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Owner name *'),
          validator: (v) => Validators.notEmpty(v, 'Owner name'),
        ),
        _gap(),
        TextFormField(
          controller: c.mobile,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Mobile number *'),
          validator: Validators.mobile,
        ),
        _gap(),
        TextFormField(
          controller: c.altContact,
          keyboardType: TextInputType.phone,
          decoration:
              const InputDecoration(labelText: 'Alternative contact number'),
          validator: Validators.optionalPhone,
        ),
        _gap(),
        TextFormField(
          controller: c.email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email address'),
          validator: Validators.optionalEmail,
        ),
      ]);
}

/// Section 3: address.
class AddressSection extends StatelessWidget {
  const AddressSection({super.key, required this.c});
  final StoreFormController c;

  @override
  Widget build(BuildContext context) => Column(children: [
        TextFormField(
          controller: c.houseNumber,
          decoration:
              const InputDecoration(labelText: 'House or building number'),
        ),
        _gap(),
        TextFormField(
          controller: c.street,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Street'),
        ),
        _gap(),
        TextFormField(
          controller: c.barangay,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Barangay'),
        ),
        _gap(),
        TextFormField(
          controller: c.municipality,
          textCapitalization: TextCapitalization.words,
          decoration:
              const InputDecoration(labelText: 'Municipality or city *'),
          validator: (v) => Validators.notEmpty(v, 'Municipality or city'),
        ),
        _gap(),
        TextFormField(
          controller: c.province,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Province *'),
          validator: (v) => Validators.notEmpty(v, 'Province'),
        ),
        _gap(),
        TextFormField(
          controller: c.zipCode,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'ZIP code'),
          validator: Validators.optionalZip,
        ),
      ]);
}

/// Section 4: hours, receipt, language, business details.
class HoursReceiptSection extends StatelessWidget {
  const HoursReceiptSection({super.key, required this.c});
  final StoreFormController c;

  Future<void> _pickTime(
      BuildContext context, String current, ValueChanged<String> set) async {
    final parts = current.split(':');
    final initial = TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 8,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      set('${picked.hour.toString().padLeft(2, '0')}:'
          '${picked.minute.toString().padLeft(2, '0')}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Column(children: [
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.wb_sunny_outlined),
              label: Text('Opens ${c.openingTime}'),
              onPressed: () =>
                  _pickTime(context, c.openingTime, c.setOpening),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.nights_stay_outlined),
              label: Text('Closes ${c.closingTime}'),
              onPressed: () =>
                  _pickTime(context, c.closingTime, c.setClosing),
            ),
          ),
        ]),
        _gap(),
        TextFormField(
          controller: c.receiptHeader,
          maxLines: 2,
          decoration: const InputDecoration(
              labelText: 'Receipt header (optional)',
              helperText: 'Printed under your store name'),
        ),
        _gap(),
        TextFormField(
          controller: c.receiptFooter,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Receipt footer'),
        ),
        _gap(),
        TextFormField(
          controller: c.businessRegNo,
          decoration: const InputDecoration(
              labelText: 'Business registration no. (optional)'),
        ),
        _gap(),
        TextFormField(
          controller: c.tin,
          decoration: const InputDecoration(labelText: 'TIN (optional)'),
        ),
        _gap(),
        DropdownButtonFormField<String>(
          initialValue: c.language,
          decoration: const InputDecoration(labelText: 'Preferred language'),
          items: [
            for (final e in AppLanguages.all.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value))
          ],
          onChanged: (v) => c.setLanguage(v ?? c.language),
        ),
        _gap(),
        DropdownButtonFormField<String>(
          initialValue: c.currency,
          decoration: const InputDecoration(labelText: 'Currency'),
          items: const [
            DropdownMenuItem(
                value: 'PHP', child: Text('Philippine Peso (₱)')),
          ],
          onChanged: (_) {},
        ),
      ]),
    );
  }
}

/// Circular logo preview with upload / replace / remove.
class LogoPickerField extends StatelessWidget {
  const LogoPickerField({super.key, required this.controller});
  final StoreFormController controller;

  Future<void> _pick(BuildContext context) async {
    try {
      // The previous logo file is deleted only when the form is SAVED
      // (see StoreProfileScreen), so cancelling never breaks the saved logo.
      final path = await LogoStorage.pickAndSave();
      if (path != null) controller.setLogo(path);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not open your photos. Please try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final path = controller.logoPath;
    final scheme = Theme.of(context).colorScheme;
    return Column(children: [
      CircleAvatar(
        radius: 48,
        backgroundColor: scheme.surfaceContainerHighest,
        backgroundImage: path != null ? FileImage(File(path)) : null,
        child: path == null
            ? Icon(Icons.storefront, size: 44, color: scheme.outline)
            : null,
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        TextButton.icon(
          icon: const Icon(Icons.photo_library_outlined),
          label: Text(path == null ? 'Upload logo' : 'Replace logo'),
          onPressed: () => _pick(context),
        ),
        if (path != null)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remove'),
            onPressed: () => controller.setLogo(null),
          ),
      ]),
    ]);
  }
}
