import 'package:flutter/foundation.dart';

import '../core/utils/formatters.dart';
import '../data/models/checklist_item.dart';
import '../data/models/hierarchy_node.dart';
import '../data/models/node_progress.dart';
import '../data/models/tag_item.dart';
import '../data/repositories/study_repository.dart';
import '../data/repositories/syllabus_repository.dart';

class SyllabusController extends ChangeNotifier {
  final SyllabusRepository _repo;
  final StudyRepository _studyRepo;

  SyllabusController(this._repo, this._studyRepo);

  List<HierarchyNode> _nodes = [];
  List<HierarchyNode> _archivedNodes = [];
  List<HierarchyNode> _deletedNodes = [];
  Map<String, List<HierarchyNode>> _childrenMap = {};
  Map<String, HierarchyNode> _nodeById = {};
  Map<String, ProgressStats> _progressMap = {};
  Map<String, int> _studySecondsByNode = {};
  List<TagItem> _tags = [];
  Map<String, TagItem> _tagById = {};

  /// Key format: `'entityType:entityId'` -> `Set<tagId>`.
  Map<String, Set<String>> _entityTagIds = {};
  List<String> _sourceLimitations = [];
  bool _loading = false;
  bool _hasLoaded = false;

  /// Optional callback invoked when an optimistic mutation fails and rolls back.
  void Function(String message)? onMutationError;

  List<HierarchyNode> get nodes => _nodes;
  List<HierarchyNode> get archivedNodes => _archivedNodes;
  List<HierarchyNode> get deletedNodes => _deletedNodes;
  List<TagItem> get tags => _tags;
  List<String> get sourceLimitations => _sourceLimitations;
  bool get loading => _loading && !_hasLoaded;
  bool get isRefreshing => _loading;

  List<HierarchyNode> get rootCourses =>
      _nodes.where((n) => n.parentId == null).toList();

  List<HierarchyNode> childrenOf(String? parentId) {
    if (parentId == null) return rootCourses;
    return _childrenMap[parentId] ?? const [];
  }

  HierarchyNode? byId(String? id) => id == null ? null : _nodeById[id];

  ProgressStats progressOf(String nodeId) =>
      _progressMap[nodeId] ?? ProgressStats.empty;

  int directStudySecondsOf(String nodeId) => _studySecondsByNode[nodeId] ?? 0;

  int recursiveStudySecondsOf(String nodeId) {
    var total = _studySecondsByNode[nodeId] ?? 0;
    for (final child in childrenOf(nodeId)) {
      total += recursiveStudySecondsOf(child.id);
    }
    return total;
  }

  /// Overall progress across ALL root courses (no double counting).
  ProgressStats get overallProgress {
    var total = 0;
    var completed = 0;
    var inProgress = 0;
    for (final c in rootCourses) {
      final s = progressOf(c.id);
      total += s.total;
      completed += s.completed;
      inProgress += s.inProgress;
    }
    return ProgressStats(
      total: total,
      completed: completed,
      inProgress: inProgress,
    );
  }

  List<HierarchyNode> breadcrumbFor(String nodeId) {
    final chain = <HierarchyNode>[];
    final seen = <String>{};
    HierarchyNode? cur = _nodeById[nodeId];
    while (cur != null && seen.add(cur.id)) {
      chain.insert(0, cur);
      cur = cur.parentId != null ? _nodeById[cur.parentId!] : null;
    }
    return chain;
  }

  String vaultFolderPathFor(String? nodeId) {
    if (nodeId == null) return 'General/Quick_Capture';
    final crumbs = breadcrumbFor(nodeId);
    if (crumbs.isEmpty) return 'General';
    final selected = crumbs.length > 3
        ? [crumbs.first, crumbs[1], crumbs.last]
        : crumbs;
    return selected.map((c) => c.title).join('/');
  }

  List<HierarchyNode> get leafTopics =>
      _nodes.where((n) => childrenOf(n.id).isEmpty).toList();

  List<HierarchyNode> get weakTopics {
    final list = leafTopics
        .where(
          (n) =>
              n.status == 'needs_revision' ||
              (n.status == 'not_started' && n.priority == 'A+'),
        )
        .toList();
    list.sort((a, b) {
      final revA = a.status == 'needs_revision' ? 0 : 1;
      final revB = b.status == 'needs_revision' ? 0 : 1;
      if (revA != revB) return revA.compareTo(revB);
      return _priorityRank(a.priority).compareTo(_priorityRank(b.priority));
    });
    return list;
  }

