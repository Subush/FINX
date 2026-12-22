import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models/tag_item.dart';
import '../../state/syllabus_controller.dart';

/// Calm medical-study palette for user tags.
const List<String> kTagColorSwatches = [
  '#64A6AB', // Teal
  '#6FA784', // Sage green
  '#D47676', // Muted coral/red
  '#D6A756', // Warm amber
  '#7D8EC7', // Soft indigo
  '#A580B5', // Muted plum
  '#8C99A6', // Slate gray
  '#C98A6B', // Terracotta
];

Color parseTagColor(String? hex, {Color fallback = const Color(0xFF64A6AB)}) {
  if (hex == null || hex.isEmpty) return fallback;
  final clean = hex.trim().replaceFirst('#', '');
  if (clean.length == 6) {
    final val = int.tryParse('FF$clean', radix: 16);
    if (val != null) return Color(val);
  } else if (clean.length == 8) {
    final val = int.tryParse(clean, radix: 16);
    if (val != null) return Color(val);
  }
  return fallback;
}

class TagBadge extends StatelessWidget {
  final TagItem tag;
  final bool compact;
  final VoidCallback? onDeleted;
  final VoidCallback? onTap;

  const TagBadge({
    super.key,
    required this.tag,
    this.compact = false,
    this.onDeleted,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = parseTagColor(tag.colorHex);
    if (onDeleted != null) {
      return InputChip(
        avatar: CircleAvatar(radius: 4.5, backgroundColor: color),
        label: Text('#${tag.name}'),
        visualDensity: VisualDensity.compact,
        onDeleted: onDeleted,
        onPressed: onTap,
      );
    }
    final chip = Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 1.5 : 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 5 : 6,
            height: compact ? 5 : 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            '#${tag.name}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontSize: compact ? 10.5 : 11.5,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ],
      ),
    );
    if (onTap == null) return chip;
    return InkWell(borderRadius: BorderRadius.circular(999), onTap: onTap, child: chip);
  }
}

/// Horizontal scrollable multi-select tag filter strip.
class TagFilterBar extends StatelessWidget {
  final Set<String> selectedTagIds;
  final void Function(String tagId) onToggle;
  final VoidCallback? onClearAll;

