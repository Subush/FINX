import 'dart:convert';

class HierarchyNode {
  final String id;
  final String? parentId;
  final String nodeType;
  final String title;
  final String? description;
  final int orderIndex;
  final String? priority;
  final String status;
  final bool isOriginalSource;
  final bool isBookmarked;
  final bool isArchived;
  final String? deletedAt;
  final String? sourceFile;
  final int? sourceLineStart;
  final int? sourceLineEnd;
  final String? qualification;
  final List<String> flags;
  final Map<String, dynamic> meta;
  final Map<String, dynamic> customFields;
  final String? lastStudiedAt;
  final String? lastOpenedAt;
  final String? nextRevisionAt;
  final int revisionCount;
  final String createdAt;
  final String updatedAt;

  const HierarchyNode({
    required this.id,
    this.parentId,
    required this.nodeType,
    required this.title,
    this.description,
    this.orderIndex = 0,
    this.priority,
    this.status = 'not_started',
    this.isOriginalSource = false,
    this.isBookmarked = false,
    this.isArchived = false,
    this.deletedAt,
    this.sourceFile,
    this.sourceLineStart,
    this.sourceLineEnd,
    this.qualification,
    this.flags = const [],
    this.meta = const {},
    this.customFields = const {},
    this.lastStudiedAt,
    this.lastOpenedAt,
    this.nextRevisionAt,
    this.revisionCount = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isDeleted => deletedAt != null;
  bool get isCompleted => status == 'completed';
  bool get hasBoundaryFlag => flags.contains('source_boundary_note');

  HierarchyNode copyWith({
    String? id,
    String? parentId,
    bool clearParent = false,
    String? nodeType,
    String? title,
    String? description,
    bool clearDescription = false,
    int? orderIndex,
    String? priority,
    bool clearPriority = false,
    String? status,
    bool? isOriginalSource,
    bool? isBookmarked,
    bool? isArchived,
    String? deletedAt,
    bool clearDeletedAt = false,
    String? sourceFile,
    int? sourceLineStart,
    int? sourceLineEnd,
    String? qualification,
    List<String>? flags,
    Map<String, dynamic>? meta,
    Map<String, dynamic>? customFields,
    String? lastStudiedAt,
    String? lastOpenedAt,
    String? nextRevisionAt,
    bool clearNextRevision = false,
    int? revisionCount,
    String? createdAt,
    String? updatedAt,
  }) {
    return HierarchyNode(
      id: id ?? this.id,
      parentId: clearParent ? null : (parentId ?? this.parentId),
      nodeType: nodeType ?? this.nodeType,
      title: title ?? this.title,
      description: clearDescription ? null : (description ?? this.description),
      orderIndex: orderIndex ?? this.orderIndex,
      priority: clearPriority ? null : (priority ?? this.priority),
      status: status ?? this.status,
      isOriginalSource: isOriginalSource ?? this.isOriginalSource,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      isArchived: isArchived ?? this.isArchived,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      sourceFile: sourceFile ?? this.sourceFile,
      sourceLineStart: sourceLineStart ?? this.sourceLineStart,
      sourceLineEnd: sourceLineEnd ?? this.sourceLineEnd,
      qualification: qualification ?? this.qualification,
      flags: flags ?? this.flags,
      meta: meta ?? this.meta,
      customFields: customFields ?? this.customFields,
      lastStudiedAt: lastStudiedAt ?? this.lastStudiedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      nextRevisionAt: clearNextRevision ? null : (nextRevisionAt ?? this.nextRevisionAt),
      revisionCount: revisionCount ?? this.revisionCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'parent_id': parentId,
        'node_type': nodeType,
        'title': title,
        'description': description,
        'order_index': orderIndex,
        'priority': priority,
        'status': status,
        'is_original_source': isOriginalSource ? 1 : 0,
        'is_bookmarked': isBookmarked ? 1 : 0,
        'is_archived': isArchived ? 1 : 0,
        'deleted_at': deletedAt,
        'source_file': sourceFile,
        'source_line_start': sourceLineStart,
        'source_line_end': sourceLineEnd,
        'qualification': qualification,
        'flags_json': jsonEncode(flags),
        'meta_json': jsonEncode(meta),
        'custom_fields_json': jsonEncode(customFields),
        'last_studied_at': lastStudiedAt,
        'last_opened_at': lastOpenedAt,
        'next_revision_at': nextRevisionAt,
        'revision_count': revisionCount,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory HierarchyNode.fromMap(Map<String, Object?> map) {
    List<String> decodeFlags(Object? raw) {
      if (raw is! String || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded.map((e) => e.toString()).toList() : const [];
    }

    Map<String, dynamic> decodeObj(Object? raw) {
      if (raw is! String || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    }

    return HierarchyNode(
      id: map['id'] as String,
      parentId: map['parent_id'] as String?,
      nodeType: map['node_type'] as String? ?? 'topic',
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      orderIndex: (map['order_index'] as num?)?.toInt() ?? 0,
      priority: map['priority'] as String?,
      status: map['status'] as String? ?? 'not_started',
      isOriginalSource: (map['is_original_source'] as num?)?.toInt() == 1,
      isBookmarked: (map['is_bookmarked'] as num?)?.toInt() == 1,
      isArchived: (map['is_archived'] as num?)?.toInt() == 1,
      deletedAt: map['deleted_at'] as String?,
      sourceFile: map['source_file'] as String?,
      sourceLineStart: (map['source_line_start'] as num?)?.toInt(),
      sourceLineEnd: (map['source_line_end'] as num?)?.toInt(),
      qualification: map['qualification'] as String?,
      flags: decodeFlags(map['flags_json']),
      meta: decodeObj(map['meta_json']),
      customFields: decodeObj(map['custom_fields_json']),
      lastStudiedAt: map['last_studied_at'] as String?,
      lastOpenedAt: map['last_opened_at'] as String?,
      nextRevisionAt: map['next_revision_at'] as String?,
      revisionCount: (map['revision_count'] as num?)?.toInt() ?? 0,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }
}
