import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/checklist_item.dart';
import '../../../data/models/study_note.dart';
import '../../../data/models/tag_item.dart';
import '../../../state/app_controller.dart';
import '../../../state/pomodoro_controller.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../../state/vault_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/node_editor_sheet.dart';
import '../../widgets/priority_badge.dart';
import '../../widgets/progress_bar.dart';
import '../../widgets/status_chip.dart';
import '../study/pomodoro_screen.dart';
import 'handwritten_note_screen.dart';

class TopicWorkspaceScreen extends StatefulWidget {
  final String nodeId;
  const TopicWorkspaceScreen({super.key, required this.nodeId});

  @override
  State<TopicWorkspaceScreen> createState() => _TopicWorkspaceScreenState();
}

class _TopicWorkspaceScreenState extends State<TopicWorkspaceScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<ChecklistItem> _checklists = [];
  List<TagItem> _nodeTags = [];
  final _checklistCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<SyllabusController>().markOpened(widget.nodeId);
      _loadExtras();
    });
  }

  Future<void> _loadExtras() async {
    final repo = context.read<SyllabusController>().repository;
    final chk = await repo.getChecklistsForNode(widget.nodeId);
    final tags = await repo.getTagsForEntity('node', widget.nodeId);
    if (mounted) {
      setState(() {
        _checklists = chk;
        _nodeTags = tags;
      });
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _checklistCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final pyq = context.watch<PyqController>();
    final vault = context.watch<VaultController>();
    final pomo = context.watch<PomodoroController>();
    final node = syllabus.byId(widget.nodeId);
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;

    if (node == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(icon: Icons.error_outline_rounded, title: 'Entry not found'),
      );
    }

    final stats = syllabus.progressOf(node.id);
    final children = syllabus.childrenOf(node.id);
    final crumbs = syllabus.breadcrumbFor(node.id);
    final studySec = syllabus.recursiveStudySecondsOf(node.id);
    final statusObj = TopicStatus.fromKey(node.status);
    final statusColor = AppColors.topicStatusColor(node.status, brightness);
    final linkedNotes = vault.notesForNode(node.id);
    final linkedFiles = vault.attachmentsForNode(node.id);
    final linkedQuestions = pyq.forNode(node.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          Formatters.nodeTypeLabel(node.nodeType),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        actions: [
          IconButton(
            tooltip: 'Start Pomodoro for this topic',
            icon: const Icon(Icons.play_circle_outline_rounded),
            onPressed: () {
              pomo.setLinkedTopic(
                nodeId: node.id,
                nodeTitle: node.title,
                courseId: crumbs.isNotEmpty ? crumbs.first.id : null,
              );
              Navigator.push(context, MaterialPageRoute(builder: (_) => const PomodoroScreen()));
            },
          ),
          IconButton(
            tooltip: node.isBookmarked ? 'Remove bookmark' : 'Bookmark',
            icon: Icon(node.isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded),
            onPressed: () => syllabus.toggleBookmark(node.id),
          ),
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showNodeEditorSheet(context: context, existing: node),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            const Tab(text: 'Overview'),
            Tab(text: 'Notes (${linkedNotes.length})'),
            Tab(text: 'Files (${linkedFiles.length})'),
            Tab(text: 'PYQ (${linkedQuestions.length})'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Header summary card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (crumbs.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      crumbs.sublist(0, crumbs.length - 1).map((c) => c.title).join(' › '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                Text(node.title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (node.priority != null) PriorityBadge(priority: node.priority),
                    StatusPill(
                      label: statusObj.label,
                      color: statusColor,
                      onTap: () async {
                        final picked = await showStatusPickerSheet(
                          context: context,
                          title: 'Topic Status',
                          currentKey: node.status,
                          options: TopicStatus.values
                              .map((s) => (s.key, s.label, AppColors.topicStatusColor(s.key, brightness)))
                              .toList(),
                        );
                        if (picked != null && context.mounted) {
                          await syllabus.updateStatus(
                            node.id,
                            picked,
                            intervals: context.read<AppController>().revisionIntervals,
                          );
                        }
                      },
                    ),
                    Text(
                      '${Formatters.durationFromSeconds(studySec)} studied',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (node.lastStudiedAt != null)
                      Text(
                        '· ${Formatters.relative(node.lastStudiedAt)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                FinxProgressBar(stats: stats, height: 5),
              ],
            ),
          ),

          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _buildOverviewTab(context, syllabus, node, children),
                _buildNotesTab(context, vault, node.id, linkedNotes),
                _buildFilesTab(context, vault, syllabus, node.id, linkedFiles),
                _buildQuestionsTab(context, pyq, node.id, linkedQuestions),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context, SyllabusController syllabus, dynamic node, List<dynamic> children) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
      children: [
        if (node.description != null && node.description!.isNotEmpty) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(node.description!, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Source boundary warning if applicable
        if (node.flags.contains('source_boundary_note')) ...[
          Card(
            color: scheme.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 18,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.warningDark
                          : AppColors.warningLight),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Source boundary note: confirm against official course outline.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Tags
        Row(
          children: [
            Text('Tags', style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add tag'),
              onPressed: () => _showAddTagDialog(context),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (_nodeTags.isEmpty)
              Text('No tags yet', style: Theme.of(context).textTheme.bodySmall)
            else
              for (final t in _nodeTags)
                InputChip(
                  label: Text(t.name),
                  onDeleted: () async {
                    await syllabus.repository.setEntityTag(t.id, 'node', widget.nodeId, false);
                    await _loadExtras();
                  },
                ),
          ],
        ),
        const SizedBox(height: 18),

        // Editable Checklist
        Text('Checklist', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _checklistCtrl,
                decoration: const InputDecoration(hintText: 'Add checklist item...'),
                onSubmitted: (_) => _addChecklist(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              icon: const Icon(Icons.add_rounded),
              onPressed: _addChecklist,
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final item in _checklists)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: item.isChecked,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              item.text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    decoration: item.isChecked ? TextDecoration.lineThrough : null,
                    color: item.isChecked ? scheme.onSurfaceVariant : null,
                  ),
            ),
            secondary: IconButton(
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () async {
                await syllabus.repository.deleteChecklistItem(item.id);
                await _loadExtras();
              },
            ),
            onChanged: (v) async {
              await syllabus.repository.toggleChecklistItem(item.id, v ?? false);
              await _loadExtras();
            },
          ),
        const SizedBox(height: 18),

        // Child subtopics / nested levels
        Row(
          children: [
            Text('Sub-items (${children.length})', style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add'),
              onPressed: () => showNodeEditorSheet(
                context: context,
                defaultParentId: widget.nodeId,
                defaultNodeType: 'subtopic',
              ),
            ),
          ],
        ),
        for (final c in children)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                title: Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: FinxProgressBar(stats: syllabus.progressOf(c.id), height: 4),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: c.id)),
                ),
              ),
            ),
          ),

        // Source metadata footer
        if (node.isOriginalSource) ...[
          const SizedBox(height: 18),
          Text(
            'Source: ${node.sourceFile ?? 'Master syllabus'}'
            '${node.sourceLineStart != null ? ' (line ${node.sourceLineStart})' : ''}'
            ' · Stable ID: ${node.id}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w400),
          ),
        ],
      ],
    );
  }

  Future<void> _addChecklist() async {
    final text = _checklistCtrl.text.trim();
    if (text.isEmpty) return;
    _checklistCtrl.clear();
    await context.read<SyllabusController>().repository.addChecklistItem(
          nodeId: widget.nodeId,
          text: text,
        );
    await _loadExtras();
  }

  Future<void> _showAddTagDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    final syllabus = context.read<SyllabusController>();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Tag'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. High-yield, Diagram, Viva'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Add')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      final tag = await syllabus.createTag(name);
      await syllabus.repository.setEntityTag(tag.id, 'node', widget.nodeId, true);
      await _loadExtras();
    }
  }

  Widget _buildNotesTab(BuildContext context, VaultController vault, String nodeId, List<StudyNote> notes) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('New Note'),
                  onPressed: () => _openNoteEditor(context, nodeId: nodeId),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.draw_outlined, size: 18),
                  label: const Text('Handwrite'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => HandwrittenNoteScreen(nodeId: nodeId)),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: notes.isEmpty
              ? const EmptyState(
                  icon: Icons.note_alt_outlined,
                  title: 'No notes yet',
                  subtitle: 'Write your own notes, answers, or handwritten sketches here.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: notes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final note = notes[i];
                    return Card(
                      child: ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        leading: Icon(
                          note.noteType == 'handwritten' ? Icons.draw_rounded : Icons.description_outlined,
                          size: 20,
                        ),
                        title: Text(note.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          note.noteType == 'handwritten'
                              ? 'Handwritten sketch · ${Formatters.relative(note.updatedAt)}'
                              : note.content.isEmpty ? 'Empty note' : note.content,
                          maxLines: 2,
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
                              MaterialPageRoute(
                                builder: (_) => HandwrittenNoteScreen(nodeId: nodeId, existing: note),
                              ),
                            );
                          } else {
                            _openNoteEditor(context, nodeId: nodeId, existing: note);
                          }
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _openNoteEditor(BuildContext context, {required String nodeId, StudyNote? existing}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _AutosaveNoteScreen(nodeId: nodeId, existing: existing),
      ),
    );
  }

  Widget _buildFilesTab(
    BuildContext context,
    VaultController vault,
    SyllabusController syllabus,
    String nodeId,
    List<dynamic> files,
  ) {
    final folder = syllabus.vaultFolderPathFor(nodeId);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: const Text('Camera'),
                  onPressed: () => _pickImage(ImageSource.camera, folder, nodeId),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Gallery'),
                  onPressed: () => _pickImage(ImageSource.gallery, folder, nodeId),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: const Text('PDF / Doc'),
                  onPressed: () => _pickDocument(folder, nodeId),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: files.isEmpty
              ? const EmptyState(
                  icon: Icons.attach_file_rounded,
                  title: 'No attachments',
                  subtitle: 'Attach diagrams, photographs, PDFs, or documents. Stored offline in your FINX Vault.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: files.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final f = files[i];
                    return Card(
                      child: ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        leading: f.isImage && File(f.localPath).existsSync()
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.file(
                                  File(f.localPath),
                                  width: 44,
                                  height: 44,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : Icon(f.isPdf ? Icons.picture_as_pdf_outlined : Icons.insert_drive_file_outlined),
                        title: Text(f.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${Formatters.fileSize(f.fileSize)} · Sync: ${f.syncStatus}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          onPressed: () => vault.softDeleteAttachment(f.id),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _pickImage(ImageSource source, String folder, String nodeId) async {
    try {
      final img = await ImagePicker().pickImage(source: source, imageQuality: 88);
      if (img == null || !mounted) return;
      final (_, isDup) = await context.read<VaultController>().importAttachment(
            sourcePath: img.path,
            folderRelPath: folder,
            category: 'photo',
            preferredFileName: img.name,
            nodeId: nodeId,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isDup ? 'Duplicate prevented — already saved' : 'Image saved locally')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _pickDocument(String folder, String nodeId) async {
    try {
      final res = await FilePicker.pickFiles();
      if (res.isEmpty || res.first.path == null || !mounted) return;
      final f = res.first;
      final (_, isDup) = await context.read<VaultController>().importAttachment(
            sourcePath: f.path!,
            folderRelPath: folder,
            category: (f.extension ?? '').toLowerCase() == 'pdf' ? 'pdf' : 'document',
            preferredFileName: f.name,
            nodeId: nodeId,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isDup ? 'Duplicate prevented — already saved' : 'Document saved locally')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Widget _buildQuestionsTab(BuildContext context, PyqController pyq, String nodeId, List<dynamic> questions) {
    final brightness = Theme.of(context).brightness;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Question for this Topic'),
              onPressed: () => _showAddQuestionDialog(context, nodeId),
            ),
          ),
        ),
        Expanded(
          child: questions.isEmpty
              ? const EmptyState(
                  icon: Icons.help_outline_rounded,
                  title: 'No linked questions',
                  subtitle: 'Add your own PYQs or practice questions linked to this topic.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: questions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final q = questions[i];
                    final statusObj = QuestionStatus.fromKey(q.status);
                    final color = AppColors.questionStatusColor(q.status, brightness);
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(q.questionText, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (q.priority != null) PriorityBadge(priority: q.priority, compact: true),
                                StatusPill(
                                  label: statusObj.label,
                                  color: color,
                                  onTap: () async {
                                    final picked = await showStatusPickerSheet(
                                      context: context,
                                      title: 'Question Status',
                                      currentKey: q.status,
                                      options: QuestionStatus.values
                                          .map((s) => (s.key, s.label, AppColors.questionStatusColor(s.key, brightness)))
                                          .toList(),
                                    );
                                    if (picked != null) await pyq.updateStatus(q.id, picked);
                                  },
                                ),
                                if (q.years.isNotEmpty)
                                  Text(q.years.join(', '), style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _showAddQuestionDialog(BuildContext context, String nodeId) async {
    final textCtrl = TextEditingController();
    final yearCtrl = TextEditingController();
    final marksCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Question'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: textCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Question text'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: yearCtrl,
              decoration: const InputDecoration(labelText: 'Years (comma separated, optional)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: marksCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Marks (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok == true && textCtrl.text.trim().isNotEmpty && context.mounted) {
      final years = yearCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      final marks = double.tryParse(marksCtrl.text.trim());
      await context.read<PyqController>().createQuestion(
            collectionType: QuestionCollectionType.userCreated.key,
            questionFormat: QuestionFormat.shortNote.key,
            questionText: textCtrl.text.trim(),
            years: years,
            marks: marks,
            linkedNodeIds: [nodeId],
          );
    }
  }
}

class _AutosaveNoteScreen extends StatefulWidget {
  final String nodeId;
  final StudyNote? existing;
  const _AutosaveNoteScreen({required this.nodeId, this.existing});

  @override
  State<_AutosaveNoteScreen> createState() => _AutosaveNoteScreenState();
}

class _AutosaveNoteScreenState extends State<_AutosaveNoteScreen> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;
  StudyNote? _active;
  Timer? _debounce;
  String _saveState = 'Saved';

  @override
  void initState() {
    super.initState();
    _active = widget.existing;
    _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
    _bodyCtrl = TextEditingController(text: widget.existing?.content ?? '');
  }

  void _scheduleSave() {
    setState(() => _saveState = 'Saving...');
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _persist);
  }

  Future<void> _persist() async {
    final vault = context.read<VaultController>();
    final title = _titleCtrl.text.trim().isEmpty ? 'Untitled note' : _titleCtrl.text.trim();
    final content = _bodyCtrl.text;
    if (_active == null) {
      _active = await vault.createNote(nodeId: widget.nodeId, title: title, content: content);
    } else {
      _active = _active!.copyWith(title: title, content: content);
      await vault.updateNote(_active!);
    }
    if (mounted) setState(() => _saveState = 'Saved');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (_, _) async {
        if (_debounce?.isActive ?? false) {
          _debounce!.cancel();
          await _persist();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Note'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(_saveState, style: Theme.of(context).textTheme.labelSmall),
              ),
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextField(
                controller: _titleCtrl,
                style: Theme.of(context).textTheme.titleMedium,
                decoration: const InputDecoration(
                  hintText: 'Title',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (_) => _scheduleSave(),
              ),
              const Divider(),
              Expanded(
                child: TextField(
                  controller: _bodyCtrl,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: const InputDecoration(
                    hintText: 'Write your own notes or answers here (autosaves locally)...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                  onChanged: (_) => _scheduleSave(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
