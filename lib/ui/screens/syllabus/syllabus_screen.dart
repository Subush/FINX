import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/hierarchy_node.dart';
import '../../../data/services/json_schema_service.dart';
import '../../../state/app_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/node_editor_sheet.dart';
import '../../widgets/priority_badge.dart';
import '../../widgets/progress_bar.dart';
import '../../widgets/searchable_node_picker.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/tag_widgets.dart';
import '../settings/data_manager_screen.dart';
import '../settings/tag_manager_screen.dart';
import 'topic_workspace_screen.dart';

class SyllabusScreen extends StatefulWidget {
  const SyllabusScreen({super.key});

  @override
  State<SyllabusScreen> createState() => _SyllabusScreenState();
}

class _SyllabusScreenState extends State<SyllabusScreen> {
  final _searchCtrl = TextEditingController();
  final Set<String> _expanded = {};
  final Set<String> _selectedTagIds = {};
  final Set<String> _selectedNodeIds = {};
  bool _selectMode = false;
  String _query = '';
  String _filter = 'all'; // all | incomplete | bookmarked | high_priority | boundary

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final syllabus = context.read<SyllabusController>();
      setState(() {
        for (final c in syllabus.rootCourses) {
          _expanded.add(c.id);
        }
      });
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedNodeIds.contains(id)) {
        _selectedNodeIds.remove(id);
      } else {
        _selectedNodeIds.add(id);
      }
    });
  }

  bool _matchesFilter(HierarchyNode node, SyllabusController syllabus) {
    if (!syllabus.entityMatchesTagFilter('node', node.id, _selectedTagIds)) {
      return false;
    }
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      final hit = node.title.toLowerCase().contains(q) ||
          (node.description ?? '').toLowerCase().contains(q) ||
          syllabus.entityHasTagNameMatch('node', node.id, _query);
      if (!hit) return false;
    }
    switch (_filter) {
      case 'incomplete':
        return node.status != 'completed';
      case 'bookmarked':
        return node.isBookmarked;
      case 'high_priority':
        return node.priority == 'A+' || node.priority == 'A';
      case 'boundary':
        return node.hasBoundaryFlag || node.flags.contains('source_page_6_poorly_captured');
      default:
        return true;
    }
  }

  Future<void> _exportSelection(SyllabusController syllabus) async {
    final ids = Set<String>.from(_selectedNodeIds);
    // Include descendants of any selected node for complete export
    final expandedIds = <String>{};
    void collect(String id) {
      if (!expandedIds.add(id)) return;
      for (final c in syllabus.childrenOf(id)) {
        collect(c.id);
      }
    }
    for (final id in ids) {
      collect(id);
    }
    final nodeTags = {
      for (final n in syllabus.nodes)
        if (expandedIds.contains(n.id))
          n.id: syllabus.tagsFor('node', n.id).map((t) => t.name).toList(),
    };
    final jsonStr = JsonSchemaService.exportSyllabusToJson(
      allNodes: syllabus.nodes,
      selectedNodeIds: expandedIds,
      nodeTagNamesById: nodeTags,
      tags: syllabus.tags,
    );
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, 'finx_selection_export.json'));
    await file.writeAsString(jsonStr, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: 'FINX Syllabus Selection'));
  }

  Future<void> _showBulkAddDialog(BuildContext context, HierarchyNode parent, String childType) async {
    final textCtrl = TextEditingController();
    String? priority;
    Set<String> tagIds = {};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: Text('Bulk Add ${Formatters.nodeTypeLabel(childType)}s'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Under: ${parent.title}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: textCtrl,
                  maxLines: 6,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'One item per line',
                    hintText: 'Define inflammation\nDescribe vascular events\nExplain phagocytosis',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: priority,
                  decoration: const InputDecoration(labelText: 'Shared Priority (optional)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('None')),
                    ...AppConstants.priorities.map((p) => DropdownMenuItem<String?>(value: p, child: Text(p))),
                  ],
                  onChanged: (v) => setDState(() => priority = v),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.label_outline_rounded, size: 16),
                  label: Text(tagIds.isEmpty ? 'Assign Shared Tags' : '${tagIds.length} tag(s) selected'),
                  onPressed: () async {
                    final picked = await showMultiTagSelectSheet(
                      context: ctx,
                      initialSelectedIds: tagIds,
                      title: 'Shared Tags for Batch',
                    );
                    if (picked != null) setDState(() => tagIds = picked);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add All')),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      final titles = textCtrl.text
          .split('\n')
          .map((l) => l.trim().replaceFirst(RegExp(r'^[-*]\s+'), ''))
          .where((l) => l.isNotEmpty)
          .toList();
      if (titles.isEmpty) return;
      final created = await context.read<SyllabusController>().createNodesBulk(
            parentId: parent.id,
            nodeType: childType,
            titles: titles,
            priority: priority,
            tagIds: tagIds.toList(),
          );
      if (mounted) {
        setState(() => _expanded.add(parent.id));
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added ${created.length} item(s)')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final scheme = Theme.of(context).colorScheme;
    final isFiltering = _query.isNotEmpty || _filter != 'all' || _selectedTagIds.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        leading: _selectMode
            ? IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() {
                  _selectMode = false;
                  _selectedNodeIds.clear();
                }),
              )
            : null,
        title: Text(_selectMode ? '${_selectedNodeIds.length} selected' : 'Syllabus'),
        actions: _selectMode
            ? [
                IconButton(
                  tooltip: 'Clear selection',
                  icon: const Icon(Icons.deselect_outlined),
                  onPressed: () => setState(() => _selectedNodeIds.clear()),
                ),
              ]
            : [
                IconButton(
                  tooltip: 'Multi-select',
                  icon: const Icon(Icons.checklist_rounded),
                  onPressed: () => setState(() => _selectMode = true),
                ),
                IconButton(
                  tooltip: 'Expand all',
                  icon: const Icon(Icons.unfold_more_rounded),
                  onPressed: () {
                    setState(() {
                      for (final n in syllabus.nodes) {
                        if (syllabus.childrenOf(n.id).isNotEmpty) _expanded.add(n.id);
                      }
                    });
                  },
                ),
                IconButton(
                  tooltip: 'Collapse all',
                  icon: const Icon(Icons.unfold_less_rounded),
                  onPressed: () {
                    setState(() {
                      _expanded.clear();
                      for (final c in syllabus.rootCourses) {
                        _expanded.add(c.id);
                      }
                    });
                  },
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'add_course') {
                      showNodeEditorSheet(context: context, defaultNodeType: 'course');
                    } else if (v == 'data_manager') {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const DataManagerScreen()));
                    } else if (v == 'tags') {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const TagManagerScreen()));
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'add_course', child: Text('Add Course')),
                    PopupMenuItem(value: 'data_manager', child: Text('Import / Export / Converter')),
                    PopupMenuItem(value: 'tags', child: Text('Tag Manager')),
                  ],
                ),
              ],
      ),
      bottomNavigationBar: _selectMode && _selectedNodeIds.isNotEmpty
          ? _buildBulkActionBar(context, syllabus)
          : null,
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search courses, topics, or #tag...',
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

          // Filter chips
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _FilterChip(label: 'All', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                const SizedBox(width: 6),
                _FilterChip(
                    label: 'Incomplete',
                    selected: _filter == 'incomplete',
                    onTap: () => setState(() => _filter = 'incomplete')),
                const SizedBox(width: 6),
                _FilterChip(
                    label: 'A+ / A',
                    selected: _filter == 'high_priority',
                    onTap: () => setState(() => _filter = 'high_priority')),
                const SizedBox(width: 6),
                _FilterChip(
                    label: 'Bookmarked',
                    selected: _filter == 'bookmarked',
                    onTap: () => setState(() => _filter = 'bookmarked')),
                const SizedBox(width: 6),
                _FilterChip(
                    label: 'Source notes',
                    selected: _filter == 'boundary',
                    onTap: () => setState(() => _filter = 'boundary')),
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
          const SizedBox(height: 8),

          Expanded(
            child: syllabus.loading
                ? const Center(child: CircularProgressIndicator())
                : isFiltering
                    ? _buildFlatResults(syllabus)
                    : _buildTreeView(syllabus, scheme),
          ),
        ],
      ),
    );
  }

  Widget _buildBulkActionBar(BuildContext context, SyllabusController syllabus) {
    final ids = _selectedNodeIds.toList();
    return SafeArea(
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              TextButton.icon(
                icon: const Icon(Icons.label_outline_rounded, size: 18),
                label: const Text('Tag'),
                onPressed: () async {
                  final picked = await showMultiTagSelectSheet(context: context, title: 'Add Tags to ${ids.length} item(s)');
                  if (picked != null && picked.isNotEmpty) {
                    for (final tid in picked) {
                      await syllabus.bulkSetTag(ids, tid, true);
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tags applied')));
                    }
                  }
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: const Text('Priority'),
                onPressed: () async {
                  final picked = await showModalBottomSheet<String?>(
                    context: context,
                    showDragHandle: true,
                    builder: (ctx) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final p in AppConstants.priorities)
                            ListTile(title: Text('Priority $p'), onTap: () => Navigator.pop(ctx, p)),
                          ListTile(title: const Text('Clear priority'), onTap: () => Navigator.pop(ctx, '')),
                        ],
                      ),
                    ),
                  );
                  if (picked != null) {
                    await syllabus.bulkSetPriority(ids, picked.isEmpty ? null : picked);
                  }
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.drive_file_move_outlined, size: 18),
                label: const Text('Move'),
                onPressed: () async {
                  final (picked, targetId) = await showSearchableNodePicker(
                    context: context,
                    title: 'Move ${ids.length} item(s) under...',
                    excludedIds: _selectedNodeIds,
                  );
                  if (picked) {
                    final moved = await syllabus.bulkMoveNodes(ids, targetId);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Moved $moved item(s)')));
                    }
                  }
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: const Text('Export'),
                onPressed: () => _exportSelection(syllabus),
              ),
              TextButton.icon(
                icon: const Icon(Icons.archive_outlined, size: 18),
                label: const Text('Archive'),
                onPressed: () async {
                  await syllabus.bulkArchiveNodes(ids, true);
                  setState(() {
                    _selectedNodeIds.clear();
                    _selectMode = false;
                  });
                },
              ),
              TextButton.icon(
                icon: Icon(Icons.delete_outline_rounded, size: 18, color: Theme.of(context).colorScheme.error),
                label: Text('Delete', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                onPressed: () async {
                  await syllabus.bulkSoftDeleteNodes(ids);
                  setState(() {
                    _selectedNodeIds.clear();
                    _selectMode = false;
                  });
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Moved ${ids.length} branch(es) to Recycle Bin')),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFlatResults(SyllabusController syllabus) {
    final matches = syllabus.nodes.where((n) => _matchesFilter(n, syllabus)).toList();
    if (matches.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No matching entries',
        subtitle: 'Try another search term or clear active filters.',
      );
    }
    return ListView.separated(
      key: const PageStorageKey<String>('syllabus_flat_list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: matches.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final node = matches[i];
        final stats = syllabus.progressOf(node.id);
        final crumbs = syllabus.breadcrumbFor(node.id);
        final pathText = crumbs.length > 1
            ? crumbs.sublist(0, crumbs.length - 1).map((c) => c.title).join(' › ')
            : Formatters.nodeTypeLabel(node.nodeType);
        final tags = syllabus.tagsFor('node', node.id);

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              if (_selectMode) {
                _toggleSelect(node.id);
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: node.id)),
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_selectMode) ...[
                        Checkbox(
                          value: _selectedNodeIds.contains(node.id),
                          onChanged: (_) => _toggleSelect(node.id),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                      Expanded(
                        child: Text(node.title, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
                      ),
                      if (node.priority != null) ...[
                        const SizedBox(width: 8),
                        PriorityBadge(priority: node.priority, compact: true),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(pathText, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(spacing: 4, runSpacing: 4, children: [for (final t in tags) TagBadge(tag: t, compact: true)]),
                  ],
                  const SizedBox(height: 8),
                  FinxProgressBar(stats: stats, height: 4),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTreeView(SyllabusController syllabus, ColorScheme scheme) {
    final roots = syllabus.rootCourses;
    if (roots.isEmpty) {
      return EmptyState(
        icon: Icons.account_tree_outlined,
        title: 'No courses yet',
        subtitle: 'Create a course or import a strict JSON / Markdown syllabus.',
        action: Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New Course'),
              onPressed: () => showNodeEditorSheet(context: context, defaultNodeType: 'course'),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: const Text('Import'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DataManagerScreen())),
            ),
          ],
        ),
      );
    }

    final rows = <_TreeRow>[];
    void walk(List<HierarchyNode> list, int depth) {
      for (final n in list) {
        final children = syllabus.childrenOf(n.id);
        rows.add(_TreeRow(node: n, depth: depth, hasChildren: children.isNotEmpty));
        if (_expanded.contains(n.id) && children.isNotEmpty) {
          walk(children, depth + 1);
        }
      }
    }

    walk(roots, 0);

    return ListView.builder(
      key: const PageStorageKey<String>('syllabus_tree_list'),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
      itemCount: rows.length,
      itemBuilder: (ctx, i) => _buildNodeTile(syllabus, rows[i], scheme),
    );
  }

  Widget _buildNodeTile(SyllabusController syllabus, _TreeRow row, ColorScheme scheme) {
    final n = row.node;
    final stats = syllabus.progressOf(n.id);
    final isExpanded = _expanded.contains(n.id);
    final brightness = Theme.of(context).brightness;
    final leftPad = (row.depth * 14.0).clamp(0.0, 56.0);
    final isMajor = row.depth <= 2;
    final statusObj = TopicStatus.fromKey(n.status);
    final statusColor = AppColors.topicStatusColor(n.status, brightness);
    final nodeTags = syllabus.tagsFor('node', n.id);
    final isSelected = _selectedNodeIds.contains(n.id);

    final suggestedChildType = switch (n.nodeType) {
      'course' => 'programme',
      'programme' => 'system',
      'system' || 'unit' => 'subject',
      'subject' || 'chapter' => 'topic',
      _ => 'subtopic',
    };

    return Padding(
      padding: EdgeInsets.only(left: leftPad, bottom: isMajor ? 8 : 5),
      child: Card(
        color: isSelected
            ? scheme.primaryContainer.withValues(alpha: 0.45)
            : (isMajor ? scheme.surfaceContainer : scheme.surfaceContainerLow),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            if (_selectMode) {
              _toggleSelect(n.id);
              return;
            }
            if (row.hasChildren) {
              setState(() {
                if (isExpanded) {
                  _expanded.remove(n.id);
                } else {
                  _expanded.add(n.id);
                }
              });
            } else {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: n.id)),
              );
            }
          },
          onLongPress: () {
            if (!_selectMode) {
              setState(() {
                _selectMode = true;
                _selectedNodeIds.add(n.id);
              });
            } else {
              _showNodeMenu(context, n);
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_selectMode)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          isSelected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                          size: 20,
                          color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
                        ),
                      )
                    else if (row.hasChildren)
                      Padding(
                        padding: const EdgeInsets.only(top: 1, right: 6),
                        child: Icon(
                          isExpanded ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_right_rounded,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    else
                      GestureDetector(
                        onTap: () async {
                          final next = n.status == 'completed' ? 'not_started' : 'completed';
                          await syllabus.updateStatus(
                            n.id,
                            next,
                            intervals: context.read<AppController>().revisionIntervals,
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2, right: 8),
                          child: Icon(
                            n.isCompleted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                            size: 18,
                            color: n.isCompleted ? statusColor : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            n.title,
                            style: (isMajor
                                    ? Theme.of(context).textTheme.titleSmall
                                    : Theme.of(context).textTheme.bodyMedium)
                                ?.copyWith(
                              decoration: (!row.hasChildren && n.isCompleted) ? TextDecoration.lineThrough : null,
                              color: (!row.hasChildren && n.isCompleted) ? scheme.onSurfaceVariant : null,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                Formatters.nodeTypeLabel(n.nodeType),
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w500),
                              ),
                              if (n.priority != null) PriorityBadge(priority: n.priority, compact: true),
                              if (n.hasBoundaryFlag)
                                Text(
                                  'Boundary note',
                                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                        color: brightness == Brightness.dark
                                            ? AppColors.warningDark
                                            : AppColors.warningLight,
                                      ),
                                ),
                              if (!row.hasChildren)
                                StatusPill(
                                  label: statusObj.label,
                                  color: statusColor,
                                  onTap: () async {
                                    final intervals = context.read<AppController>().revisionIntervals;
                                    final picked = await showStatusPickerSheet(
                                      context: context,
                                      title: 'Topic Status',
                                      currentKey: n.status,
                                      options: TopicStatus.values
                                          .map((s) => (s.key, s.label, AppColors.topicStatusColor(s.key, brightness)))
                                          .toList(),
                                    );
                                    if (picked != null) {
                                      await syllabus.updateStatus(n.id, picked, intervals: intervals);
                                    }
                                  },
                                ),
                              for (final t in nodeTags) TagBadge(tag: t, compact: true),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (!_selectMode && row.hasChildren && isExpanded)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Quick add child',
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                        onPressed: () async {
                          final created = await showNodeEditorSheet(
                            context: context,
                            defaultParentId: n.id,
                            defaultNodeType: suggestedChildType,
                          );
                          if (created != null && mounted) setState(() => _expanded.add(n.id));
                        },
                      ),
                    if (!_selectMode)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Options',
                        icon: const Icon(Icons.more_vert_rounded, size: 18),
                        onPressed: () => _showNodeMenu(context, n),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 26, right: 8),
                  child: FinxProgressBar(stats: stats, height: isMajor ? 5 : 3.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showNodeMenu(BuildContext context, HierarchyNode node) async {
    final syllabus = context.read<SyllabusController>();
    final suggestedChildType = switch (node.nodeType) {
      'course' => 'programme',
      'programme' => 'system',
      'system' || 'unit' => 'subject',
      'subject' || 'chapter' => 'topic',
      _ => 'subtopic',
    };

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(node.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(ctx).textTheme.titleSmall),
                subtitle: Text(Formatters.nodeTypeLabel(node.nodeType)),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.open_in_new_rounded, size: 20),
                title: const Text('Open workspace'),
                onTap: () => Navigator.pop(ctx, 'open'),
              ),
              ListTile(
                leading: const Icon(Icons.add_circle_outline_rounded, size: 20),
                title: Text('Add child (${Formatters.nodeTypeLabel(suggestedChildType)})'),
                onTap: () => Navigator.pop(ctx, 'add_child'),
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add_rounded, size: 20),
                title: Text('Bulk add ${Formatters.nodeTypeLabel(suggestedChildType)}s'),
                onTap: () => Navigator.pop(ctx, 'bulk_add'),
              ),
              ListTile(
                leading: const Icon(Icons.label_outline_rounded, size: 20),
                title: const Text('Manage tags'),
                onTap: () => Navigator.pop(ctx, 'tags'),
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined, size: 20),
                title: const Text('Rename / Edit / Move'),
                onTap: () => Navigator.pop(ctx, 'edit'),
              ),
              ListTile(
                leading: const Icon(Icons.arrow_upward_rounded, size: 20),
                title: const Text('Move up'),
                onTap: () => Navigator.pop(ctx, 'up'),
              ),
              ListTile(
                leading: const Icon(Icons.arrow_downward_rounded, size: 20),
                title: const Text('Move down'),
                onTap: () => Navigator.pop(ctx, 'down'),
              ),
              ListTile(
                leading: Icon(node.isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded, size: 20),
                title: Text(node.isBookmarked ? 'Remove bookmark' : 'Bookmark'),
                onTap: () => Navigator.pop(ctx, 'bookmark'),
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded, size: 20),
                title: const Text('Duplicate'),
                onTap: () => Navigator.pop(ctx, 'duplicate'),
              ),
              ListTile(
                leading: const Icon(Icons.archive_outlined, size: 20),
                title: const Text('Archive'),
                onTap: () => Navigator.pop(ctx, 'archive'),
              ),
              if (node.isOriginalSource)
                ListTile(
                  leading: const Icon(Icons.history_rounded, size: 20),
                  title: const Text('Restore original source wording'),
                  onTap: () => Navigator.pop(ctx, 'restore_orig'),
                ),
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, size: 20, color: Theme.of(ctx).colorScheme.error),
                title: Text('Move to Recycle Bin', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!context.mounted || action == null) return;
    switch (action) {
      case 'open':
        Navigator.push(context, MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: node.id)));
      case 'add_child':
        final created = await showNodeEditorSheet(
          context: context,
          defaultParentId: node.id,
          defaultNodeType: suggestedChildType,
        );
        if (created != null && mounted) setState(() => _expanded.add(node.id));
      case 'bulk_add':
        await _showBulkAddDialog(context, node, suggestedChildType);
      case 'tags':
        await showTagPickerSheet(context: context, entityType: 'node', entityId: node.id);
      case 'edit':
        await showNodeEditorSheet(context: context, existing: node);
      case 'up':
        await syllabus.moveSibling(node.id, -1);
      case 'down':
        await syllabus.moveSibling(node.id, 1);
      case 'bookmark':
        await syllabus.toggleBookmark(node.id);
      case 'duplicate':
        await syllabus.duplicateNode(node.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Entry duplicated')));
        }
      case 'archive':
        await syllabus.archiveNode(node.id, true);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Archived'),
              action: SnackBarAction(label: 'Undo', onPressed: () => syllabus.archiveNode(node.id, false)),
            ),
          );
        }
      case 'restore_orig':
        await syllabus.restoreOriginalNode(node.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Restored from source archive')));
        }
      case 'delete':
        await syllabus.softDeleteNode(node.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Moved to Recycle Bin'),
              action: SnackBarAction(label: 'Undo', onPressed: () => syllabus.restoreFromTrash(node.id)),
            ),
          );
        }
    }
  }
}

class _TreeRow {
  final HierarchyNode node;
  final int depth;
  final bool hasChildren;
  _TreeRow({required this.node, required this.depth, required this.hasChildren});
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );
  }
}
