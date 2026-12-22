class SyncQueueItem {
  final String id;
  final String entityType; // attachment | backup | note_export
  final String entityId;
  final String action; // upload | update | delete
  final String? localPath;
  final String driveRelPath;
  final String? sha256;
  final String status; // pending | in_progress | synced | conflict | failed
  final int retryCount;
  final String? lastError;
  final String? conflictDriveFileId;
  final String createdAt;
  final String updatedAt;

  const SyncQueueItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.action,
    this.localPath,
    required this.driveRelPath,
    this.sha256,
    this.status = 'pending',
    this.retryCount = 0,
    this.lastError,
    this.conflictDriveFileId,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'entity_type': entityType,
        'entity_id': entityId,
        'action': action,
        'local_path': localPath,
        'drive_rel_path': driveRelPath,
        'sha256': sha256,
        'status': status,
        'retry_count': retryCount,
        'last_error': lastError,
        'conflict_drive_file_id': conflictDriveFileId,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory SyncQueueItem.fromMap(Map<String, Object?> map) => SyncQueueItem(
        id: map['id'] as String,
        entityType: map['entity_type'] as String? ?? 'attachment',
        entityId: map['entity_id'] as String? ?? '',
        action: map['action'] as String? ?? 'upload',
        localPath: map['local_path'] as String?,
        driveRelPath: map['drive_rel_path'] as String? ?? '',
        sha256: map['sha256'] as String?,
        status: map['status'] as String? ?? 'pending',
        retryCount: (map['retry_count'] as num?)?.toInt() ?? 0,
        lastError: map['last_error'] as String?,
        conflictDriveFileId: map['conflict_drive_file_id'] as String?,
        createdAt: map['created_at'] as String? ?? '',
        updatedAt: map['updated_at'] as String? ?? '',
      );
}
