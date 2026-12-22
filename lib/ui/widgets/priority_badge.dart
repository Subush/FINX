import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

class PriorityBadge extends StatelessWidget {
  final String? priority;
  final bool compact;

  const PriorityBadge({super.key, this.priority, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (priority == null || priority!.isEmpty) return const SizedBox.shrink();
    final color = AppColors.priorityColor(priority, Theme.of(context).brightness);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Text(
        priority!,
        style: TextStyle(
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.2,
          height: 1.1,
        ),
      ),
    );
  }
}
