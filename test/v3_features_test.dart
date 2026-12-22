import 'dart:convert';
import 'dart:io';

import 'package:finx/data/db/app_database.dart';
import 'package:finx/data/db/schema_sql.dart';
import 'package:finx/data/repositories/question_repository.dart';
import 'package:finx/data/repositories/study_repository.dart';
import 'package:finx/data/repositories/syllabus_repository.dart';
import 'package:finx/data/repositories/vault_repository.dart';
import 'package:finx/data/services/json_schema_service.dart';
import 'package:finx/data/services/notification_service.dart';
import 'package:finx/state/pyq_controller.dart';
import 'package:finx/state/syllabus_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<Database> openV2TestDb() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: (d, _) async {
          final batch = d.batch();
          for (final sql in SchemaSql.createStatements) {
            batch.execute(sql);
          }
          await batch.commit(noResult: true);
        },
        onUpgrade: (d, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await SchemaSql.migrateV1ToV2(d);
          }
        },
      ),
    );
    AppDatabase.instance.overrideForTest(db);
    return db;
  }

  test('SQLite v1 -> v2 migration is non-destructive and idempotent', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (d, _) async {
          // Simulate legacy v1 questions table without next_revision_at / revision_count
          await d.execute('''
            CREATE TABLE questions (
              id TEXT PRIMARY KEY,
              collection_type TEXT NOT NULL,
              question_format TEXT NOT NULL DEFAULT 'short_note',
              programme TEXT,
              system_or_unit TEXT,
              section_heading TEXT,
              question_text TEXT NOT NULL,
              evidence_text TEXT,
              years_json TEXT NOT NULL DEFAULT '[]',
              year_uncertain INTEGER NOT NULL DEFAULT 0,
              marks REAL,
              priority TEXT,
              study_direction TEXT,
              user_answer TEXT,
              status TEXT NOT NULL DEFAULT 'not_attempted',
              is_original_source INTEGER NOT NULL DEFAULT 0,
              is_bookmarked INTEGER NOT NULL DEFAULT 0,
              is_archived INTEGER NOT NULL DEFAULT 0,
              deleted_at TEXT,
              source_file TEXT,
              source_line INTEGER,
              flags_json TEXT NOT NULL DEFAULT '[]',
              attempt_count INTEGER NOT NULL DEFAULT 0,
              last_attempted_at TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
          await d.insert('questions', {
            'id': 'q_legacy_1',
            'collection_type': 'actual_pyq',
            'question_text': 'Legacy question',
            'created_at': '2026-01-01T00:00:00Z',
            'updated_at': '2026-01-01T00:00:00Z',
          });
        },
      ),
    );

    await SchemaSql.migrateV1ToV2(db);
    // Running twice must remain idempotent
    await SchemaSql.migrateV1ToV2(db);

    final rows = await db.query('questions', where: 'id = ?', whereArgs: ['q_legacy_1']);
    expect(rows.length, 1);
    expect(rows.first['question_text'], 'Legacy question');
    expect(rows.first['marks'], isNull);
    expect(rows.first['next_revision_at'], isNull);
    expect(rows.first['revision_count'], 0);
    await db.close();
  });

  test('Optimistic updates never flash loading=true and update progress immediately', () async {
    final db = await openV2TestDb();
    final sCtrl = SyllabusController(SyllabusRepository(), StudyRepository());
    final pCtrl = PyqController(QuestionRepository());
    await sCtrl.loadAll();
    await pCtrl.loadAll();

    var loadingFlippedTrue = false;
    sCtrl.addListener(() {
      if (sCtrl.loading) loadingFlippedTrue = true;
    });
    pCtrl.addListener(() {
      if (pCtrl.loading) loadingFlippedTrue = true;
    });

    final course = await sCtrl.createNode(parentId: null, nodeType: 'course', title: 'MBBS');
    final topic = await sCtrl.createNode(parentId: course.id, nodeType: 'topic', title: 'Inflammation');
    await sCtrl.updateStatus(topic.id, 'completed');
    expect(sCtrl.progressOf(course.id).completed, 1);
    await sCtrl.toggleBookmark(topic.id);
    expect(sCtrl.byId(topic.id)!.isBookmarked, true);

    final q = await pCtrl.createQuestion(
      collectionType: 'actual_pyq',
      questionFormat: 'short_note',
      questionText: 'Define apoptosis',
    );
    await pCtrl.updateStatus(q.id, 'completed');
    expect(pCtrl.overallProgress.completed, 1);
    await pCtrl.toggleBookmark(q.id);
    expect(pCtrl.questions.first.isBookmarked, true);

    expect(loadingFlippedTrue, false);
    await db.close();
  });

  test('Tag CRUD, merge, cached entity_tags, and unused cleanup', () async {
    final db = await openV2TestDb();
    final sCtrl = SyllabusController(SyllabusRepository(), StudyRepository());
    await sCtrl.loadAll();

    final node = await sCtrl.createNode(parentId: null, nodeType: 'topic', title: 'Necrosis');
    final t1 = await sCtrl.createTag('High-yield', colorHex: '#D47676');
    final t2 = await sCtrl.createTag('HY', colorHex: '#64A6AB');
    final unused = await sCtrl.createTag('Unused', colorHex: '#7D8EC7');

    await sCtrl.toggleEntityTag(t1.id, 'node', node.id, attach: true);
    await sCtrl.toggleEntityTag(t2.id, 'node', node.id, attach: true);
    expect(sCtrl.entityHasTagNameMatch('node', node.id, '#high'), true);
    expect(sCtrl.tagUsageCount(unused.id), 0);

    await sCtrl.mergeTags(t2.id, t1.id);
    expect(sCtrl.tags.any((t) => t.id == t2.id), false);
    expect(sCtrl.tagIdsFor('node', node.id), {t1.id});

    final removed = await sCtrl.deleteUnusedTags();
    expect(removed, 1);
    expect(sCtrl.tags.any((t) => t.id == unused.id), false);
    await db.close();
  });

  test('Strict JSON validator rejects invalid schemas with exact field paths', () {
    final badPriority = jsonEncode({
      'schema': 'finx.syllabus.v1',
      'mode': 'tree',
      'nodes': [
        {
          'node_type': 'subject',
          'title': 'Anatomy',
          'children': [
            {
              'node_type': 'topic',
              'title': 'Upper Limb',
              'children': [
                {'node_type': 'subtopic', 'title': 'Nerves', 'priority': 'Z'},
              ],
            },
          ],
        },
      ],
    });
    final res1 = JsonSchemaService.validateJson(badPriority);
    expect(res1.isValid, false);
    expect(res1.errors.any((e) => e.contains('nodes[0].children[0].children[0].priority')), true);

    final dupId = jsonEncode({
      'schema': 'finx.syllabus.v1',
      'mode': 'flat',
      'nodes': [
        {'id': 'a', 'parent_id': 'b', 'node_type': 'topic', 'title': 'A'},
        {'id': 'b', 'parent_id': 'a', 'node_type': 'topic', 'title': 'B'},
      ],
    });
    final res2 = JsonSchemaService.validateJson(dupId);
    expect(res2.isValid, false);
    expect(res2.errors.any((e) => e.contains('circular')), true);

    final badColor = jsonEncode({
      'schema': 'finx.tags.v1',
      'tags': [{'name': 'Bad', 'color_hex': 'red'}],
    });
    final res3 = JsonSchemaService.validateJson(badColor);
    expect(res3.isValid, false);
    expect(res3.errors.any((e) => e.contains('tags[0].color_hex')), true);
  });

  test('Legacy MASTER_SYLLABUS.json converts cleanly to strict finx.syllabus.v1', () {
    final raw = File('assets/master/MASTER_SYLLABUS.json').readAsStringSync();
    final converted = JsonSchemaService.convertLegacyMasterSyllabus(raw);
    final res = JsonSchemaService.validateJson(converted);
    expect(res.isValid, true);
    expect(res.schema, 'finx.syllabus.v1');
    expect(res.totalNodes, 416);
  });

  test('Markdown outline converter produces valid strict tree JSON with auto-tags', () {
    const md = '''
# Pathology
## Inflammation
- Acute vascular events
  - Vasodilation
  - Increased permeability
''';
    final converted = JsonSchemaService.convertMarkdownOutline(md, autoTags: ['Exam']);
    final res = JsonSchemaService.validateJson(converted);
    expect(res.isValid, true);
    expect(res.totalNodes, 5);
    expect(res.tags.first.name, 'Exam');
  });

  test('Merge import preserves completion status and linked notes; replaceSubtree keeps parent', () async {
    final db = await openV2TestDb();
    final syllabusRepo = SyllabusRepository();
    final vaultRepo = VaultRepository();

    final initialJson = jsonEncode({
      'schema': 'finx.syllabus.v1',
      'mode': 'tree',
      'nodes': [
        {
          'id': 'subj_1',
          'node_type': 'subject',
          'title': 'Pathology',
          'children': [
            {'id': 'top_1', 'node_type': 'topic', 'title': 'Old Title', 'priority': 'B'},
          ],
        },
      ],
    });
    await JsonSchemaService.applySyllabusImport(
      db: db,
      parsed: JsonSchemaService.validateJson(initialJson),
      mode: SyllabusImportMode.addUnderParent,
    );
    await syllabusRepo.updateStatus('top_1', 'completed');
    await vaultRepo.createNote(nodeId: 'top_1', title: 'My Note', content: 'Keep me');

    final mergeJson = jsonEncode({
      'schema': 'finx.syllabus.v1',
      'mode': 'tree',
      'nodes': [
        {
          'id': 'subj_1',
          'node_type': 'subject',
          'title': 'General Pathology',
          'children': [
            {'id': 'top_1', 'node_type': 'topic', 'title': 'Renamed Title', 'priority': 'A+'},
          ],
        },
      ],
    });
    final mergeSummary = await JsonSchemaService.applySyllabusImport(
      db: db,
      parsed: JsonSchemaService.validateJson(mergeJson),
      mode: SyllabusImportMode.mergeUpdate,
    );
    expect(mergeSummary.nodesUpdated, 2);
    final mergedTopic = await syllabusRepo.getNode('top_1');
    expect(mergedTopic!.title, 'Renamed Title');
    expect(mergedTopic.priority, 'A+');
    expect(mergedTopic.status, 'completed'); // Preserved!
    final notes = await vaultRepo.getAllNotes(nodeId: 'top_1');
    expect(notes.length, 1);
    expect(notes.first.title, 'My Note'); // Preserved!

    // Round-trip export -> validate
    final allNodes = await syllabusRepo.getAllNodes();
    final exported = JsonSchemaService.exportSyllabusToJson(allNodes: allNodes);
    expect(JsonSchemaService.validateJson(exported).isValid, true);

    // Replace subtree moves old children to Recycle Bin while keeping parent
    final replaceSub = jsonEncode({
      'schema': 'finx.syllabus.v1',
      'mode': 'tree',
      'nodes': [
        {'node_type': 'topic', 'title': 'Fresh Topic'},
      ],
    });
    final subSum = await JsonSchemaService.applySyllabusImport(
      db: db,
      parsed: JsonSchemaService.validateJson(replaceSub),
      mode: SyllabusImportMode.replaceSubtree,
      targetParentId: 'subj_1',
      moveOldToTrash: true,
    );
    expect(subSum.nodesRemoved, 1);
    expect(subSum.nodesCreated, 1);
    final deleted = await syllabusRepo.getDeletedNodes();
    expect(deleted.any((n) => n.id == 'top_1'), true);
    expect(await syllabusRepo.getNode('subj_1'), isNotNull);

    await db.close();
  });

  test('NotificationService produces deterministic non-reserved IDs', () {
    final id1 = NotificationService.stableIdForEntity('q_abc');
    final id2 = NotificationService.stableIdForEntity('q_abc');
    final id3 = NotificationService.stableIdForEntity('q_xyz');
    expect(id1, id2);
    expect(id1, isNot(id3));
    expect(id1, greaterThanOrEqualTo(10000));
  });
}
