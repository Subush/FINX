import 'dart:convert';

class PracticalStationGroup {
  final String id;
  final String subject;
  final String groupName;
  final String? checklistText;
  final int orderIndex;
  final bool isOriginalSource;
  final int? sourceLine;
  final String? deletedAt;
  final String createdAt;
  final String updatedAt;

  const PracticalStationGroup({
    required this.id,
    required this.subject,
    required this.groupName,
    this.checklistText,
    this.orderIndex = 0,
    this.isOriginalSource = false,
    this.sourceLine,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'subject': subject,
        'group_name': groupName,
        'checklist_text': checklistText,
        'order_index': orderIndex,
        'is_original_source': isOriginalSource ? 1 : 0,
        'source_line': sourceLine,
        'deleted_at': deletedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory PracticalStationGroup.fromMap(Map<String, Object?> map) => PracticalStationGroup(
        id: map['id'] as String,
        subject: map['subject'] as String? ?? '',
        groupName: map['group_name'] as String? ?? '',
        checklistText: map['checklist_text'] as String?,
        orderIndex: (map['order_index'] as num?)?.toInt() ?? 0,
        isOriginalSource: (map['is_original_source'] as num?)?.toInt() == 1,
        sourceLine: (map['source_line'] as num?)?.toInt(),
        deletedAt: map['deleted_at'] as String?,
        createdAt: map['created_at'] as String? ?? '',
        updatedAt: map['updated_at'] as String? ?? '',
      );
}

class PracticalItem {
  final String id;
  final String? nodeId;
  final String subject;
  final String category;
  final String title;
  final List<String> sourceChecklist;
  final String? userNotes;
  final String? priority;
  final String? relatedPyqEvidence;
  final List<String> relatedPyqYears;
  final String? qualification;
  final String status; // not_studied | identified | features_revised | viva_practised | completed
  final bool isOriginalSource;
  final bool isBookmarked;
  final bool isArchived;
  final String? deletedAt;
  final String? sourceRef;
  final String? sourceFile;
  final int? sourceLine;
  final List<String> flags;
  final Map<String, dynamic> meta;
  final String createdAt;
  final String updatedAt;

  const PracticalItem({
    required this.id,
    this.nodeId,
    required this.subject,
    required this.category,
    required this.title,
    this.sourceChecklist = const [],
    this.userNotes,
    this.priority,
    this.relatedPyqEvidence,
    this.relatedPyqYears = const [],
    this.qualification,
    this.status = 'not_studied',
    this.isOriginalSource = false,
    this.isBookmarked = false,
    this.isArchived = false,
    this.deletedAt,
    this.sourceRef,
    this.sourceFile,
    this.sourceLine,
    this.flags = const [],
    this.meta = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isCompleted => status == 'completed';
  bool get isDeleted => deletedAt != null;

  PracticalItem copyWith({
    String? nodeId,
    String? subject,
    String? category,
    String? title,
    List<String>? sourceChecklist,
    String? userNotes,
    String? priority,
    bool clearPriority = false,
    String? status,
    bool? isBookmarked,
    bool? isArchived,
    String? deletedAt,
    bool clearDeletedAt = false,
    String? updatedAt,
  }) {
    return PracticalItem(
      id: id,
      nodeId: nodeId ?? this.nodeId,
      subject: subject ?? this.subject,
      category: category ?? this.category,
      title: title ?? this.title,
      sourceChecklist: sourceChecklist ?? this.sourceChecklist,
      userNotes: userNotes ?? this.userNotes,
      priority: clearPriority ? null : (priority ?? this.priority),
      relatedPyqEvidence: relatedPyqEvidence,
      relatedPyqYears: relatedPyqYears,
      qualification: qualification,
      status: status ?? this.status,
      isOriginalSource: isOriginalSource,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      isArchived: isArchived ?? this.isArchived,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      sourceRef: sourceRef,
      sourceFile: sourceFile,
      sourceLine: sourceLine,
      flags: flags,
      meta: meta,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'node_id': nodeId,
        'subject': subject,
        'category': category,
        'title': title,
        'source_checklist_json': jsonEncode(sourceChecklist),
        'user_notes': userNotes,
        'priority': priority,
        'related_pyq_evidence': relatedPyqEvidence,
        'related_pyq_years_json': jsonEncode(relatedPyqYears),
        'qualification': qualification,
        'status': status,
        'is_original_source': isOriginalSource ? 1 : 0,
        'is_bookmarked': isBookmarked ? 1 : 0,
        'is_archived': isArchived ? 1 : 0,
        'deleted_at': deletedAt,
        'source_ref': sourceRef,
        'source_file': sourceFile,
        'source_line': sourceLine,
        'flags_json': jsonEncode(flags),
        'meta_json': jsonEncode(meta),
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory PracticalItem.fromMap(Map<String, Object?> map) {
    List<String> decodeList(Object? raw) {
      if (raw is! String || raw.isEmpty) return const [];
      final d = jsonDecode(raw);
      return d is List ? d.map((e) => e.toString()).toList() : const [];
    }

    Map<String, dynamic> decodeMap(Object? raw) {
      if (raw is! String || raw.isEmpty) return const {};
      final d = jsonDecode(raw);
      return d is Map<String, dynamic> ? d : const {};
    }

    return PracticalItem(
      id: map['id'] as String,
      nodeId: map['node_id'] as String?,
      subject: map['subject'] as String? ?? '',
      category: map['category'] as String? ?? '',
      title: map['title'] as String? ?? '',
      sourceChecklist: decodeList(map['source_checklist_json']),
      userNotes: map['user_notes'] as String?,
      priority: map['priority'] as String?,
      relatedPyqEvidence: map['related_pyq_evidence'] as String?,
      relatedPyqYears: decodeList(map['related_pyq_years_json']),
      qualification: map['qualification'] as String?,
      status: map['status'] as String? ?? 'not_studied',
      isOriginalSource: (map['is_original_source'] as num?)?.toInt() == 1,
      isBookmarked: (map['is_bookmarked'] as num?)?.toInt() == 1,
      isArchived: (map['is_archived'] as num?)?.toInt() == 1,
      deletedAt: map['deleted_at'] as String?,
      sourceRef: map['source_ref'] as String?,
      sourceFile: map['source_file'] as String?,
      sourceLine: (map['source_line'] as num?)?.toInt(),
      flags: decodeList(map['flags_json']),
      meta: decodeMap(map['meta_json']),
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }
}
