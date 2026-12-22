import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';

/// Seeds SQLite once from the verified Phase 0 JSON master files.
/// Never inserts fake progress, answers, notes, or fabricated marks.
class SeedImporter {
  static Future<bool> seedIfNeeded(Database db) async {
    final meta = await db.query(
      'app_meta',
      where: 'key = ?',
      whereArgs: ['seed_version'],
      limit: 1,
    );
    if (meta.isNotEmpty) return false;

    final syllabusStr = await rootBundle.loadString('assets/master/MASTER_SYLLABUS.json');
    final pyqStr = await rootBundle.loadString('assets/master/MASTER_PYQ.json');
    final pracStr = await rootBundle.loadString('assets/master/MASTER_PRACTICALS.json');
    final manifestStr = await rootBundle.loadString('assets/master/SOURCE_MANIFEST.json');

    await seedFromJsonStrings(
      db: db,
      syllabusJson: syllabusStr,
      pyqJson: pyqStr,
      practicalsJson: pracStr,
      manifestJson: manifestStr,
    );
    return true;
  }

  /// Pure-Dart seeder usable in both app runtime and unit tests.
  static Future<void> seedFromJsonStrings({
    required Database db,
    required String syllabusJson,
    required String pyqJson,
    required String practicalsJson,
    required String manifestJson,
  }) async {
    final now = Formatters.nowIso();
    final syllabus = jsonDecode(syllabusJson) as Map<String, dynamic>;
    final pyq = jsonDecode(pyqJson) as Map<String, dynamic>;
    final practicals = jsonDecode(practicalsJson) as Map<String, dynamic>;
    final manifest = jsonDecode(manifestJson) as Map<String, dynamic>;

    await db.transaction((txn) async {
      final batch = txn.batch();

      // Store manifest in source_archive
      batch.insert(
        'source_archive',
        {
          'entity_type': 'manifest',
          'entity_id': 'master_manifest',
          'payload_json': manifestJson,
          'source_file': syllabus['source_file']?.toString(),
          'imported_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // 1. Syllabus hierarchy nodes
      final nodes = (syllabus['nodes'] as List<dynamic>? ?? const []);
      for (final raw in nodes) {
        final n = raw as Map<String, dynamic>;
        final id = n['id'] as String;
        batch.insert(
          'source_archive',
          {
            'entity_type': 'node',
            'entity_id': id,
            'payload_json': jsonEncode(n),
            'source_file': n['source_file']?.toString(),
            'imported_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        batch.insert(
          'hierarchy_nodes',
          {
            'id': id,
            'parent_id': n['parent_id'],
            'node_type': n['node_type'] ?? 'topic',
            'title': n['title'] ?? '',
            'description': null,
            'order_index': (n['order_index'] as num?)?.toInt() ?? 0,
            'priority': n['priority'],
            'status': 'not_started', // strictly zero fake progress
            'is_original_source': 1,
            'is_bookmarked': 0,
            'is_archived': 0,
            'deleted_at': null,
            'source_file': n['source_file'],
            'source_line_start': (n['source_line_start'] as num?)?.toInt(),
            'source_line_end': (n['source_line_end'] as num?)?.toInt(),
            'qualification': n['qualification'],
            'flags_json': jsonEncode(n['flags'] ?? const []),
            'meta_json': jsonEncode(n['meta'] ?? const {}),
            'custom_fields_json': '{}',
            'last_studied_at': null,
            'last_opened_at': null,
            'next_revision_at': null,
            'revision_count': 0,
            'created_at': now,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      // 2. PYQ grouped patterns (marks strictly null, no fabricated answers)
      final patterns = (pyq['patterns'] as List<dynamic>? ?? const []);
      for (final raw in patterns) {
        final q = raw as Map<String, dynamic>;
        final id = q['id'] as String;
        batch.insert(
          'source_archive',
          {
            'entity_type': 'question',
            'entity_id': id,
            'payload_json': jsonEncode(q),
            'source_file': q['source_file']?.toString(),
            'imported_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        batch.insert(
          'questions',
          {
            'id': id,
            'collection_type': 'grouped_pyq_pattern',
            'question_format': 'short_note',
            'programme': q['programme'],
            'system_or_unit': q['system_or_unit'],
            'section_heading': q['section_heading'],
            'question_text': q['question_pattern'] ?? '',
            'evidence_text': q['evidence_text'],
            'years_json': jsonEncode(q['years'] ?? const []),
            'year_uncertain': (q['year_uncertain'] == true) ? 1 : 0,
            'marks': (q['marks'] as num?)?.toDouble(), // null when absent
            'priority': q['priority'],
            'study_direction': q['study_direction'],
            'user_answer': null,
            'status': 'not_attempted',
            'is_original_source': 1,
            'is_bookmarked': 0,
            'is_archived': 0,
            'deleted_at': null,
            'source_file': q['source_file'],
            'source_line': (q['source_line'] as num?)?.toInt(),
            'flags_json': jsonEncode(q['flags'] ?? const []),
            'attempt_count': 0,
            'last_attempted_at': null,
            'created_at': now,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );

        final linkedIds = (q['linked_node_ids'] as List<dynamic>? ?? const []);
        for (final nid in linkedIds) {
          batch.insert(
            'question_node_links',
            {'question_id': id, 'node_id': nid.toString()},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }

      // 3. Practical station groups & items
      final groups = (practicals['anatomy_station_groups'] as List<dynamic>? ?? const []);
      for (var i = 0; i < groups.length; i++) {
        final g = groups[i] as Map<String, dynamic>;
        batch.insert(
          'practical_station_groups',
          {
            'id': g['id'] as String,
            'subject': g['subject'] ?? 'Anatomy',
            'group_name': g['group'] ?? '',
            'checklist_text': g['checklist'],
            'order_index': i,
            'is_original_source': 1,
            'source_line': (g['source_line'] as num?)?.toInt(),
            'deleted_at': null,
            'created_at': now,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      final items = (practicals['items'] as List<dynamic>? ?? const []);
      for (final raw in items) {
        final pItem = raw as Map<String, dynamic>;
        final id = pItem['id'] as String;
        batch.insert(
          'source_archive',
          {
            'entity_type': 'practical',
            'entity_id': id,
            'payload_json': jsonEncode(pItem),
            'source_file': pItem['source_file']?.toString(),
            'imported_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        batch.insert(
          'practical_items',
          {
            'id': id,
            'node_id': null,
            'subject': pItem['subject'] ?? '',
            'category': pItem['category'] ?? '',
            'title': pItem['title'] ?? '',
            'source_checklist_json': jsonEncode(pItem['source_checklist'] ?? const []),
            'user_notes': null,
            'priority': pItem['priority'],
            'related_pyq_evidence': pItem['related_written_pyq_evidence'],
            'related_pyq_years_json': jsonEncode(pItem['related_written_pyq_years'] ?? const []),
            'qualification': pItem['qualification'],
            'status': 'not_studied',
            'is_original_source': 1,
            'is_bookmarked': 0,
            'is_archived': 0,
            'deleted_at': null,
            'source_ref': pItem['source_ref'],
            'source_file': pItem['source_file'],
            'source_line': (pItem['source_line'] as num?)?.toInt(),
            'flags_json': jsonEncode(pItem['flags'] ?? const []),
            'meta_json': jsonEncode(pItem['meta'] ?? const {}),
            'created_at': now,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      // 4. Meta markers
      final sourceHash = syllabus['source_sha256']?.toString() ?? '';
      batch.insert(
        'app_meta',
        {'key': 'seed_version', 'value': AppConstants.seedVersion, 'updated_at': now},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      batch.insert(
        'app_meta',
        {'key': 'source_sha256', 'value': sourceHash, 'updated_at': now},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      batch.insert(
        'app_meta',
        {'key': 'seeded_at', 'value': now, 'updated_at': now},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      batch.insert(
        'app_meta',
        {
          'key': 'practical_unverified_gaps',
          'value': jsonEncode(practicals['unverified_gaps'] ?? const []),
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      batch.insert(
        'app_meta',
        {
          'key': 'source_limitations',
          'value': jsonEncode(syllabus['source_limitations'] ?? const []),
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      await batch.commit(noResult: true);
    });
  }

  /// Restores an original syllabus node's title/hierarchy/priority from `source_archive`
  /// WITHOUT destroying notes, attachments, study sessions, or progress.
  static Future<bool> restoreNodeFromArchive(Database db, String nodeId) async {
    final rows = await db.query(
      'source_archive',
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: ['node', nodeId],
      limit: 1,
    );
    if (rows.isEmpty) return false;
    final data = jsonDecode(rows.first['payload_json'] as String) as Map<String, dynamic>;
    await db.update(
      'hierarchy_nodes',
      {
        'parent_id': data['parent_id'],
        'node_type': data['node_type'],
        'title': data['title'],
        'order_index': (data['order_index'] as num?)?.toInt() ?? 0,
        'priority': data['priority'],
        'is_archived': 0,
        'deleted_at': null,
        'updated_at': Formatters.nowIso(),
      },
      where: 'id = ?',
      whereArgs: [nodeId],
    );
    return true;
  }

  /// Restores ALL missing/soft-deleted original source nodes without touching user notes/progress.
  static Future<int> restoreAllMissingOriginalNodes(Database db) async {
    final archiveRows = await db.query(
      'source_archive',
      where: 'entity_type = ?',
      whereArgs: ['node'],
    );
    final existingRows = await db.query('hierarchy_nodes', columns: ['id', 'deleted_at']);
    final existingMap = {for (final r in existingRows) r['id'] as String: r['deleted_at']};
    final now = Formatters.nowIso();
    var restored = 0;

    await db.transaction((txn) async {
      for (final row in archiveRows) {
        final id = row['entity_id'] as String;
        final data = jsonDecode(row['payload_json'] as String) as Map<String, dynamic>;
        if (!existingMap.containsKey(id)) {
          await txn.insert('hierarchy_nodes', {
            'id': id,
            'parent_id': data['parent_id'],
            'node_type': data['node_type'] ?? 'topic',
            'title': data['title'] ?? '',
            'order_index': (data['order_index'] as num?)?.toInt() ?? 0,
            'priority': data['priority'],
            'status': 'not_started',
            'is_original_source': 1,
            'is_bookmarked': 0,
            'is_archived': 0,
            'deleted_at': null,
            'source_file': data['source_file'],
            'source_line_start': (data['source_line_start'] as num?)?.toInt(),
            'source_line_end': (data['source_line_end'] as num?)?.toInt(),
            'qualification': data['qualification'],
            'flags_json': jsonEncode(data['flags'] ?? const []),
            'meta_json': jsonEncode(data['meta'] ?? const {}),
            'custom_fields_json': '{}',
            'created_at': now,
            'updated_at': now,
          });
          restored++;
        } else if (existingMap[id] != null) {
          await txn.update(
            'hierarchy_nodes',
            {'deleted_at': null, 'is_archived': 0, 'updated_at': now},
            where: 'id = ?',
            whereArgs: [id],
          );
          restored++;
        }
      }
    });
    return restored;
  }
}
