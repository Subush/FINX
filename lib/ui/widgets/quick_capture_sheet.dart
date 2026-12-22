import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../state/syllabus_controller.dart';
import '../../state/vault_controller.dart';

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

  Future<void> _saveNote() async {
    if (_titleCtrl.text.trim().isEmpty && _bodyCtrl.text.trim().isEmpty) return;
    setState(() => _busy = true);
    await context.read<VaultController>().createNote(
          nodeId: _selectedNodeId,
          title: _titleCtrl.text.trim().isEmpty ? 'Quick Capture' : _titleCtrl.text.trim(),
          content: _bodyCtrl.text.trim(),
          noteType: 'quick_capture',
        );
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
      final (_, isDup) = await context.read<VaultController>().importAttachment(
            sourcePath: img.path,
            folderRelPath: folder,
            category: 'photo',
            preferredFileName: img.name,
            nodeId: _selectedNodeId,
          );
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
      if (result.isEmpty || result.first.path == null || !mounted) {
        return;
      }
      final file = result.first;
      setState(() => _busy = true);
      final syllabus = context.read<SyllabusController>();
      final folder = syllabus.vaultFolderPathFor(_selectedNodeId);
      final isPdf = (file.extension ?? '').toLowerCase() == 'pdf';
      final (_, isDup) = await context.read<VaultController>().importAttachment(
            sourcePath: file.path!,
            folderRelPath: folder,
            category: isPdf ? 'pdf' : 'document',
            preferredFileName: file.name,
            nodeId: _selectedNodeId,
          );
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
    final nodes = syllabus.nodes.where((n) => n.nodeType == 'topic' || n.nodeType == 'subtopic').take(120).toList();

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
              const SizedBox(height: 14),
              Divider(color: scheme.outlineVariant),
              const SizedBox(height: 12),
              if (widget.nodeId == null) ...[
                DropdownButtonFormField<String?>(
                  initialValue: nodes.any((n) => n.id == _selectedNodeId) ? _selectedNodeId : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Link to topic (optional)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('General Vault')),
                    ...nodes.map((n) => DropdownMenuItem<String?>(
                          value: n.id,
                          child: Text(n.title, overflow: TextOverflow.ellipsis),
                        )),
                  ],
                  onChanged: (v) => setState(() => _selectedNodeId = v),
                ),
                const SizedBox(height: 10),
              ],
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
