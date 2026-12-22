import 'package:material_ui/material_ui.dart';

class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.32), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
              height: 1.1,
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 3),
            Icon(Icons.expand_more_rounded, size: 14, color: color),
          ],
        ],
      ),
    );
    if (onTap == null) return pill;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: pill,
    );
  }
}

Future<String?> showStatusPickerSheet({
  required BuildContext context,
  required String title,
  required String currentKey,
  required List<(String key, String label, Color color)> options,
}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Text(title, style: Theme.of(ctx).textTheme.titleMedium),
              ),
              const SizedBox(height: 6),
              for (final opt in options)
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: opt.$3, shape: BoxShape.circle),
                  ),
                  title: Text(opt.$2, style: Theme.of(ctx).textTheme.bodyMedium),
                  trailing: opt.$1 == currentKey
                      ? Icon(Icons.check_rounded, color: Theme.of(ctx).colorScheme.primary, size: 20)
                      : null,
                  onTap: () => Navigator.pop(ctx, opt.$1),
                ),
            ],
          ),
        ),
      );
    },
  );
}