  List<HierarchyNode> get dueRevisions {
    final now = DateTime.now().toUtc();
    return _nodes.where((n) {
      if (n.nextRevisionAt == null) return false;
      final dt = DateTime.tryParse(n.nextRevisionAt!);
      return dt != null && !dt.isAfter(now);
    }).toList();
  }

  List<HierarchyNode> get studyNextRecommendations {
    final now = DateTime.now().toUtc();
    final candidates = leafTopics
        .where((n) => n.status != 'completed')
        .toList();
    candidates.sort((a, b) {
      final aDue =
          a.nextRevisionAt != null &&
              (DateTime.tryParse(a.nextRevisionAt!)?.isBefore(now) ?? false)
          ? 0
          : 1;
      final bDue =
          b.nextRevisionAt != null &&
              (DateTime.tryParse(b.nextRevisionAt!)?.isBefore(now) ?? false)
          ? 0
          : 1;
      if (aDue != bDue) return aDue.compareTo(bDue);
      final aNeed = a.status == 'needs_revision'
          ? 0
          : (a.status == 'learning' ? 1 : 2);
      final bNeed = b.status == 'needs_revision'
          ? 0
          : (b.status == 'learning' ? 1 : 2);
      if (aNeed != bNeed) return aNeed.compareTo(bNeed);
      return _priorityRank(a.priority).compareTo(_priorityRank(b.priority));
    });
    return candidates.take(8).toList();
  }

  List<HierarchyNode> get recentlyOpened {
    final list = _nodes.where((n) => n.lastOpenedAt != null).toList();
    list.sort((a, b) => (b.lastOpenedAt ?? '').compareTo(a.lastOpenedAt ?? ''));
    return list.take(10).toList();
  }

  List<HierarchyNode> get bookmarkedNodes =>
      _nodes.where((n) => n.isBookmarked).toList();

  static int _priorityRank(String? p) {
    switch (p) {
      case 'A+':
        return 0;
      case 'A':
        return 1;
      case 'B':
        return 2;
      case 'C':
        return 3;
      default:
        return 4;
    }
  }

  // ---- Cached Tag Helpers ----

  static String _entityKey(String entityType, String entityId) =>
      '$entityType:$entityId';

  Set<String> tagIdsFor(String entityType, String entityId) =>
      _entityTagIds[_entityKey(entityType, entityId)] ?? const <String>{};

