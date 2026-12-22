import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/node_progress.dart';
import '../../../state/app_controller.dart';
import '../../../state/pomodoro_controller.dart';
import '../../../state/practical_controller.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/study_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/priority_badge.dart';
import '../../widgets/progress_bar.dart';
import '../../widgets/quick_capture_sheet.dart';
import '../planner/planner_screen.dart';
import '../settings/settings_screen.dart';
import '../study/pomodoro_screen.dart';
import '../syllabus/topic_workspace_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final syllabus = context.watch<SyllabusController>();
    final study = context.watch<StudyController>();
    final pyq = context.watch<PyqController>();
    final prac = context.watch<PracticalController>();
    final pomoRunning = context.select<PomodoroController, bool>(
      (p) => p.isRunning,
    );
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;

    final todaySec = study.todaySeconds;
    final goalSec = app.dailyGoalMinutes * 60;
    final goalStats = ProgressStats(
      total: goalSec,
      completed: todaySec.clamp(0, goalSec),
    );

    final overallSyllabus = syllabus.overallProgress;
    final overallPyq = pyq.overallProgress;
    final overallPrac = prac.overallProgress;
    final studyNext = syllabus.studyNextRecommendations;
    final weak = syllabus.weakTopics;
    final recent = syllabus.recentlyOpened;
    final due = syllabus.dueRevisions;

    return Scaffold(
      appBar: AppBar(
        title: const Text('FINX'),
        actions: [
          IconButton(
            tooltip: 'Pomodoro',
            icon: Icon(
              pomoRunning ? Icons.timer_rounded : Icons.timer_outlined,
              color: pomoRunning ? scheme.primary : null,
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PomodoroScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Planner',
            icon: const Icon(Icons.event_note_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PlannerScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showQuickCaptureSheet(context),
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text('Capture'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            syllabus.loadAll(),
            study.loadSessions(),
            pyq.loadAll(),
            prac.loadAll(),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
          children: [
            // Daily study goal card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Today',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const Spacer(),
                        Text(
                          '${Formatters.durationFromSeconds(todaySec)} / ${Formatters.durationFromSeconds(goalSec)}',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FinxProgressBar(
                      stats: goalStats,
                      height: 6,
                      showCounts: false,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          '${Formatters.percent(goalStats.ratio)} of daily goal',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const Spacer(),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: Text(
                            pomoRunning ? 'Open Timer' : 'Start Focus',
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PomodoroScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Independent Progress Trio (Syllabus, PYQs, Practicals)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Overview',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const Spacer(),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => app.setTab(3),
                          child: const Text('Details'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _ProgressRow(
                      label: 'Syllabus Topics',
                      stats: overallSyllabus,
                    ),
                    const SizedBox(height: 12),
                    _ProgressRow(
                      label: 'PYQ & Questions',
                      stats: overallPyq,
                      color: brightness == Brightness.dark
                          ? AppColors.infoDark
                          : AppColors.infoLight,
                    ),
                    const SizedBox(height: 12),
                    _ProgressRow(
                      label: 'Practical Stations',
                      stats: overallPrac,
                      color: brightness == Brightness.dark
                          ? AppColors.warningDark
                          : AppColors.warningLight,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Due revisions / weak topics strip
            if (due.isNotEmpty || weak.isNotEmpty) ...[
              Row(
                children: [
                  if (due.isNotEmpty)
                    Expanded(
                      child: Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PlannerScreen(),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${due.length}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        color: brightness == Brightness.dark
                                            ? AppColors.warningDark
                                            : AppColors.warningLight,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Due for revision',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (due.isNotEmpty && weak.isNotEmpty)
                    const SizedBox(width: 10),
                  if (weak.isNotEmpty)
                    Expanded(
                      child: Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PlannerScreen(),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${weak.length}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        color: brightness == Brightness.dark
                                            ? AppColors.dangerDark
                                            : AppColors.dangerLight,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'High-priority / weak',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
            ],

            // Study Next recommendations
            if (studyNext.isNotEmpty) ...[
              _SectionHeader(
                title: 'Study Next',
                actionLabel: 'Syllabus',
                onAction: () => app.setTab(1),
              ),
              const SizedBox(height: 8),
              ...studyNext
                  .take(5)
                  .map(
                    (node) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          title: Text(
                            node.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w500),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                if (node.priority != null) ...[
                                  PriorityBadge(
                                    priority: node.priority,
                                    compact: true,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: Text(
                                    syllabus.breadcrumbFor(node.id).length > 1
                                        ? syllabus
                                              .breadcrumbFor(node.id)[syllabus
                                                      .breadcrumbFor(node.id)
                                                      .length -
                                                  2]
                                              .title
                                        : Formatters.nodeTypeLabel(
                                            node.nodeType,
                                          ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                          ),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  TopicWorkspaceScreen(nodeId: node.id),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
            ],

            if (recent.isNotEmpty) ...[
              const SizedBox(height: 12),
              const _SectionHeader(title: 'Recently Opened'),
              const SizedBox(height: 8),
              ...recent
                  .take(4)
                  .map(
                    (node) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Card(
                        child: ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          leading: const Icon(Icons.history_rounded, size: 18),
                          title: Text(
                            node.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            Formatters.relative(node.lastOpenedAt),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  TopicWorkspaceScreen(nodeId: node.id),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  final String label;
  final ProgressStats stats;
  final Color? color;

  const _ProgressRow({required this.label, required this.stats, this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const Spacer(),
            Text(
              '${stats.completed}/${stats.total}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
        const SizedBox(height: 5),
        FinxProgressBar(
          stats: stats,
          height: 5,
          showCounts: false,
          color: color,
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SectionHeader({required this.title, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const Spacer(),
        if (actionLabel != null && onAction != null)
          TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onAction,
            child: Text(actionLabel!),
          ),
      ],
    );
  }
}
