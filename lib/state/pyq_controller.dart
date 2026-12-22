import 'package:flutter/foundation.dart';

import '../core/utils/formatters.dart';
import '../data/models/node_progress.dart';
import '../data/models/question_item.dart';
import '../data/repositories/question_repository.dart';

class PyqController extends ChangeNotifier {
  final QuestionRepository _repo;
  PyqController(this._repo);

  List<QuestionItem> _questions = [];
  List<QuestionItem> _deleted = [];
  bool _loading = false;
  bool _hasLoaded = false;

  void Function(String message)? onMutationError;

  List<QuestionItem> get questions => _questions;
  List<QuestionItem> get deletedQuestions => _deleted;
  bool get loading => _loading && !_hasLoaded;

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

  List<QuestionItem> get dueRevisions {
    final now = DateTime.now().toUtc();
    return _questions.where((q) {
      if (q.nextRevisionAt == null) return false;
      final dt = DateTime.tryParse(q.nextRevisionAt!);
      return dt != null && !dt.isAfter(now);
    }).toList();
  }

  List<QuestionItem> forNode(String nodeId) =>
      _questions.where((q) => q.linkedNodeIds.contains(nodeId)).toList();

  Future<void> loadAll({bool showSpinner = false}) async {
    if (showSpinner || !_hasLoaded) {
      _loading = true;
      notifyListeners();
    }
    _questions = await _repo.getAllQuestions();
    _deleted = await _repo.getDeletedQuestions();
    _loading = false;
    _hasLoaded = true;
    notifyListeners();
  }

  void _reportError(String action, Object e) {
    onMutationError?.call('Could not $action: $e');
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
    final item = await _repo.createQuestion(
      collectionType: collectionType,
      questionFormat: questionFormat,
      questionText: questionText,
      programme: programme,
      systemOrUnit: systemOrUnit,
      sectionHeading: sectionHeading,
      evidenceText: evidenceText,
      years: years,
      yearUncertain: yearUncertain,
      marks: marks,
      priority: priority,
      studyDirection: studyDirection,
      userAnswer: userAnswer,
      flags: flags,
      nextRevisionAt: nextRevisionAt,
      revisionCount: revisionCount,
      linkedNodeIds: linkedNodeIds,
    );
    _questions = [item, ..._questions];
    notifyListeners();
    return item;
  }

  Future<void> updateQuestion(QuestionItem item) async {
    final idx = _questions.indexWhere((q) => q.id == item.id);
    if (idx == -1) return;
    final previous = _questions[idx];
    final optimistic = item.copyWith(updatedAt: Formatters.nowIso());
    _questions[idx] = optimistic;
    notifyListeners();
    try {
      await _repo.updateQuestion(optimistic);
    } catch (e) {
      _questions[idx] = previous;
      notifyListeners();
      _reportError('update question', e);
      rethrow;
    }
  }

  Future<void> updateStatus(String id, String status) async {
    final idx = _questions.indexWhere((q) => q.id == id);
    if (idx == -1) return;
    final previous = _questions[idx];
    final isAttempt = status != 'not_attempted';
    final now = Formatters.nowIso();
    _questions[idx] = previous.copyWith(
      status: status,
      attemptCount: previous.attemptCount + (isAttempt ? 1 : 0),
      lastAttemptedAt: isAttempt ? now : previous.lastAttemptedAt,
      updatedAt: now,
    );
    notifyListeners();
    try {
      await _repo.updateStatus(id, status);
    } catch (e) {
      final restoreIdx = _questions.indexWhere((q) => q.id == id);
      if (restoreIdx != -1) {
        _questions[restoreIdx] = previous;
        notifyListeners();
      }
      _reportError('update status', e);
    }
  }

  Future<void> updateRevision(
    String id, {
    required String? nextRevisionAt,
    int? revisionCount,
  }) async {
    final idx = _questions.indexWhere((q) => q.id == id);
    if (idx == -1) return;
    final previous = _questions[idx];
    _questions[idx] = previous.copyWith(
      nextRevisionAt: nextRevisionAt,
      clearNextRevisionAt: nextRevisionAt == null,
      revisionCount: revisionCount ?? previous.revisionCount,
      updatedAt: Formatters.nowIso(),
    );
    notifyListeners();
    try {
      await _repo.updateRevision(id, nextRevisionAt: nextRevisionAt, revisionCount: revisionCount);
    } catch (e) {
      final restoreIdx = _questions.indexWhere((q) => q.id == id);
      if (restoreIdx != -1) {
        _questions[restoreIdx] = previous;
        notifyListeners();
      }
      _reportError('update revision reminder', e);
    }
  }

  Future<void> saveUserAnswer(String id, String answer) async {
    final idx = _questions.indexWhere((q) => q.id == id);
    if (idx == -1) return;
    final previous = _questions[idx];
    _questions[idx] = previous.copyWith(
      userAnswer: answer,
      clearUserAnswer: answer.isEmpty,
      updatedAt: Formatters.nowIso(),
    );
    notifyListeners();
    try {
      await _repo.saveUserAnswer(id, answer);
    } catch (e) {
      final restoreIdx = _questions.indexWhere((q) => q.id == id);
      if (restoreIdx != -1) {
        _questions[restoreIdx] = previous;
        notifyListeners();
      }
      _reportError('save answer', e);
    }
  }

  Future<void> toggleBookmark(String id) async {
    final idx = _questions.indexWhere((q) => q.id == id);
    if (idx == -1) return;
    final previous = _questions[idx];
    final next = !previous.isBookmarked;
    _questions[idx] = previous.copyWith(isBookmarked: next, updatedAt: Formatters.nowIso());
    notifyListeners();
    try {
      await _repo.toggleBookmark(id, next);
    } catch (e) {
      final restoreIdx = _questions.indexWhere((q) => q.id == id);
      if (restoreIdx != -1) {
        _questions[restoreIdx] = previous;
        notifyListeners();
      }
      _reportError('update bookmark', e);
    }
  }

  Future<void> softDelete(String id) async {
    final idx = _questions.indexWhere((q) => q.id == id);
    QuestionItem? removed;
    if (idx != -1) {
      removed = _questions.removeAt(idx);
      _deleted = [removed.copyWith(deletedAt: Formatters.nowIso()), ..._deleted];
      notifyListeners();
    }
    try {
      await _repo.softDelete(id);
    } catch (e) {
      if (removed != null) {
        await loadAll();
      }
      _reportError('delete question', e);
    }
  }

  Future<void> restore(String id) async {
    await _repo.restore(id);
    await loadAll();
  }

  Future<void> permanentlyDelete(String id) async {
    await _repo.permanentlyDelete(id);
    await loadAll();
  }

  Future<int> clearAllQuestions({bool permanent = false}) async {
    final count = await _repo.clearAllQuestions(permanent: permanent);
    await loadAll();
    return count;
  }

  Future<void> unlinkAllNodes() async {
    await _repo.unlinkAllNodes();
    await loadAll();
  }

  QuestionRepository get repository => _repo;
}
