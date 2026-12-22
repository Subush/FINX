import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/services/google_drive_service.dart';
import '../../../state/syllabus_controller.dart';
import '../../../state/vault_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/quick_capture_sheet.dart';
import '../settings/recycle_bin_screen.dart';
import '../settings/settings_screen.dart';
import '../syllabus/handwritten_note_screen.dart';
import '../syllabus/topic_workspace_screen.dart';

class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  int _segment = 0; // 0: Notes, 1: Files, 2: Bookmarks

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultController>();
    final syllabus = context.watch<SyllabusController>();
    final scheme = Theme.of(context).colorScheme;
    final signedIn = GoogleDriveService.instance.isSignedIn;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vault'),
        actions: [
          IconButton(
            tooltip: 'Handwritten note',
            icon: const Icon(Icons.draw_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HandwrittenNoteScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Recycle Bin',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RecycleBinScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showQuickCaptureSheet(context),
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(
        children: [
          // Drive sync status strip
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(
                    children: [
                      Icon(
                        signedIn ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                        size: 20,
                        color: signedIn ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              signedIn
                                  ? 'My Drive/${AppConstants.driveVaultFolderName}'
                                  : 'Local Vault (Offline)',
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                            Text(
                              vault.pendingSyncCount > 0
                                  ? '${vault.pendingSyncCount} queued · Last sync: ${Formatters.relative(vault.lastSyncedAt)}'
                                  : 'Last sync: ${Formatters.relative(vault.lastSyncedAt)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (vault.syncing)
                        const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      else if (signedIn)
                        TextButton(
                          onPressed: () => vault.runSyncNow(),
                          child: const Text('Sync'),
                        )
                      else
                        const Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text('Notes (${vault.notes.length})')),
                ButtonSegment(value: 1, label: Text('Files (${vault.attachments.length})')),
                ButtonSegment(value: 2, label: Text('Saved (${syllabus.bookmarkedNodes.length})')),
              ],
              selected: {_segment},
              onSelectionChanged: (s) => setState(() => _segment = s.first),
            ),
          ),
          const SizedBox(height: 10),

          Expanded(
            child: _segment == 0
                ? _buildNotes(vault, syllabus)
                : _segment == 1
                    ? _buildFiles(vault)
                    : _buildBookmarks(syllabus),
          ),
        ],
      ),
    );
  }

  Widget _buildNotes(VaultController vault, SyllabusController syllabus) {
    if (vault.notes.isEmpty) {
      return const EmptyState(
        icon: Icons.note_alt_outlined,
        title: 'No notes stored yet',
        subtitle: 'Tap + to capture a quick note, or open any topic workspace.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: vault.notes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final note = vault.notes[i];
        final linked = syllabus.byId(note.nodeId);
        return Card(
          child: ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            leading: Icon(
              note.noteType == 'handwritten' ? Icons.draw_outlined : Icons.description_outlined,
              size: 20,
            ),
            title: Text(note.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              [
                if (linked != null) linked.title,
                Formatters.relative(note.updatedAt),
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              onPressed: () => vault.softDeleteNote(note.id),
            ),
            onTap: () {
              if (note.noteType == 'handwritten') {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => HandwrittenNoteScreen(existing: note, nodeId: note.nodeId)),
                );
              } else if (note.nodeId != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: note.nodeId!)),
                );
              }
            },
          ),
        );
      },
    );
  }

  Widget _buildFiles(VaultController vault) {
    if (vault.attachments.isEmpty) {
      return const EmptyState(
        icon: Icons.folder_open_outlined,
        title: 'No files in Vault',
        subtitle: 'Store photographs, PDFs, and study documents offline. Syncs safely when connected to Drive.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: vault.attachments.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final f = vault.attachments[i];
        return Card(
          child: ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            leading: f.isImage && File(f.localPath).existsSync()
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(File(f.localPath), width: 42, height: 42, fit: BoxFit.cover),
                  )
                : Icon(f.isPdf ? Icons.picture_as_pdf_outlined : Icons.insert_drive_file_outlined),
            title: Text(f.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${Formatters.fileSize(f.fileSize)} · ${f.syncStatus}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              onPressed: () => vault.softDeleteAttachment(f.id),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBookmarks(SyllabusController syllabus) {
    final saved = syllabus.bookmarkedNodes;
    if (saved.isEmpty) {
      return const EmptyState(
        icon: Icons.bookmark_outline_rounded,
        title: 'No bookmarks yet',
        subtitle: 'Bookmark important topics from the Syllabus or Topic Workspace.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: saved.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final n = saved[i];
        return Card(
          child: ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            leading: const Icon(Icons.bookmark_rounded, size: 18),
            title: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: n.id)),
            ),
          ),
        );
      },
    );
  }
}
