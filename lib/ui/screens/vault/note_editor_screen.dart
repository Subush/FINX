import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../data/models/attachment_item.dart';
import '../../../data/models/study_note.dart';
import '../../../state/syllabus_controller.dart';
import '../../../state/vault_controller.dart';
import '../../widgets/attachment_actions.dart';
import '../../widgets/searchable_node_picker.dart';
import '../../widgets/tag_widgets.dart';

/// Shared autosaving note editor for both linked (nodeId != null) and unlinked Vault notes.
class NoteEditorScreen extends StatefulWidget {
  final String? nodeId;
  final StudyNote? existing;

  const NoteEditorScreen({
    super.key,
    this.nodeId,
    this.existing,
  });

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;
  StudyNote? _active;
  String? _nodeId;
  Timer? _debounce;
  String _saveState = 'Saved';

  @override
  void initState() {
    super.initState();
    _active = widget.existing;
    _nodeId = widget.existing?.nodeId ?? widget.nodeId;
    _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
    _bodyCtrl = TextEditingController(text: widget.existing?.content ?? '');
  }

  void _scheduleSave() {
    setState(() => _saveState = 'Saving...');
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 550), _persist);
  }

  Future<StudyNote> _ensureCreated() async {
    if (_active != null) return _active!;
    final vault = context.read<VaultController>();
    final title = _titleCtrl.text.trim().isEmpty ? 'Untitled note' : _titleCtrl.text.trim();
    _active = await vault.createNote(
      nodeId: _nodeId,
      title: title,
      content: _bodyCtrl.text,
    );
    if (mounted) setState(() => _saveState = 'Saved');
    return _active!;
  }

  Future<void> _persist() async {
    final vault = context.read<VaultController>();
    final title = _titleCtrl.text.trim().isEmpty ? 'Untitled note' : _titleCtrl.text.trim();
    final content = _bodyCtrl.text;
    try {
      if (_active == null) {
        _active = await vault.createNote(nodeId: _nodeId, title: title, content: content);
      } else {
        _active = _active!.copyWith(
          nodeId: _nodeId,
          clearNodeId: _nodeId == null,
          title: title,
          content: content,
        );
        await vault.updateNote(_active!);
      }
      if (mounted) setState(() => _saveState = 'Saved');
    } catch (_) {
      if (mounted) setState(() => _saveState = 'Error');
    }
  }

  Future<void> _pickTopic() async {
    final (picked, nextNodeId) = await showSearchableNodePicker(
      context: context,
      title: 'Link Note to Topic',
      currentNodeId: _nodeId,
      noneLabel: 'Unlinked (General Vault)',
    );
    if (!picked || !mounted) return;
    setState(() => _nodeId = nextNodeId);
    await _persist();
  }

  Future<void> _manageTags() async {
    final note = await _ensureCreated();
    if (!mounted) return;
    await showTagPickerSheet(context: context, entityType: 'note', entityId: note.id, title: 'Note Tags');
  }

  Future<void> _attachImage(ImageSource source) async {
    try {
      final img = await ImagePicker().pickImage(source: source, imageQuality: 88);
      if (img == null || !mounted) return;
      final note = await _ensureCreated();
      if (!mounted) return;
      final folder = context.read<SyllabusController>().vaultFolderPathFor(_nodeId);
      final (_, isDup) = await context.read<VaultController>().importAttachment(
            sourcePath: img.path,
            folderRelPath: folder,
            category: 'photo',
            preferredFileName: img.name,
            nodeId: _nodeId,
            noteId: note.id,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isDup ? 'Duplicate prevented — already saved' : 'Image attached')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Attach failed: $e')));
      }
    }
  }

  Future<void> _attachFile() async {
    try {
      final res = await FilePicker.pickFiles();
      if (res.isEmpty || res.first.path == null || !mounted) return;
      final note = await _ensureCreated();
      if (!mounted) return;
      final f = res.first;
      final folder = context.read<SyllabusController>().vaultFolderPathFor(_nodeId);
      final (_, isDup) = await context.read<VaultController>().importAttachment(
            sourcePath: f.path!,
            folderRelPath: folder,
            category: (f.extension ?? '').toLowerCase() == 'pdf' ? 'pdf' : 'document',
            preferredFileName: f.name,
            nodeId: _nodeId,
            noteId: note.id,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isDup ? 'Duplicate prevented — already saved' : 'File attached')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Attach failed: $e')));
      }
    }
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
    final syllabus = context.watch<SyllabusController>();
    final vault = context.watch<VaultController>();
    final linkedNode = syllabus.byId(_nodeId);
    final tags = _active != null ? syllabus.tagsFor('note', _active!.id) : const [];
    final attachments = _active != null ? vault.attachmentsForNote(_active!.id) : const <AttachmentItem>[];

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
            Center(
              child: Text(_saveState, style: Theme.of(context).textTheme.labelSmall),
            ),
            IconButton(
              tooltip: 'Attach camera photo',
              icon: const Icon(Icons.photo_camera_outlined, size: 20),
              onPressed: () => _attachImage(ImageSource.camera),
            ),
            IconButton(
              tooltip: 'Attach image from gallery',
              icon: const Icon(Icons.photo_library_outlined, size: 20),
              onPressed: () => _attachImage(ImageSource.gallery),
            ),
            IconButton(
              tooltip: 'Attach PDF or file',
              icon: const Icon(Icons.attach_file_rounded, size: 20),
              onPressed: _attachFile,
            ),
            if (_active != null)
              IconButton(
                tooltip: 'Delete note',
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                onPressed: () async {
                  await vault.softDeleteNote(_active!.id);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
          ],
        ),
        body: Column(
          children: [
            // Topic linker + Tags strip
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.account_tree_outlined, size: 16),
                    label: Text(
                      linkedNode != null ? linkedNode.title : 'Link topic',
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: _pickTopic,
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.label_outline_rounded, size: 16),
                    label: const Text('Tag'),
                    onPressed: _manageTags,
                  ),
                  for (final t in tags)
                    TagBadge(
                      tag: t,
                      compact: true,
                      onDeleted: _active == null
                          ? null
                          : () => syllabus.toggleEntityTag(t.id, 'note', _active!.id, attach: false),
                    ),
                ],
              ),
            ),

            // Attachments gallery strip (tappable to zoom/annotate or open/share)
            if (attachments.isNotEmpty)
              SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  itemCount: attachments.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final att = attachments[i];
                    final isImgFile = att.isImage && File(att.localPath).existsSync();
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => openAttachmentItem(ctx, att, gallery: attachments),
                      child: Container(
                        width: isImgFile ? 70 : 120,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                          border: Border.all(color: Theme.of(ctx).colorScheme.outlineVariant),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: isImgFile
                            ? Image.file(
                                File(att.localPath),
                                key: ValueKey('${att.id}_${att.sha256}'),
                                fit: BoxFit.cover,
                              )
                            : Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      att.isPdf ? Icons.picture_as_pdf_outlined : Icons.insert_drive_file_outlined,
                                      size: 20,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      att.fileName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(ctx).textTheme.labelSmall,
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    );
                  },
                ),
              ),

            // Title & Content editor
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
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
          ],
        ),
      ),
    );
  }
}
