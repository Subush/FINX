import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/attachment_item.dart';
import '../../state/syllabus_controller.dart';
import '../../state/vault_controller.dart';
import '../screens/vault/image_viewer_editor_screen.dart';
import 'searchable_node_picker.dart';
import 'tag_widgets.dart';

/// Opens an image inside [ImageViewerEditorScreen] (with swipe gallery across [gallery]),
/// or shows a clean action sheet for PDFs/documents (open/share, rename, link topic, tag, delete).
Future<void> openAttachmentItem(
  BuildContext context,
  AttachmentItem item, {
  List<AttachmentItem>? gallery,
}) async {
  if (item.isImage) {
    final images = (gallery ?? [item]).where((a) => a.isImage).toList();
    final idx = images.indexWhere((a) => a.id == item.id);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ImageViewerEditorScreen(
          images: images.isEmpty ? [item] : images,
          initialIndex: idx < 0 ? 0 : idx,
        ),
      ),
    );
    return;
  }

  final syllabus = context.read<SyllabusController>();
  final vault = context.read<VaultController>();
  final linked = syllabus.byId(item.nodeId);

  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(
              item.isPdf
                  ? Icons.picture_as_pdf_outlined
                  : Icons.insert_drive_file_outlined,
            ),
            title: Text(
              item.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${Formatters.fileSize(item.fileSize)} · ${linked?.title ?? 'Unlinked'}',
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.open_in_new_rounded, size: 20),
            title: const Text('Open / Share with system app'),
            onTap: () => Navigator.pop(ctx, 'share'),
          ),
          ListTile(
            leading: const Icon(Icons.drive_file_rename_outline, size: 20),
            title: const Text('Rename'),
            onTap: () => Navigator.pop(ctx, 'rename'),
          ),
          ListTile(
            leading: const Icon(Icons.account_tree_outlined, size: 20),
            title: const Text('Link / change topic'),
            onTap: () => Navigator.pop(ctx, 'link'),
          ),
          ListTile(
            leading: const Icon(Icons.label_outline_rounded, size: 20),
            title: const Text('Manage tags'),
            onTap: () => Navigator.pop(ctx, 'tags'),
          ),
          ListTile(
            leading: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: Theme.of(ctx).colorScheme.error,
            ),
            title: Text(
              'Move to Recycle Bin',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ],
      ),
    ),
  );

  if (!context.mounted || action == null) return;
  switch (action) {
    case 'share':
      await SharePlus.instance.share(
        ShareParams(files: [XFile(item.localPath)], text: item.fileName),
      );
    case 'rename':
      final ctrl = TextEditingController(text: item.fileName);
      String? newName;
      try {
        newName = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Rename File'),
            content: TextField(controller: ctrl, autofocus: true),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                child: const Text('Rename'),
              ),
            ],
          ),
        );
      } finally {
        ctrl.dispose();
      }
      if (newName != null && newName.isNotEmpty) {
        await vault.updateAttachment(item.copyWith(fileName: newName));
      }
    case 'link':
      final (picked, nodeId) = await showSearchableNodePicker(
        context: context,
        title: 'Link File to Topic',
        currentNodeId: item.nodeId,
        noneLabel: 'Unlinked (General Vault)',
      );
      if (picked) {
        await vault.updateAttachment(
          item.copyWith(nodeId: nodeId, clearNodeId: nodeId == null),
        );
      }
    case 'tags':
      await showTagPickerSheet(
        context: context,
        entityType: 'attachment',
        entityId: item.id,
      );
    case 'delete':
      await vault.softDeleteAttachment(item.id);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Moved to Recycle Bin')));
      }
  }
}