  List<TagItem> tagsFor(String entityType, String entityId) {
    final ids = _entityTagIds[_entityKey(entityType, entityId)];
    if (ids == null || ids.isEmpty) return const [];
    final list = ids.map((id) => _tagById[id]).whereType<TagItem>().toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  bool entityMatchesTagFilter(
    String entityType,
    String entityId,
    Set<String> selectedTagIds,
  ) {
    if (selectedTagIds.isEmpty) return true;
    final ids = _entityTagIds[_entityKey(entityType, entityId)];
    if (ids == null || ids.isEmpty) return false;
    return selectedTagIds.every(ids.contains);
  }

  bool entityHasTagNameMatch(
    String entityType,
    String entityId,
    String rawQuery,
  ) {
    final q = rawQuery.trim().toLowerCase().replaceFirst(RegExp(r'^#'), '');
    if (q.isEmpty) return false;
    final list = tagsFor(entityType, entityId);
    return list.any((t) => t.name.toLowerCase().contains(q));
  }

  TagItem? tagById(String id) => _tagById[id];

  int tagUsageCount(String tagId) {
    var count = 0;
    for (final s in _entityTagIds.values) {
      if (s.contains(tagId)) count++;
    }
    return count;
  }

  Map<String, int> tagUsageBreakdown(String tagId) {
    final breakdown = <String, int>{};
    _entityTagIds.forEach((key, tagIds) {
      if (!tagIds.contains(tagId)) return;
      final sep = key.indexOf(':');
      final entityType = sep == -1 ? key : key.substring(0, sep);
      breakdown[entityType] = (breakdown[entityType] ?? 0) + 1;
    });
    return breakdown;
  }

  void _rebuildTagIndex() {
    _tagById = {for (final t in _tags) t.id: t};
  }

  // ---- Loading ----

  Future<void> loadAll({bool showSpinner = false}) async {
    if (showSpinner || !_hasLoaded) {
      _loading = true;
      notifyListeners();
    }
    final results = await Future.wait<Object?>([
      _repo.getAllNodes(),
      _repo.getArchivedNodes(),
      _repo.getDeletedNodes(),
      _studyRepo.getActiveSecondsByNode(),
      _repo.getAllTags(),
      _repo.getAllEntityTagsMap(),
      _repo.getSourceLimitations(),
    ]);
    _nodes = results[0] as List<HierarchyNode>;
    _archivedNodes = results[1] as List<HierarchyNode>;
    _deletedNodes = results[2] as List<HierarchyNode>;
    _studySecondsByNode = results[3] as Map<String, int>;
    _tags = results[4] as List<TagItem>;
    _entityTagIds = results[5] as Map<String, Set<String>>;
    _sourceLimitations = results[6] as List<String>;
    _rebuildTagIndex();
    _rebuildIndexes();
    _loading = false;
    _hasLoaded = true;
    notifyListeners();
  }

  void _rebuildIndexes() {
    _nodeById = {for (final n in _nodes) n.id: n};
    final cmap = <String, List<HierarchyNode>>{};
    for (final n in _nodes) {
      if (n.parentId != null) {
        cmap.putIfAbsent(n.parentId!, () => []).add(n);
      }
    }
    for (final lst in cmap.values) {
      lst.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    }
    _childrenMap = cmap;
    _progressMap = ProgressCalculator.computeForTree(_nodes);
  }

  void _reportError(String action, Object e) {
    onMutationError?.call('Could not $action: $e');
  }

  // ---- Node CRUD (Optimistic, zero flicker) ----

  Future<HierarchyNode> createNode({
    required String? parentId,
    required String nodeType,
    required String title,
    String? description,
    String? priority,
    Map<String, dynamic>? customFields,
  }) async {
    final created = await _repo.createNode(
      parentId: parentId,
      nodeType: nodeType,
      title: title,
      description: description,
      priority: priority,
      customFields: customFields,
    );
    _nodes = [..._nodes, created];
    _rebuildIndexes();
    notifyListeners();
    return created;
  }

  Future<List<HierarchyNode>> createNodesBulk({
    required String? parentId,
    required String nodeType,
    required List<String> titles,
    String? priority,
    List<String> tagIds = const [],
  }) async {
    final created = await _repo.createNodesBulk(
      parentId: parentId,
      nodeType: nodeType,
      titles: titles,
      priority: priority,
      tagIds: tagIds,
    );
    if (created.isNotEmpty) {
      _nodes = [..._nodes, ...created];
      for (final n in created) {
        if (tagIds.isNotEmpty) {
          _entityTagIds[_entityKey('node', n.id)] = {...tagIds};
        }
      }
      _rebuildIndexes();
      notifyListeners();
    }
    return created;
  }

  Future<void> updateNode(HierarchyNode node) async {
    final idx = _nodes.indexWhere((n) => n.id == node.id);
    if (idx == -1) return;
    final previous = _nodes[idx];
    final optimistic = node.copyWith(updatedAt: Formatters.nowIso());
    _nodes[idx] = optimistic;
    _rebuildIndexes();
    notifyListeners();
    try {
      await _repo.updateNode(optimistic);
    } catch (e) {
      _nodes[idx] = previous;
      _rebuildIndexes();
      notifyListeners();
      _reportError('update entry', e);
      rethrow;
    }
  }

  Future<void> updateStatus(
    String nodeId,
    String status, {
    List<int>? intervals,
  }) async {
    final idx = _nodes.indexWhere((n) => n.id == nodeId);
    if (idx == -1) return;
    final previous = _nodes[idx];
    final now = DateTime.now().toUtc();

    int revCount = previous.revisionCount;
    String? nextRev = previous.nextRevisionAt;
    if (status == 'needs_revision') {
      nextRev = now.add(const Duration(days: 1)).toIso8601String();
    } else if (status == 'well_prepared' || status == 'completed') {
      final list = (intervals != null && intervals.isNotEmpty)
          ? intervals
          : const [1, 3, 7, 14, 30];
      final days = list[revCount.clamp(0, list.length - 1)];
      nextRev = now.add(Duration(days: days)).toIso8601String();
      if (status == 'completed') revCount += 1;
    }

    _nodes[idx] = previous.copyWith(
      status: status,
      nextRevisionAt: nextRev,
      revisionCount: revCount,
      lastStudiedAt: status == 'not_started'
          ? previous.lastStudiedAt
          : now.toIso8601String(),
      updatedAt: now.toIso8601String(),
    );
    _rebuildIndexes();
    notifyListeners();

    try {
      await _repo.updateStatus(
        nodeId,
        status,
        revisionIntervalsDays: intervals,
      );
    } catch (e) {
      final restoreIdx = _nodes.indexWhere((n) => n.id == nodeId);
      if (restoreIdx != -1) {
        _nodes[restoreIdx] = previous;
        _rebuildIndexes();
        notifyListeners();
      }
      _reportError('update status', e);
    }
  }

  Future<void> snoozeNodeRevision(String nodeId, Duration duration) async {
    final idx = _nodes.indexWhere((n) => n.id == nodeId);
    if (idx == -1) return;
    final previous = _nodes[idx];
    final nextDt = DateTime.now().toUtc().add(duration).toIso8601String();
    final updated = previous.copyWith(
      nextRevisionAt: nextDt,
      updatedAt: Formatters.nowIso(),
    );
    _nodes[idx] = updated;
    _nodeById[nodeId] = updated;
    notifyListeners();
    try {
      await _repo.updateNode(updated);
    } catch (e) {
      _nodes[idx] = previous;
      _nodeById[nodeId] = previous;
      notifyListeners();
      _reportError('snooze revision', e);
    }
  }

  Future<void> markOpened(String nodeId) async {
    final idx = _nodes.indexWhere((n) => n.id == nodeId);
    if (idx != -1) {
      final now = Formatters.nowIso();
      _nodes[idx] = _nodes[idx].copyWith(lastOpenedAt: now);
      _nodeById[nodeId] = _nodes[idx];
      notifyListeners();
    }
    try {
      await _repo.markOpened(nodeId);
    } catch (_) {
      // Non-critical timestamp update.
    }
  }

  Future<void> toggleBookmark(String nodeId) async {
    final idx = _nodes.indexWhere((n) => n.id == nodeId);
    if (idx == -1) return;
    final previous = _nodes[idx];
    final next = !previous.isBookmarked;
    _nodes[idx] = previous.copyWith(
      isBookmarked: next,
      updatedAt: Formatters.nowIso(),
    );
    _nodeById[nodeId] = _nodes[idx];
    notifyListeners();
    try {
      await _repo.toggleBookmark(nodeId, next);
    } catch (e) {
      final restoreIdx = _nodes.indexWhere((n) => n.id == nodeId);
      if (restoreIdx != -1) {
        _nodes[restoreIdx] = previous;
        _nodeById[nodeId] = previous;
        notifyListeners();
      }
      _reportError('update bookmark', e);
    }
  }

  Future<bool> moveNode(String nodeId, String? newParentId) async {
    final ok = await _repo.moveNode(nodeId, newParentId);
    if (ok) {
      final idx = _nodes.indexWhere((n) => n.id == nodeId);
      if (idx != -1) {
        final maxSibling = childrenOf(newParentId)
            .fold<int>(-1, (m, e) => e.orderIndex > m ? e.orderIndex : m);
        _nodes[idx] = _nodes[idx].copyWith(
          parentId: newParentId,
          clearParent: newParentId == null,
          orderIndex: maxSibling + 1,
          updatedAt: Formatters.nowIso(),
        );
        _rebuildIndexes();
        notifyListeners();
      } else {
        await loadAll();
      }
    }
    return ok;
  }

  Future<void> reorderChildren(
    String? parentId,
    int oldIndex,
    int newIndex,
  ) async {
    final list = List<HierarchyNode>.from(childrenOf(parentId));
    if (newIndex > oldIndex) newIndex -= 1;
    if (oldIndex < 0 ||
        oldIndex >= list.length ||
        newIndex < 0 ||
        newIndex >= list.length) {
      return;
    }
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);
    final orderedIds = list.map((e) => e.id).toList();
    final previousNodes = List<HierarchyNode>.from(_nodes);
    for (var i = 0; i < orderedIds.length; i++) {
      final idx = _nodes.indexWhere((n) => n.id == orderedIds[i]);
      if (idx != -1) _nodes[idx] = _nodes[idx].copyWith(orderIndex: i);
    }
    _rebuildIndexes();
    notifyListeners();
    try {
      await _repo.reorderSiblings(orderedIds);
    } catch (e) {
      _nodes = previousNodes;
      _rebuildIndexes();
      notifyListeners();
      _reportError('reorder items', e);
    }
  }

