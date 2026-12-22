import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/question_item.dart';
import '../../../state/pyq_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/priority_badge.dart';
import '../../widgets/progress_bar.dart';
import '../../widgets/status_chip.dart';

class PyqScreen extends StatefulWidget {
  const PyqScreen({super.key});

  @override
  State<PyqScreen> createState() => _PyqScreenState();
}

class _PyqScreenState extends State<PyqScreen> {
  final _searchCtrl = TextEditingController();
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
    final brightness = Theme.of(context).brightness;

    final filtered = pyq.questions.where((q) {
      if (_collection != 'all' && q.collectionType != _collection) return false;
      if (_priority != 'all' && q.priority != _priority) return false;
      if (_statusFilter == 'unanswered' && q.status != 'not_attempted') return false;
      if (_statusFilter == 'bookmarked' && !q.isBookmarked) return false;
      if (_query.isNotEmpty) {
        final s = _query.toLowerCase();
        final hit = q.questionText.toLowerCase().contains(s) ||
            (q.systemOrUnit ?? '').toLowerCase().contains(s) ||
            q.years.any((y) => y.toLowerCase().contains(s));
        if (!hit) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('PYQ & Questions'),
        actions: [
          IconButton(
            tooltip: 'Add question',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showEditor(context),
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
              decoration: const InputDecoration(
                hintText: 'Search question, system, or year (e.g. 2076)...',
                prefixIcon: Icon(Icons.search_rounded, size: 20),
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
          const SizedBox(height: 8),
          Expanded(
            child: filtered.isEmpty
                ? EmptyState(
                    icon: Icons.quiz_outlined,
                    title: 'No questions found',
                    subtitle: 'Add actual PYQs, custom questions, or practice items.',
                    action: FilledButton.icon(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add Question'),
                      onPressed: () => _showEditor(context),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      final q = filtered[i];
                      final st = QuestionStatus.fromKey(q.status);
                      final color = AppColors.questionStatusColor(q.status, brightness);
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _openDetail(context, q),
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
                                    if (q.yearUncertain)
                                      Icon(Icons.help_outline_rounded,
                                          size: 14,
                                          color: brightness == Brightness.dark
                                              ? AppColors.warningDark
                                              : AppColors.warningLight),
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

  Future<void> _openDetail(BuildContext context, QuestionItem q) async {
    final ansCtrl = TextEditingController(text: q.userAnswer ?? '');
    final pyq = context.read<PyqController>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 0, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (q.priority != null) ...[
                      PriorityBadge(priority: q.priority),
                      const SizedBox(width: 8),
                    ],
                    Text(q.systemOrUnit ?? QuestionCollectionType.fromKey(q.collectionType).label,
                        style: Theme.of(ctx).textTheme.labelMedium),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showEditor(context, existing: q);
                      },
                    ),
                    IconButton(
                      icon: Icon(Icons.delete_outline_rounded, size: 18, color: Theme.of(ctx).colorScheme.error),
                      onPressed: () async {
                        await pyq.softDelete(q.id);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(q.questionText, style: Theme.of(ctx).textTheme.titleMedium),
                if (q.evidenceText != null && q.evidenceText!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Source evidence: ${q.evidenceText}', style: Theme.of(ctx).textTheme.bodySmall),
                ],
                if (q.studyDirection != null && q.studyDirection!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('Study direction: ${q.studyDirection}', style: Theme.of(ctx).textTheme.bodySmall),
                ],
                const SizedBox(height: 14),
                TextField(
                  controller: ansCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Your personal answer / outline',
                    hintText: 'FINX never generates answers — write yours here.',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    await pyq.saveUserAnswer(q.id, ansCtrl.text.trim());
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Answer'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showEditor(BuildContext context, {QuestionItem? existing}) async {
    final textCtrl = TextEditingController(text: existing?.questionText ?? '');
    final yearCtrl = TextEditingController(text: existing?.years.join(', ') ?? '');
    final marksCtrl = TextEditingController(text: existing?.marks?.toString() ?? '');
    String collection = existing?.collectionType ?? QuestionCollectionType.actualPyq.key;
    String format = existing?.questionFormat ?? QuestionFormat.shortNote.key;
    String? priority = existing?.priority;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add Question' : 'Edit Question'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: textCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Question / pattern'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: collection,
                  decoration: const InputDecoration(labelText: 'Collection'),
                  items: QuestionCollectionType.values
                      .map((c) => DropdownMenuItem(value: c.key, child: Text(c.label)))
                      .toList(),
                  onChanged: (v) => setState(() => collection = v ?? collection),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: format,
                  decoration: const InputDecoration(labelText: 'Format'),
                  items: QuestionFormat.values
                      .map((f) => DropdownMenuItem(value: f.key, child: Text(f.label)))
                      .toList(),
                  onChanged: (v) => setState(() => format = v ?? format),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('None')),
                    ...AppConstants.priorities.map((p) => DropdownMenuItem<String?>(value: p, child: Text(p))),
                  ],
                  onChanged: (v) => setState(() => priority = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: yearCtrl,
                  decoration: const InputDecoration(labelText: 'Years (e.g. 2076, 2079)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: marksCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Marks (leave blank if unknown)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );

    if (ok == true && textCtrl.text.trim().isNotEmpty && context.mounted) {
      final years = yearCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      final marks = double.tryParse(marksCtrl.text.trim());
      final pyq = context.read<PyqController>();
      if (existing == null) {
        await pyq.createQuestion(
          collectionType: collection,
          questionFormat: format,
          questionText: textCtrl.text.trim(),
          years: years,
          marks: marks,
          priority: priority,
        );
      } else {
        await pyq.updateQuestion(existing.copyWith(
          collectionType: collection,
          questionFormat: format,
          questionText: textCtrl.text.trim(),
          years: years,
          marks: marks,
          clearMarks: marks == null,
          priority: priority,
          clearPriority: priority == null,
        ));
      }
    }
  }
}
