import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/attachment_item.dart';
import '../../../data/models/study_note.dart';
import '../../../data/services/google_drive_service.dart';
import '../../../state/syllabus_controller.dart';
import '../../../state/vault_controller.dart';
import '../../widgets/attachment_actions.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/quick_capture_sheet.dart';
import '../../widgets/tag_widgets.dart';
import '../settings/recycle_bin_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/tag_manager_screen.dart';
import '../syllabus/handwritten_note_screen.dart';
import '../syllabus/topic_workspace_screen.dart';
import 'note_editor_screen.dart';

class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  final _searchCtrl = TextEditingController();
  int _segment = 0; // 0: Notes, 1: Files, 2: Saved
  String _query = '';
  String _typeFilter = 'all'; // all | unlinked | photos | pdfs | docs
  final Set<String> _selectedTagIds = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _noteMatches(StudyNote note, SyllabusController syllabus) {
    if (_typeFilter == 'unlinked' && note.nodeId != null) return false;
    if (_typeFilter == 'photos' || _typeFilter == 'pdfs' || _typeFilter == 'docs') return false;
    if (!syllabus.entityMatchesTagFilter('note', note.id, _selectedTagIds)) return false;
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      final linkedTitle = syllabus.byId(note.nodeId)?.title.toLowerCase() ?? '';
      final hit = note.title.toLowerCase().contains(q) ||
          note.content.toLowerCase().contains(q) ||
          linkedTitle.contains(q) ||
          syllabus.entityHasTagNameMatch('note', note.id, _query);
      if (!hit) return false;
    }
    return true;
  }

  bool _fileMatches(AttachmentItem f, SyllabusController syllabus) {
    if (_typeFilter == 'unlinked' && f.nodeId != null) return false;
    if (_typeFilter == 'photos' && !f.isImage) return false;
    if (_typeFilter == 'pdfs' && !f.isPdf) return false;
    if (_typeFilter == 'docs' && (f.isImage || f.isPdf)) return false;
    if (!syllabus.entityMatchesTagFilter('attachment', f.id, _selectedTagIds)) return false;
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      final linkedTitle = syllabus.byId(f.nodeId)?.title.toLowerCase() ?? '';
      final hit = f.fileName.toLowerCase().contains(q) ||
          linkedTitle.contains(q) ||
          syllabus.entityHasTagNameMatch('attachment', f.id, _query);
      if (!hit) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultController>();
    final syllabus = context.watch<SyllabusController>();
    final scheme = Theme.of(context).colorScheme;
    final signedIn = GoogleDriveService.instance.isSignedIn;

    final filteredNotes = vault.notes.where((n) => _noteMatches(n, syllabus)).toList();
    final filteredFiles = vault.attachments.where((f) => _fileMatches(f, syllabus)).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vault'),
        actions: [
          IconButton(
            tooltip: 'Tag Manager',
            icon: const Icon(Icons.label_outline_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TagManagerScreen()),
            ),
          ),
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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

          // Search bar
          if (_segment != 2)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Search notes, files, topics, or #tag...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text('Notes (${filteredNotes.length})')),
                ButtonSegment(value: 1, label: Text('Files (${filteredFiles.length})')),
                ButtonSegment(value: 2, label: Text('Saved (${syllabus.bookmarkedNodes.length})')),
              ],
              selected: {_segment},
              onSelectionChanged: (s) => setState(() => _segment = s.first),
            ),
          ),

          if (_segment != 2) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final entry in const [
                    ('all', 'All'),
                    ('unlinked', 'Unlinked'),
                    ('photos', 'Photos'),
                    ('pdfs', 'PDFs'),
                    ('docs', 'Docs'),
                  ]) ...[
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: _typeFilter == entry.$1,
                      showCheckmark: false,
                      onSelected: (_) => setState(() {
                        _typeFilter = entry.$1;
                        if (entry.$1 == 'photos' || entry.$1 == 'pdfs' || entry.$1 == 'docs') {
                          _segment = 1;
                        }
                      }),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            if (syllabus.tags.isNotEmpty) ...[
              const SizedBox(height: 6),
              TagFilterBar(
                selectedTagIds: _selectedTagIds,
                onToggle: (id) => setState(() {
                  if (_selectedTagIds.contains(id)) {
                    _selectedTagIds.remove(id);
                  } else {
                    _selectedTagIds.add(id);
                  }
                }),
                onClearAll: () => setState(() => _selectedTagIds.clear()),
              ),
            ],
          ],
          const SizedBox(height: 8),

          Expanded(
            child: _segment == 0
                ? _buildNotes(vault, syllabus, filteredNotes)
                : _segment == 1
                    ? _buildFiles(vault, syllabus, filteredFiles)
                    : _buildBookmarks(syllabus),
          ),
        ],
      ),
    );
  }

  Widget _buildNotes(VaultController vault, SyllabusController syllabus, List<StudyNote> notes) {
    if (notes.isEmpty) {
      return EmptyState(
        icon: Icons.note_alt_outlined,
        title: _query.isNotEmpty || _selectedTagIds.isNotEmpty || _typeFilter != 'all'
            ? 'No matching notes'
            : 'No notes stored yet',
        subtitle: _query.isNotEmpty || _selectedTagIds.isNotEmpty
            ? 'Try clearing search or tag filters.'
            : 'Tap + to capture a quick note, or create a new unlinked note.',
        action: FilledButton.tonalIcon(
          icon: const Icon(Icons.edit_note_rounded, size: 18),
          label: const Text('New Note'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NoteEditorScreen()),
          ),
        ),
      );
    }
    return ListView.separated(
      key: const PageStorageKey<String>('vault_notes_list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: notes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final note = notes[i];
        final linked = syllabus.byId(note.nodeId);
        final tags = syllabus.tagsFor('note', note.id);
        return Card(
          child: ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            leading: Icon(
              note.noteType == 'handwritten' ? Icons.draw_outlined : Icons.description_outlined,
              size: 20,
            ),
            title: Text(note.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    linked?.title ?? 'Unlinked',
                    Formatters.relative(note.updatedAt),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [for (final t in tags) TagBadge(tag: t, compact: true)],
                  ),
                ],
              ],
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
              } else {
                // Works for BOTH linked and unlinked notes!
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => NoteEditorScreen(existing: note, nodeId: note.nodeId)),
                );
              }
            },
          ),
        );
      },
    );
  }

  Widget _buildFiles(VaultController vault, SyllabusController syllabus, List<AttachmentItem> files) {
    if (files.isEmpty) {
      return const EmptyState(
        icon: Icons.folder_open_outlined,
        title: 'No matching files',
        subtitle: 'Store photographs, PDFs, and study documents offline. Tap any image to zoom or annotate.',
      );
    }
    return ListView.separated(
      key: const PageStorageKey<String>('vault_files_list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: files.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final f = files[i];
        final linked = syllabus.byId(f.nodeId);
        final tags = syllabus.tagsFor('attachment', f.id);
        return Card(
          child: ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            leading: f.isImage && File(f.localPath).existsSync()
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(f.localPath),
                      key: ValueKey('${f.id}_${f.sha256}'),
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                    ),
                  )
                : Icon(f.isPdf ? Icons.picture_as_pdf_outlined : Icons.insert_drive_file_outlined),
            title: Text(f.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    Formatters.fileSize(f.fileSize),
                    linked?.title ?? 'Unlinked',
                    f.syncStatus,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [for (final t in tags) TagBadge(tag: t, compact: true)],
                  ),
                ],
              ],
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              onPressed: () => vault.softDeleteAttachment(f.id),
            ),
            onTap: () => openAttachmentItem(ctx, f, gallery: files),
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
      key: const PageStorageKey<String>('vault_bookmarks_list'),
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
