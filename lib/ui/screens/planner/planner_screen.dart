import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../data/models/node_progress.dart';
import '../../../data/services/notification_service.dart';
import '../../../state/app_controller.dart';
import '../../../state/study_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/priority_badge.dart';
import '../../widgets/progress_bar.dart';
import '../syllabus/topic_workspace_screen.dart';

class PlannerScreen extends StatelessWidget {
  const PlannerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final study = context.watch<StudyController>();
    final syllabus = context.watch<SyllabusController>();

    final dailyGoalSec = app.dailyGoalMinutes * 60;
    final weeklyGoalSec = app.weeklyGoalMinutes * 60;
    final due = syllabus.dueRevisions;
    final weak = syllabus.weakTopics;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Planner'),
        actions: [
          IconButton(
            tooltip: 'Send revision reminder',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () async {
              await NotificationService.instance.showRevisionReminder(dueCount: due.length);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(due.isEmpty
                        ? 'No revisions due today.'
                        : 'Reminder sent for ${due.length} due topic(s).'),
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: ListView(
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
                      Text('Study Goals', style: Theme.of(context).textTheme.titleSmall),
                      const Spacer(),
                      TextButton(
                        onPressed: () => _editGoals(context, app),
                        child: const Text('Edit'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Daily · ${Formatters.durationFromSeconds(study.todaySeconds)} / ${Formatters.durationFromSeconds(dailyGoalSec)}',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 6),
                  FinxProgressBar(
                    stats: ProgressStats(total: dailyGoalSec, completed: study.todaySeconds.clamp(0, dailyGoalSec)),
                    height: 5,
                    showCounts: false,
                  ),
                  const SizedBox(height: 14),
                  Text('Weekly · ${Formatters.durationFromSeconds(study.weekSeconds)} / ${Formatters.durationFromSeconds(weeklyGoalSec)}',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 6),
                  FinxProgressBar(
                    stats: ProgressStats(total: weeklyGoalSec, completed: study.weekSeconds.clamp(0, weeklyGoalSec)),
                    height: 5,
                    showCounts: false,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          Text('Due for Revision (${due.length})', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          if (due.isEmpty)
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
            ...due.take(15).map((n) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      title: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text('Due ${Formatters.shortDate(n.nextRevisionAt)}'),
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: n.id)),
                      ),
                    ),
                  ),
                )),
          const SizedBox(height: 16),

          Text('Weak / High-Priority Topics (${weak.length})', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          ...weak.take(15).map((n) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    title: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Row(
                      children: [
                        if (n.priority != null) ...[
                          PriorityBadge(priority: n.priority, compact: true),
                          const SizedBox(width: 8),
                        ],
                        Text(n.status.replaceAll('_', ' '), style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => TopicWorkspaceScreen(nodeId: n.id)),
                    ),
                  ),
                ),
              )),
        ],
      ),
    );
  }

  Future<void> _editGoals(BuildContext context, AppController app) async {
    final dCtrl = TextEditingController(text: '${app.dailyGoalMinutes}');
    final wCtrl = TextEditingController(text: '${app.weeklyGoalMinutes}');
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
              decoration: const InputDecoration(labelText: 'Daily goal (minutes)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: wCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Weekly goal (minutes)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) {
      await app.setGoals(
        dailyMinutes: int.tryParse(dCtrl.text.trim()) ?? app.dailyGoalMinutes,
        weeklyMinutes: int.tryParse(wCtrl.text.trim()) ?? app.weeklyGoalMinutes,
      );
    }
  }
}
