import 'package:flutter/material.dart';

import 'nav_items.dart';

/// Honest placeholder for modules that belong to a later build stage.
/// It does not pretend to work and shows no fake data.
class ComingSoonView extends StatelessWidget {
  const ComingSoonView({super.key, required this.item});
  final NavItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(item.icon, size: 64, color: scheme.primary),
            const SizedBox(height: 12),
            Text(item.label,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Chip(label: Text('Not built yet - planned for Stage ${item.stage}')),
            const SizedBox(height: 8),
            const Text(
              'This part of KAPITAN POS is built in a later stage. '
              'Nothing here is simulated.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
