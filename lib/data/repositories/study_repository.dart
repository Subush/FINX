import 'package:sqflite/sqflite.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/id_generator.dart';
import '../db/app_database.dart';
import '../models/study_session.dart';

class StudyRepository {
  Future<Database> get _db => AppDatabase.instance.database;

  Future<StudySession> logSession({
    String? nodeId,
    String? courseId,
    required String sessionType,
    required String startedAt,
    required String endedAt,
    required int activeSeconds,
    int pausedSeconds = 0,
    int? plannedSeconds,
    bool completed = true,
    String? note,
  }) async {
    final db = await _db;
    final session = StudySession(
      id: IdGen.next('sess'),
      nodeId: nodeId,
      courseId: courseId,
      sessionType: sessionType,
      startedAt: startedAt,
      endedAt: endedAt,
      activeSeconds: activeSeconds < 0 ? 0 : activeSeconds,
      pausedSeconds: pausedSeconds < 0 ? 0 : pausedSeconds,
      plannedSeconds: plannedSeconds,
      completed: completed,
      note: note,
      createdAt: Formatters.nowIso(),
    );
    await db.transaction((txn) async {
      await txn.insert('study_sessions', session.toMap());
      if (nodeId != null && session.isStudyType && session.activeSeconds > 0) {
        await txn.update(
          'hierarchy_nodes',
          {'last_studied_at': endedAt, 'updated_at': Formatters.nowIso()},
          where: 'id = ?',
          whereArgs: [nodeId],
        );
      }
    });
    return session;
  }

  Future<List<StudySession>> getAllSessions({int limit = 200}) async {
    final db = await _db;
    final rows = await db.query(
      'study_sessions',
      orderBy: 'started_at DESC',
      limit: limit,
    );
    return rows.map(StudySession.fromMap).toList();
  }

  Future<List<StudySession>> getSessionsForNode(String nodeId) async {
    final db = await _db;
    final rows = await db.query(
      'study_sessions',
      where: 'node_id = ?',
      whereArgs: [nodeId],
      orderBy: 'started_at DESC',
    );
    return rows.map(StudySession.fromMap).toList();
  }

  Future<int> getTotalActiveSecondsForNode(String nodeId) async {
    final db = await _db;
    final res = await db.rawQuery('''
      SELECT COALESCE(SUM(active_seconds), 0) AS total
      FROM study_sessions
      WHERE node_id = ? AND session_type IN ('pomodoro', 'focus', 'manual')
    ''', [nodeId]);
    return (res.first['total'] as num?)?.toInt() ?? 0;
  }

  Future<Map<String, int>> getActiveSecondsByNode() async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT node_id, COALESCE(SUM(active_seconds), 0) AS total
      FROM study_sessions
      WHERE node_id IS NOT NULL AND session_type IN ('pomodoro', 'focus', 'manual')
      GROUP BY node_id
    ''');
    return {
      for (final r in rows) r['node_id'] as String: (r['total'] as num?)?.toInt() ?? 0,
    };
  }

  Future<void> deleteSession(String id) async {
    final db = await _db;
    await db.delete('study_sessions', where: 'id = ?', whereArgs: [id]);
  }
}