  Future<void> moveSibling(String nodeId, int delta) async {
    final node = _nodeById[nodeId];
    if (node == null) return;
    final siblings = List<HierarchyNode>.from(childrenOf(node.parentId));
    final idx = siblings.indexWhere((s) => s.id == nodeId);
    if (idx == -1) return;
    final target = idx + delta;
    if (target < 0 || target >= siblings.length) return;
    final item = siblings.removeAt(idx);
    siblings.insert(target, item);
    final orderedIds = siblings.map((e) => e.id).toList();
    final previousNodes = List<HierarchyNode>.from(_nodes);
    for (var i = 0; i < orderedIds.length; i++) {
      final nIdx = _nodes.indexWhere((n) => n.id == orderedIds[i]);
      if (nIdx != -1) _nodes[nIdx] = _nodes[nIdx].copyWith(orderIndex: i);
    }
    _rebuildIndexes();
    notifyListeners();
    try {
      await _repo.reorderSiblings(orderedIds);
    } catch (e) {
      _nodes = previousNodes;
      _rebuildIndexes();
      notifyListeners();
      _reportError('reorder item', e);
    }
  }

  Future<HierarchyNode?> duplicateNode(String nodeId) async {
    final copy = await _repo.duplicateNode(nodeId);
    await loadAll();
    return copy;
  }

