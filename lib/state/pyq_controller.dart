import 'package:flutter/foundation.dart';

import '../data/models/node_progress.dart';
import '../data/models/question_item.dart';
import '../data/repositories/question_repository.dart';

class PyqController extends ChangeNotifier {
  final QuestionRepository _repo;
  PyqController(this._repo);

  List<QuestionItem> _questions = [];
  List<QuestionItem> _deleted = [];
  bool _loading = false;

  List<QuestionItem> get questions => _questions;
  List<QuestionItem> get deletedQuestions => _deleted;
  bool get loading => _loading;

  ProgressStats get overallProgress => ProgressStats(
        total: _questions.length,
        completed: _questions.where((q) => q.isCompleted).length,
        inProgress: _questions.where((q) => q.status != 'not_attempted' && !q.isCompleted).length,
      );

  ProgressStats progressForCollection(String collectionType) {
    final list = _questions.where((q) => q.collectionType == collectionType).toList();
    return ProgressStats(
      total: list.length,
      completed: list.where((q) => q.isCompleted).length,
      inProgress: list.where((q) => q.status != 'not_attempted' && !q.isCompleted).length,
    );
  }

  List<QuestionItem> get bookmarked => _questions.where((q) => q.isBookmarked).toList();

  List<QuestionItem> get unanswered => _questions.where((q) => q.status == 'not_attempted').toList();

  List<QuestionItem> forNode(String nodeId) =>
      _questions.where((q) => q.linkedNodeIds.contains(nodeId)).toList();

  Future<void> loadAll() async {
    _loading = true;
    notifyListeners();
    _questions = await _repo.getAllQuestions();
    _deleted = await _repo.getDeletedQuestions();
    _loading = false;
    notifyListeners();
  }

  Future<QuestionItem> createQuestion({
    required String collectionType,
    required String questionFormat,
    required String questionText,
    String? programme,
    String? systemOrUnit,
    List<String> years = const [],
    double? marks,
    String? priority,
    String? studyDirection,
    List<String> linkedNodeIds = const [],
  }) async {
    final item = await _repo.createQuestion(
      collectionType: collectionType,
      questionFormat: questionFormat,
      questionText: questionText,
      programme: programme,
      systemOrUnit: systemOrUnit,
      years: years,
      marks: marks,
      priority: priority,
      studyDirection: studyDirection,
      linkedNodeIds: linkedNodeIds,
    );
    await loadAll();
    return item;
  }

  Future<void> updateQuestion(QuestionItem item) async {
    await _repo.updateQuestion(item);
    await loadAll();
  }

  Future<void> updateStatus(String id, String status) async {
    await _repo.updateStatus(id, status);
    await loadAll();
  }

  Future<void> saveUserAnswer(String id, String answer) async {
    await _repo.saveUserAnswer(id, answer);
    await loadAll();
  }

  Future<void> toggleBookmark(String id) async {
    final q = _questions.where((e) => e.id == id).firstOrNull;
    if (q == null) return;
    await _repo.toggleBookmark(id, !q.isBookmarked);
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
