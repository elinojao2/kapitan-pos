import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../database/app_database.dart';
import '../../repositories/category_repository.dart';

const List<int> _palette = [
  0xFF0B47C9, 0xFF1E88E5, 0xFF00ACC1, 0xFF00897B, 0xFF43A047, 0xFFC0CA33,
  0xFFFFB300, 0xFFFB8C00, 0xFFF4511E, 0xFFE53935, 0xFF8E24AA, 0xFF5D4037,
];

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, ProductCategory? c) async {
    final name = TextEditingController(text: c?.name ?? '');
    var color = c?.colorValue ?? _palette.first;
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(c == null ? 'Add category' : 'Edit category'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: 'Category name', errorText: error),
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final v in _palette)
                GestureDetector(
                  onTap: () => setS(() => color = v),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Color(v),
                      shape: BoxShape.circle,
                      border: Border.all(
                          width: 3,
                          color: color == v ? Colors.black87 : Colors.transparent),
                    ),
                  ),
                ),
            ]),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  final repo = ref.read(categoryRepositoryProvider);
                  if (c == null) {
                    await repo.create(name.text, color);
                  } else {
                    await repo.update(c.id, name.text, color);
                  }
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on DuplicateNameException catch (e) {
                  setS(() => error = e.message);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    if (saved == true) {
      await ref.read(auditRepositoryProvider).log(
          c == null ? 'category_created' : 'category_updated',
          userId: ref.read(sessionProvider).user?.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(allCategoriesProvider).valueOrNull ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref, null),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          for (final c in cats)
            ListTile(
              leading: CircleAvatar(backgroundColor: Color(c.colorValue), radius: 14),
              title: Text(c.name,
                  style: TextStyle(
                      decoration: c.isArchived ? TextDecoration.lineThrough : null)),
              subtitle: c.isArchived ? const Text('Archived') : null,
              onTap: () => _edit(context, ref, c),
              trailing: IconButton(
                tooltip: c.isArchived ? 'Restore' : 'Archive',
                icon: Icon(c.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
                onPressed: () => ref
                    .read(categoryRepositoryProvider)
                    .setArchived(c.id, !c.isArchived),
              ),
            ),
        ],
      ),
    );
  }
}
