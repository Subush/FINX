import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/formatters.dart';
import '../../../data/models/attachment_item.dart';
import '../../../state/syllabus_controller.dart';
import '../../../state/vault_controller.dart';
import '../../widgets/searchable_node_picker.dart';
import '../../widgets/tag_widgets.dart';

enum _AnnotTool { pen, highlighter, arrow, rect, ellipse, text, crop }

class _DrawOp {
  final _AnnotTool tool;
  final Color color;
  final double strokeWidth;
  final List<Offset> points; // normalized [0..1] in rotated image coordinates
  final String? text;

  _DrawOp({
    required this.tool,
    required this.color,
    required this.strokeWidth,
    required this.points,
    this.text,
  });

  _DrawOp copyWith({List<Offset>? points, String? text}) => _DrawOp(
        tool: tool,
        color: color,
        strokeWidth: strokeWidth,
        points: points ?? this.points,
        text: text ?? this.text,
      );
}

const List<Color> _kMarkupColors = [
  Color(0xFFE53935), // Crimson Red
  Color(0xFF1E88E5), // Surgical Blue
  Color(0xFF43A047), // Emerald Green
  Color(0xFFFDD835), // Amber Yellow
  Color(0xFFFFFFFF), // White
  Color(0xFF121212), // Ink Black
];

/// Fullscreen offline image viewer with pinch-to-zoom, double-tap zoom, swipe gallery,
/// and pure-Flutter annotation/edit studio (pen, highlighter, shapes, text, rotate, crop).
class ImageViewerEditorScreen extends StatefulWidget {
  final List<AttachmentItem> images;
  final int initialIndex;

  const ImageViewerEditorScreen({
    super.key,
    required this.images,
    this.initialIndex = 0,
  });

  @override
  State<ImageViewerEditorScreen> createState() => _ImageViewerEditorScreenState();
}

class _ImageViewerEditorScreenState extends State<ImageViewerEditorScreen> {
  late PageController _pageCtrl;
  late List<AttachmentItem> _images;
  late int _currentIndex;
  bool _editMode = false;
  bool _saving = false;
  bool _zoomed = false;
  final TransformationController _txCtrl = TransformationController();
  Offset? _doubleTapPos;

  // Edit state
  ui.Image? _decodedImage;
  _AnnotTool _tool = _AnnotTool.pen;
  Color _color = _kMarkupColors.first;
  double _strokeWidth = 4.0;
  int _quarterTurns = 0; // 0, 1, 2, 3
  Rect _cropNorm = const Rect.fromLTWH(0, 0, 1, 1);
  final List<_DrawOp> _ops = [];
  final List<_DrawOp> _redoOps = [];
  _DrawOp? _activeOp;
  int? _draggingTextIdx;
  String? _activeCropHandle; // tl | tr | bl | br | move
  Offset? _cropDragStart;
  Rect? _cropRectStart;

  AttachmentItem get _current => _images[_currentIndex];

  @override
  void initState() {
    super.initState();
    _images = List<AttachmentItem>.from(widget.images);
    _currentIndex = widget.initialIndex.clamp(0, math.max(0, _images.length - 1));
    _pageCtrl = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    _txCtrl.dispose();
    _decodedImage?.dispose();
    super.dispose();
  }

