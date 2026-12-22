import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/hierarchy_node.dart';
import '../../state/syllabus_controller.dart';
import 'priority_badge.dart';

/// Opens a searchable bottom sheet to select a single syllabus node (or null if cleared).
/// Returns `(picked, nodeId)` where `picked == false` means cancelled.
Future<(bool, String?)> showSearchableNodePicker({
  required BuildContext context,
  String title = 'Link to Topic',
  String? currentNodeId,
  bool allowRootNone = true,
  String noneLabel = 'None (Root / Unlinked)',
  Set<String> excludedIds = const {},
}) async {
  final result = await showModalBottomSheet<_SinglePickResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _SingleNodePickerSheet(
      title: title,
      currentNodeId: currentNodeId,
      allowRootNone: allowRootNone,
      noneLabel: noneLabel,
      excludedIds: excludedIds,
    ),
  );
  if (result == null) return (false, currentNodeId);
  return (true, result.nodeId);
}

/// Opens a searchable bottom sheet to select zero or more syllabus nodes.
Future<List<String>?> showMultiNodePicker({
  required BuildContext context,
  String title = 'Link Topics',
  List<String> initialNodeIds = const [],
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _MultiNodePickerSheet(
      title: title,
      initialNodeIds: initialNodeIds,
    ),
  );
}

class _SinglePickResult {
  final String? nodeId;
  const _SinglePickResult(this.nodeId);
}

class _SingleNodePickerSheet extends StatefulWidget {
  final String title;
  final String? currentNodeId;
  final bool allowRootNone;
  final String noneLabel;
  final Set<String> excludedIds;

  const _SingleNodePickerSheet({
    required this.title,
    this.currentNodeId,
    required this.allowRootNone,
    required this.noneLabel,
    required this.excludedIds,
  });

  @override
  State<_SingleNodePickerSheet> createState() => _SingleNodePickerSheetState();
}

class _SingleNodePickerSheetState extends State<_SingleNodePickerSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final q = _query.trim().toLowerCase();
    final candidates = syllabus.nodes.where((n) {
      if (widget.excludedIds.contains(n.id)) return false;
      if (q.isEmpty) return true;
      if (n.title.toLowerCase().contains(q)) return true;
      if (n.nodeType.toLowerCase().contains(q)) return true;
      final path = syllabus.breadcrumbFor(n.id).map((c) => c.title.toLowerCase()).join(' ');
      return path.contains(q);
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (ctx, scrollCtrl) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Row(
                children: [
                  Expanded(child: Text(widget.title, style: Theme.of(ctx).textTheme.titleLarge)),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search course, subject, topic, or type...',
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
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                itemCount: candidates.length + (widget.allowRootNone ? 1 : 0),
                itemBuilder: (ctx, index) {
                  if (widget.allowRootNone && index == 0) {
                    final selected = widget.currentNodeId == null;
                    return ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      leading: Icon(
                        selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                        size: 20,
                      ),
                      title: Text(widget.noneLabel),
                      onTap: () => Navigator.pop(ctx, const _SinglePickResult(null)),
                    );
                  }
                  final node = candidates[widget.allowRootNone ? index - 1 : index];
                  final selected = widget.currentNodeId == node.id;
                  return _NodePickerTile(
                    node: node,
                    syllabus: syllabus,
                    selected: selected,
                    onTap: () => Navigator.pop(ctx, _SinglePickResult(node.id)),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MultiNodePickerSheet extends StatefulWidget {
  final String title;
  final List<String> initialNodeIds;
  const _MultiNodePickerSheet({required this.title, required this.initialNodeIds});

  @override
  State<_MultiNodePickerSheet> createState() => _MultiNodePickerSheetState();
}

class _MultiNodePickerSheetState extends State<_MultiNodePickerSheet> {
  final _searchCtrl = TextEditingController();
  late final Set<String> _selected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initialNodeIds};
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final q = _query.trim().toLowerCase();
    final candidates = syllabus.nodes.where((n) {
      if (q.isEmpty) return true;
      if (n.title.toLowerCase().contains(q)) return true;
      if (n.nodeType.toLowerCase().contains(q)) return true;
      final path = syllabus.breadcrumbFor(n.id).map((c) => c.title.toLowerCase()).join(' ');
      return path.contains(q);
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (ctx, scrollCtrl) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.title} (${_selected.length})',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, _selected.toList()),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Search syllabus topics...',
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
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                itemCount: candidates.length,
                itemBuilder: (ctx, i) {
                  final node = candidates[i];
                  final isSelected = _selected.contains(node.id);
                  final crumbs = syllabus.breadcrumbFor(node.id);
                  final sub = crumbs.length > 1
                      ? crumbs.sublist(0, crumbs.length - 1).map((c) => c.title).join(' › ')
                      : Formatters.nodeTypeLabel(node.nodeType);
                  return CheckboxListTile(
                    value: isSelected,
                    controlAffinity: ListTileControlAffinity.leading,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    title: Text(node.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
                    secondary: node.priority != null ? PriorityBadge(priority: node.priority, compact: true) : null,
                    onChanged: (_) {
                      setState(() {
                        if (isSelected) {
                          _selected.remove(node.id);
                        } else {
                          _selected.add(node.id);
                        }
                      });
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NodePickerTile extends StatelessWidget {
  final HierarchyNode node;
  final SyllabusController syllabus;
  final bool selected;
  final VoidCallback onTap;

  const _NodePickerTile({
    required this.node,
    required this.syllabus,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final crumbs = syllabus.breadcrumbFor(node.id);
    final path = crumbs.length > 1
        ? crumbs.sublist(0, crumbs.length - 1).map((c) => c.title).join(' › ')
        : Formatters.nodeTypeLabel(node.nodeType);

    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Icon(
        selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
        size: 20,
      ),
      title: Text(node.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${Formatters.nodeTypeLabel(node.nodeType)} · $path',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: node.priority != null ? PriorityBadge(priority: node.priority, compact: true) : null,
      onTap: onTap,
    );
  }
}
