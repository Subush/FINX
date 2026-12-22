import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../state/pomodoro_controller.dart';
import '../screens/study/pomodoro_screen.dart';

/// Persistent quick-access Pomodoro strip docked above bottom navigation.
class MiniPomodoroBar extends StatelessWidget {
  const MiniPomodoroBar({super.key});

  @override
  Widget build(BuildContext context) {
    final pomo = context.watch<PomodoroController>();
    final scheme = Theme.of(context).colorScheme;
    if (!pomo.isVisible) return const SizedBox.shrink();

    return Material(
      color: scheme.surfaceContainerHigh,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PomodoroScreen()),
          );
        },
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outlineVariant, width: 1)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  value: pomo.progress,
                  strokeWidth: 2.6,
                  backgroundColor: scheme.outlineVariant.withValues(alpha: 0.4),
                  valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          Formatters.timerClock(pomo.remainingSeconds),
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          pomo.phaseLabel,
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: scheme.primary,
                              ),
                        ),
                      ],
                    ),
                    if (pomo.linkedNodeTitle != null)
                      Text(
                        pomo.linkedNodeTitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: pomo.isRunning ? 'Pause' : 'Resume',
                icon: Icon(
                  pomo.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 22,
                ),
                onPressed: () => pomo.isRunning ? pomo.pause() : pomo.resume(),
              ),
              IconButton(
                tooltip: 'Stop',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => pomo.reset(savePartial: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
