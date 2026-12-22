import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/priority_badge.dart';
import '../../widgets/progress_bar.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/tag_widgets.dart';
import '../settings/data_manager_screen.dart';
import '../settings/tag_manager_screen.dart';
import 'question_editor_screen.dart';

class PyqScreen extends StatefulWidget {
  const PyqScreen({super.key});

  @override
  State<PyqScreen> createState() => _PyqScreenState();
}

class _PyqScreenState extends State<PyqScreen> {
  final _searchCtrl = TextEditingController();
  final Set<String> _selectedTagIds = {};
  String _collection = 'all';
  String _priority = 'all';
  String _statusFilter = 'all'; // all | unanswered | bookmarked
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pyq = context.watch<PyqController>();
    final syllabus = context.watch<SyllabusController>();
    final brightness = Theme.of(context).brightness;

    final filtered = pyq.questions.where((q) {
      if (_collection != 'all' && q.collectionType != _collection) return false;
      if (_priority != 'all' && q.priority != _priority) return false;
      if (_statusFilter == 'unanswered' && q.status != 'not_attempted') return false;
      if (_statusFilter == 'bookmarked' && !q.isBookmarked) return false;
      if (!syllabus.entityMatchesTagFilter('question', q.id, _selectedTagIds)) return false;
      if (_query.isNotEmpty) {
        final s = _query.toLowerCase();
        final hit = q.questionText.toLowerCase().contains(s) ||
            (q.systemOrUnit ?? '').toLowerCase().contains(s) ||
            q.years.any((y) => y.toLowerCase().contains(s)) ||
            syllabus.entityHasTagNameMatch('question', q.id, _query);
        if (!hit) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('PYQ & Questions'),
        actions: [
          IconButton(
            tooltip: 'Import / Export PYQs',
            icon: const Icon(Icons.import_export_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DataManagerScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Tag Manager',
            icon: const Icon(Icons.label_outline_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TagManagerScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Add question',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const QuestionEditorScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Question Progress', style: Theme.of(context).textTheme.titleSmall),
                        const Spacer(),
                        Text(
                          '${pyq.overallProgress.completed}/${pyq.overallProgress.total}',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FinxProgressBar(stats: pyq.overallProgress, height: 5),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search question, unit, year, or #tag...',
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
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _chip('All', _collection == 'all', () => setState(() => _collection = 'all')),
                const SizedBox(width: 6),
                for (final col in QuestionCollectionType.values) ...[
                  _chip(col.label, _collection == col.key, () => setState(() => _collection = col.key)),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final p in ['all', ...AppConstants.priorities]) ...[
                  _chip(p == 'all' ? 'Any priority' : p, _priority == p, () => setState(() => _priority = p)),
                  const SizedBox(width: 6),
                ],
                _chip('Unanswered', _statusFilter == 'unanswered',
                    () => setState(() => _statusFilter = _statusFilter == 'unanswered' ? 'all' : 'unanswered')),
                const SizedBox(width: 6),
                _chip('Bookmarked', _statusFilter == 'bookmarked',
                    () => setState(() => _statusFilter = _statusFilter == 'bookmarked' ? 'all' : 'bookmarked')),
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
            child: filtered.isEmpty
                ? EmptyState(
                    icon: Icons.quiz_outlined,
                    title: 'No questions found',
                    subtitle: 'Add actual PYQs, custom questions, or import JSON.',
                    action: FilledButton.icon(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add Question'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const QuestionEditorScreen()),
                      ),
                    ),
                  )
                : ListView.separated(
                    key: const PageStorageKey<String>('pyq_list'),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      final q = filtered[i];
                      final st = QuestionStatus.fromKey(q.status);
                      final color = AppColors.questionStatusColor(q.status, brightness);
                      final tags = syllabus.tagsFor('question', q.id);
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => QuestionEditorScreen(existing: q)),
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
                                      child: Text(
                                        q.questionText,
                                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        q.isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () => pyq.toggleBookmark(q.id),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (q.priority != null) PriorityBadge(priority: q.priority, compact: true),
                                    StatusPill(
                                      label: st.label,
                                      color: color,
                                      onTap: () async {
                                        final picked = await showStatusPickerSheet(
                                          context: context,
                                          title: 'Question Status',
                                          currentKey: q.status,
                                          options: QuestionStatus.values
                                              .map((s) => (s.key, s.label, AppColors.questionStatusColor(s.key, brightness)))
                                              .toList(),
                                        );
                                        if (picked != null) await pyq.updateStatus(q.id, picked);
                                      },
                                    ),
                                    Text(
                                      QuestionCollectionType.fromKey(q.collectionType).label,
                                      style: Theme.of(context).textTheme.labelSmall,
                                    ),
                                    if (q.marks != null)
                                      Text('· ${q.marks}m', style: Theme.of(context).textTheme.labelSmall),
                                    if (q.years.isNotEmpty)
                                      Text('· ${q.years.join(", ")}', style: Theme.of(context).textTheme.labelSmall),
                                    if (q.nextRevisionAt != null)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.notifications_active_outlined, size: 12),
                                          const SizedBox(width: 2),
                                          Text(
                                            Formatters.shortDate(q.nextRevisionAt),
                                            style: Theme.of(context).textTheme.labelSmall,
                                          ),
                                        ],
                                      ),
                                    if (q.yearUncertain)
                                      Icon(Icons.help_outline_rounded,
                                          size: 14,
                                          color: brightness == Brightness.dark
                                              ? AppColors.warningDark
                                              : AppColors.warningLight),
                                    for (final t in tags) TagBadge(tag: t, compact: true),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
      );
}
