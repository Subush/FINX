import 'package:sqflite/sqflite.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/id_generator.dart';
import '../db/app_database.dart';
import '../models/question_item.dart';

class QuestionRepository {
  Future<Database> get _db => AppDatabase.instance.database;

  Future<List<QuestionItem>> getAllQuestions({
    String? collectionType,
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (!includeDeleted) where.add('deleted_at IS NULL');
    if (!includeArchived) where.add('is_archived = 0');
    if (collectionType != null && collectionType.isNotEmpty) {
      where.add('collection_type = ?');
      args.add(collectionType);
    }

    final rows = await db.query(
      'questions',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: '''
        CASE priority
          WHEN 'A+' THEN 1
          WHEN 'A' THEN 2
          WHEN 'B' THEN 3
          WHEN 'C' THEN 4
          ELSE 5
        END ASC,
        created_at ASC
      ''',
    );

    final linkRows = await db.query('question_node_links');
    final linkMap = <String, List<String>>{};
    for (final l in linkRows) {
      linkMap
          .putIfAbsent(l['question_id'] as String, () => [])
          .add(l['node_id'] as String);
    }
    return rows
        .map(
          (r) => QuestionItem.fromMap(
            r,
            linkedNodeIds: linkMap[r['id']] ?? const [],
          ),
        )
        .toList();
  }

  Future<List<QuestionItem>> getQuestionsForNode(String nodeId) async {
    final db = await _db;
    final rows = await db.rawQuery(
      '''
      SELECT q.* FROM questions q
      INNER JOIN question_node_links qnl ON qnl.question_id = q.id
      WHERE qnl.node_id = ? AND q.deleted_at IS NULL AND q.is_archived = 0
      ORDER BY CASE q.priority WHEN 'A+' THEN 1 WHEN 'A' THEN 2 WHEN 'B' THEN 3 WHEN 'C' THEN 4 ELSE 5 END ASC
    ''',
      [nodeId],
    );
    return rows
        .map((r) => QuestionItem.fromMap(r, linkedNodeIds: [nodeId]))
        .toList();
  }

  Future<List<QuestionItem>> getDeletedQuestions() async {
    final db = await _db;
    final rows = await db.query(
      'questions',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    return rows.map((r) => QuestionItem.fromMap(r)).toList();
  }

  Future<QuestionItem> createQuestion({
    required String collectionType,
    required String questionFormat,
    required String questionText,
    String? programme,
    String? systemOrUnit,
    String? sectionHeading,
    String? evidenceText,
    List<String> years = const [],
    bool yearUncertain = false,
    double? marks,
    String? priority,
    String? studyDirection,
    String? userAnswer,
    List<String> flags = const [],
    String? nextRevisionAt,
    int revisionCount = 0,
    List<String> linkedNodeIds = const [],
  }) async {
    final db = await _db;
    final now = Formatters.nowIso();
    final item = QuestionItem(
      id: IdGen.next('q'),
      collectionType: collectionType,
      questionFormat: questionFormat,
      programme: programme,
      systemOrUnit: systemOrUnit,
      sectionHeading: sectionHeading,
      questionText: questionText.trim(),
      evidenceText: evidenceText,
      years: years,
      yearUncertain: yearUncertain,
      marks: marks,
      priority: priority,
      studyDirection: studyDirection,
      userAnswer: userAnswer,
      status: 'not_attempted',
      isOriginalSource: false,
      flags: flags,
      nextRevisionAt: nextRevisionAt,
      revisionCount: revisionCount,
      createdAt: now,
      updatedAt: now,
      linkedNodeIds: linkedNodeIds,
    );
    await db.transaction((txn) async {
      await txn.insert('questions', item.toMap());
      for (final nid in linkedNodeIds) {
        await txn.insert('question_node_links', {
          'question_id': item.id,
          'node_id': nid,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
    return item;
  }

  Future<void> updateQuestion(QuestionItem item) async {
    final db = await _db;
    final updated = item.copyWith(updatedAt: Formatters.nowIso());
    await db.transaction((txn) async {
      await txn.update(
        'questions',
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [item.id],
      );
      await txn.delete(
        'question_node_links',
        where: 'question_id = ?',
        whereArgs: [item.id],
      );
      for (final nid in updated.linkedNodeIds) {
        await txn.insert('question_node_links', {
          'question_id': item.id,
          'node_id': nid,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  Future<void> updateStatus(String questionId, String status) async {
    final db = await _db;
    final now = Formatters.nowIso();
    final isAttempt = status != 'not_attempted';
    if (isAttempt) {
      await db.rawUpdate(
        '''
        UPDATE questions
        SET status = ?,
            attempt_count = attempt_count + 1,
            last_attempted_at = ?,
            updated_at = ?
        WHERE id = ?
      ''',
        [status, now, now, questionId],
      );
    } else {
      await db.update(
        'questions',
        {'status': status, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [questionId],
      );
    }
  }

  Future<void> updateRevision(
    String questionId, {
    required String? nextRevisionAt,
    int? revisionCount,
  }) async {
    final db = await _db;
    final values = <String, Object?>{
      'next_revision_at': nextRevisionAt,
      'updated_at': Formatters.nowIso(),
    };
    if (revisionCount != null) {
      values['revision_count'] = revisionCount;
    }
    await db.update(
      'questions',
      values,
      where: 'id = ?',
      whereArgs: [questionId],
    );
  }

  Future<void> saveUserAnswer(String questionId, String answer) async {
    final db = await _db;
    await db.update(
      'questions',
      {'user_answer': answer, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [questionId],
    );
  }

  Future<void> toggleBookmark(String questionId, bool bookmarked) async {
    final db = await _db;
    await db.update(
      'questions',
      {'is_bookmarked': bookmarked ? 1 : 0, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [questionId],
    );
  }

  Future<void> softDelete(String questionId) async {
    final db = await _db;
    final now = Formatters.nowIso();
    await db.update(
      'questions',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [questionId],
    );
  }

  Future<void> restore(String questionId) async {
    final db = await _db;
    await db.update(
      'questions',
      {'deleted_at': null, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [questionId],
    );
  }

  Future<void> permanentlyDelete(String questionId) async {
    final db = await _db;
    await db.delete('questions', where: 'id = ?', whereArgs: [questionId]);
    await db.delete(
      'question_node_links',
      where: 'question_id = ?',
      whereArgs: [questionId],
    );
    await db.delete(
      'entity_tags',
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: ['question', questionId],
    );
  }

  Future<void> unlinkAllNodes() async {
    final db = await _db;
    await db.delete('question_node_links');
  }

  Future<int> clearAllQuestions({bool permanent = false}) async {
    final db = await _db;
    if (permanent) {
      final count =
          (await db.rawQuery('SELECT COUNT(*) AS c FROM questions')).first['c']
              as int;
      await db.transaction((txn) async {
        await txn.delete('questions');
        await txn.delete('question_node_links');
        await txn.delete(
          'entity_tags',
          where: 'entity_type = ?',
          whereArgs: ['question'],
        );
      });
      return count;
    } else {
      final now = Formatters.nowIso();
      return db.update('questions', {
        'deleted_at': now,
        'updated_at': now,
      }, where: 'deleted_at IS NULL');
    }
  }
}
