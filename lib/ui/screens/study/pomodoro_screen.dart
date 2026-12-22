import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/formatters.dart';
import '../../../state/pomodoro_controller.dart';
import '../../../state/syllabus_controller.dart';

class PomodoroScreen extends StatelessWidget {
  const PomodoroScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pomo = context.watch<PomodoroController>();
    final syllabus = context.watch<SyllabusController>();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pomodoro'),
        actions: [
          IconButton(
            tooltip: 'Customize durations',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _showDurationSettings(context, pomo),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            children: [
              // Phase selector
              SegmentedButton<PomodoroPhase>(
                segments: const [
                  ButtonSegment(
                    value: PomodoroPhase.focus,
                    label: Text('Focus'),
                  ),
                  ButtonSegment(
                    value: PomodoroPhase.shortBreak,
                    label: Text('Short'),
                  ),
                  ButtonSegment(
                    value: PomodoroPhase.longBreak,
                    label: Text('Long'),
                  ),
                ],
                selected: {pomo.phase},
                onSelectionChanged: pomo.state == PomodoroState.idle
                    ? (set) => pomo.selectPhase(set.first)
                    : null,
              ),
              const SizedBox(height: 18),

              // Linked topic selector
              Card(
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: const Icon(Icons.topic_outlined, size: 20),
                  title: Text(
                    pomo.linkedNodeTitle ?? 'Link to a topic (optional)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  subtitle: const Text(
                    'Study time is saved strictly excluding paused time',
                  ),
                  trailing: pomo.linkedNodeId != null
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => pomo.setLinkedTopic(
                            nodeId: null,
                            nodeTitle: null,
                          ),
                        )
                      : const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () => _showTopicPicker(context, pomo, syllabus),
                ),
              ),

              const Spacer(),

              // Circular clock
              SizedBox(
                width: 248,
                height: 248,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 248,
                      height: 248,
                      child: CircularProgressIndicator(
                        value: pomo.progress,
                        strokeWidth: 8,
                        strokeCap: StrokeCap.round,
                        backgroundColor: scheme.outlineVariant.withValues(
                          alpha: 0.35,
                        ),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          scheme.primary,
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          pomo.phaseLabel.toUpperCase(),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: scheme.primary,
                                letterSpacing: 1.2,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          Formatters.timerClock(pomo.remainingSeconds),
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                fontSize: 54,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -1.5,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Active ${Formatters.timerClock(pomo.activeSeconds)} · Paused ${Formatters.timerClock(pomo.pausedSeconds)}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(fontWeight: FontWeight.w400),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // Round dots
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(pomo.roundsBeforeLong, (i) {
                  final filled =
                      i < (pomo.completedFocusRounds % pomo.roundsBeforeLong);
                  return Container(
                    width: 9,
                    height: 9,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled
                          ? scheme.primary
                          : scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 6),
              Text(
                '${pomo.completedFocusRounds} focus round${pomo.completedFocusRounds == 1 ? '' : 's'} completed',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 24),

              // Controls
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.outlined(
                    tooltip: 'Reset (save partial)',
                    icon: const Icon(Icons.replay_rounded),
                    iconSize: 22,
                    onPressed: pomo.state == PomodoroState.idle
                        ? null
                        : () => pomo.reset(savePartial: true),
                  ),
                  const SizedBox(width: 20),
                  SizedBox(
                    width: 72,
                    height: 72,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: () {
                        if (pomo.state == PomodoroState.idle) {
                          pomo.start();
                        } else if (pomo.isRunning) {
                          pomo.pause();
                        } else {
                          pomo.resume();
                        }
                      },
                      child: Icon(
                        pomo.isRunning
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 34,
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  IconButton.outlined(
                    tooltip: 'Skip to next phase',
                    icon: const Icon(Icons.skip_next_rounded),
                    iconSize: 22,
                    onPressed: () => pomo.skip(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDurationSettings(
    BuildContext context,
    PomodoroController pomo,
  ) async {
    final fCtrl = TextEditingController(text: '${pomo.focusMinutes}');
    final sCtrl = TextEditingController(text: '${pomo.shortBreakMinutes}');
    final lCtrl = TextEditingController(text: '${pomo.longBreakMinutes}');
    final rCtrl = TextEditingController(text: '${pomo.roundsBeforeLong}');

    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Pomodoro Durations'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: fCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Focus (minutes)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: sCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Short break (minutes)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: lCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Long break (minutes)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: rCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Rounds before long break',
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
        await pomo.updateDurations(
          focusMinutes: int.tryParse(fCtrl.text.trim()) ?? pomo.focusMinutes,
          shortBreakMinutes:
              int.tryParse(sCtrl.text.trim()) ?? pomo.shortBreakMinutes,
          longBreakMinutes:
              int.tryParse(lCtrl.text.trim()) ?? pomo.longBreakMinutes,
          roundsBeforeLong:
              int.tryParse(rCtrl.text.trim()) ?? pomo.roundsBeforeLong,
        );
      }
    } finally {
      fCtrl.dispose();
      sCtrl.dispose();
      lCtrl.dispose();
      rCtrl.dispose();
    }
  }

  Future<void> _showTopicPicker(
    BuildContext context,
    PomodoroController pomo,
    SyllabusController syllabus,
  ) async {
    final searchCtrl = TextEditingController();
    final leaves = syllabus.leafTopics;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final q = searchCtrl.text.trim().toLowerCase();
          final filtered = q.isEmpty
              ? leaves.take(60).toList()
              : leaves
                    .where((n) => n.title.toLowerCase().contains(q))
                    .take(60)
                    .toList();
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            builder: (ctx, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: TextField(
                    controller: searchCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Search topic...',
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: filtered.length,
                    itemBuilder: (ctx, i) {
                      final n = filtered[i];
                      final crumbs = syllabus.breadcrumbFor(n.id);
                      return ListTile(
                        title: Text(
                          n.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: crumbs.length > 1
                            ? Text(
                                crumbs[crumbs.length - 2].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              )
                            : null,
                        onTap: () {
                          pomo.setLinkedTopic(
                            nodeId: n.id,
                            nodeTitle: n.title,
                            courseId: crumbs.isNotEmpty
                                ? crumbs.first.id
                                : null,
                          );
                          Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
