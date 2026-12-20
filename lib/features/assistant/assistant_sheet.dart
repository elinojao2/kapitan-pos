import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/providers.dart';

/// Opens the Kapitan Natoy panel.
///
/// STAGE 1 NOTE: this shows the official avatar, offline status and the
/// official welcome message. Answering questions (FAQ engine, intent
/// recognition, business-data queries, tutorials) is built in Stage 6.
/// The input is intentionally disabled until then; no fake answers.
void showAssistantSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _AssistantPanel(),
  );
}

class _AssistantPanel extends ConsumerWidget {
  const _AssistantPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang =
        ref.watch(storeProfileProvider).valueOrNull?.language ?? 'en';
    final welcome =
        AppLanguages.natoyWelcome[lang] ?? AppLanguages.natoyWelcome['en']!;
    final scheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: Column(
        children: [
          ListTile(
            leading: const CircleAvatar(
              radius: 26,
              backgroundImage: AssetImage(Assets.natoy),
            ),
            title: const Text(AppInfo.assistantName,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            subtitle: const Text(AppInfo.assistantRole),
            trailing: Chip(
              avatar: Icon(Icons.circle, size: 12, color: Colors.green.shade600),
              label: const Text('Available Offline'),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CircleAvatar(
                        radius: 16, backgroundImage: AssetImage(Assets.natoy)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(welcome),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Card(
                  color: scheme.secondaryContainer,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Chat, FAQ answers, sales questions and tutorials are coming in Stage 6 of the build. '
                      'Until then I can only say hello.',
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: TextField(
              enabled: false,
              decoration: InputDecoration(
                hintText: 'Chat will be available in Stage 6',
                suffixIcon: const Icon(Icons.send),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
