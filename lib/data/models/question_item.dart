import 'dart:convert';

class QuestionItem {
  final String id;
  final String collectionType; // actual_pyq | grouped_pyq_pattern | user_created | practice_question
  final String questionFormat; // short_answer | short_note | long_question | viva | spotter | diagram_label | matching | ordering
  final String? programme;
  final String? systemOrUnit;
  final String? sectionHeading;
  final String questionText;
  final String? evidenceText;
  final List<String> years;
  final bool yearUncertain;
  final double? marks; // never fabricated
  final String? priority; // A+ | A | B | C
  final String? studyDirection;
  final String? userAnswer;
  final String status; // not_attempted | attempted | needs_improvement | revised | completed
  final bool isOriginalSource;
  final bool isBookmarked;
  final bool isArchived;
  final String? deletedAt;
  final String? sourceFile;
  final int? sourceLine;
  final List<String> flags;
  final int attemptCount;
  final String? lastAttemptedAt;
  final String? nextRevisionAt;
  final int revisionCount;
  final String createdAt;
  final String updatedAt;
  final List<String> linkedNodeIds;

  const QuestionItem({
    required this.id,
    required this.collectionType,
    this.questionFormat = 'short_note',
    this.programme,
    this.systemOrUnit,
    this.sectionHeading,
    required this.questionText,
    this.evidenceText,
    this.years = const [],
    this.yearUncertain = false,
    this.marks,
    this.priority,
    this.studyDirection,
    this.userAnswer,
    this.status = 'not_attempted',
    this.isOriginalSource = false,
    this.isBookmarked = false,
    this.isArchived = false,
    this.deletedAt,
    this.sourceFile,
    this.sourceLine,
    this.flags = const [],
    this.attemptCount = 0,
    this.lastAttemptedAt,
    this.nextRevisionAt,
    this.revisionCount = 0,
    required this.createdAt,
    required this.updatedAt,
    this.linkedNodeIds = const [],
  });

  bool get isCompleted => status == 'completed';
  bool get isDeleted => deletedAt != null;

  QuestionItem copyWith({
    String? collectionType,
    String? questionFormat,
    String? programme,
    bool clearProgramme = false,
    String? systemOrUnit,
    bool clearSystemOrUnit = false,
    String? sectionHeading,
    bool clearSectionHeading = false,
    String? questionText,
    String? evidenceText,
    bool clearEvidenceText = false,
    List<String>? years,
    bool? yearUncertain,
    double? marks,
    bool clearMarks = false,
    String? priority,
    bool clearPriority = false,
    String? studyDirection,
    bool clearStudyDirection = false,
    String? userAnswer,
    bool clearUserAnswer = false,
    String? status,
    bool? isBookmarked,
    bool? isArchived,
    String? deletedAt,
    bool clearDeletedAt = false,
    List<String>? flags,
    int? attemptCount,
    String? lastAttemptedAt,
    String? nextRevisionAt,
    bool clearNextRevisionAt = false,
    int? revisionCount,
    String? updatedAt,
    List<String>? linkedNodeIds,
  }) {
    return QuestionItem(
      id: id,
      collectionType: collectionType ?? this.collectionType,
      questionFormat: questionFormat ?? this.questionFormat,
      programme: clearProgramme ? null : (programme ?? this.programme),
      systemOrUnit: clearSystemOrUnit ? null : (systemOrUnit ?? this.systemOrUnit),
      sectionHeading: clearSectionHeading ? null : (sectionHeading ?? this.sectionHeading),
      questionText: questionText ?? this.questionText,
      evidenceText: clearEvidenceText ? null : (evidenceText ?? this.evidenceText),
      years: years ?? this.years,
      yearUncertain: yearUncertain ?? this.yearUncertain,
      marks: clearMarks ? null : (marks ?? this.marks),
      priority: clearPriority ? null : (priority ?? this.priority),
      studyDirection: clearStudyDirection ? null : (studyDirection ?? this.studyDirection),
      userAnswer: clearUserAnswer ? null : (userAnswer ?? this.userAnswer),
      status: status ?? this.status,
      isOriginalSource: isOriginalSource,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      isArchived: isArchived ?? this.isArchived,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      sourceFile: sourceFile,
      sourceLine: sourceLine,
      flags: flags ?? this.flags,
      attemptCount: attemptCount ?? this.attemptCount,
      lastAttemptedAt: lastAttemptedAt ?? this.lastAttemptedAt,
      nextRevisionAt: clearNextRevisionAt ? null : (nextRevisionAt ?? this.nextRevisionAt),
      revisionCount: revisionCount ?? this.revisionCount,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      linkedNodeIds: linkedNodeIds ?? this.linkedNodeIds,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'collection_type': collectionType,
        'question_format': questionFormat,
        'programme': programme,
        'system_or_unit': systemOrUnit,
        'section_heading': sectionHeading,
        'question_text': questionText,
        'evidence_text': evidenceText,
        'years_json': jsonEncode(years),
        'year_uncertain': yearUncertain ? 1 : 0,
        'marks': marks,
        'priority': priority,
        'study_direction': studyDirection,
        'user_answer': userAnswer,
        'status': status,
        'is_original_source': isOriginalSource ? 1 : 0,
        'is_bookmarked': isBookmarked ? 1 : 0,
        'is_archived': isArchived ? 1 : 0,
        'deleted_at': deletedAt,
        'source_file': sourceFile,
        'source_line': sourceLine,
        'flags_json': jsonEncode(flags),
        'attempt_count': attemptCount,
        'last_attempted_at': lastAttemptedAt,
        'next_revision_at': nextRevisionAt,
        'revision_count': revisionCount,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory QuestionItem.fromMap(Map<String, Object?> map, {List<String> linkedNodeIds = const []}) {
    List<String> decodeStrList(Object? raw) {
      if (raw is! String || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded.map((e) => e.toString()).toList() : const [];
    }

    return QuestionItem(
      id: map['id'] as String,
      collectionType: map['collection_type'] as String? ?? 'grouped_pyq_pattern',
      questionFormat: map['question_format'] as String? ?? 'short_note',
      programme: map['programme'] as String?,
      systemOrUnit: map['system_or_unit'] as String?,
      sectionHeading: map['section_heading'] as String?,
      questionText: map['question_text'] as String? ?? '',
      evidenceText: map['evidence_text'] as String?,
      years: decodeStrList(map['years_json']),
      yearUncertain: (map['year_uncertain'] as num?)?.toInt() == 1,
      marks: (map['marks'] as num?)?.toDouble(),
      priority: map['priority'] as String?,
      studyDirection: map['study_direction'] as String?,
      userAnswer: map['user_answer'] as String?,
      status: map['status'] as String? ?? 'not_attempted',
      isOriginalSource: (map['is_original_source'] as num?)?.toInt() == 1,
      isBookmarked: (map['is_bookmarked'] as num?)?.toInt() == 1,
      isArchived: (map['is_archived'] as num?)?.toInt() == 1,
      deletedAt: map['deleted_at'] as String?,
      sourceFile: map['source_file'] as String?,
      sourceLine: (map['source_line'] as num?)?.toInt(),
      flags: decodeStrList(map['flags_json']),
      attemptCount: (map['attempt_count'] as num?)?.toInt() ?? 0,
      lastAttemptedAt: map['last_attempted_at'] as String?,
      nextRevisionAt: map['next_revision_at'] as String?,
      revisionCount: (map['revision_count'] as num?)?.toInt() ?? 0,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      linkedNodeIds: linkedNodeIds,
    );
  }
}
