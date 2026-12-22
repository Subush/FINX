class AttachmentItem {
  final String id;
  final String? nodeId;
  final String? questionId;
  final String? practicalId;
  final String? noteId;
  final String fileName;
  final String localPath;
  final String vaultRelPath;
  final String mimeType;
  final int fileSize;
  final String sha256;
  final String category; // photo | pdf | document | handwritten_export | answer_photo
  final String? driveFileId;
  final String syncStatus; // local_only | pending | synced | conflict | error
  final String? deletedAt;
  final String createdAt;
  final String updatedAt;

  const AttachmentItem({
    required this.id,
    this.nodeId,
    this.questionId,
    this.practicalId,
    this.noteId,
    required this.fileName,
    required this.localPath,
    required this.vaultRelPath,
    required this.mimeType,
    this.fileSize = 0,
    required this.sha256,
    this.category = 'document',
    this.driveFileId,
    this.syncStatus = 'local_only',
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isImage => mimeType.startsWith('image/');
  bool get isPdf => mimeType == 'application/pdf' || fileName.toLowerCase().endsWith('.pdf');

  AttachmentItem copyWith({
    String? nodeId,
    bool clearNodeId = false,
    String? noteId,
    bool clearNoteId = false,
    String? fileName,
    String? localPath,
    String? vaultRelPath,
    String? mimeType,
    int? fileSize,
    String? sha256,
    String? category,
    String? driveFileId,
    String? syncStatus,
    String? deletedAt,
    bool clearDeletedAt = false,
    String? updatedAt,
  }) =>
      AttachmentItem(
        id: id,
        nodeId: clearNodeId ? null : (nodeId ?? this.nodeId),
        questionId: questionId,
        practicalId: practicalId,
        noteId: clearNoteId ? null : (noteId ?? this.noteId),
        fileName: fileName ?? this.fileName,
        localPath: localPath ?? this.localPath,
        vaultRelPath: vaultRelPath ?? this.vaultRelPath,
        mimeType: mimeType ?? this.mimeType,
        fileSize: fileSize ?? this.fileSize,
        sha256: sha256 ?? this.sha256,
        category: category ?? this.category,
        driveFileId: driveFileId ?? this.driveFileId,
        syncStatus: syncStatus ?? this.syncStatus,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'node_id': nodeId,
        'question_id': questionId,
        'practical_id': practicalId,
        'note_id': noteId,
        'file_name': fileName,
        'local_path': localPath,
        'vault_rel_path': vaultRelPath,
        'mime_type': mimeType,
        'file_size': fileSize,
        'sha256': sha256,
        'category': category,
        'drive_file_id': driveFileId,
        'sync_status': syncStatus,
        'deleted_at': deletedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory AttachmentItem.fromMap(Map<String, Object?> map) => AttachmentItem(
        id: map['id'] as String,
        nodeId: map['node_id'] as String?,
        questionId: map['question_id'] as String?,
        practicalId: map['practical_id'] as String?,
        noteId: map['note_id'] as String?,
        fileName: map['file_name'] as String? ?? '',
        localPath: map['local_path'] as String? ?? '',
        vaultRelPath: map['vault_rel_path'] as String? ?? '',
        mimeType: map['mime_type'] as String? ?? 'application/octet-stream',
        fileSize: (map['file_size'] as num?)?.toInt() ?? 0,
        sha256: map['sha256'] as String? ?? '',
        category: map['category'] as String? ?? 'document',
        driveFileId: map['drive_file_id'] as String?,
        syncStatus: map['sync_status'] as String? ?? 'local_only',
        deletedAt: map['deleted_at'] as String?,
        createdAt: map['created_at'] as String? ?? '',
        updatedAt: map['updated_at'] as String? ?? '',
      );
}