  Future<void> archiveNode(String nodeId, bool archived) async {
    await _repo.archiveNode(nodeId, archived);
    await loadAll();
  }

  Future<void> softDeleteNode(String nodeId) async {
    await _repo.softDeleteSubtree(nodeId);
    await loadAll();
  }

  Future<void> bulkSetPriority(List<String> nodeIds, String? priority) async {
    final idSet = nodeIds.toSet();
    final previous = List<HierarchyNode>.from(_nodes);
    for (var i = 0; i < _nodes.length; i++) {
      if (idSet.contains(_nodes[i].id)) {
        _nodes[i] = _nodes[i].copyWith(
          priority: priority,
          clearPriority: priority == null,
          updatedAt: Formatters.nowIso(),
        );
      }
    }
    _rebuildIndexes();
    notifyListeners();
    try {
      await _repo.bulkUpdatePriority(nodeIds, priority);
    } catch (e) {
      _nodes = previous;
      _rebuildIndexes();
      notifyListeners();
      _reportError('update priorities', e);
    }
  }

  Future<void> bulkSetTag(
    List<String> nodeIds,
    String tagId,
    bool attach,
  ) async {
    for (final id in nodeIds) {
      await toggleEntityTag(tagId, 'node', id, attach: attach);
    }
  }

  Future<int> bulkMoveNodes(List<String> nodeIds, String? newParentId) async {
    var moved = 0;
    for (final id in nodeIds) {
      if (await _repo.moveNode(id, newParentId)) moved++;
    }
    await loadAll();
    return moved;
  }

  Future<void> bulkArchiveNodes(List<String> nodeIds, bool archived) async {
    await _repo.bulkArchiveNodes(nodeIds, archived);
    await loadAll();
  }

  Future<void> bulkSoftDeleteNodes(List<String> nodeIds) async {
    await _repo.bulkSoftDeleteSubtrees(nodeIds);
    await loadAll();
  }

  Future<int> deleteChildrenOf(
    String parentId, {
    bool permanent = false,
  }) async {
    final count = await _repo.deleteChildrenOf(parentId, permanent: permanent);
    await loadAll();
    return count;
  }

  Future<int> clearEntireSyllabus({bool permanent = false}) async {
    final count = await _repo.clearEntireSyllabus(permanent: permanent);
    await loadAll();
    return count;
  }

  Future<void> restoreFromTrash(String nodeId) async {
    await _repo.restoreFromTrash(nodeId);
    await loadAll();
  }

