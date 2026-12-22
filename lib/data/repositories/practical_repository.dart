import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/id_generator.dart';
import '../db/app_database.dart';
import '../models/practical_item.dart';

class PracticalRepository {
  Future<Database> get _db => AppDatabase.instance.database;

  Future<List<PracticalStationGroup>> getGroups() async {
    final db = await _db;
    final rows = await db.query(
      'practical_station_groups',
      where: 'deleted_at IS NULL',
      orderBy: 'subject ASC, order_index ASC',
    );
    return rows.map(PracticalStationGroup.fromMap).toList();
  }

  Future<List<PracticalItem>> getAllItems({bool includeDeleted = false}) async {
    final db = await _db;
    final rows = await db.query(
      'practical_items',
      where: includeDeleted ? null : 'deleted_at IS NULL AND is_archived = 0',
      orderBy: 'subject ASC, category ASC, title COLLATE NOCASE ASC',
    );
    return rows.map(PracticalItem.fromMap).toList();
  }

  Future<List<PracticalItem>> getDeletedItems() async {
    final db = await _db;
    final rows = await db.query(
      'practical_items',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    return rows.map(PracticalItem.fromMap).toList();
  }

  Future<List<String>> getUnverifiedGaps() async {
    final db = await _db;
    final rows = await db.query(
      'app_meta',
      where: 'key = ?',
      whereArgs: ['practical_unverified_gaps'],
      limit: 1,
    );
    if (rows.isEmpty) return const [];
    final raw = rows.first['value'] as String;
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => e is Map ? (e['text']?.toString() ?? '') : e.toString())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  Future<PracticalItem> createItem({
    required String subject,
    required String category,
    required String title,
    List<String> checklist = const [],
    String? priority,
    String? nodeId,
  }) async {
    final db = await _db;
    final now = Formatters.nowIso();
    final item = PracticalItem(
      id: IdGen.next('prac'),
      nodeId: nodeId,
      subject: subject.trim(),
      category: category.trim().isEmpty ? 'General' : category.trim(),
      title: title.trim(),
      sourceChecklist: checklist,
      priority: priority,
      status: 'not_studied',
      isOriginalSource: false,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert('practical_items', item.toMap());
    return item;
  }

  Future<void> updateItem(PracticalItem item) async {
    final db = await _db;
    await db.update(
      'practical_items',
      item.copyWith(updatedAt: Formatters.nowIso()).toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> updateStatus(String id, String status) async {
    final db = await _db;
    await db.update(
      'practical_items',
      {'status': status, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> saveNotes(String id, String notes) async {
    final db = await _db;
    await db.update(
      'practical_items',
      {'user_notes': notes, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> toggleBookmark(String id, bool bookmarked) async {
    final db = await _db;
    await db.update(
      'practical_items',
      {'is_bookmarked': bookmarked ? 1 : 0, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> softDelete(String id) async {
    final db = await _db;
    final now = Formatters.nowIso();
    await db.update(
      'practical_items',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> restore(String id) async {
    final db = await _db;
    await db.update(
      'practical_items',
      {'deleted_at': null, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> permanentlyDelete(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        'entity_tags',
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['practical', id],
      );
      await txn.delete(
        'checklists',
        where: 'practical_id = ?',
        whereArgs: [id],
      );
      await txn.delete('practical_items', where: 'id = ?', whereArgs: [id]);
    });
  }
}
