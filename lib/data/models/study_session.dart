class StudySession {
  final String id;
  final String? nodeId;
  final String? courseId;
  final String sessionType; // pomodoro | focus | manual | short_break | long_break
  final String startedAt;
  final String? endedAt;
  final int activeSeconds; // strictly excludes paused time
  final int pausedSeconds;
  final int? plannedSeconds;
  final bool completed;
  final String? note;
  final String createdAt;

  const StudySession({
    required this.id,
    this.nodeId,
    this.courseId,
    this.sessionType = 'pomodoro',
    required this.startedAt,
    this.endedAt,
    this.activeSeconds = 0,
    this.pausedSeconds = 0,
    this.plannedSeconds,
    this.completed = false,
    this.note,
    required this.createdAt,
  });

  bool get isStudyType =>
      sessionType == 'pomodoro' || sessionType == 'focus' || sessionType == 'manual';

  Map<String, Object?> toMap() => {
        'id': id,
        'node_id': nodeId,
        'course_id': courseId,
        'session_type': sessionType,
        'started_at': startedAt,
        'ended_at': endedAt,
        'active_seconds': activeSeconds,
        'paused_seconds': pausedSeconds,
        'planned_seconds': plannedSeconds,
        'completed': completed ? 1 : 0,
        'note': note,
        'created_at': createdAt,
      };

  factory StudySession.fromMap(Map<String, Object?> map) => StudySession(
        id: map['id'] as String,
        nodeId: map['node_id'] as String?,
        courseId: map['course_id'] as String?,
        sessionType: map['session_type'] as String? ?? 'pomodoro',
        startedAt: map['started_at'] as String? ?? '',
        endedAt: map['ended_at'] as String?,
        activeSeconds: (map['active_seconds'] as num?)?.toInt() ?? 0,
        pausedSeconds: (map['paused_seconds'] as num?)?.toInt() ?? 0,
        plannedSeconds: (map['planned_seconds'] as num?)?.toInt(),
        completed: (map['completed'] as num?)?.toInt() == 1,
        note: map['note'] as String?,
        createdAt: map['created_at'] as String? ?? '',
      );
}
