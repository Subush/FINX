import 'dart:io';

import 'package:finx/data/db/app_database.dart';
import 'package:finx/data/db/schema_sql.dart';
import 'package:finx/data/models/attachment_item.dart';
import 'package:finx/data/repositories/practical_repository.dart';
import 'package:finx/data/repositories/question_repository.dart';
import 'package:finx/data/repositories/syllabus_repository.dart';
import 'package:finx/data/repositories/vault_repository.dart';
import 'package:finx/data/services/local_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<Database> openV2TestDb() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: 2,
        onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: (d, _) async {
          final batch = d.batch();
          for (final sql in SchemaSql.createStatements) {
            batch.execute(sql);
          }
          await batch.commit(noResult: true);
        },
      ),
    );
    AppDatabase.instance.overrideForTest(db);
    return db;
  }

  test(
    'Attachment soft delete, restore, and permanent delete clean up tags',
    () async {
      final db = await openV2TestDb();
      final vaultRepo = VaultRepository();
      final syllabusRepo = SyllabusRepository();
      final tag = await syllabusRepo.createTag('Histology');

      final att = AttachmentItem(
        id: 'att_test_1',
        fileName: 'slide.png',
        localPath: '/tmp/nonexistent_finx_slide.png',
        vaultRelPath: 'General/slide.png',
        mimeType: 'image/png',
        fileSize: 42,
        sha256: 'abc123',
        category: 'photo',
        createdAt: '2026-01-01T00:00:00Z',
        updatedAt: '2026-01-01T00:00:00Z',
      );
      await vaultRepo.insertAttachment(att, enqueueSync: false);
      await syllabusRepo.setEntityTag(tag.id, 'attachment', att.id, true);

      await vaultRepo.softDeleteAttachment(att.id);
      expect((await vaultRepo.getAllAttachments()).length, 0);
      expect((await vaultRepo.getDeletedAttachments()).map((a) => a.id), [
        att.id,
      ]);

      await vaultRepo.restoreAttachment(att.id);
      expect((await vaultRepo.getAllAttachments()).map((a) => a.id), [att.id]);
      expect((await vaultRepo.getDeletedAttachments()).length, 0);

      await vaultRepo.permanentlyDeleteAttachment(att.id);
      expect((await vaultRepo.getAllAttachments()).length, 0);
      final orphanedTags = await db.query(
        'entity_tags',
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['attachment', att.id],
      );
      expect(orphanedTags, isEmpty);
    },
  );

  test(
    'Permanent deletes remove orphaned entity_tags and checklists',
    () async {
      final db = await openV2TestDb();
      final syllabusRepo = SyllabusRepository();
      final pracRepo = PracticalRepository();
      final vaultRepo = VaultRepository();
      final qRepo = QuestionRepository();

      final tag = await syllabusRepo.createTag('HighYield');
      final node = await syllabusRepo.createNode(
        parentId: null,
        nodeType: 'topic',
        title: 'Brachial plexus',
      );
      await syllabusRepo.addChecklistItem(nodeId: node.id, text: 'Roots');
      await syllabusRepo.setEntityTag(tag.id, 'node', node.id, true);
      await qRepo.createQuestion(
        collectionType: 'user_created',
        questionFormat: 'short_note',
        questionText: 'Erb palsy?',
        linkedNodeIds: [node.id],
      );

      await syllabusRepo.permanentlyDeleteNode(node.id);
      expect(
        await db.query(
          'entity_tags',
          where: 'entity_type = ? AND entity_id = ?',
          whereArgs: ['node', node.id],
        ),
        isEmpty,
      );
      expect(
        await db.query(
          'checklists',
          where: 'node_id = ?',
          whereArgs: [node.id],
        ),
        isEmpty,
      );
      expect(
        await db.query(
          'question_node_links',
          where: 'node_id = ?',
          whereArgs: [node.id],
        ),
        isEmpty,
      );

      final prac = await pracRepo.createItem(
        subject: 'Anatomy',
        category: 'Slide',
        title: 'Trachea',
      );
      await syllabusRepo.addChecklistItem(
        practicalId: prac.id,
        text: 'Hyaline cartilage',
      );
      await syllabusRepo.setEntityTag(tag.id, 'practical', prac.id, true);
      await pracRepo.permanentlyDelete(prac.id);
      expect(
        await db.query(
          'entity_tags',
          where: 'entity_type = ? AND entity_id = ?',
          whereArgs: ['practical', prac.id],
        ),
        isEmpty,
      );
      expect(
        await db.query(
          'checklists',
          where: 'practical_id = ?',
          whereArgs: [prac.id],
        ),
        isEmpty,
      );

      final note = await vaultRepo.createNote(title: 'Temp note');
      await syllabusRepo.setEntityTag(tag.id, 'note', note.id, true);
      await vaultRepo.permanentlyDeleteNote(note.id);
      expect(
        await db.query(
          'entity_tags',
          where: 'entity_type = ? AND entity_id = ?',
          whereArgs: ['note', note.id],
        ),
        isEmpty,
      );
    },
  );

  test(
    'QuestionRepository.updateStatus preserves last_attempted_at on reset',
    () async {
      await openV2TestDb();
      final qRepo = QuestionRepository();
      final q = await qRepo.createQuestion(
        collectionType: 'user_created',
        questionFormat: 'short_answer',
        questionText: 'Define preload.',
      );

      await qRepo.updateStatus(q.id, 'attempted');
      final afterAttempt = (await qRepo.getAllQuestions()).first;
      expect(afterAttempt.status, 'attempted');
      expect(afterAttempt.lastAttemptedAt, isNotNull);
      expect(afterAttempt.attemptCount, 1);

      await qRepo.updateStatus(q.id, 'not_attempted');
      final afterReset = (await qRepo.getAllQuestions()).first;
      expect(afterReset.status, 'not_attempted');
      expect(afterReset.lastAttemptedAt, afterAttempt.lastAttemptedAt);
      expect(afterReset.attemptCount, 1);
    },
  );

  test(
    'LocalStorageService.computeSha256 matches deterministic digest',
    () async {
      final tmp = await Directory.systemTemp.createTemp('finx_sha_test_');
      try {
        final f = File('${tmp.path}/sample.txt');
        await f.writeAsString('FINX');
        final digest = await LocalStorageService.instance.computeSha256(f.path);
        expect(digest.length, 64);
        final digest2 = await LocalStorageService.instance.computeSha256(
          f.path,
        );
        expect(digest2, digest);
      } finally {
        await tmp.delete(recursive: true);
      }
    },
  );
}
