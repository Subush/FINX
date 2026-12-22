import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../state/practical_controller.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/study_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/progress_bar.dart';
import '../syllabus/topic_workspace_screen.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final pyq = context.watch<PyqController>();
    final prac = context.watch<PracticalController>();
    final study = context.watch<StudyController>();
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;

    final weekSeries = study.last7DaysSeries;
    final maxSec = weekSeries.fold<int>(60, (m, e) => e.value > m ? e.value : m);

    final majorNodes = syllabus.nodes
        .where((n) => ['course', 'programme', 'system', 'unit'].contains(n.nodeType))
        .toList();

    final byNodeSec = study.activeSecondsByNode;
    final studiedEntries = byNodeSec.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(title: const Text('Progress & Analytics')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
        children: [
          // Study time summary grid
          Row(
            children: [
              Expanded(child: _StatCard(label: 'Today', value: Formatters.durationFromSeconds(study.todaySeconds))),
              const SizedBox(width: 8),
              Expanded(child: _StatCard(label: '7 Days', value: Formatters.durationFromSeconds(study.weekSeconds))),
              const SizedBox(width: 8),
              Expanded(child: _StatCard(label: '30 Days', value: Formatters.durationFromSeconds(study.monthSeconds))),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'Total Active',
                  value: Formatters.durationFromSeconds(study.totalSeconds),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatCard(
                  label: 'Avg Session',
                  value: Formatters.durationFromSeconds(study.averageSessionSeconds),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 7-day minimal bar chart
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Last 7 Days (active time)', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 108,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: weekSeries.map((entry) {
                        final ratio = maxSec == 0 ? 0.0 : (entry.value / maxSec).clamp(0.0, 1.0);
                        final barH = entry.value == 0 ? 4.0 : (ratio * 76).clamp(8.0, 76.0);
                        return Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                width: 18,
                                height: barH,
                                decoration: BoxDecoration(
                                  color: entry.value > 0
                                      ? scheme.primary
                                      : scheme.outlineVariant.withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                DateFormat('E').format(entry.key).substring(0, 1),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Hierarchy progress breakdown
          Text('Syllabus Breakdown', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  for (var i = 0; i < majorNodes.length; i++) ...[
                    if (i > 0) const Divider(height: 18),
                    InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: majorNodes[i].id)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  majorNodes[i].title,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        fontWeight: majorNodes[i].nodeType == 'course' || majorNodes[i].nodeType == 'programme'
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                      ),
                                ),
                              ),
                              Text(
                                Formatters.nodeTypeLabel(majorNodes[i].nodeType),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          FinxProgressBar(stats: syllabus.progressOf(majorNodes[i].id), height: 4.5),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Independent Question collection progress
          Text('PYQ & Question Collections', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  for (var i = 0; i < QuestionCollectionType.values.length; i++) ...[
                    if (i > 0) const Divider(height: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(QuestionCollectionType.values[i].label,
                            style: Theme.of(context).textTheme.bodyMedium),
                        const SizedBox(height: 6),
                        FinxProgressBar(
                          stats: pyq.progressForCollection(QuestionCollectionType.values[i].key),
                          height: 4.5,
                          color: brightness == Brightness.dark ? AppColors.infoDark : AppColors.infoLight,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Independent Practical subject progress
          Text('Practical Progress by Subject', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  for (var i = 0; i < prac.subjects.length; i++) ...[
                    if (i > 0) const Divider(height: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(prac.subjects[i], style: Theme.of(context).textTheme.bodyMedium),
                        const SizedBox(height: 6),
                        FinxProgressBar(
                          stats: prac.progressForSubject(prac.subjects[i]),
                          height: 4.5,
                          color: brightness == Brightness.dark ? AppColors.warningDark : AppColors.warningLight,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Most studied topics
          Text('Most Studied Topics', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: studiedEntries.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No study sessions recorded yet. Start a Pomodoro or log a session to see real topic analytics.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  )
                : Column(
                    children: studiedEntries.take(6).map((e) {
                      final node = syllabus.byId(e.key);
                      return ListTile(
                        dense: true,
                        title: Text(node?.title ?? 'Deleted topic', maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Text(
                          Formatters.durationFromSeconds(e.value),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      );
                    }).toList(),
                  ),
          ),

          // Session history
          const SizedBox(height: 18),
          Text('Recent Sessions', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: study.studyOnlySessions.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('No sessions logged yet.', style: Theme.of(context).textTheme.bodySmall),
                  )
                : Column(
                    children: study.studyOnlySessions.take(8).map((s) {
                      final node = syllabus.byId(s.nodeId);
                      return ListTile(
                        dense: true,
                        title: Text(
                          node?.title ?? 'General study',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${s.sessionType} · ${Formatters.relative(s.startedAt)}'
                          '${s.pausedSeconds > 0 ? ' · paused ${Formatters.durationFromSeconds(s.pausedSeconds)} excluded' : ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        trailing: Text(
                          Formatters.durationFromSeconds(s.activeSeconds),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  const _StatCard({required this.label, required this.value});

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
