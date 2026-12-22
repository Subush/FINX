import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../state/pomodoro_controller.dart';
import '../../../state/practical_controller.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/study_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/progress_bar.dart';
import '../planner/planner_screen.dart';
import '../practicals/practicals_screen.dart';
import '../pyq/pyq_screen.dart';
import 'pomodoro_screen.dart';
import 'recall_practice_screen.dart';

class StudyScreen extends StatelessWidget {
  const StudyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pyq = context.watch<PyqController>();
    final prac = context.watch<PracticalController>();
    final study = context.watch<StudyController>();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Study'),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Log time'),
            onPressed: () => _showManualLogDialog(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
        children: [
          // Pomodoro hero card (scoped Consumer so only this card ticks at 1 Hz)
          Consumer<PomodoroController>(
            builder: (context, pomo, _) => Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PomodoroScreen()),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 54,
                        height: 54,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: pomo.isVisible ? pomo.progress : 1,
                              strokeWidth: 4,
                              backgroundColor: scheme.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                pomo.isVisible
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                              ),
                            ),
                            Icon(
                              pomo.isRunning
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: scheme.primary,
                              size: 24,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pomo.isVisible
                                  ? '${pomo.phaseLabel} · ${Formatters.timerClock(pomo.remainingSeconds)}'
                                  : 'Pomodoro Timer',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              pomo.linkedNodeTitle ??
                                  '${pomo.focusMinutes}m focus · ${pomo.shortBreakMinutes}m break · ${pomo.longBreakMinutes}m long',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 20),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Today stat strip
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  label: 'Today',
                  value: Formatters.durationFromSeconds(study.todaySeconds),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStat(
                  label: 'This week',
                  value: Formatters.durationFromSeconds(study.weekSeconds),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStat(
                  label: 'Sessions',
                  value: '${study.studyOnlySessions.length}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Text('Tools', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 10),

          _ToolCard(
            icon: Icons.quiz_outlined,
            title: 'PYQ & Question Bank',
            subtitle:
                '${pyq.questions.length} items across patterns, PYQs & personal collections',
            stats: pyq.overallProgress,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PyqScreen()),
            ),
          ),
          const SizedBox(height: 10),

          _ToolCard(
            icon: Icons.psychology_outlined,
            title: 'Question-Only Recall',
            subtitle: 'Active recall practice — no auto-generated answers',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RecallPracticeScreen()),
            ),
          ),
          const SizedBox(height: 10),

          _ToolCard(
            icon: Icons.biotech_outlined,
            title: 'Practicals & OSPE',
            subtitle:
                '${prac.items.length} slides, spotters, graphs, media & applied tasks',
            stats: prac.overallProgress,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PracticalsScreen()),
            ),
          ),
          const SizedBox(height: 10),

          _ToolCard(
            icon: Icons.event_note_outlined,
            title: 'Planner & Revisions',
            subtitle: 'Goals, due revisions & weak-topic dashboard',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PlannerScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showManualLogDialog(BuildContext context) async {
    final minCtrl = TextEditingController(text: '30');
    final noteCtrl = TextEditingController();
    final syllabus = context.read<SyllabusController>();
    String? selectedNodeId;
    final nodes = syllabus.leafTopics.take(150).toList();

    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: const Text('Log Study Session'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: minCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duration (minutes)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String?>(
                    initialValue: selectedNodeId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Topic (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('General study'),
                      ),
                      ...nodes.map(
                        (n) => DropdownMenuItem<String?>(
                          value: n.id,
                          child: Text(n.title, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => selectedNodeId = v),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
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
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );

      if (ok == true && context.mounted) {
        final mins = int.tryParse(minCtrl.text.trim()) ?? 0;
        if (mins > 0) {
          await context.read<StudyController>().logManualSession(
            nodeId: selectedNodeId,
            minutes: mins,
            note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
          );
          if (context.mounted) {
            await context.read<SyllabusController>().loadAll();
          }
        }
      }
    } finally {
      minCtrl.dispose();
      noteCtrl.dispose();
    }
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final dynamic stats;
  final VoidCallback onTap;

  const _ToolCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.stats,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 20, color: scheme.primary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 20),
                ],
              ),
              if (stats != null) ...[
                const SizedBox(height: 12),
                FinxProgressBar(stats: stats, height: 4),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