  Future<void> _enterEditMode() async {
    final file = File(_current.localPath);
    if (!await file.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Image file not found on disk.')),
        );
      }
      return;
    }
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    _decodedImage?.dispose();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() {
      _decodedImage = frame.image;
      _editMode = true;
      _tool = _AnnotTool.pen;
      _quarterTurns = 0;
      _cropNorm = const Rect.fromLTWH(0, 0, 1, 1);
      _ops.clear();
      _redoOps.clear();
      _activeOp = null;
      _txCtrl.value = Matrix4.identity();
      _zoomed = false;
    });
  }

  void _exitEditMode() {
    setState(() {
      _editMode = false;
      _activeOp = null;
      _draggingTextIdx = null;
    });
  }

  Size _rotatedSize(ui.Image img) {
    final w = img.width.toDouble();
    final h = img.height.toDouble();
    return (_quarterTurns % 2 == 0) ? Size(w, h) : Size(h, w);
  }

  Rect _fitRect(Size content, Size box) {
    if (content.width <= 0 || content.height <= 0) return Offset.zero & box;
    final scale = math.min(box.width / content.width, box.height / content.height);
    final w = content.width * scale;
    final h = content.height * scale;
    return Rect.fromLTWH((box.width - w) / 2, (box.height - h) / 2, w, h);
  }

  Future<List<int>> _renderFlattenedPng() async {
    final img = _decodedImage!;
    final rotSize = _rotatedSize(img);
    final cropPx = Rect.fromLTWH(
      _cropNorm.left * rotSize.width,
      _cropNorm.top * rotSize.height,
      math.max(16, _cropNorm.width * rotSize.width),
      math.max(16, _cropNorm.height * rotSize.height),
    );

    final outW = cropPx.width.round();
    final outH = cropPx.height.round();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()));

    // Translate so crop origin maps to (0, 0)
    canvas.translate(-cropPx.left, -cropPx.top);

    // Draw rotated base image
    canvas.save();
    canvas.translate(rotSize.width / 2, rotSize.height / 2);
    canvas.rotate(_quarterTurns * math.pi / 2);
    canvas.drawImage(
      img,
      Offset(-img.width / 2, -img.height / 2),
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();

    // Scale stroke widths proportionally to image resolution
    final strokeScale = math.max(rotSize.width, rotSize.height) / 420.0;
    for (final op in _ops) {
      _paintOp(canvas, op, Rect.fromLTWH(0, 0, rotSize.width, rotSize.height), strokeScale);
    }

    final picture = recorder.endRecording();
    final rendered = await picture.toImage(outW, outH);
    final byteData = await rendered.toByteData(format: ui.ImageByteFormat.png);
    rendered.dispose();
    picture.dispose();
    if (byteData == null) throw StateError('Failed to encode annotated PNG');
    return byteData.buffer.asUint8List();
  }

  Future<void> _saveEdit({required bool replaceOriginal}) async {
    if (_decodedImage == null || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final vault = context.read<VaultController>();
    final syllabus = context.read<SyllabusController>();
    try {
      final pngBytes = await _renderFlattenedPng();
      if (replaceOriginal) {
        final file = File(_current.localPath);
        await file.writeAsBytes(pngBytes, flush: true);
        // Evict cached image so Flutter renders updated bytes immediately.
        await FileImage(file).evict();
        final newSha = sha256.convert(pngBytes).toString();
        final updated = _current.copyWith(
          fileSize: pngBytes.length,
          sha256: newSha,
          mimeType: 'image/png',
          syncStatus: 'pending',
          updatedAt: Formatters.nowIso(),
        );
        await vault.updateAttachment(updated, enqueueSync: true);
        setState(() {
          _images[_currentIndex] = updated;
          _editMode = false;
        });
        messenger.showSnackBar(const SnackBar(content: Text('Original image updated')));
      } else {
        final base = p.basenameWithoutExtension(_current.fileName);
        final folder = syllabus.vaultFolderPathFor(_current.nodeId);
        final saved = await vault.saveBytesAsAttachment(
          bytes: pngBytes,
          fileName: '${base}_annotated.png',
          folderRelPath: folder,
          category: _current.category,
          nodeId: _current.nodeId,
          questionId: _current.questionId,
          practicalId: _current.practicalId,
          noteId: _current.noteId,
        );
        // Copy existing tags to the new annotated copy
        for (final tid in syllabus.tagIdsFor('attachment', _current.id)) {
          await syllabus.toggleEntityTag(tid, 'attachment', saved.id, attach: true);
        }
        setState(() {
          _images.insert(_currentIndex + 1, saved);
          _currentIndex += 1;
          _editMode = false;
        });
        _pageCtrl.jumpToPage(_currentIndex);
        messenger.showSnackBar(const SnackBar(content: Text('Saved annotated copy to Vault')));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Save failed: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _promptSave() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy_all_outlined),
              title: const Text('Save as Copy (Recommended)'),
              subtitle: const Text('Keeps original photo safe in Vault'),
              onTap: () => Navigator.pop(ctx, 'copy'),
            ),
            ListTile(
              leading: const Icon(Icons.save_outlined),
              title: const Text('Replace Original'),
              subtitle: const Text('Overwrites file, recomputes SHA-256 & queues Drive sync'),
              onTap: () => Navigator.pop(ctx, 'replace'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == 'copy') await _saveEdit(replaceOriginal: false);
    if (choice == 'replace') await _saveEdit(replaceOriginal: true);
  }

  Future<void> _promptTextLabel(Offset normPos) async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Label'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. Nucleus, Artery, Fracture...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Place')),
        ],
      ),
    );
    if (text != null && text.isNotEmpty) {
      setState(() {
        _ops.add(_DrawOp(
          tool: _AnnotTool.text,
          color: _color,
          strokeWidth: _strokeWidth,
          points: [normPos],
          text: text,
        ));
        _redoOps.clear();
      });
    }
  }

  void _handleDoubleTap() {
    if (_zoomed) {
      _txCtrl.value = Matrix4.identity();
      setState(() => _zoomed = false);
    } else {
      final pos = _doubleTapPos ?? Offset.zero;
      final zoomed = Matrix4.identity()
        ..translateByDouble(-pos.dx * 1.5, -pos.dy * 1.5, 0, 1)
        ..scaleByDouble(2.5, 2.5, 1, 1);
      _txCtrl.value = zoomed;
      setState(() => _zoomed = true);
    }
  }

  Future<void> _showDetailsSheet() async {
    final syllabus = context.read<SyllabusController>();
    final item = _current;
    final linked = syllabus.byId(item.nodeId);
    final tags = syllabus.tagsFor('attachment', item.id);

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('File Details', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 12),
              _DetailRow('Name', item.fileName),
              _DetailRow('Size', Formatters.fileSize(item.fileSize)),
              _DetailRow('Type', item.mimeType),
              _DetailRow('Sync', item.syncStatus),
              _DetailRow('Linked topic', linked?.title ?? 'Unlinked'),
              _DetailRow('SHA-256', item.sha256.length > 20 ? '${item.sha256.substring(0, 20)}…' : item.sha256),
              _DetailRow('Path', item.vaultRelPath),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final t in tags) TagBadge(tag: t, compact: true)],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLinkAndTags() async {
    final syllabus = context.read<SyllabusController>();
    final vault = context.read<VaultController>();
    final item = _current;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.account_tree_outlined),
              title: const Text('Link / change topic'),
              subtitle: Text(syllabus.byId(item.nodeId)?.title ?? 'Unlinked'),
              onTap: () => Navigator.pop(ctx, 'link'),
            ),
            ListTile(
              leading: const Icon(Icons.label_outline_rounded),
              title: const Text('Manage tags'),
              onTap: () => Navigator.pop(ctx, 'tags'),
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('Rename display name'),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'link') {
      final (picked, nodeId) = await showSearchableNodePicker(
        context: context,
        title: 'Link Image to Topic',
        currentNodeId: item.nodeId,
        noneLabel: 'Unlinked (General Vault)',
      );
      if (picked && mounted) {
        final updated = item.copyWith(nodeId: nodeId, clearNodeId: nodeId == null);
        await vault.updateAttachment(updated);
        setState(() => _images[_currentIndex] = updated);
      }
    } else if (choice == 'tags') {
      await showTagPickerSheet(context: context, entityType: 'attachment', entityId: item.id);
    } else if (choice == 'rename') {
      final ctrl = TextEditingController(text: item.fileName);
      final newName = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Rename File'),
          content: TextField(controller: ctrl, autofocus: true),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Rename')),
          ],
        ),
      );
      if (newName != null && newName.isNotEmpty) {
        final updated = item.copyWith(fileName: newName);
        await vault.updateAttachment(updated);
        setState(() => _images[_currentIndex] = updated);
      }
    }
  }

  Future<void> _deleteCurrent() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete image?'),
        content: Text('Moves "${_current.fileName}" to Recycle Bin.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<VaultController>().softDeleteAttachment(_current.id);
    setState(() => _images.removeAt(_currentIndex));
    if (_images.isEmpty && mounted) {
      Navigator.pop(context);
    } else {
      setState(() {
        _currentIndex = _currentIndex.clamp(0, _images.length - 1);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _current;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: Icon(_editMode ? Icons.close_rounded : Icons.arrow_back_rounded),
          onPressed: _editMode ? _exitEditMode : () => Navigator.pop(context),
        ),
        title: Text(
          _editMode
              ? 'Annotate & Edit'
              : _images.length > 1
                  ? '${_currentIndex + 1}/${_images.length} · ${item.fileName}'
                  : item.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15),
        ),
        actions: _editMode
            ? [
                IconButton(
                  tooltip: 'Undo',
                  icon: const Icon(Icons.undo_rounded),
                  onPressed: _ops.isEmpty
                      ? null
                      : () => setState(() => _redoOps.add(_ops.removeLast())),
                ),
                IconButton(
                  tooltip: 'Redo',
                  icon: const Icon(Icons.redo_rounded),
                  onPressed: _redoOps.isEmpty
                      ? null
                      : () => setState(() => _ops.add(_redoOps.removeLast())),
                ),
                IconButton(
                  tooltip: 'Clear annotations',
                  icon: const Icon(Icons.layers_clear_outlined),
                  onPressed: _ops.isEmpty
                      ? null
                      : () => setState(() {
                            _redoOps.addAll(_ops.reversed);
                            _ops.clear();
                          }),
                ),
                TextButton(
                  onPressed: _saving ? null : _promptSave,
                  child: Text(_saving ? '...' : 'Save', style: const TextStyle(color: Colors.tealAccent)),
                ),
              ]
            : null,
      ),
      body: _editMode ? _buildEditorCanvas() : _buildGalleryViewer(),
      bottomNavigationBar: _editMode ? _buildEditorToolbar() : _buildViewBottomBar(),
    );
  }

  Widget _buildGalleryViewer() {
    return PageView.builder(
      controller: _pageCtrl,
      physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
      itemCount: _images.length,
      onPageChanged: (i) {
        _txCtrl.value = Matrix4.identity();
        setState(() {
          _currentIndex = i;
          _zoomed = false;
        });
      },
      itemBuilder: (ctx, i) {
        final f = File(_images[i].localPath);
        if (!f.existsSync()) {
          return const Center(
            child: Text('Image file not found on device', style: TextStyle(color: Colors.white70)),
          );
        }
        return GestureDetector(
          onDoubleTapDown: (d) => _doubleTapPos = d.localPosition,
          onDoubleTap: _handleDoubleTap,
          child: InteractiveViewer(
            transformationController: _txCtrl,
            minScale: 0.5,
            maxScale: 6.0,
            onInteractionEnd: (_) {
              final scale = _txCtrl.value.getMaxScaleOnAxis();
              if ((scale > 1.05) != _zoomed) {
                setState(() => _zoomed = scale > 1.05);
              }
            },
            child: Center(
              child: Image.file(
                f,
                key: ValueKey('${_images[i].id}_${_images[i].sha256}'),
                fit: BoxFit.contain,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildViewBottomBar() {
    return SafeArea(
      child: Container(
        color: Colors.black.withValues(alpha: 0.9),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _BarBtn(icon: Icons.edit_outlined, label: 'Edit', onTap: _enterEditMode),
            _BarBtn(icon: Icons.info_outline_rounded, label: 'Details', onTap: _showDetailsSheet),
            _BarBtn(icon: Icons.label_outline_rounded, label: 'Link/Tags', onTap: _showLinkAndTags),
            _BarBtn(
              icon: Icons.share_outlined,
              label: 'Share',
              onTap: () => SharePlus.instance.share(
                ShareParams(files: [XFile(_current.localPath)], text: _current.fileName),
              ),
            ),
            _BarBtn(icon: Icons.delete_outline_rounded, label: 'Delete', color: Colors.redAccent, onTap: _deleteCurrent),
          ],
        ),
      ),
    );
  }

  Widget _buildEditorCanvas() {
    final img = _decodedImage;
    if (img == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final box = Size(constraints.maxWidth, constraints.maxHeight);
        final rotSize = _rotatedSize(img);
        final drawRect = _fitRect(rotSize, box);

        Offset toNorm(Offset local) => Offset(
              ((local.dx - drawRect.left) / drawRect.width).clamp(0.0, 1.0),
              ((local.dy - drawRect.top) / drawRect.height).clamp(0.0, 1.0),
            );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            if (_tool == _AnnotTool.text) {
              _promptTextLabel(toNorm(d.localPosition));
            }
          },
          onPanStart: (d) {
            final norm = toNorm(d.localPosition);
            if (_tool == _AnnotTool.crop) {
              final cropPx = Rect.fromLTWH(
                drawRect.left + _cropNorm.left * drawRect.width,
                drawRect.top + _cropNorm.top * drawRect.height,
                _cropNorm.width * drawRect.width,
                _cropNorm.height * drawRect.height,
              );
              const hitR = 28.0;
              if ((d.localPosition - cropPx.topLeft).distance < hitR) {
                _activeCropHandle = 'tl';
              } else if ((d.localPosition - cropPx.topRight).distance < hitR) {
                _activeCropHandle = 'tr';
              } else if ((d.localPosition - cropPx.bottomLeft).distance < hitR) {
                _activeCropHandle = 'bl';
              } else if ((d.localPosition - cropPx.bottomRight).distance < hitR) {
                _activeCropHandle = 'br';
              } else if (cropPx.contains(d.localPosition)) {
                _activeCropHandle = 'move';
              } else {
                _activeCropHandle = null;
              }
              _cropDragStart = norm;
              _cropRectStart = _cropNorm;
              return;
            }
            if (_tool == _AnnotTool.text) {
              // Check if grabbing an existing text label
              for (var i = _ops.length - 1; i >= 0; i--) {
                if (_ops[i].tool != _AnnotTool.text) continue;
                final px = Offset(
                  drawRect.left + _ops[i].points.first.dx * drawRect.width,
                  drawRect.top + _ops[i].points.first.dy * drawRect.height,
                );
                if ((d.localPosition - px).distance < 48) {
                  _draggingTextIdx = i;
                  return;
                }
              }
              return;
            }
            setState(() {
              _activeOp = _DrawOp(
                tool: _tool,
                color: _color,
                strokeWidth: _tool == _AnnotTool.highlighter ? _strokeWidth * 3.2 : _strokeWidth,
                points: [norm],
              );
            });
          },
          onPanUpdate: (d) {
            final norm = toNorm(d.localPosition);
            if (_tool == _AnnotTool.crop && _activeCropHandle != null && _cropDragStart != null && _cropRectStart != null) {
              final dx = norm.dx - _cropDragStart!.dx;
              final dy = norm.dy - _cropDragStart!.dy;
              final r = _cropRectStart!;
              const minSz = 0.12;
              Rect next = r;
              switch (_activeCropHandle) {
                case 'tl':
                  next = Rect.fromLTRB(
                    (r.left + dx).clamp(0.0, r.right - minSz),
                    (r.top + dy).clamp(0.0, r.bottom - minSz),
                    r.right,
                    r.bottom,
                  );
                case 'tr':
                  next = Rect.fromLTRB(
                    r.left,
                    (r.top + dy).clamp(0.0, r.bottom - minSz),
                    (r.right + dx).clamp(r.left + minSz, 1.0),
                    r.bottom,
                  );
                case 'bl':
                  next = Rect.fromLTRB(
                    (r.left + dx).clamp(0.0, r.right - minSz),
                    r.top,
                    r.right,
                    (r.bottom + dy).clamp(r.top + minSz, 1.0),
                  );
                case 'br':
                  next = Rect.fromLTRB(
                    r.left,
                    r.top,
                    (r.right + dx).clamp(r.left + minSz, 1.0),
                    (r.bottom + dy).clamp(r.top + minSz, 1.0),
                  );
                case 'move':
                  final nl = (r.left + dx).clamp(0.0, 1.0 - r.width);
                  final nt = (r.top + dy).clamp(0.0, 1.0 - r.height);
                  next = Rect.fromLTWH(nl, nt, r.width, r.height);
              }
              setState(() => _cropNorm = next);
              return;
            }
            if (_tool == _AnnotTool.text && _draggingTextIdx != null) {
              setState(() {
                _ops[_draggingTextIdx!] = _ops[_draggingTextIdx!].copyWith(points: [norm]);
              });
              return;
            }
            if (_activeOp == null) return;
            setState(() {
              if (_activeOp!.tool == _AnnotTool.pen || _activeOp!.tool == _AnnotTool.highlighter) {
                _activeOp = _activeOp!.copyWith(points: [..._activeOp!.points, norm]);
              } else {
                _activeOp = _activeOp!.copyWith(points: [_activeOp!.points.first, norm]);
              }
            });
          },
          onPanEnd: (_) {
            if (_tool == _AnnotTool.crop) {
              _activeCropHandle = null;
              return;
            }
            if (_tool == _AnnotTool.text) {
              _draggingTextIdx = null;
              return;
            }
            if (_activeOp != null) {
              setState(() {
                _ops.add(_activeOp!);
                _redoOps.clear();
                _activeOp = null;
              });
            }
          },
          child: CustomPaint(
            size: box,
            painter: _EditorCanvasPainter(
              image: img,
              quarterTurns: _quarterTurns,
              drawRect: drawRect,
              ops: _ops,
              activeOp: _activeOp,
              showCropOverlay: _tool == _AnnotTool.crop,
              cropNorm: _cropNorm,
            ),
          ),
        );
      },
    );
  }

  Widget _buildEditorToolbar() {
    return SafeArea(
      child: Container(
        color: const Color(0xFF14181A),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Color palette & stroke width
            if (_tool != _AnnotTool.crop)
              Row(
                children: [
                  for (final c in _kMarkupColors)
                    GestureDetector(
                      onTap: () => setState(() => _color = c),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == c ? Colors.tealAccent : Colors.white24,
                            width: _color == c ? 2.5 : 1,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Slider(
                      value: _strokeWidth,
                      min: 2,
                      max: 16,
                      onChanged: (v) => setState(() => _strokeWidth = v),
                    ),
                  ),
                ],
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Drag corners to crop', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: () => setState(() => _cropNorm = const Rect.fromLTWH(0, 0, 1, 1)),
                    child: const Text('Reset Crop', style: TextStyle(color: Colors.tealAccent)),
                  ),
                ],
              ),
            const SizedBox(height: 6),
            // Tool selector strip
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _ToolBtn(
                    icon: Icons.edit_rounded,
                    label: 'Pen',
                    active: _tool == _AnnotTool.pen,
                    onTap: () => setState(() => _tool = _AnnotTool.pen),
                  ),
                  _ToolBtn(
                    icon: Icons.border_color_rounded,
                    label: 'Marker',
                    active: _tool == _AnnotTool.highlighter,
                    onTap: () => setState(() => _tool = _AnnotTool.highlighter),
                  ),
                  _ToolBtn(
                    icon: Icons.north_east_rounded,
                    label: 'Arrow',
                    active: _tool == _AnnotTool.arrow,
                    onTap: () => setState(() => _tool = _AnnotTool.arrow),
                  ),
                  _ToolBtn(
                    icon: Icons.crop_square_rounded,
                    label: 'Rect',
                    active: _tool == _AnnotTool.rect,
                    onTap: () => setState(() => _tool = _AnnotTool.rect),
                  ),
                  _ToolBtn(
                    icon: Icons.circle_outlined,
                    label: 'Oval',
                    active: _tool == _AnnotTool.ellipse,
                    onTap: () => setState(() => _tool = _AnnotTool.ellipse),
                  ),
                  _ToolBtn(
                    icon: Icons.text_fields_rounded,
                    label: 'Text',
                    active: _tool == _AnnotTool.text,
                    onTap: () => setState(() => _tool = _AnnotTool.text),
                  ),
                  _ToolBtn(
                    icon: Icons.crop_rounded,
                    label: 'Crop',
                    active: _tool == _AnnotTool.crop,
                    onTap: () => setState(() => _tool = _AnnotTool.crop),
                  ),
                  _ToolBtn(
                    icon: Icons.rotate_right_rounded,
                    label: 'Rotate',
                    active: false,
                    onTap: () => setState(() {
                      _quarterTurns = (_quarterTurns + 1) % 4;
                      _cropNorm = const Rect.fromLTWH(0, 0, 1, 1);
                    }),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _paintOp(Canvas canvas, _DrawOp op, Rect rect, double strokeScale) {
  if (op.points.isEmpty) return;
  Offset toPx(Offset n) => Offset(rect.left + n.dx * rect.width, rect.top + n.dy * rect.height);

  if (op.tool == _AnnotTool.text && op.text != null) {
    final pos = toPx(op.points.first);
    final tp = TextPainter(
      text: TextSpan(
        text: op.text,
        style: TextStyle(
          color: op.color,
          fontSize: (14 + op.strokeWidth * 1.1) * strokeScale,
          fontWeight: FontWeight.w700,
          shadows: const [Shadow(color: Colors.black87, blurRadius: 3)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    return;
  }

  final paint = Paint()
    ..color = op.tool == _AnnotTool.highlighter ? op.color.withValues(alpha: 0.36) : op.color
    ..strokeWidth = op.strokeWidth * strokeScale
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;

  switch (op.tool) {
    case _AnnotTool.pen:
    case _AnnotTool.highlighter:
      final path = Path();
      final p0 = toPx(op.points.first);
      path.moveTo(p0.dx, p0.dy);
      for (var i = 1; i < op.points.length; i++) {
        final pi = toPx(op.points[i]);
        path.lineTo(pi.dx, pi.dy);
      }
      if (op.points.length == 1) {
        canvas.drawCircle(p0, paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
      } else {
        canvas.drawPath(path, paint);
      }
    case _AnnotTool.rect:
      if (op.points.length < 2) return;
      canvas.drawRect(Rect.fromPoints(toPx(op.points.first), toPx(op.points.last)), paint);
    case _AnnotTool.ellipse:
      if (op.points.length < 2) return;
      canvas.drawOval(Rect.fromPoints(toPx(op.points.first), toPx(op.points.last)), paint);
    case _AnnotTool.arrow:
      if (op.points.length < 2) return;
      final a = toPx(op.points.first);
      final b = toPx(op.points.last);
      canvas.drawLine(a, b, paint);
      final angle = math.atan2(b.dy - a.dy, b.dx - a.dx);
      final headLen = (12 + op.strokeWidth * 1.4) * strokeScale;
      canvas.drawLine(b, b - Offset(math.cos(angle - 0.45) * headLen, math.sin(angle - 0.45) * headLen), paint);
      canvas.drawLine(b, b - Offset(math.cos(angle + 0.45) * headLen, math.sin(angle + 0.45) * headLen), paint);
    case _AnnotTool.text:
    case _AnnotTool.crop:
      break;
  }
}

class _EditorCanvasPainter extends CustomPainter {
  final ui.Image image;
  final int quarterTurns;
  final Rect drawRect;
  final List<_DrawOp> ops;
  final _DrawOp? activeOp;
  final bool showCropOverlay;
  final Rect cropNorm;

  _EditorCanvasPainter({
    required this.image,
    required this.quarterTurns,
    required this.drawRect,
    required this.ops,
    required this.activeOp,
    required this.showCropOverlay,
    required this.cropNorm,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw rotated image inside drawRect
    canvas.save();
    canvas.translate(drawRect.center.dx, drawRect.center.dy);
    canvas.rotate(quarterTurns * math.pi / 2);
    final dstW = quarterTurns % 2 == 0 ? drawRect.width : drawRect.height;
    final dstH = quarterTurns % 2 == 0 ? drawRect.height : drawRect.width;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(-dstW / 2, -dstH / 2, dstW, dstH),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();

    // Annotations
    for (final op in ops) {
      _paintOp(canvas, op, drawRect, 1.0);
    }
    if (activeOp != null) {
      _paintOp(canvas, activeOp!, drawRect, 1.0);
    }

    // Crop overlay
    if (showCropOverlay || cropNorm != const Rect.fromLTWH(0, 0, 1, 1)) {
      final cropPx = Rect.fromLTWH(
        drawRect.left + cropNorm.left * drawRect.width,
        drawRect.top + cropNorm.top * drawRect.height,
        cropNorm.width * drawRect.width,
        cropNorm.height * drawRect.height,
      );
      final dimPaint = Paint()..color = Colors.black.withValues(alpha: showCropOverlay ? 0.58 : 0.45);
      final outer = Path()
        ..addRect(drawRect)
        ..addRect(cropPx)
        ..fillType = PathFillType.evenOdd;
      canvas.drawPath(outer, dimPaint);
      canvas.drawRect(
        cropPx,
        Paint()
          ..color = Colors.tealAccent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      if (showCropOverlay) {
        final handlePaint = Paint()..color = Colors.tealAccent;
        for (final corner in [cropPx.topLeft, cropPx.topRight, cropPx.bottomLeft, cropPx.bottomRight]) {
          canvas.drawCircle(corner, 7, handlePaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EditorCanvasPainter oldDelegate) => true;
}

class _BarBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;

  const _BarBtn({
    required this.icon,
    required this.label,
    this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? Colors.white;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: c, size: 22),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: c, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _ToolBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ToolBtn({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: active ? Colors.tealAccent.withValues(alpha: 0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: active ? Colors.tealAccent : Colors.white12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: active ? Colors.tealAccent : Colors.white70, size: 19),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(color: active ? Colors.tealAccent : Colors.white70, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
