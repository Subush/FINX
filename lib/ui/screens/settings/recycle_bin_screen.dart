import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../state/practical_controller.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../../state/vault_controller.dart';
import '../../widgets/empty_state.dart';

class RecycleBinScreen extends StatelessWidget {
  const RecycleBinScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final pyq = context.watch<PyqController>();
    final prac = context.watch<PracticalController>();
    final vault = context.watch<VaultController>();

    final total =
        syllabus.deletedNodes.length +
        pyq.deletedQuestions.length +
        prac.deletedItems.length +
        vault.deletedNotes.length +
        vault.deletedAttachments.length;

    return Scaffold(
      appBar: AppBar(title: const Text('Recycle Bin')),
      body: total == 0
          ? const EmptyState(
              icon: Icons.delete_outline_rounded,
              title: 'Recycle Bin is empty',
              subtitle:
                  'Deleted items appear here so you can restore them anytime.',
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (syllabus.deletedNodes.isNotEmpty) ...[
                  Text(
                    'Syllabus (${syllabus.deletedNodes.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final n in syllabus.deletedNodes)
                    Card(
                      child: ListTile(
                        title: Text(
                          n.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(n.nodeType),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Restore',
                              icon: const Icon(Icons.restore_rounded),
                              onPressed: () => syllabus.restoreFromTrash(n.id),
                            ),
                            IconButton(
                              tooltip: 'Delete permanently',
                              icon: Icon(
                                Icons.delete_forever_outlined,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              onPressed: () =>
                                  syllabus.permanentlyDeleteNode(n.id),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
                if (pyq.deletedQuestions.isNotEmpty) ...[
                  Text(
                    'Questions (${pyq.deletedQuestions.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final q in pyq.deletedQuestions)
                    Card(
                      child: ListTile(
                        title: Text(
                          q.questionText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.restore_rounded),
                              onPressed: () => pyq.restore(q.id),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_forever_outlined,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              onPressed: () => pyq.permanentlyDelete(q.id),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
                if (prac.deletedItems.isNotEmpty) ...[
                  Text(
                    'Practicals (${prac.deletedItems.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final p in prac.deletedItems)
                    Card(
                      child: ListTile(
                        title: Text(
                          p.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.restore_rounded),
                              onPressed: () => prac.restore(p.id),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_forever_outlined,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              onPressed: () => prac.permanentlyDelete(p.id),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
                if (vault.deletedNotes.isNotEmpty) ...[
                  Text(
                    'Notes (${vault.deletedNotes.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final note in vault.deletedNotes)
                    Card(
                      child: ListTile(
                        title: Text(
                          note.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.restore_rounded),
                              onPressed: () => vault.restoreNote(note.id),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_forever_outlined,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              onPressed: () =>
                                  vault.permanentlyDeleteNote(note.id),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
                if (vault.deletedAttachments.isNotEmpty) ...[
                  Text(
                    'Files (${vault.deletedAttachments.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final att in vault.deletedAttachments)
                    Card(
                      child: ListTile(
                        title: Text(
                          att.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(att.category),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Restore',
                              icon: const Icon(Icons.restore_rounded),
                              onPressed: () => vault.restoreAttachment(att.id),
                            ),
                            IconButton(
                              tooltip: 'Delete permanently',
                              icon: Icon(
                                Icons.delete_forever_outlined,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              onPressed: () =>
                                  vault.permanentlyDeleteAttachment(att.id),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}
