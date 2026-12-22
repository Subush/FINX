import 'package:sqflite/sqflite.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/id_generator.dart';
import '../db/app_database.dart';
import '../models/attachment_item.dart';
import '../models/study_note.dart';
import '../models/sync_queue_item.dart';

class VaultRepository {
  Future<Database> get _db => AppDatabase.instance.database;

  // Notes
  Future<List<StudyNote>> getAllNotes({
    String? nodeId,
    String? questionId,
    String? practicalId,
  }) async {
    final db = await _db;
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (nodeId != null) {
      where.add('node_id = ?');
      args.add(nodeId);
    }
    if (questionId != null) {
      where.add('question_id = ?');
      args.add(questionId);
    }
    if (practicalId != null) {
      where.add('practical_id = ?');
      args.add(practicalId);
    }
    final rows = await db.query(
      'notes',
      where: where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'updated_at DESC',
    );
    return rows.map(StudyNote.fromMap).toList();
  }

  Future<List<StudyNote>> getDeletedNotes() async {
    final db = await _db;
    final rows = await db.query(
      'notes',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    return rows.map(StudyNote.fromMap).toList();
  }

  Future<StudyNote> createNote({
    String? nodeId,
    String? questionId,
    String? practicalId,
    required String title,
    String content = '',
    String noteType = 'note',
    String? strokesJson,
  }) async {
    final db = await _db;
    final now = Formatters.nowIso();
    final note = StudyNote(
      id: IdGen.next('note'),
      nodeId: nodeId,
      questionId: questionId,
      practicalId: practicalId,
      title: title.trim().isEmpty ? 'Untitled note' : title.trim(),
      content: content,
      noteType: noteType,
      strokesJson: strokesJson,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert('notes', note.toMap());
    return note;
  }

  Future<void> updateNote(StudyNote note) async {
    final db = await _db;
    await db.update(
      'notes',
      note.copyWith(updatedAt: Formatters.nowIso()).toMap(),
      where: 'id = ?',
      whereArgs: [note.id],
    );
  }

  Future<void> softDeleteNote(String id) async {
    final db = await _db;
    final now = Formatters.nowIso();
    await db.update(
      'notes',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> restoreNote(String id) async {
    final db = await _db;
    await db.update(
      'notes',
      {'deleted_at': null, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> permanentlyDeleteNote(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        'entity_tags',
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['note', id],
      );
      await txn.delete('notes', where: 'id = ?', whereArgs: [id]);
    });
  }

  // Attachments
  Future<List<AttachmentItem>> getAllAttachments({
    String? nodeId,
    String? questionId,
    String? practicalId,
  }) async {
    final db = await _db;
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (nodeId != null) {
      where.add('node_id = ?');
      args.add(nodeId);
    }
    if (questionId != null) {
      where.add('question_id = ?');
      args.add(questionId);
    }
    if (practicalId != null) {
      where.add('practical_id = ?');
      args.add(practicalId);
    }
    final rows = await db.query(
      'attachments',
      where: where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'created_at DESC',
    );
    return rows.map(AttachmentItem.fromMap).toList();
  }

  Future<AttachmentItem?> findBySha256(String sha256) async {
    final db = await _db;
    final rows = await db.query(
      'attachments',
      where: 'sha256 = ? AND deleted_at IS NULL',
      whereArgs: [sha256],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AttachmentItem.fromMap(rows.first);
  }

  Future<AttachmentItem> insertAttachment(
    AttachmentItem item, {
    bool enqueueSync = true,
  }) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.insert('attachments', item.toMap());
      if (enqueueSync) {
        final now = Formatters.nowIso();
        await txn.insert(
          'sync_queue',
          SyncQueueItem(
            id: IdGen.next('sync'),
            entityType: 'attachment',
            entityId: item.id,
            action: 'upload',
            localPath: item.localPath,
            driveRelPath: item.vaultRelPath,
            sha256: item.sha256,
            status: 'pending',
            createdAt: now,
            updatedAt: now,
          ).toMap(),
        );
      }
    });
    return item;
  }

  Future<void> updateAttachment(
    AttachmentItem item, {
    bool enqueueSync = false,
  }) async {
    final db = await _db;
    final updated = item.copyWith(updatedAt: Formatters.nowIso());
    await db.transaction((txn) async {
      await txn.update(
        'attachments',
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [item.id],
      );
      if (enqueueSync) {
        final now = Formatters.nowIso();
        await txn.insert(
          'sync_queue',
          SyncQueueItem(
            id: IdGen.next('sync'),
            entityType: 'attachment',
            entityId: updated.id,
            action: 'upload',
            localPath: updated.localPath,
            driveRelPath: updated.vaultRelPath,
            sha256: updated.sha256,
            status: 'pending',
            createdAt: now,
            updatedAt: now,
          ).toMap(),
        );
      }
    });
  }

  Future<void> updateAttachmentSync({
    required String id,
    required String syncStatus,
    String? driveFileId,
  }) async {
    final db = await _db;
    await db.update(
      'attachments',
      {
        'sync_status': syncStatus,
        'drive_file_id': ?driveFileId,
        'updated_at': Formatters.nowIso(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> softDeleteAttachment(String id) async {
    final db = await _db;
    final now = Formatters.nowIso();
    await db.update(
      'attachments',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<AttachmentItem>> getDeletedAttachments() async {
    final db = await _db;
    final rows = await db.query(
      'attachments',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    return rows.map(AttachmentItem.fromMap).toList();
  }

  Future<void> restoreAttachment(String id) async {
    final db = await _db;
    await db.update(
      'attachments',
      {'deleted_at': null, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> permanentlyDeleteAttachment(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        'entity_tags',
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['attachment', id],
      );
      await txn.delete('attachments', where: 'id = ?', whereArgs: [id]);
    });
  }

  // Sync queue
  Future<List<SyncQueueItem>> getPendingSyncItems() async {
    final db = await _db;
    final rows = await db.query(
      'sync_queue',
      where: "status IN ('pending', 'failed', 'conflict')",
      orderBy: 'created_at ASC',
    );
    return rows.map(SyncQueueItem.fromMap).toList();
  }

  Future<List<SyncQueueItem>> getAllSyncItems() async {
    final db = await _db;
    final rows = await db.query(
      'sync_queue',
      orderBy: 'updated_at DESC',
      limit: 100,
    );
    return rows.map(SyncQueueItem.fromMap).toList();
  }

  Future<void> updateSyncQueueItem({
    required String id,
    required String status,
    int? retryCount,
    String? lastError,
    String? conflictDriveFileId,
  }) async {
    final db = await _db;
    await db.update(
      'sync_queue',
      {
        'status': status,
        'retry_count': ?retryCount,
        'last_error': lastError,
        'conflict_drive_file_id': ?conflictDriveFileId,
        'updated_at': Formatters.nowIso(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> enqueueBackupUpload({
    required String localPath,
    required String driveRelPath,
    required String sha256,
  }) async {
    final db = await _db;
    final now = Formatters.nowIso();
    await db.insert(
      'sync_queue',
      SyncQueueItem(
        id: IdGen.next('sync'),
        entityType: 'backup',
        entityId: IdGen.next('bkp'),
        action: 'upload',
        localPath: localPath,
        driveRelPath: driveRelPath,
        sha256: sha256,
        status: 'pending',
        createdAt: now,
        updatedAt: now,
      ).toMap(),
    );
  }

  Future<void> setMeta(String key, String value) async {
    final db = await _db;
    await db.insert('app_meta', {
      'key': key,
      'value': value,
      'updated_at': Formatters.nowIso(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> getMeta(String key) async {
    final db = await _db;
    final rows = await db.query(
      'app_meta',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }
}
