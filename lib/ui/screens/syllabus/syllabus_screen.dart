import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/hierarchy_node.dart';
import '../../../state/app_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/node_editor_sheet.dart';
import '../../widgets/priority_badge.dart';
import '../../widgets/progress_bar.dart';
import '../../widgets/status_chip.dart';
import 'topic_workspace_screen.dart';

class SyllabusScreen extends StatefulWidget {
  const SyllabusScreen({super.key});

  @override
  State<SyllabusScreen> createState() => _SyllabusScreenState();
}

class _SyllabusScreenState extends State<SyllabusScreen> {
  final _searchCtrl = TextEditingController();
  final Set<String> _expanded = {};
  String _query = '';
  String _filter = 'all'; // all | incomplete | bookmarked | high_priority | boundary

  @override
  void initState() {
    super.initState();
    // Auto-expand root course on first view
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

  bool _matchesFilter(HierarchyNode node) {
    if (_query.isNotEmpty && !node.title.toLowerCase().contains(_query.toLowerCase())) {
      return false;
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

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final scheme = Theme.of(context).colorScheme;
    final isFiltering = _query.isNotEmpty || _filter != 'all';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Syllabus'),
        actions: [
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
          IconButton(
            tooltip: 'Add Course',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => showNodeEditorSheet(
              context: context,
              defaultNodeType: 'course',
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search courses, subjects, topics...',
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
            height: 38,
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

  Widget _buildFlatResults(SyllabusController syllabus) {
    final matches = syllabus.nodes.where(_matchesFilter).toList();
    if (matches.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No matching entries',
        subtitle: 'Try another search term or clear active filters.',
      );
    }
    return ListView.separated(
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

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: node.id)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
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
        subtitle: 'Create a course to organize subjects, units, topics, and subtopics.',
        action: FilledButton.icon(
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('New Course'),
          onPressed: () => showNodeEditorSheet(context: context, defaultNodeType: 'course'),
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
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
      itemCount: rows.length,
      itemBuilder: (ctx, i) {
        final row = rows[i];
        return _buildNodeTile(syllabus, row, scheme);
      },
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

    return Padding(
      padding: EdgeInsets.only(left: leftPad, bottom: isMajor ? 8 : 5),
      child: Card(
        color: isMajor ? scheme.surfaceContainer : scheme.surfaceContainerLow,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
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
          onLongPress: () => _showNodeMenu(context, n),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (row.hasChildren)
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
                                      await syllabus.updateStatus(
                                        n.id,
                                        picked,
                                        intervals: intervals,
                                      );
                                    }
                                  },
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Options',
                      icon: const Icon(Icons.more_vert_rounded, size: 18),
                      onPressed: () => _showNodeMenu(context, n),
                    ),
                  ],
                ),
                // Progress bar at EVERY hierarchy level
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
      builder: (ctx) => SafeArea(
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
              leading: const Icon(Icons.edit_outlined, size: 20),
              title: const Text('Rename / Edit / Move'),
              onTap: () => Navigator.pop(ctx, 'edit'),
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
    );

    if (!context.mounted || action == null) return;
    switch (action) {
      case 'open':
        Navigator.push(context, MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: node.id)));
        break;
      case 'add_child':
        final created = await showNodeEditorSheet(
          context: context,
          defaultParentId: node.id,
          defaultNodeType: suggestedChildType,
        );
        if (created != null && mounted) setState(() => _expanded.add(node.id));
        break;
      case 'edit':
        await showNodeEditorSheet(context: context, existing: node);
        break;
      case 'bookmark':
        await syllabus.toggleBookmark(node.id);
        break;
      case 'duplicate':
        await syllabus.duplicateNode(node.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Entry duplicated')));
        }
        break;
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
        break;
      case 'restore_orig':
        await syllabus.restoreOriginalNode(node.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Restored from source archive')));
        }
        break;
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
        break;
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
