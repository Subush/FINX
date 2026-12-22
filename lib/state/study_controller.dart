import 'package:flutter/foundation.dart';

import '../data/models/study_session.dart';
import '../data/repositories/study_repository.dart';

class StudyController extends ChangeNotifier {
  final StudyRepository _repo;
  StudyController(this._repo);

  List<StudySession> _sessions = [];
  bool _loading = false;

  List<StudySession> get sessions => _sessions;
  List<StudySession> get studyOnlySessions =>
      _sessions.where((s) => s.isStudyType).toList();
  bool get loading => _loading;

  Future<void> loadSessions() async {
    _loading = true;
    notifyListeners();
    _sessions = await _repo.getAllSessions(limit: 500);
    _loading = false;
    notifyListeners();
  }

  Future<void> logManualSession({
    String? nodeId,
    String? courseId,
    required int minutes,
    String? note,
  }) async {
    final now = DateTime.now().toUtc();
    final sec = (minutes.clamp(1, 720)) * 60;
    await _repo.logSession(
      nodeId: nodeId,
      courseId: courseId,
      sessionType: 'manual',
      startedAt: now.subtract(Duration(seconds: sec)).toIso8601String(),
      endedAt: now.toIso8601String(),
      activeSeconds: sec,
      plannedSeconds: sec,
      completed: true,
      note: note,
    );
    await loadSessions();
  }

  Future<void> deleteSession(String id) async {
    await _repo.deleteSession(id);
    await loadSessions();
  }

  int get todaySeconds {
    final now = DateTime.now();
    return studyOnlySessions.where((s) {
      final dt = DateTime.tryParse(s.startedAt)?.toLocal();
      return dt != null && dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }).fold(0, (a, b) => a + b.activeSeconds);
  }

  int get weekSeconds {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return studyOnlySessions.where((s) {
      final dt = DateTime.tryParse(s.startedAt)?.toLocal();
      return dt != null && dt.isAfter(cutoff);
    }).fold(0, (a, b) => a + b.activeSeconds);
  }

  int get monthSeconds {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    return studyOnlySessions.where((s) {
      final dt = DateTime.tryParse(s.startedAt)?.toLocal();
      return dt != null && dt.isAfter(cutoff);
    }).fold(0, (a, b) => a + b.activeSeconds);
  }

  int get totalSeconds => studyOnlySessions.fold(0, (a, b) => a + b.activeSeconds);

  int get averageSessionSeconds {
    final list = studyOnlySessions;
    if (list.isEmpty) return 0;
    return totalSeconds ~/ list.length;
  }

  /// Last 7 days daily active seconds (index 6 = today).
  List<MapEntry<DateTime, int>> get last7DaysSeries {
    final today = DateTime.now();
    final buckets = <MapEntry<DateTime, int>>[];
    for (var i = 6; i >= 0; i--) {
      final day = DateTime(today.year, today.month, today.day).subtract(Duration(days: i));
      final sec = studyOnlySessions.where((s) {
        final dt = DateTime.tryParse(s.startedAt)?.toLocal();
        return dt != null && dt.year == day.year && dt.month == day.month && dt.day == day.day;
      }).fold(0, (a, b) => a + b.activeSeconds);
      buckets.add(MapEntry(day, sec));
    }
    return buckets;
  }

  Map<String, int> get activeSecondsByNode {
    final map = <String, int>{};
    for (final s in studyOnlySessions) {
      if (s.nodeId == null) continue;
      map[s.nodeId!] = (map[s.nodeId!] ?? 0) + s.activeSeconds;
    }
    return map;
  }
}
