import 'package:flutter/material.dart';

import '../../core/constants.dart';

class AboutView extends StatelessWidget {
  const AboutView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(child: Image.asset(Assets.logo, height: 160)),
        const SizedBox(height: 12),
        const Center(
          child: Text(AppInfo.name,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        ),
        const Center(child: Text(AppInfo.tagline)),
        const SizedBox(height: 16),
        const Center(child: Text('Version ${AppInfo.version}')),
        const Center(child: Text('Build: ${AppInfo.stage}')),
        const SizedBox(height: 20),
        const Text(
          'KAPITAN POS is an offline point-of-sale app. Your data stays on this '
          'phone. No internet is needed for normal use.\n\n'
          'Receipts from KAPITAN POS are ordinary store receipts and are not '
          'BIR-registered invoices.',
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          icon: const Icon(Icons.description_outlined),
          label: const Text('Open-source licenses'),
          onPressed: () => showLicensePage(
            context: context,
            applicationName: AppInfo.name,
            applicationVersion: AppInfo.version,
          ),
        ),
      ],
    );
  }
}
