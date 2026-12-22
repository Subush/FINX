import 'package:flutter/foundation.dart';

import '../data/models/node_progress.dart';
import '../data/models/practical_item.dart';
import '../data/repositories/practical_repository.dart';

class PracticalController extends ChangeNotifier {
  final PracticalRepository _repo;
  PracticalController(this._repo);

  List<PracticalStationGroup> _groups = [];
  List<PracticalItem> _items = [];
  List<PracticalItem> _deleted = [];
  List<String> _unverifiedGaps = [];
  bool _loading = false;

  List<PracticalStationGroup> get groups => _groups;
  List<PracticalItem> get items => _items;
  List<PracticalItem> get deletedItems => _deleted;
  List<String> get unverifiedGaps => _unverifiedGaps;
  bool get loading => _loading;

  List<String> get subjects {
    final set = <String>{for (final i in _items) i.subject};
    final list = set.toList()..sort();
    return list;
  }

  ProgressStats get overallProgress => ProgressStats(
        total: _items.length,
        completed: _items.where((i) => i.isCompleted).length,
        inProgress: _items.where((i) => i.status != 'not_studied' && !i.isCompleted).length,
      );

  ProgressStats progressForSubject(String subject) {
    final list = _items.where((i) => i.subject == subject).toList();
    return ProgressStats(
      total: list.length,
      completed: list.where((i) => i.isCompleted).length,
      inProgress: list.where((i) => i.status != 'not_studied' && !i.isCompleted).length,
    );
  }

  Future<void> loadAll() async {
    _loading = true;
    notifyListeners();
    _groups = await _repo.getGroups();
    _items = await _repo.getAllItems();
    _deleted = await _repo.getDeletedItems();
    _unverifiedGaps = await _repo.getUnverifiedGaps();
    _loading = false;
    notifyListeners();
  }

  Future<PracticalItem> createItem({
    required String subject,
    required String category,
    required String title,
    List<String> checklist = const [],
    String? priority,
    String? nodeId,
  }) async {
    final item = await _repo.createItem(
      subject: subject,
      category: category,
      title: title,
      checklist: checklist,
      priority: priority,
      nodeId: nodeId,
    );
    await loadAll();
    return item;
  }

  Future<void> updateStatus(String id, String status) async {
    await _repo.updateStatus(id, status);
    await loadAll();
  }

  Future<void> saveNotes(String id, String notes) async {
    await _repo.saveNotes(id, notes);
    await loadAll();
  }

  Future<void> toggleBookmark(String id) async {
    final item = _items.where((e) => e.id == id).firstOrNull;
    if (item == null) return;
    await _repo.toggleBookmark(id, !item.isBookmarked);
    await loadAll();
  }

  Future<void> softDelete(String id) async {
    await _repo.softDelete(id);
    await loadAll();
  }

  Future<void> restore(String id) async {
    await _repo.restore(id);
    await loadAll();
  }

  Future<void> permanentlyDelete(String id) async {
    await _repo.permanentlyDelete(id);
    await loadAll();
  }
}
