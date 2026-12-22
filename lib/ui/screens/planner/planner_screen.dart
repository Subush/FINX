import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../data/models/node_progress.dart';
import '../../../data/services/notification_service.dart';
import '../../../state/app_controller.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/study_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/priority_badge.dart';
import '../../widgets/progress_bar.dart';
import '../pyq/question_editor_screen.dart';
import '../syllabus/topic_workspace_screen.dart';

class PlannerScreen extends StatelessWidget {
  const PlannerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final study = context.watch<StudyController>();
    final syllabus = context.watch<SyllabusController>();
    final pyq = context.watch<PyqController>();

    final dailyGoalSec = app.dailyGoalMinutes * 60;
    final weeklyGoalSec = app.weeklyGoalMinutes * 60;
    final dueTopics = syllabus.dueRevisions;
    final duePyqs = pyq.dueRevisions;
    final totalDue = dueTopics.length + duePyqs.length;
    final weak = syllabus.weakTopics;

    final digestTimeStr =
        '${app.dailyDigestHour.toString().padLeft(2, '0')}:${app.dailyDigestMinute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Planner'),
        actions: [
          IconButton(
            tooltip: 'Send revision reminder',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () async {
              await NotificationService.instance.showRevisionReminder(
                dueCount: totalDue,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      totalDue == 0
                          ? 'No revisions due today.'
                          : 'Reminder sent for $totalDue due item(s).',
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: ListView(
        key: const PageStorageKey<String>('planner_list'),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Study Goals',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => _editGoals(context, app),
                        child: const Text('Edit'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Daily · ${Formatters.durationFromSeconds(study.todaySeconds)} / ${Formatters.durationFromSeconds(dailyGoalSec)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  FinxProgressBar(
                    stats: ProgressStats(
                      total: dailyGoalSec,
                      completed: study.todaySeconds.clamp(0, dailyGoalSec),
                    ),
                    height: 5,
                    showCounts: false,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Weekly · ${Formatters.durationFromSeconds(study.weekSeconds)} / ${Formatters.durationFromSeconds(weeklyGoalSec)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  FinxProgressBar(
                    stats: ProgressStats(
                      total: weeklyGoalSec,
                      completed: study.weekSeconds.clamp(0, weeklyGoalSec),
                    ),
                    height: 5,
                    showCounts: false,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Daily Revision Digest toggle
          Card(
            child: SwitchListTile(
              title: const Text('Daily Revision Digest'),
              subtitle: Text(
                app.dailyDigestEnabled
                    ? 'Daily offline reminder at $digestTimeStr'
                    : 'Off — tap time to configure',
              ),
              value: app.dailyDigestEnabled,
              secondary: IconButton(
                icon: const Icon(Icons.schedule_rounded),
                tooltip: 'Change digest time',
                onPressed: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                      hour: app.dailyDigestHour,
                      minute: app.dailyDigestMinute,
                    ),
                  );
                  if (picked != null) {
                    await app.setDailyDigest(
                      enabled: app.dailyDigestEnabled,
                      hour: picked.hour,
                      minute: picked.minute,
                      dueCount: totalDue,
                    );
                  }
                },
              ),
              onChanged: (v) =>
                  app.setDailyDigest(enabled: v, dueCount: totalDue),
            ),
          ),
          const SizedBox(height: 18),

          // Due Syllabus Topics (tracked independently from PYQs)
          Text(
            'Due Syllabus Topics (${dueTopics.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          if (dueTopics.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'No topics due right now. Mark topics as "Needs revision" or "Completed" to schedule spaced reviews (${app.revisionIntervals.join("d, ")}d).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            )
          else
            ...dueTopics
                .take(15)
                .map(
                  (n) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      TopicWorkspaceScreen(nodeId: n.id),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          n.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          'Due ${Formatters.shortDate(n.nextRevisionAt)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                TextButton.icon(
                                  icon: const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Mark Revised'),
                                  onPressed: () => syllabus.updateStatus(
                                    n.id,
                                    'completed',
                                    intervals: app.revisionIntervals,
                                  ),
                                ),
                                TextButton.icon(
                                  icon: const Icon(
                                    Icons.snooze_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Snooze 1d'),
                                  onPressed: () => syllabus.snoozeNodeRevision(
                                    n.id,
                                    const Duration(days: 1),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
          const SizedBox(height: 18),

          // Due PYQs (separate section — zero double-counting)
          Text(
            'Due PYQs (${duePyqs.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          if (duePyqs.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'No PYQs due for revision. Open any question in PYQ & Questions to schedule a reminder.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            )
          else
            ...duePyqs
                .take(15)
                .map(
                  (q) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      QuestionEditorScreen(existing: q),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          q.questionText,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          'Due ${Formatters.shortDate(q.nextRevisionAt)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                TextButton.icon(
                                  icon: const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Mark Revised'),
                                  onPressed: () async {
                                    final intervals = app.revisionIntervals;
                                    final days =
                                        intervals[q.revisionCount.clamp(
                                          0,
                                          intervals.length - 1,
                                        )];
                                    final nextDt = DateTime.now().add(
                                      Duration(days: days),
                                    );
                                    await pyq.updateRevision(
                                      q.id,
                                      nextRevisionAt: nextDt
                                          .toUtc()
                                          .toIso8601String(),
                                      revisionCount: q.revisionCount + 1,
                                    );
                                    await NotificationService.instance
                                        .scheduleRevisionNotification(
                                          id: NotificationService.stableIdForEntity(
                                            q.id,
                                          ),
                                          title: 'PYQ Revision Due',
                                          body: q.questionText,
                                          scheduledAt: nextDt,
                                        );
                                  },
                                ),
                                TextButton.icon(
                                  icon: const Icon(
                                    Icons.snooze_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Snooze 1d'),
                                  onPressed: () async {
                                    final nextDt = DateTime.now().add(
                                      const Duration(days: 1),
                                    );
                                    await pyq.updateRevision(
                                      q.id,
                                      nextRevisionAt: nextDt
                                          .toUtc()
                                          .toIso8601String(),
                                    );
                                    await NotificationService.instance
                                        .scheduleRevisionNotification(
                                          id: NotificationService.stableIdForEntity(
                                            q.id,
                                          ),
                                          title: 'PYQ Revision Due',
                                          body: q.questionText,
                                          scheduledAt: nextDt,
                                        );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
          const SizedBox(height: 18),

          Text(
            'Weak / High-Priority Topics (${weak.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          ...weak
              .take(15)
              .map(
                (n) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      title: Text(
                        n.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Row(
                        children: [
                          if (n.priority != null) ...[
                            PriorityBadge(priority: n.priority, compact: true),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            n.status.replaceAll('_', ' '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TopicWorkspaceScreen(nodeId: n.id),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _editGoals(BuildContext context, AppController app) async {
    final dCtrl = TextEditingController(text: '${app.dailyGoalMinutes}');
    final wCtrl = TextEditingController(text: '${app.weeklyGoalMinutes}');
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Study Goals'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: dCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Daily goal (minutes)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: wCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Weekly goal (minutes)',
                ),
              ),
            ],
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
      );
      if (ok == true) {
        await app.setGoals(
          dailyMinutes: int.tryParse(dCtrl.text.trim()) ?? app.dailyGoalMinutes,
          weeklyMinutes:
              int.tryParse(wCtrl.text.trim()) ?? app.weeklyGoalMinutes,
        );
      }
    } finally {
      dCtrl.dispose();
      wCtrl.dispose();
    }
  }
}
