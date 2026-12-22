import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/practical_item.dart';
import '../../../state/practical_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/progress_bar.dart';
import '../../widgets/status_chip.dart';

class PracticalsScreen extends StatefulWidget {
  const PracticalsScreen({super.key});

  @override
  State<PracticalsScreen> createState() => _PracticalsScreenState();
}

class _PracticalsScreenState extends State<PracticalsScreen> {
  String _selectedSubject = 'All';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final prac = context.watch<PracticalController>();
    final brightness = Theme.of(context).brightness;
    final subjects = ['All', ...prac.subjects];

    final filtered = prac.items.where((i) {
      if (_selectedSubject != 'All' && i.subject != _selectedSubject) {
        return false;
      }
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        if (!i.title.toLowerCase().contains(q) &&
            !i.category.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Practicals & OSPE'),
        actions: [
          IconButton(
            tooltip: 'Add station',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showAddStationDialog(context),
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
                        Text(
                          _selectedSubject == 'All'
                              ? 'All Practicals'
                              : _selectedSubject,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const Spacer(),
                        Text(
                          '${(_selectedSubject == 'All' ? prac.overallProgress : prac.progressForSubject(_selectedSubject)).completed}/${(_selectedSubject == 'All' ? prac.overallProgress : prac.progressForSubject(_selectedSubject)).total}',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FinxProgressBar(
                      stats: _selectedSubject == 'All'
                          ? prac.overallProgress
                          : prac.progressForSubject(_selectedSubject),
                      height: 5,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search slide, spotter, media, instrument...',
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
              children: subjects
                  .map(
                    (s) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(s),
                        selected: _selectedSubject == s,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _selectedSubject = s),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: filtered.isEmpty
                ? const EmptyState(
                    icon: Icons.biotech_outlined,
                    title: 'No practical stations',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    itemCount:
                        filtered.length +
                        (prac.unverifiedGaps.isNotEmpty ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      if (i == filtered.length) {
                        return Card(
                          color: Theme.of(ctx).colorScheme.surfaceContainerHigh,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Source coverage notes',
                                  style: Theme.of(ctx).textTheme.titleSmall,
                                ),
                                const SizedBox(height: 6),
                                for (final gap in prac.unverifiedGaps)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      '• $gap',
                                      style: Theme.of(ctx).textTheme.bodySmall,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }
                      final item = filtered[i];
                      final st = PracticalStatus.fromKey(item.status);
                      final color = AppColors.practicalStatusColor(
                        item.status,
                        brightness,
                      );
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _openDetail(context, item),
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
                                        item.title,
                                        style: Theme.of(ctx)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w500,
                                            ),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        item.isBookmarked
                                            ? Icons.bookmark_rounded
                                            : Icons.bookmark_outline_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () =>
                                          prac.toggleBookmark(item.id),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${item.subject} · ${item.category}',
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 8),
                                StatusPill(
                                  label: st.label,
                                  color: color,
                                  onTap: () async {
                                    final picked = await showStatusPickerSheet(
                                      context: context,
                                      title: 'Practical Status',
                                      currentKey: item.status,
                                      options: PracticalStatus.values
                                          .map(
                                            (s) => (
                                              s.key,
                                              s.label,
                                              AppColors.practicalStatusColor(
                                                s.key,
                                                brightness,
                                              ),
                                            ),
                                          )
                                          .toList(),
                                    );
                                    if (picked != null) {
                                      await prac.updateStatus(item.id, picked);
                                    }
                                  },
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

  Future<void> _openDetail(BuildContext context, PracticalItem item) async {
    final notesCtrl = TextEditingController(text: item.userNotes ?? '');
    final prac = context.read<PracticalController>();
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              0,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 18,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${item.subject} · ${item.category}',
                    style: Theme.of(ctx).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(item.title, style: Theme.of(ctx).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  if (item.sourceChecklist.isNotEmpty) ...[
                    Text(
                      'Source checklist',
                      style: Theme.of(ctx).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    for (final pt in item.sourceChecklist)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• $pt',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: notesCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Personal viva / spotter notes',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () async {
                          await prac.softDelete(item.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: Text(
                          'Delete',
                          style: TextStyle(
                            color: Theme.of(ctx).colorScheme.error,
                          ),
                        ),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () async {
                          await prac.saveNotes(item.id, notesCtrl.text.trim());
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('Save Notes'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      notesCtrl.dispose();
    }
  }

  Future<void> _showAddStationDialog(BuildContext context) async {
    final subjCtrl = TextEditingController(
      text: _selectedSubject == 'All' ? 'Anatomy' : _selectedSubject,
    );
    final catCtrl = TextEditingController(text: 'Custom Station');
    final titleCtrl = TextEditingController();
    final checklistCtrl = TextEditingController();

    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Add Practical Station'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: subjCtrl,
                  decoration: const InputDecoration(labelText: 'Subject'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: catCtrl,
                  decoration: const InputDecoration(labelText: 'Category'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Station / Slide title',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: checklistCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Checklist points (one per line)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add'),
            ),
          ],
        ),
      );

      if (ok == true && titleCtrl.text.trim().isNotEmpty && context.mounted) {
        await context.read<PracticalController>().createItem(
          subject: subjCtrl.text.trim(),
          category: catCtrl.text.trim(),
          title: titleCtrl.text.trim(),
          checklist: checklistCtrl.text
              .split('\n')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList(),
        );
      }
    } finally {
      subjCtrl.dispose();
      catCtrl.dispose();
      titleCtrl.dispose();
      checklistCtrl.dispose();
    }
  }
}
