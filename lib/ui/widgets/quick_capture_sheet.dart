import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../state/syllabus_controller.dart';
import '../../state/vault_controller.dart';
import 'searchable_node_picker.dart';
import 'tag_widgets.dart';

/// Quick Capture sheet accessible from Home or Vault for instant note, photo, or file capture.
Future<void> showQuickCaptureSheet(BuildContext context, {String? nodeId}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _QuickCaptureSheet(nodeId: nodeId),
  );
}

class _QuickCaptureSheet extends StatefulWidget {
  final String? nodeId;
  const _QuickCaptureSheet({this.nodeId});

  @override
  State<_QuickCaptureSheet> createState() => _QuickCaptureSheetState();
}

class _QuickCaptureSheetState extends State<_QuickCaptureSheet> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  String? _selectedNodeId;
  final Set<String> _selectedTagIds = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _selectedNodeId = widget.nodeId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _attachTags(String entityType, String entityId) async {
    final syllabus = context.read<SyllabusController>();
    for (final tid in _selectedTagIds) {
      await syllabus.toggleEntityTag(tid, entityType, entityId, attach: true);
    }
  }

  Future<void> _saveNote() async {
    if (_titleCtrl.text.trim().isEmpty && _bodyCtrl.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final note = await context.read<VaultController>().createNote(
          nodeId: _selectedNodeId,
          title: _titleCtrl.text.trim().isEmpty ? 'Quick Capture' : _titleCtrl.text.trim(),
          content: _bodyCtrl.text.trim(),
          noteType: 'quick_capture',
        );
    await _attachTags('note', note.id);
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to Vault')),
      );
    }
  }

  Future<void> _capturePhoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final img = await picker.pickImage(source: source, imageQuality: 88);
      if (img == null || !mounted) return;
      setState(() => _busy = true);
      final syllabus = context.read<SyllabusController>();
      final folder = syllabus.vaultFolderPathFor(_selectedNodeId);
      final (att, isDup) = await context.read<VaultController>().importAttachment(
            sourcePath: img.path,
            folderRelPath: folder,
            category: 'photo',
            preferredFileName: img.name,
            nodeId: _selectedNodeId,
          );
      await _attachTags('attachment', att.id);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isDup ? 'Photo already exists in Vault (duplicate prevented)' : 'Photo saved locally')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not capture photo: $e')),
        );
      }
    }
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.pickFiles();
      if (result.isEmpty || result.first.path == null || !mounted) return;
      final file = result.first;
      setState(() => _busy = true);
      final syllabus = context.read<SyllabusController>();
      final folder = syllabus.vaultFolderPathFor(_selectedNodeId);
      final isPdf = (file.extension ?? '').toLowerCase() == 'pdf';
      final (att, isDup) = await context.read<VaultController>().importAttachment(
            sourcePath: file.path!,
            folderRelPath: folder,
            category: isPdf ? 'pdf' : 'document',
            preferredFileName: file.name,
            nodeId: _selectedNodeId,
          );
      await _attachTags('attachment', att.id);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isDup ? 'File already in Vault (duplicate prevented)' : 'File saved locally')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not import file: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final syllabus = context.watch<SyllabusController>();
    final linkedNode = syllabus.byId(_selectedNodeId);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Quick Capture', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text('Camera'),
                      onPressed: _busy ? null : () => _capturePhoto(ImageSource.camera),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Gallery'),
                      onPressed: _busy ? null : () => _capturePhoto(ImageSource.gallery),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.attach_file_rounded, size: 18),
                      label: const Text('File'),
                      onPressed: _busy ? null : _pickFile,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(color: scheme.outlineVariant),
              const SizedBox(height: 10),
              if (widget.nodeId == null) ...[
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: scheme.outlineVariant),
                  ),
                  leading: const Icon(Icons.account_tree_outlined, size: 18),
                  title: Text(linkedNode?.title ?? 'General Vault (Unlinked)', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: const Text('Tap to link to any topic'),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () async {
                    final (picked, id) = await showSearchableNodePicker(
                      context: context,
                      title: 'Link Capture to Topic',
                      currentNodeId: _selectedNodeId,
                      noneLabel: 'General Vault (Unlinked)',
                    );
                    if (picked && mounted) setState(() => _selectedNodeId = id);
                  },
                ),
                const SizedBox(height: 10),
              ],
              // Inline tags selector / quick-create
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.label_outline_rounded, size: 16),
                    label: Text(_selectedTagIds.isEmpty ? 'Add tags' : 'Tags (${_selectedTagIds.length})'),
                    onPressed: () async {
                      final next = await showMultiTagSelectSheet(
                        context: context,
                        initialSelectedIds: _selectedTagIds,
                        title: 'Tag Capture',
                      );
                      if (next != null && mounted) {
                        setState(() {
                          _selectedTagIds
                            ..clear()
                            ..addAll(next);
                        });
                      }
                    },
                  ),
                  for (final tid in _selectedTagIds)
                    if (syllabus.tagById(tid) != null)
                      TagBadge(
                        tag: syllabus.tagById(tid)!,
                        compact: true,
                        onDeleted: () => setState(() => _selectedTagIds.remove(tid)),
                      ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Note title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _bodyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Write your note',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _busy ? null : _saveNote,
                child: Text(_busy ? 'Saving...' : 'Save Note'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
