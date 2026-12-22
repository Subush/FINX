import 'package:material_ui/material_ui.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/node_progress.dart';

class FinxProgressBar extends StatelessWidget {
  final ProgressStats stats;
  final double height;
  final bool showCounts;
  final Color? color;

  const FinxProgressBar({
    super.key,
    required this.stats,
    this.height = 5,
    this.showCounts = true,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final barColor = color ?? scheme.primary;
    final trackColor = scheme.outlineVariant.withValues(alpha: 0.45);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: SizedBox(
            height: height,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: stats.ratio),
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return LinearProgressIndicator(
                  value: value,
                  backgroundColor: trackColor,
                  valueColor: AlwaysStoppedAnimation<Color>(barColor),
                );
              },
            ),
          ),
        ),
        if (showCounts) ...[
          const SizedBox(height: 5),
          Row(
            children: [
              Text(
                Formatters.percent(stats.ratio),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: stats.completed > 0 ? barColor : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(width: 8),
              Text(
                '${stats.completed} done · ${stats.remaining} left',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w400,
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
