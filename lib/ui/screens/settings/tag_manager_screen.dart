import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../data/models/tag_item.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/tag_widgets.dart';

class TagManagerScreen extends StatelessWidget {
  const TagManagerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final tags = syllabus.tags;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tag Manager'),
        actions: [
          IconButton(
            tooltip: 'Delete unused tags',
            icon: const Icon(Icons.cleaning_services_outlined),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete unused tags?'),
                  content: const Text(
                    'Removes tags that are not linked to any topic, note, file, or question.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Clean up'),
                    ),
                  ],
                ),
              );
              if (ok == true && context.mounted) {
                final count = await syllabus.deleteUnusedTags();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        count == 0
                            ? 'No unused tags found.'
                            : 'Deleted $count unused tag(s).',
                      ),
                    ),
                  );
                }
              }
            },
          ),
          IconButton(
            tooltip: 'New tag',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showTagEditor(context),
          ),
        ],
      ),
      body: tags.isEmpty
          ? EmptyState(
              icon: Icons.label_outline_rounded,
              title: 'No tags yet',
              subtitle: 'Create color-coded tags to organize topics, notes, files, and PYQs.',
              action: FilledButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Create Tag'),
                onPressed: () => _showTagEditor(context),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              itemCount: tags.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final tag = tags[i];
                final color = parseTagColor(tag.colorHex);
                final breakdown = syllabus.tagUsageBreakdown(tag.id);
                final total = breakdown.values.fold<int>(0, (s, v) => s + v);
                final parts = <String>[
                  if ((breakdown['node'] ?? 0) > 0)
                    '${breakdown['node']} topic(s)',
                  if ((breakdown['note'] ?? 0) > 0)
                    '${breakdown['note']} note(s)',
                  if ((breakdown['attachment'] ?? 0) > 0)
                    '${breakdown['attachment']} file(s)',
                  if ((breakdown['question'] ?? 0) > 0)
                    '${breakdown['question']} PYQ(s)',
                ];

                return Card(
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: color.withValues(alpha: 0.2),
                      child: CircleAvatar(radius: 6, backgroundColor: color),
                    ),
                    title: Text(
                      '#${tag.name}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(total == 0 ? 'Unused' : parts.join(' · ')),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) async {
                        if (action == 'edit') {
                          await _showTagEditor(context, existing: tag);
                        } else if (action == 'merge') {
                          await _showMergeDialog(
                            context,
                            tag,
                            tags.where((t) => t.id != tag.id).toList(),
                          );
                        } else if (action == 'delete') {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (dCtx) => AlertDialog(
                              title: Text('Delete "#${tag.name}"?'),
                              content: Text(
                                total == 0
                                    ? 'This tag is unused.'
                                    : 'It will be removed from $total linked item(s). Your items will NOT be deleted.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) await syllabus.deleteTag(tag.id);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('Rename / Recolor'),
                        ),
                        if (tags.length > 1)
                          const PopupMenuItem(
                            value: 'merge',
                            child: Text('Merge into another tag'),
                          ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Delete',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                    onTap: () => _showTagEditor(context, existing: tag),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _showTagEditor(BuildContext context, {TagItem? existing}) async {
    final ctrl = TextEditingController(text: existing?.name ?? '');
    String colorHex = existing?.colorHex ?? kTagColorSwatches.first;
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: Text(existing == null ? 'Create Tag' : 'Edit Tag'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Tag name',
                    prefixText: '#',
                  ),
                ),
                const SizedBox(height: 14),
                Text('Color', style: Theme.of(ctx).textTheme.labelMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (final hex in kTagColorSwatches)
                      GestureDetector(
                        onTap: () => setState(() => colorHex = hex),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: parseTagColor(hex),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colorHex == hex
                                  ? Theme.of(ctx).colorScheme.onSurface
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );

      if (ok == true && ctrl.text.trim().isNotEmpty && context.mounted) {
        final syllabus = context.read<SyllabusController>();
        if (existing == null) {
          await syllabus.createTag(ctrl.text.trim(), colorHex: colorHex);
        } else {
          await syllabus.updateTag(
            existing.copyWith(name: ctrl.text.trim(), colorHex: colorHex),
          );
        }
      }
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _showMergeDialog(
    BuildContext context,
    TagItem source,
    List<TagItem> targets,
  ) async {
    String targetId = targets.first.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Merge "#${source.name}" into...'),
          content: DropdownButtonFormField<String>(
            initialValue: targetId,
            items: targets
                .map(
                  (t) =>
                      DropdownMenuItem(value: t.id, child: Text('#${t.name}')),
                )
                .toList(),
            onChanged: (v) => setState(() => targetId = v ?? targetId),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Merge'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<SyllabusController>().mergeTags(source.id, targetId);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Merged "#${source.name}"')));
      }
    }
  }
}