  const TagFilterBar({
    super.key,
    required this.selectedTagIds,
    required this.onToggle,
    this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final tags = context.watch<SyllabusController>().tags;
    if (tags.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          if (selectedTagIds.isNotEmpty && onClearAll != null) ...[
            ActionChip(
              avatar: const Icon(Icons.close_rounded, size: 14),
              label: Text('Tags (${selectedTagIds.length})'),
              onPressed: onClearAll,
            ),
            const SizedBox(width: 6),
          ],
          for (final t in tags) ...[
            FilterChip(
              avatar: CircleAvatar(radius: 4.5, backgroundColor: parseTagColor(t.colorHex)),
              label: Text('#${t.name}'),
              selected: selectedTagIds.contains(t.id),
              showCheckmark: false,
              onSelected: (_) => onToggle(t.id),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

/// Opens a sheet to attach/detach/create tags on any entity (`node`, `note`, `attachment`, `question`).
Future<void> showTagPickerSheet({
  required BuildContext context,
  required String entityType,
  required String entityId,
  String title = 'Manage Tags',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _TagPickerSheet(
      entityType: entityType,
      entityId: entityId,
      title: title,
    ),
  );
}

class _TagPickerSheet extends StatefulWidget {
  final String entityType;
  final String entityId;
  final String title;

  const _TagPickerSheet({
    required this.entityType,
    required this.entityId,
    required this.title,
  });

  @override
  State<_TagPickerSheet> createState() => _TagPickerSheetState();
}

class _TagPickerSheetState extends State<_TagPickerSheet> {
  final _newCtrl = TextEditingController();
  String _colorHex = kTagColorSwatches.first;

  @override
  void dispose() {
    _newCtrl.dispose();
    super.dispose();
  }

  Future<void> _createAndAttach() async {
    final name = _newCtrl.text.trim();
    if (name.isEmpty) return;
    final syllabus = context.read<SyllabusController>();
    final tag = await syllabus.createTag(name, colorHex: _colorHex);
    await syllabus.toggleEntityTag(tag.id, widget.entityType, widget.entityId, attach: true);
    _newCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final attachedIds = syllabus.tagIdsFor(widget.entityType, widget.entityId);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, MediaQuery.of(context).viewInsets.bottom + 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Create tag (e.g. High-yield, Diagram)...',
                      prefixIcon: Icon(Icons.tag_rounded, size: 18),
                    ),
                    onSubmitted: (_) => _createAndAttach(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  icon: const Icon(Icons.add_rounded),
                  onPressed: _createAndAttach,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final hex in kTagColorSwatches)
                  GestureDetector(
                    onTap: () => setState(() => _colorHex = hex),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: parseTagColor(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _colorHex == hex
                              ? Theme.of(context).colorScheme.onSurface
                              : Colors.transparent,
                          width: 2.2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (syllabus.tags.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No tags yet. Type a name above to create your first tag.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in syllabus.tags)
                        FilterChip(
                          avatar: CircleAvatar(radius: 4.5, backgroundColor: parseTagColor(t.colorHex)),
                          label: Text('#${t.name}'),
                          selected: attachedIds.contains(t.id),
                          onSelected: (sel) => syllabus.toggleEntityTag(
                            t.id,
                            widget.entityType,
                            widget.entityId,
                            attach: sel,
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

/// Inline picker for selecting tag IDs before an entity is created (e.g., Quick Capture or Bulk Add).
Future<Set<String>?> showMultiTagSelectSheet({
  required BuildContext context,
  Set<String> initialSelectedIds = const {},
  String title = 'Select Tags',
}) {
  return showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _MultiTagSelectSheet(
      initialSelectedIds: initialSelectedIds,
      title: title,
    ),
  );
}

class _MultiTagSelectSheet extends StatefulWidget {
  final Set<String> initialSelectedIds;
  final String title;

  const _MultiTagSelectSheet({
    required this.initialSelectedIds,
    required this.title,
  });

  @override
  State<_MultiTagSelectSheet> createState() => _MultiTagSelectSheetState();
}

class _MultiTagSelectSheetState extends State<_MultiTagSelectSheet> {
  final _newCtrl = TextEditingController();
  late final Set<String> _selected;
  String _colorHex = kTagColorSwatches.first;

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initialSelectedIds};
  }

  @override
  void dispose() {
    _newCtrl.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _newCtrl.text.trim();
    if (name.isEmpty) return;
    final tag = await context.read<SyllabusController>().createTag(name, colorHex: _colorHex);
    setState(() {
      _selected.add(tag.id);
      _newCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, MediaQuery.of(context).viewInsets.bottom + 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(widget.title, style: Theme.of(context).textTheme.titleLarge)),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _selected),
                  child: const Text('Apply'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newCtrl,
                    decoration: const InputDecoration(
                      hintText: 'New tag...',
                      prefixIcon: Icon(Icons.tag_rounded, size: 18),
                    ),
                    onSubmitted: (_) => _create(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(icon: const Icon(Icons.add_rounded), onPressed: _create),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final hex in kTagColorSwatches)
                  GestureDetector(
                    onTap: () => setState(() => _colorHex = hex),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: parseTagColor(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _colorHex == hex
                              ? Theme.of(context).colorScheme.onSurface
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in syllabus.tags)
                  FilterChip(
                    avatar: CircleAvatar(radius: 4.5, backgroundColor: parseTagColor(t.colorHex)),
                    label: Text('#${t.name}'),
                    selected: _selected.contains(t.id),
                    onSelected: (sel) => setState(() {
                      if (sel) {
                        _selected.add(t.id);
                      } else {
                        _selected.remove(t.id);
                      }
                    }),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
