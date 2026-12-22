import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/id_generator.dart';
import '../db/app_database.dart';
import '../models/checklist_item.dart';
import '../models/hierarchy_node.dart';
import '../models/tag_item.dart';
import '../services/seed_importer.dart';

class SyllabusRepository {
  Future<Database> get _db => AppDatabase.instance.database;

  Future<List<HierarchyNode>> getAllNodes({
    bool includeArchived = false,
    bool includeDeleted = false,
  }) async {
    final db = await _db;
    final where = <String>[];
    if (!includeDeleted) where.add('deleted_at IS NULL');
    if (!includeArchived) where.add('is_archived = 0');
    final rows = await db.query(
      'hierarchy_nodes',
      where: where.isEmpty ? null : where.join(' AND '),
      orderBy: 'order_index ASC, title COLLATE NOCASE ASC',
    );
    return rows.map(HierarchyNode.fromMap).toList();
  }

  Future<List<HierarchyNode>> getDeletedNodes() async {
    final db = await _db;
    final rows = await db.query(
      'hierarchy_nodes',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    return rows.map(HierarchyNode.fromMap).toList();
  }

  Future<List<HierarchyNode>> getArchivedNodes() async {
    final db = await _db;
    final rows = await db.query(
      'hierarchy_nodes',
      where: 'is_archived = 1 AND deleted_at IS NULL',
      orderBy: 'updated_at DESC',
    );
    return rows.map(HierarchyNode.fromMap).toList();
  }

  Future<HierarchyNode?> getNode(String id) async {
    final db = await _db;
    final rows = await db.query(
      'hierarchy_nodes',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return HierarchyNode.fromMap(rows.first);
  }

  Future<HierarchyNode> createNode({
    required String? parentId,
    required String nodeType,
    required String title,
    String? description,
    String? priority,
    Map<String, dynamic>? customFields,
  }) async {
    final db = await _db;
    final now = Formatters.nowIso();
    final maxOrderRes = await db.rawQuery(
      'SELECT COALESCE(MAX(order_index), -1) as max_idx FROM hierarchy_nodes WHERE parent_id IS ?',
      [parentId],
    );
    final nextOrder =
        ((maxOrderRes.first['max_idx'] as num?)?.toInt() ?? -1) + 1;
    final node = HierarchyNode(
      id: IdGen.next('node'),
      parentId: parentId,
      nodeType: nodeType.trim().isEmpty
          ? 'topic'
          : nodeType.trim().toLowerCase(),
      title: title.trim(),
      description: (description != null && description.trim().isNotEmpty)
          ? description.trim()
          : null,
      orderIndex: nextOrder,
      priority: (priority != null && priority.isNotEmpty) ? priority : null,
      status: 'not_started',
      isOriginalSource: false,
      customFields: customFields ?? const {},
      createdAt: now,
      updatedAt: now,
    );
    await db.insert('hierarchy_nodes', node.toMap());
    return node;
  }

  Future<void> updateNode(HierarchyNode node) async {
    final db = await _db;
    await db.update(
      'hierarchy_nodes',
      node.copyWith(updatedAt: Formatters.nowIso()).toMap(),
      where: 'id = ?',
      whereArgs: [node.id],
    );
  }

  Future<void> updateStatus(
    String nodeId,
    String status, {
    List<int>? revisionIntervalsDays,
  }) async {
    final db = await _db;
    final now = DateTime.now().toUtc();
    final existing = await getNode(nodeId);
    if (existing == null) return;

    int revCount = existing.revisionCount;
    String? nextRev = existing.nextRevisionAt;
    if (status == 'needs_revision') {
      nextRev = now.add(const Duration(days: 1)).toIso8601String();
    } else if (status == 'well_prepared' || status == 'completed') {
      final intervals =
          (revisionIntervalsDays != null && revisionIntervalsDays.isNotEmpty)
          ? revisionIntervalsDays
          : const [1, 3, 7, 14, 30];
      final days = intervals[revCount.clamp(0, intervals.length - 1)];
      nextRev = now.add(Duration(days: days)).toIso8601String();
      if (status == 'completed') revCount += 1;
    }

    await db.update(
      'hierarchy_nodes',
      {
        'status': status,
        'next_revision_at': nextRev,
        'revision_count': revCount,
        'last_studied_at': status == 'not_started'
            ? existing.lastStudiedAt
            : now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [nodeId],
    );
  }

  Future<void> markOpened(String nodeId) async {
    final db = await _db;
    await db.update(
      'hierarchy_nodes',
      {'last_opened_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [nodeId],
    );
  }

  Future<void> toggleBookmark(String nodeId, bool bookmarked) async {
    final db = await _db;
    await db.update(
      'hierarchy_nodes',
      {'is_bookmarked': bookmarked ? 1 : 0, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [nodeId],
    );
  }

  /// Move a node under a new parent without losing any linked notes, attachments, questions, or study history.
  Future<bool> moveNode(String nodeId, String? newParentId) async {
    if (nodeId == newParentId) return false;
    final db = await _db;
    // Cycle guard: ensure newParentId is not a descendant of nodeId.
    if (newParentId != null) {
      final all = await getAllNodes(
        includeArchived: true,
        includeDeleted: true,
      );
      final parentById = {for (final n in all) n.id: n.parentId};
      String? cursor = newParentId;
      while (cursor != null) {
        if (cursor == nodeId) return false;
        cursor = parentById[cursor];
      }
    }
    final maxRes = await db.rawQuery(
      'SELECT COALESCE(MAX(order_index), -1) as max_idx FROM hierarchy_nodes WHERE parent_id IS ?',
      [newParentId],
    );
    final nextOrder = ((maxRes.first['max_idx'] as num?)?.toInt() ?? -1) + 1;
    await db.update(
      'hierarchy_nodes',
      {
        'parent_id': newParentId,
        'order_index': nextOrder,
        'updated_at': Formatters.nowIso(),
      },
      where: 'id = ?',
      whereArgs: [nodeId],
    );
    return true;
  }

  Future<void> reorderSiblings(List<String> orderedIds) async {
    final db = await _db;
    final now = Formatters.nowIso();
    await db.transaction((txn) async {
      for (var i = 0; i < orderedIds.length; i++) {
        await txn.update(
          'hierarchy_nodes',
          {'order_index': i, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [orderedIds[i]],
        );
      }
    });
  }

  /// Duplicate a node (and optionally its entire subtree) with fresh IDs and zero fake progress.
  Future<HierarchyNode?> duplicateNode(
    String nodeId, {
    bool includeChildren = true,
  }) async {
    final original = await getNode(nodeId);
    if (original == null) return null;
    final db = await _db;
    final now = Formatters.nowIso();
    final all = await getAllNodes(
      includeArchived: false,
      includeDeleted: false,
    );
    final childrenMap = <String, List<HierarchyNode>>{};
    for (final n in all) {
      if (n.parentId != null) {
        childrenMap.putIfAbsent(n.parentId!, () => []).add(n);
      }
    }

    HierarchyNode? rootCopy;
    await db.transaction((txn) async {
      Future<void> cloneSubtree(
        HierarchyNode src,
        String? newParentId,
        bool isRoot,
      ) async {
        final copy = HierarchyNode(
          id: IdGen.next('node'),
          parentId: newParentId,
          nodeType: src.nodeType,
          title: isRoot ? '${src.title} (copy)' : src.title,
          description: src.description,
          orderIndex: src.orderIndex + (isRoot ? 1 : 0),
          priority: src.priority,
          status: 'not_started',
          isOriginalSource: false,
          customFields: src.customFields,
          createdAt: now,
          updatedAt: now,
        );
        await txn.insert('hierarchy_nodes', copy.toMap());
        if (isRoot) rootCopy = copy;
        if (includeChildren) {
          for (final child in childrenMap[src.id] ?? const <HierarchyNode>[]) {
            await cloneSubtree(child, copy.id, false);
          }
        }
      }

      await cloneSubtree(original, original.parentId, true);
    });
    return rootCopy;
  }

  Future<void> archiveNode(String nodeId, bool archived) async {
    final db = await _db;
    await db.update(
      'hierarchy_nodes',
      {'is_archived': archived ? 1 : 0, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [nodeId],
    );
  }

  /// Soft delete node and its subtree (moves to Recycle Bin so Undo/Restore works safely).
  Future<void> softDeleteSubtree(String nodeId) async {
    final db = await _db;
    final all = await getAllNodes(includeArchived: true, includeDeleted: false);
    final childrenMap = <String, List<String>>{};
    for (final n in all) {
      if (n.parentId != null) {
        childrenMap.putIfAbsent(n.parentId!, () => []).add(n.id);
      }
    }
    final toDelete = <String>[];
    void collect(String id) {
      toDelete.add(id);
      for (final cid in childrenMap[id] ?? const <String>[]) {
        collect(cid);
      }
    }

    collect(nodeId);
    final now = Formatters.nowIso();
    await db.transaction((txn) async {
      for (final id in toDelete) {
        await txn.update(
          'hierarchy_nodes',
          {'deleted_at': now, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<void> restoreFromTrash(String nodeId) async {
    final db = await _db;
    final now = Formatters.nowIso();
    // Also restore deleted ancestors so it becomes visible again.
    final all = await getAllNodes(includeArchived: true, includeDeleted: true);
    final byId = {for (final n in all) n.id: n};
    final toRestore = <String>{nodeId};
    String? cur = byId[nodeId]?.parentId;
    while (cur != null) {
      if (byId[cur]?.deletedAt != null) toRestore.add(cur);
      cur = byId[cur]?.parentId;
    }
    await db.transaction((txn) async {
      for (final id in toRestore) {
        await txn.update(
          'hierarchy_nodes',
          {'deleted_at': null, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<void> permanentlyDeleteNode(String nodeId) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        'question_node_links',
        where: 'node_id = ?',
        whereArgs: [nodeId],
      );
      await txn.delete(
        'entity_tags',
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['node', nodeId],
      );
      await txn.delete('checklists', where: 'node_id = ?', whereArgs: [nodeId]);
      await txn.delete('hierarchy_nodes', where: 'id = ?', whereArgs: [nodeId]);
    });
  }

  Future<bool> restoreOriginalFromArchive(String nodeId) async {
    final db = await _db;
    return SeedImporter.restoreNodeFromArchive(db, nodeId);
  }

  Future<int> restoreAllMissingOriginals() async {
    final db = await _db;
    return SeedImporter.restoreAllMissingOriginalNodes(db);
  }

  // Checklists
  Future<List<ChecklistItem>> getChecklistsForNode(String nodeId) async {
    final db = await _db;
    final rows = await db.query(
      'checklists',
      where: 'node_id = ?',
      whereArgs: [nodeId],
      orderBy: 'order_index ASC, created_at ASC',
    );
    return rows.map(ChecklistItem.fromMap).toList();
  }

  Future<ChecklistItem> addChecklistItem({
    String? nodeId,
    String? practicalId,
    required String text,
  }) async {
    final db = await _db;
    final now = Formatters.nowIso();
    final item = ChecklistItem(
      id: IdGen.next('chk'),
      nodeId: nodeId,
      practicalId: practicalId,
      text: text.trim(),
      isChecked: false,
      orderIndex: 0,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert('checklists', item.toMap());
    return item;
  }

  Future<void> toggleChecklistItem(String id, bool checked) async {
    final db = await _db;
    await db.update(
      'checklists',
      {'is_checked': checked ? 1 : 0, 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateChecklistText(String id, String text) async {
    final db = await _db;
    await db.update(
      'checklists',
      {'text': text.trim(), 'updated_at': Formatters.nowIso()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteChecklistItem(String id) async {
    final db = await _db;
    await db.delete('checklists', where: 'id = ?', whereArgs: [id]);
  }

  // Tags
  Future<List<TagItem>> getAllTags() async {
    final db = await _db;
    final rows = await db.query('tags', orderBy: 'name COLLATE NOCASE ASC');
    return rows.map(TagItem.fromMap).toList();
  }

  Future<TagItem> createTag(String name, {String colorHex = '#64A6AB'}) async {
    final db = await _db;
    final clean = name.trim();
    final existing = await db.query(
      'tags',
      where: 'LOWER(name) = LOWER(?)',
      whereArgs: [clean],
      limit: 1,
    );
    if (existing.isNotEmpty) return TagItem.fromMap(existing.first);
    final tag = TagItem(
      id: IdGen.next('tag'),
      name: clean,
      colorHex: colorHex,
      createdAt: Formatters.nowIso(),
    );
    await db.insert('tags', tag.toMap());
    return tag;
  }

  Future<void> updateTag(TagItem tag) async {
    final db = await _db;
    await db.update(
      'tags',
      {'name': tag.name.trim(), 'color_hex': tag.colorHex},
      where: 'id = ?',
      whereArgs: [tag.id],
    );
  }

  Future<void> deleteTag(String tagId) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('entity_tags', where: 'tag_id = ?', whereArgs: [tagId]);
      await txn.delete('tags', where: 'id = ?', whereArgs: [tagId]);
    });
  }

  /// Merges [sourceTagId] into [targetTagId] across all entity types, then deletes source tag.
  Future<void> mergeTags(String sourceTagId, String targetTagId) async {
    if (sourceTagId == targetTagId) return;
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'entity_tags',
        where: 'tag_id = ?',
        whereArgs: [sourceTagId],
      );
      for (final r in rows) {
        await txn.insert('entity_tags', {
          'tag_id': targetTagId,
          'entity_type': r['entity_type'],
          'entity_id': r['entity_id'],
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await txn.delete(
        'entity_tags',
        where: 'tag_id = ?',
        whereArgs: [sourceTagId],
      );
      await txn.delete('tags', where: 'id = ?', whereArgs: [sourceTagId]);
    });
  }

  Future<int> deleteUnusedTags() async {
    final db = await _db;
    return db.rawDelete('''
      DELETE FROM tags
      WHERE id NOT IN (SELECT DISTINCT tag_id FROM entity_tags)
    ''');
  }

  /// Returns a map of `'entityType:entityId' -> Set<tagId>`.
  Future<Map<String, Set<String>>> getAllEntityTagsMap() async {
    final db = await _db;
    final rows = await db.query('entity_tags');
    final map = <String, Set<String>>{};
    for (final r in rows) {
      final key = '${r['entity_type']}:${r['entity_id']}';
      map.putIfAbsent(key, () => <String>{}).add(r['tag_id'] as String);
    }
    return map;
  }

  Future<List<TagItem>> getTagsForEntity(
    String entityType,
    String entityId,
  ) async {
    final db = await _db;
    final rows = await db.rawQuery(
      '''
      SELECT t.* FROM tags t
      INNER JOIN entity_tags et ON et.tag_id = t.id
      WHERE et.entity_type = ? AND et.entity_id = ?
      ORDER BY t.name COLLATE NOCASE ASC
    ''',
      [entityType, entityId],
    );
    return rows.map(TagItem.fromMap).toList();
  }

  Future<void> setEntityTag(
    String tagId,
    String entityType,
    String entityId,
    bool attach,
  ) async {
    final db = await _db;
    if (attach) {
      await db.insert('entity_tags', {
        'tag_id': tagId,
        'entity_type': entityType,
        'entity_id': entityId,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await db.delete(
        'entity_tags',
        where: 'tag_id = ? AND entity_type = ? AND entity_id = ?',
        whereArgs: [tagId, entityType, entityId],
      );
    }
  }

  // Bulk node operations
  Future<List<HierarchyNode>> createNodesBulk({
    required String? parentId,
    required String nodeType,
    required List<String> titles,
    String? priority,
    List<String> tagIds = const [],
  }) async {
    final db = await _db;
    final now = Formatters.nowIso();
    final created = <HierarchyNode>[];
    final maxOrderRes = await db.rawQuery(
      'SELECT COALESCE(MAX(order_index), -1) as max_idx FROM hierarchy_nodes WHERE parent_id IS ?',
      [parentId],
    );
    var nextOrder = ((maxOrderRes.first['max_idx'] as num?)?.toInt() ?? -1) + 1;
    await db.transaction((txn) async {
      for (final raw in titles) {
        final t = raw.trim();
        if (t.isEmpty) continue;
        final node = HierarchyNode(
          id: IdGen.next('node'),
          parentId: parentId,
          nodeType: nodeType.trim().isEmpty
              ? 'subtopic'
              : nodeType.trim().toLowerCase(),
          title: t,
          orderIndex: nextOrder++,
          priority: (priority != null && priority.isNotEmpty) ? priority : null,
          status: 'not_started',
          isOriginalSource: false,
          createdAt: now,
          updatedAt: now,
        );
        await txn.insert('hierarchy_nodes', node.toMap());
        for (final tid in tagIds) {
          await txn.insert('entity_tags', {
            'tag_id': tid,
            'entity_type': 'node',
            'entity_id': node.id,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        created.add(node);
      }
    });
    return created;
  }

  Future<void> bulkUpdatePriority(
    List<String> nodeIds,
    String? priority,
  ) async {
    if (nodeIds.isEmpty) return;
    final db = await _db;
    final now = Formatters.nowIso();
    await db.transaction((txn) async {
      for (final id in nodeIds) {
        await txn.update(
          'hierarchy_nodes',
          {'priority': priority, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<void> bulkArchiveNodes(List<String> nodeIds, bool archived) async {
    if (nodeIds.isEmpty) return;
    final db = await _db;
    final now = Formatters.nowIso();
    await db.transaction((txn) async {
      for (final id in nodeIds) {
        await txn.update(
          'hierarchy_nodes',
          {'is_archived': archived ? 1 : 0, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<void> bulkSoftDeleteSubtrees(List<String> nodeIds) async {
    if (nodeIds.isEmpty) return;
    final db = await _db;
    final all = await getAllNodes(includeArchived: true, includeDeleted: false);
    final childrenMap = <String, List<String>>{};
    for (final n in all) {
      if (n.parentId != null) {
        childrenMap.putIfAbsent(n.parentId!, () => []).add(n.id);
      }
    }
    final toDelete = <String>{};
    void collect(String id) {
      if (!toDelete.add(id)) return;
      for (final cid in childrenMap[id] ?? const <String>[]) {
        collect(cid);
      }
    }

    for (final id in nodeIds) {
      collect(id);
    }
    final now = Formatters.nowIso();
    await db.transaction((txn) async {
      for (final id in toDelete) {
        await txn.update(
          'hierarchy_nodes',
          {'deleted_at': now, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<int> deleteChildrenOf(
    String parentId, {
    bool permanent = false,
  }) async {
    final db = await _db;
    final all = await getAllNodes(includeArchived: true, includeDeleted: false);
    final childrenMap = <String, List<String>>{};
    for (final n in all) {
      if (n.parentId != null) {
        childrenMap.putIfAbsent(n.parentId!, () => []).add(n.id);
      }
    }
    final toDelete = <String>{};
    void collect(String id) {
      if (!toDelete.add(id)) return;
      for (final cid in childrenMap[id] ?? const <String>[]) {
        collect(cid);
      }
    }

    for (final cid in childrenMap[parentId] ?? const <String>[]) {
      collect(cid);
    }
    if (toDelete.isEmpty) return 0;
    final now = Formatters.nowIso();
    await db.transaction((txn) async {
      for (final id in toDelete) {
        if (permanent) {
          await txn.delete('hierarchy_nodes', where: 'id = ?', whereArgs: [id]);
          await txn.delete(
            'question_node_links',
            where: 'node_id = ?',
            whereArgs: [id],
          );
          await txn.delete(
            'entity_tags',
            where: 'entity_type = ? AND entity_id = ?',
            whereArgs: ['node', id],
          );
        } else {
          await txn.update(
            'hierarchy_nodes',
            {'deleted_at': now, 'updated_at': now},
            where: 'id = ?',
            whereArgs: [id],
          );
        }
      }
    });
    return toDelete.length;
  }

  /// Clears live hierarchy_nodes without touching source_archive.
  Future<int> clearEntireSyllabus({bool permanent = false}) async {
    final db = await _db;
    final now = Formatters.nowIso();
    if (permanent) {
      final count =
          (await db.rawQuery('SELECT COUNT(*) AS c FROM hierarchy_nodes'))
                  .first['c']
              as int;
      await db.transaction((txn) async {
        await txn.delete('hierarchy_nodes');
        await txn.delete('question_node_links');
        await txn.delete(
          'entity_tags',
          where: 'entity_type = ?',
          whereArgs: ['node'],
        );
      });
      return count;
    } else {
      return db.update('hierarchy_nodes', {
        'deleted_at': now,
        'updated_at': now,
      }, where: 'deleted_at IS NULL');
    }
  }

  Future<Map<String, String>> getSourceMeta() async {
    final db = await _db;
    final rows = await db.query('app_meta');
    return {for (final r in rows) r['key'] as String: r['value'] as String};
  }

  Future<List<String>> getSourceLimitations() async {
    final meta = await getSourceMeta();
    final raw = meta['source_limitations'];
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => e is Map ? (e['text']?.toString() ?? '') : e.toString())
        .where((s) => s.isNotEmpty)
        .toList();
  }
}
