import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/providers.dart';
import 'change_pin_screen.dart';
import 'store_profile_screen.dart';

class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  Future<void> _set(WidgetRef ref, String key, String value) =>
      ref.read(settingsRepositoryProvider).set(key, value);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsValueProvider);

    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
          child: Text(t.toUpperCase(),
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: Theme.of(context).colorScheme.primary)),
        );

    return ListView(children: [
      header('Store'),
      ListTile(
        leading: const Icon(Icons.storefront),
        title: const Text('Store profile'),
        subtitle: const Text('Name, address, contact, receipt text, logo'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const StoreProfileScreen())),
      ),
      header('Appearance'),
      ListTile(
        leading: const Icon(Icons.brightness_6_outlined),
        title: const Text('Theme'),
        trailing: DropdownButton<String>(
          value: prefs.themeMode,
          underline: const SizedBox.shrink(),
          items: const [
            DropdownMenuItem(value: 'system', child: Text('Same as phone')),
            DropdownMenuItem(value: 'light', child: Text('Light')),
            DropdownMenuItem(value: 'dark', child: Text('Dark')),
          ],
          onChanged: (v) => _set(ref, SettingKeys.themeMode, v ?? 'system'),
        ),
      ),
      ListTile(
        leading: const Icon(Icons.text_fields),
        title: const Text('Text size'),
        trailing: DropdownButton<String>(
          value: prefs.textScale,
          underline: const SizedBox.shrink(),
          items: const [
            DropdownMenuItem(value: 'small', child: Text('Small')),
            DropdownMenuItem(value: 'normal', child: Text('Normal')),
            DropdownMenuItem(value: 'large', child: Text('Large')),
          ],
          onChanged: (v) => _set(ref, SettingKeys.textScale, v ?? 'normal'),
        ),
      ),
      header('Kapitan Natoy'),
      SwitchListTile(
        secondary: const Icon(Icons.support_agent),
        title: const Text('Enable assistant'),
        value: prefs.assistantEnabled,
        onChanged: (v) => _set(ref, SettingKeys.assistantEnabled, '$v'),
      ),
      SwitchListTile(
        secondary: const Icon(Icons.bubble_chart_outlined),
        title: const Text('Floating assistant button'),
        value: prefs.floatingAssistant,
        onChanged: prefs.assistantEnabled
            ? (v) => _set(ref, SettingKeys.floatingAssistant, '$v')
            : null,
      ),
      header('Security'),
      ListTile(
        leading: const Icon(Icons.lock_outline),
        title: const Text('Change PIN'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ChangePinScreen())),
      ),
      ListTile(
        leading: const Icon(Icons.timer_outlined),
        title: const Text('Auto-lock after'),
        trailing: DropdownButton<int>(
          value: const [0, 1, 2, 5, 10, 30].contains(prefs.autoLockMinutes)
              ? prefs.autoLockMinutes
              : 5,
          underline: const SizedBox.shrink(),
          items: const [
            DropdownMenuItem(value: 1, child: Text('1 minute')),
            DropdownMenuItem(value: 2, child: Text('2 minutes')),
            DropdownMenuItem(value: 5, child: Text('5 minutes')),
            DropdownMenuItem(value: 10, child: Text('10 minutes')),
            DropdownMenuItem(value: 30, child: Text('30 minutes')),
            DropdownMenuItem(value: 0, child: Text('Never')),
          ],
          onChanged: (v) =>
              _set(ref, SettingKeys.autoLockMinutes, '${v ?? 5}'),
        ),
      ),
      ListTile(
        leading: const Icon(Icons.lock_clock),
        title: const Text('Lock now'),
        onTap: () => ref.read(sessionProvider.notifier).lock(),
      ),
      const SizedBox(height: 110),
    ]);
  }
}
