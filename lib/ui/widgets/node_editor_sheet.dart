import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/hierarchy_node.dart';
import '../../state/syllabus_controller.dart';

/// Full Add / Edit modal supporting arbitrary hierarchy levels & custom node types.
Future<HierarchyNode?> showNodeEditorSheet({
  required BuildContext context,
  HierarchyNode? existing,
  String? defaultParentId,
  String? defaultNodeType,
}) {
  return showModalBottomSheet<HierarchyNode>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _NodeEditorSheet(
      existing: existing,
      defaultParentId: defaultParentId,
      defaultNodeType: defaultNodeType,
    ),
  );
}

class _NodeEditorSheet extends StatefulWidget {
  final HierarchyNode? existing;
  final String? defaultParentId;
  final String? defaultNodeType;

  const _NodeEditorSheet({
    this.existing,
    this.defaultParentId,
    this.defaultNodeType,
  });

  @override
  State<_NodeEditorSheet> createState() => _NodeEditorSheetState();
}

class _NodeEditorSheetState extends State<_NodeEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _customTypeCtrl;
  late String _nodeType;
  late String? _priority;
  late String? _parentId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _nodeType = e?.nodeType ?? widget.defaultNodeType ?? 'topic';
    _customTypeCtrl = TextEditingController(
      text: AppConstants.defaultNodeTypes.contains(_nodeType) ? '' : _nodeType,
    );
    if (!AppConstants.defaultNodeTypes.contains(_nodeType)) {
      _nodeType = 'custom';
    }
    _priority = e?.priority;
    _parentId = e != null ? e.parentId : widget.defaultParentId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _customTypeCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final syllabus = context.read<SyllabusController>();
    final resolvedType = _nodeType == 'custom'
        ? (_customTypeCtrl.text.trim().isEmpty ? 'custom' : _customTypeCtrl.text.trim().toLowerCase())
        : _nodeType;

    HierarchyNode? result;
    if (widget.existing == null) {
      result = await syllabus.createNode(
        parentId: _parentId,
        nodeType: resolvedType,
        title: _titleCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        priority: _priority,
      );
    } else {
      final updated = widget.existing!.copyWith(
        title: _titleCtrl.text.trim(),
        description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        clearDescription: _descCtrl.text.trim().isEmpty,
        nodeType: resolvedType,
        priority: _priority,
        clearPriority: _priority == null,
      );
      await syllabus.updateNode(updated);
      if (updated.parentId != _parentId) {
        await syllabus.moveNode(updated.id, _parentId);
      }
      result = updated;
    }

    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final parentCandidates = syllabus.nodes
        .where((n) => widget.existing == null || n.id != widget.existing!.id)
        .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.existing == null ? 'Add Entry' : 'Edit Entry',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _titleCtrl,
                  autofocus: widget.existing == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    hintText: 'Course, subject, unit, topic, or subtopic name',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Title is required' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _nodeType,
                  decoration: const InputDecoration(labelText: 'Hierarchy Level'),
                  items: AppConstants.defaultNodeTypes
                      .map((t) => DropdownMenuItem(
                            value: t,
                            child: Text(Formatters.nodeTypeLabel(t)),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _nodeType = v ?? 'topic'),
                ),
                if (_nodeType == 'custom') ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _customTypeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Custom Level Name',
                      hintText: 'e.g. Module, Lecture, Block, Case',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: parentCandidates.any((n) => n.id == _parentId) ? _parentId : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Parent (leave empty for root Course)'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None (Top-level Course)'),
                    ),
                    ...parentCandidates.map((n) => DropdownMenuItem<String?>(
                          value: n.id,
                          child: Text(
                            '${Formatters.nodeTypeLabel(n.nodeType)} · ${n.title}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                  ],
                  onChanged: (v) => setState(() => _parentId = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _priority,
                  decoration: const InputDecoration(labelText: 'Priority (optional)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('None')),
                    ...AppConstants.priorities.map(
                      (p) => DropdownMenuItem<String?>(value: p, child: Text('Priority $p')),
                    ),
                  ],
                  onChanged: (v) => setState(() => _priority = v),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving
                      ? 'Saving...'
                      : widget.existing == null
                          ? 'Create'
                          : 'Save Changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