  Future<void> permanentlyDeleteNode(String nodeId) async {
    await _repo.permanentlyDeleteNode(nodeId);
    await loadAll();
  }

  Future<bool> restoreOriginalNode(String nodeId) async {
    final ok = await _repo.restoreOriginalFromArchive(nodeId);
    if (ok) await loadAll();
    return ok;
  }

  Future<int> restoreAllMissingOriginals() async {
    final count = await _repo.restoreAllMissingOriginals();
    await loadAll();
    return count;
  }

  // ---- Tag Management (Optimistic, zero flicker) ----

  Future<TagItem> createTag(String name, {String colorHex = '#64A6AB'}) async {
    final tag = await _repo.createTag(name, colorHex: colorHex);
    if (!_tagById.containsKey(tag.id)) {
      _tags = [..._tags, tag]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _rebuildTagIndex();
      notifyListeners();
    }
    return tag;
  }

  Future<void> updateTag(TagItem tag) async {
    final idx = _tags.indexWhere((t) => t.id == tag.id);
    if (idx == -1) return;
    final previous = List<TagItem>.from(_tags);
    _tags[idx] = tag;
    _tags.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _rebuildTagIndex();
    notifyListeners();
    try {
      await _repo.updateTag(tag);
    } catch (e) {
      _tags = previous;
      _rebuildTagIndex();
      notifyListeners();
      _reportError('update tag', e);
    }
  }

  Future<void> deleteTag(String tagId) async {
    final prevTags = List<TagItem>.from(_tags);
    final prevEntityTags = _entityTagIds.map(
      (k, v) => MapEntry(k, Set<String>.from(v)),
    );
    _tags = _tags.where((t) => t.id != tagId).toList();
    for (final s in _entityTagIds.values) {
      s.remove(tagId);
    }
    _rebuildTagIndex();
    notifyListeners();
    try {
      await _repo.deleteTag(tagId);
    } catch (e) {
      _tags = prevTags;
      _entityTagIds = prevEntityTags;
      _rebuildTagIndex();
      notifyListeners();
      _reportError('delete tag', e);
    }
  }

  Future<void> mergeTags(String sourceTagId, String targetTagId) async {
    if (sourceTagId == targetTagId) return;
    await _repo.mergeTags(sourceTagId, targetTagId);
    for (final s in _entityTagIds.values) {
      if (s.remove(sourceTagId)) {
        s.add(targetTagId);
      }
    }
    _tags = _tags.where((t) => t.id != sourceTagId).toList();
    _rebuildTagIndex();
    notifyListeners();
  }

  Future<int> deleteUnusedTags() async {
    final count = await _repo.deleteUnusedTags();
    _tags = await _repo.getAllTags();
    _entityTagIds = await _repo.getAllEntityTagsMap();
    _rebuildTagIndex();
    notifyListeners();
    return count;
  }

  Future<void> toggleEntityTag(
    String tagId,
    String entityType,
    String entityId, {
    bool? attach,
  }) async {
    final key = _entityKey(entityType, entityId);
    final current = _entityTagIds.putIfAbsent(key, () => <String>{});
    final shouldAttach = attach ?? !current.contains(tagId);
    if (shouldAttach == current.contains(tagId)) return;

    if (shouldAttach) {
      current.add(tagId);
    } else {
      current.remove(tagId);
    }
    notifyListeners();

    try {
      await _repo.setEntityTag(tagId, entityType, entityId, shouldAttach);
    } catch (e) {
      if (shouldAttach) {
        current.remove(tagId);
      } else {
        current.add(tagId);
      }
      notifyListeners();
      _reportError('update tag', e);
    }
  }

  // ---- Checklists ----

  Future<List<ChecklistItem>> getChecklistsForNode(String nodeId) =>
      _repo.getChecklistsForNode(nodeId);

  Future<ChecklistItem> addChecklistItem({
    String? nodeId,
    String? practicalId,
    required String text,
  }) => _repo.addChecklistItem(
    nodeId: nodeId,
    practicalId: practicalId,
    text: text,
  );

  Future<void> toggleChecklistItem(String id, bool checked) =>
      _repo.toggleChecklistItem(id, checked);

  Future<void> deleteChecklistItem(String id) => _repo.deleteChecklistItem(id);

  SyllabusRepository get repository => _repo;
}
