import 'package:flutter/foundation.dart';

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
  List<String> _sourceLimitations = [];
  bool _loading = false;

  List<HierarchyNode> get nodes => _nodes;
  List<HierarchyNode> get archivedNodes => _archivedNodes;
  List<HierarchyNode> get deletedNodes => _deletedNodes;
  List<TagItem> get tags => _tags;
  List<String> get sourceLimitations => _sourceLimitations;
  bool get loading => _loading;

  List<HierarchyNode> get rootCourses =>
      _nodes.where((n) => n.parentId == null).toList();

  List<HierarchyNode> childrenOf(String? parentId) {
    if (parentId == null) return rootCourses;
    return _childrenMap[parentId] ?? const [];
  }

  HierarchyNode? byId(String? id) => id == null ? null : _nodeById[id];

  ProgressStats progressOf(String nodeId) => _progressMap[nodeId] ?? ProgressStats.empty;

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
    return ProgressStats(total: total, completed: completed, inProgress: inProgress);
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
    // Use up to 3 meaningful levels for tidy Drive/local folders
    final selected = crumbs.length > 3 ? [crumbs.first, crumbs[1], crumbs.last] : crumbs;
    return selected.map((c) => c.title).join('/');
  }

  List<HierarchyNode> get leafTopics =>
      _nodes.where((n) => childrenOf(n.id).isEmpty).toList();

  List<HierarchyNode> get weakTopics {
    final list = leafTopics
        .where((n) => n.status == 'needs_revision' || (n.status == 'not_started' && n.priority == 'A+'))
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
    final candidates = leafTopics.where((n) => n.status != 'completed').toList();
    candidates.sort((a, b) {
      // Due revision first, then needs_revision, then A+/A priority, then learning
      final aDue = a.nextRevisionAt != null && (DateTime.tryParse(a.nextRevisionAt!)?.isBefore(now) ?? false) ? 0 : 1;
      final bDue = b.nextRevisionAt != null && (DateTime.tryParse(b.nextRevisionAt!)?.isBefore(now) ?? false) ? 0 : 1;
      if (aDue != bDue) return aDue.compareTo(bDue);
      final aNeed = a.status == 'needs_revision' ? 0 : (a.status == 'learning' ? 1 : 2);
      final bNeed = b.status == 'needs_revision' ? 0 : (b.status == 'learning' ? 1 : 2);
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

  Future<void> loadAll() async {
    _loading = true;
    notifyListeners();
    _nodes = await _repo.getAllNodes();
    _archivedNodes = await _repo.getArchivedNodes();
    _deletedNodes = await _repo.getDeletedNodes();
    _studySecondsByNode = await _studyRepo.getActiveSecondsByNode();
    _tags = await _repo.getAllTags();
    _sourceLimitations = await _repo.getSourceLimitations();
    _rebuildIndexes();
    _loading = false;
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
    await loadAll();
    return created;
  }

  Future<void> updateNode(HierarchyNode node) async {
    await _repo.updateNode(node);
    await loadAll();
  }

  Future<void> updateStatus(String nodeId, String status, {List<int>? intervals}) async {
    await _repo.updateStatus(nodeId, status, revisionIntervalsDays: intervals);
    await loadAll();
  }

  Future<void> markOpened(String nodeId) async {
    await _repo.markOpened(nodeId);
    final idx = _nodes.indexWhere((n) => n.id == nodeId);
    if (idx != -1) {
      final now = DateTime.now().toUtc().toIso8601String();
      _nodes[idx] = _nodes[idx].copyWith(lastOpenedAt: now);
      _nodeById[nodeId] = _nodes[idx];
      notifyListeners();
    }
  }

  Future<void> toggleBookmark(String nodeId) async {
    final node = _nodeById[nodeId];
    if (node == null) return;
    await _repo.toggleBookmark(nodeId, !node.isBookmarked);
    await loadAll();
  }

  Future<bool> moveNode(String nodeId, String? newParentId) async {
    final ok = await _repo.moveNode(nodeId, newParentId);
    if (ok) await loadAll();
    return ok;
  }

  Future<void> reorderChildren(String? parentId, int oldIndex, int newIndex) async {
    final list = List<HierarchyNode>.from(childrenOf(parentId));
    if (newIndex > oldIndex) newIndex -= 1;
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);
    await _repo.reorderSiblings(list.map((e) => e.id).toList());
    await loadAll();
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

  Future<TagItem> createTag(String name) async {
    final tag = await _repo.createTag(name);
    _tags = await _repo.getAllTags();
    notifyListeners();
    return tag;
  }

  SyllabusRepository get repository => _repo;
}
