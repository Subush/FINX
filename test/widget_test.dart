import 'dart:io';

import 'package:finx/core/utils/formatters.dart';
import 'package:finx/data/db/app_database.dart';
import 'package:finx/data/db/schema_sql.dart';
import 'package:finx/data/models/node_progress.dart';
import 'package:finx/data/repositories/study_repository.dart';
import 'package:finx/data/repositories/syllabus_repository.dart';
import 'package:finx/data/repositories/vault_repository.dart';
import 'package:finx/data/services/seed_importer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<Database> openTestDb() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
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

  test('Phase 0 master JSON seeds cleanly with zero fake progress or marks', () async {
    final db = await openTestDb();
    final syllabusJson = File('assets/master/MASTER_SYLLABUS.json').readAsStringSync();
    final pyqJson = File('assets/master/MASTER_PYQ.json').readAsStringSync();
    final pracJson = File('assets/master/MASTER_PRACTICALS.json').readAsStringSync();
    final manifestJson = File('assets/master/SOURCE_MANIFEST.json').readAsStringSync();

    await SeedImporter.seedFromJsonStrings(
      db: db,
      syllabusJson: syllabusJson,
      pyqJson: pyqJson,
      practicalsJson: pracJson,
      manifestJson: manifestJson,
    );

    final syllabusRepo = SyllabusRepository();
    final nodes = await syllabusRepo.getAllNodes();
    expect(nodes.length, 416);
    expect(nodes.where((n) => n.isCompleted).length, 0);

    final pyqCount = (await db.rawQuery('SELECT COUNT(*) AS c FROM questions')).first['c'] as int;
    expect(pyqCount, 58);

    final fabricatedMarks = (await db.rawQuery('SELECT COUNT(*) AS c FROM questions WHERE marks IS NOT NULL')).first['c'] as int;
    expect(fabricatedMarks, 0);

    final fabricatedAnswers = (await db.rawQuery('SELECT COUNT(*) AS c FROM questions WHERE user_answer IS NOT NULL')).first['c'] as int;
    expect(fabricatedAnswers, 0);

    final pracCount = (await db.rawQuery('SELECT COUNT(*) AS c FROM practical_items')).first['c'] as int;
    expect(pracCount, 112);

    final groupCount = (await db.rawQuery('SELECT COUNT(*) AS c FROM practical_station_groups')).first['c'] as int;
    expect(groupCount, 9);

    // Check progress starts at exactly 0% across all nodes
    final progress = ProgressCalculator.computeForTree(nodes);
    final rootStats = progress['course_mbbs_y1']!;
    expect(rootStats.completed, 0);
    expect(rootStats.total, 328); // exact leaf subtopic count — zero double counting!

    await db.close();
  });

  test('Arbitrary hierarchy CRUD, rename, move, cycle guard & data preservation', () async {
    final db = await openTestDb();
    final syllabusRepo = SyllabusRepository();
    final vaultRepo = VaultRepository();
    final studyRepo = StudyRepository();

    final course = await syllabusRepo.createNode(
      parentId: null,
      nodeType: 'course',
      title: 'Second-Year MBBS',
    );
    final subject = await syllabusRepo.createNode(
      parentId: course.id,
      nodeType: 'subject',
      title: 'Pathology',
    );
    final unit = await syllabusRepo.createNode(
      parentId: subject.id,
      nodeType: 'custom_module',
      title: 'Systemic Unit',
    );
    final topic = await syllabusRepo.createNode(
      parentId: unit.id,
      nodeType: 'topic',
      title: 'Atherosclerosis',
      priority: 'A+',
    );
    final otherSubject = await syllabusRepo.createNode(
      parentId: course.id,
      nodeType: 'subject',
      title: 'Pharmacology',
    );

    // Attach note, checklist, and study session
    await vaultRepo.createNote(nodeId: topic.id, title: 'My Summary', content: 'Personal text');
    await syllabusRepo.addChecklistItem(nodeId: topic.id, text: 'Revise diagram');
    await studyRepo.logSession(
      nodeId: topic.id,
      sessionType: 'pomodoro',
      startedAt: '2026-12-22T08:00:00Z',
      endedAt: '2026-12-22T08:25:00Z',
      activeSeconds: 1500,
      pausedSeconds: 300,
      plannedSeconds: 1500,
      completed: true,
    );
    await syllabusRepo.updateStatus(topic.id, 'completed');

    // Rename & move topic under otherSubject
    await syllabusRepo.updateNode((await syllabusRepo.getNode(topic.id))!.copyWith(title: 'Atheroma'));
    final moved = await syllabusRepo.moveNode(topic.id, otherSubject.id);
    expect(moved, true);

    // Cycle guard: moving parent into its own descendant must fail
    final cycleAllowed = await syllabusRepo.moveNode(course.id, topic.id);
    expect(cycleAllowed, false);

    // Verify all linked data survived rename + move
    final notes = await vaultRepo.getAllNotes(nodeId: topic.id);
    expect(notes.length, 1);
    expect(notes.first.title, 'My Summary');

    final chk = await syllabusRepo.getChecklistsForNode(topic.id);
    expect(chk.length, 1);

    final sec = await studyRepo.getTotalActiveSecondsForNode(topic.id);
    expect(sec, 1500); // paused 300s excluded!

    // Progress propagates strictly without double-counting:
    // topic (completed) is under otherSubject; unit is now an empty leaf (not_started) under subject.
    final allNodes = await syllabusRepo.getAllNodes();
    final prog = ProgressCalculator.computeForTree(allNodes);
    expect(prog[course.id]!.total, 2);
    expect(prog[course.id]!.completed, 1);
    expect(prog[otherSubject.id]!.completed, 1);
    expect(prog[subject.id]!.completed, 0);
    expect(prog[topic.id]!.completed, 1);

    await db.close();
  });

  test('Formatters output concise readable values', () {
    expect(Formatters.timerClock(1500), '25:00');
    expect(Formatters.timerClock(65), '01:05');
    expect(Formatters.durationFromSeconds(0), '0m');
    expect(Formatters.durationFromSeconds(3900), '1h 5m');
    expect(Formatters.percent(0.0), '0%');
    expect(Formatters.percent(1.0), '100%');
  });
}
