/// Computed progress summary for any node or collection.
/// Always derived from unique leaf items so parent totals never double-count.
class ProgressStats {
  final int total;
  final int completed;
  final int inProgress;

  const ProgressStats({
    required this.total,
    required this.completed,
    this.inProgress = 0,
  });

  static const ProgressStats empty = ProgressStats(total: 0, completed: 0, inProgress: 0);

  int get remaining => (total - completed).clamp(0, total);
  double get ratio => total == 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
  int get percentRounded => (ratio * 100).round();
}

/// Pure-Dart recursive aggregator guaranteeing zero double counting.
class ProgressCalculator {
  static Map<String, ProgressStats> computeForTree(
    List<dynamic> nodes,
  ) {
    // Expects objects with id, parentId, status, isArchived, isDeleted
    final byId = <String, dynamic>{};
    final children = <String, List<String>>{};
    for (final n in nodes) {
      if (n.isArchived || n.isDeleted) continue;
      byId[n.id as String] = n;
      final pid = n.parentId as String?;
      if (pid != null) {
        children.putIfAbsent(pid, () => []).add(n.id as String);
      }
    }

    final memo = <String, ProgressStats>{};
    final visiting = <String>{};

    ProgressStats visit(String id) {
      if (memo.containsKey(id)) return memo[id]!;
      if (visiting.contains(id)) return ProgressStats.empty; // guard cycles
      visiting.add(id);
      final node = byId[id];
      if (node == null) {
        visiting.remove(id);
        return ProgressStats.empty;
      }
      final ch = children[id] ?? const <String>[];
      ProgressStats result;
      if (ch.isEmpty) {
        final st = node.status as String;
        result = ProgressStats(
          total: 1,
          completed: st == 'completed' ? 1 : 0,
          inProgress: (st != 'not_started' && st != 'completed') ? 1 : 0,
        );
      } else {
        var total = 0;
        var completed = 0;
        var inProgress = 0;
        for (final cid in ch) {
          final cs = visit(cid);
          total += cs.total;
          completed += cs.completed;
          inProgress += cs.inProgress;
        }
        result = ProgressStats(total: total, completed: completed, inProgress: inProgress);
      }
      visiting.remove(id);
      memo[id] = result;
      return result;
    }

    for (final id in byId.keys) {
      visit(id);
    }
    return memo;
  }
}
