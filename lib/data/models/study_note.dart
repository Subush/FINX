class StudyNote {
  final String id;
  final String? nodeId;
  final String? questionId;
  final String? practicalId;
  final String title;
  final String content;
  final String noteType; // note | answer | handwritten | quick_capture
  final String? strokesJson;
  final bool isBookmarked;
  final String? deletedAt;
  final String createdAt;
  final String updatedAt;

  const StudyNote({
    required this.id,
    this.nodeId,
    this.questionId,
    this.practicalId,
    required this.title,
    this.content = '',
    this.noteType = 'note',
    this.strokesJson,
    this.isBookmarked = false,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  StudyNote copyWith({
    String? nodeId,
    bool clearNodeId = false,
    String? questionId,
    String? practicalId,
    String? title,
    String? content,
    String? noteType,
    String? strokesJson,
    bool? isBookmarked,
    String? deletedAt,
    bool clearDeletedAt = false,
    String? updatedAt,
  }) =>
      StudyNote(
        id: id,
        nodeId: clearNodeId ? null : (nodeId ?? this.nodeId),
        questionId: questionId ?? this.questionId,
        practicalId: practicalId ?? this.practicalId,
        title: title ?? this.title,
        content: content ?? this.content,
        noteType: noteType ?? this.noteType,
        strokesJson: strokesJson ?? this.strokesJson,
        isBookmarked: isBookmarked ?? this.isBookmarked,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'node_id': nodeId,
        'question_id': questionId,
        'practical_id': practicalId,
        'title': title,
        'content': content,
        'note_type': noteType,
        'strokes_json': strokesJson,
        'is_bookmarked': isBookmarked ? 1 : 0,
        'deleted_at': deletedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory StudyNote.fromMap(Map<String, Object?> map) => StudyNote(
        id: map['id'] as String,
        nodeId: map['node_id'] as String?,
        questionId: map['question_id'] as String?,
        practicalId: map['practical_id'] as String?,
        title: map['title'] as String? ?? '',
        content: map['content'] as String? ?? '',
        noteType: map['note_type'] as String? ?? 'note',
        strokesJson: map['strokes_json'] as String?,
        isBookmarked: (map['is_bookmarked'] as num?)?.toInt() == 1,
        deletedAt: map['deleted_at'] as String?,
        createdAt: map['created_at'] as String? ?? '',
        updatedAt: map['updated_at'] as String? ?? '',
      );
}
