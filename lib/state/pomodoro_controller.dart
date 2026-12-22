import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/formatters.dart';
import '../data/repositories/study_repository.dart';
import '../data/services/notification_service.dart';

enum PomodoroPhase { focus, shortBreak, longBreak }

enum PomodoroState { idle, running, paused }

/// Persistent Pomodoro timer that survives app closure/lock.
/// Strictly excludes paused intervals from recorded active study seconds.
class PomodoroController extends ChangeNotifier {
  final StudyRepository _studyRepo;
  VoidCallback? onSessionLogged;

  PomodoroController(this._studyRepo);

  int _focusMinutes = AppConstants.defaultFocusMinutes;
  int _shortBreakMinutes = AppConstants.defaultShortBreakMinutes;
  int _longBreakMinutes = AppConstants.defaultLongBreakMinutes;
  int _roundsBeforeLong = AppConstants.defaultRoundsBeforeLongBreak;

  PomodoroPhase _phase = PomodoroPhase.focus;
  PomodoroState _state = PomodoroState.idle;
  int _completedFocusRounds = 0;

  String? _linkedNodeId;
  String? _linkedNodeTitle;
  String? _linkedCourseId;

  // Timestamp-based precision so locking/killing the app never loses elapsed time
  DateTime? _sessionStartedAt;
  DateTime? _segmentResumedAt;
  DateTime? _pausedAt;
  int _accumulatedActiveSeconds = 0;
  int _accumulatedPausedSeconds = 0;

  Timer? _ticker;
  bool _completing = false;

  int get focusMinutes => _focusMinutes;
  int get shortBreakMinutes => _shortBreakMinutes;
  int get longBreakMinutes => _longBreakMinutes;
  int get roundsBeforeLong => _roundsBeforeLong;
  PomodoroPhase get phase => _phase;
  PomodoroState get state => _state;
  int get completedFocusRounds => _completedFocusRounds;
  String? get linkedNodeId => _linkedNodeId;
  String? get linkedNodeTitle => _linkedNodeTitle;

  bool get isVisible => _state != PomodoroState.idle;
  bool get isRunning => _state == PomodoroState.running;
  bool get isPaused => _state == PomodoroState.paused;

  int get plannedSeconds {
    switch (_phase) {
      case PomodoroPhase.focus:
        return _focusMinutes * 60;
      case PomodoroPhase.shortBreak:
        return _shortBreakMinutes * 60;
      case PomodoroPhase.longBreak:
        return _longBreakMinutes * 60;
    }
  }

  int get activeSeconds {
    var total = _accumulatedActiveSeconds;
    if (_state == PomodoroState.running && _segmentResumedAt != null) {
      total += DateTime.now().difference(_segmentResumedAt!).inSeconds;
    }
    return total < 0 ? 0 : total;
  }

  int get pausedSeconds {
    var total = _accumulatedPausedSeconds;
    if (_state == PomodoroState.paused && _pausedAt != null) {
      total += DateTime.now().difference(_pausedAt!).inSeconds;
    }
    return total < 0 ? 0 : total;
  }

  int get remainingSeconds {
    final rem = plannedSeconds - activeSeconds;
    return rem < 0 ? 0 : rem;
  }

  double get progress {
    if (plannedSeconds == 0) return 0;
    return (activeSeconds / plannedSeconds).clamp(0.0, 1.0);
  }

  String get phaseLabel {
    switch (_phase) {
      case PomodoroPhase.focus:
        return 'Focus';
      case PomodoroPhase.shortBreak:
        return 'Short Break';
      case PomodoroPhase.longBreak:
        return 'Long Break';
    }
  }

  String get _sessionTypeKey {
    switch (_phase) {
      case PomodoroPhase.focus:
        return 'pomodoro';
      case PomodoroPhase.shortBreak:
        return 'short_break';
      case PomodoroPhase.longBreak:
        return 'long_break';
    }
  }

  Future<void> loadPersistedState() async {
    final prefs = await SharedPreferences.getInstance();
    _focusMinutes =
        prefs.getInt('pomo_focus_min') ?? AppConstants.defaultFocusMinutes;
    _shortBreakMinutes =
        prefs.getInt('pomo_short_min') ?? AppConstants.defaultShortBreakMinutes;
    _longBreakMinutes =
        prefs.getInt('pomo_long_min') ?? AppConstants.defaultLongBreakMinutes;
    _roundsBeforeLong =
        prefs.getInt('pomo_rounds_long') ??
        AppConstants.defaultRoundsBeforeLongBreak;

    final phaseIdx = prefs.getInt('pomo_phase') ?? 0;
    _phase = PomodoroPhase
        .values[phaseIdx.clamp(0, PomodoroPhase.values.length - 1)];
    final stateIdx = prefs.getInt('pomo_state') ?? 0;
    _state = PomodoroState
        .values[stateIdx.clamp(0, PomodoroState.values.length - 1)];
    _completedFocusRounds = prefs.getInt('pomo_completed_rounds') ?? 0;
    _linkedNodeId = prefs.getString('pomo_node_id');
    _linkedNodeTitle = prefs.getString('pomo_node_title');
    _linkedCourseId = prefs.getString('pomo_course_id');
    _accumulatedActiveSeconds = prefs.getInt('pomo_acc_active') ?? 0;
    _accumulatedPausedSeconds = prefs.getInt('pomo_acc_paused') ?? 0;

    final startedIso = prefs.getString('pomo_started_at');
    _sessionStartedAt = startedIso != null
        ? DateTime.tryParse(startedIso)
        : null;
    final resumedIso = prefs.getString('pomo_resumed_at');
    _segmentResumedAt = resumedIso != null
        ? DateTime.tryParse(resumedIso)
        : null;
    final pausedIso = prefs.getString('pomo_paused_at');
    _pausedAt = pausedIso != null ? DateTime.tryParse(pausedIso) : null;

    if (_state == PomodoroState.running) {
      if (remainingSeconds <= 0) {
        await _completeCurrentPhase(autoStartNext: false);
      } else {
        _startTicker();
      }
    }
    notifyListeners();
  }

  Future<void> updateDurations({
    required int focusMinutes,
    required int shortBreakMinutes,
    required int longBreakMinutes,
    int roundsBeforeLong = 4,
  }) async {
    _focusMinutes = focusMinutes.clamp(1, 180);
    _shortBreakMinutes = shortBreakMinutes.clamp(1, 60);
    _longBreakMinutes = longBreakMinutes.clamp(1, 90);
    _roundsBeforeLong = roundsBeforeLong.clamp(1, 12);
    await _persist();
    notifyListeners();
  }

  void setLinkedTopic({String? nodeId, String? nodeTitle, String? courseId}) {
    _linkedNodeId = nodeId;
    _linkedNodeTitle = nodeTitle;
    _linkedCourseId = courseId;
    _persist();
    notifyListeners();
  }

  void selectPhase(PomodoroPhase phase) {
    if (_state != PomodoroState.idle) return;
    _phase = phase;
    _accumulatedActiveSeconds = 0;
    _accumulatedPausedSeconds = 0;
    _persist();
    notifyListeners();
  }

  Future<void> start({
    String? nodeId,
    String? nodeTitle,
    String? courseId,
  }) async {
    if (nodeId != null) {
      _linkedNodeId = nodeId;
      _linkedNodeTitle = nodeTitle;
      _linkedCourseId = courseId;
    }
    final now = DateTime.now();
    _sessionStartedAt ??= now;
    _segmentResumedAt = now;
    _pausedAt = null;
    _state = PomodoroState.running;
    _startTicker();
    await _persist();
    _pushOngoingNotification();
    notifyListeners();
  }

  Future<void> pause() async {
    if (_state != PomodoroState.running) return;
    final now = DateTime.now();
    if (_segmentResumedAt != null) {
      _accumulatedActiveSeconds += now.difference(_segmentResumedAt!).inSeconds;
    }
    _segmentResumedAt = null;
    _pausedAt = now;
    _state = PomodoroState.paused;
    _ticker?.cancel();
    await _persist();
    await NotificationService.instance.showPomodoroOngoing(
      title: '$phaseLabel paused (${Formatters.timerClock(remainingSeconds)})',
      body: _linkedNodeTitle ?? 'FINX study timer',
    );
    notifyListeners();
  }

  Future<void> resume() async {
    if (_state != PomodoroState.paused) return;
    final now = DateTime.now();
    if (_pausedAt != null) {
      _accumulatedPausedSeconds += now.difference(_pausedAt!).inSeconds;
    }
    _pausedAt = null;
    _segmentResumedAt = now;
    _state = PomodoroState.running;
    _startTicker();
    await _persist();
    _pushOngoingNotification();
    notifyListeners();
  }

  Future<void> reset({bool savePartial = false}) async {
    final active = activeSeconds;
    final paused = pausedSeconds;
    if (savePartial && active >= 15 && _phase == PomodoroPhase.focus) {
      await _studyRepo.logSession(
        nodeId: _linkedNodeId,
        courseId: _linkedCourseId,
        sessionType: _sessionTypeKey,
        startedAt: (_sessionStartedAt ?? DateTime.now())
            .toUtc()
            .toIso8601String(),
        endedAt: Formatters.nowIso(),
        activeSeconds: active,
        pausedSeconds: paused,
        plannedSeconds: plannedSeconds,
        completed: false,
      );
      onSessionLogged?.call();
    }
    _ticker?.cancel();
    _state = PomodoroState.idle;
    _sessionStartedAt = null;
    _segmentResumedAt = null;
    _pausedAt = null;
    _accumulatedActiveSeconds = 0;
    _accumulatedPausedSeconds = 0;
    await NotificationService.instance.cancelPomodoroOngoing();
    await _persist();
    notifyListeners();
  }

  Future<void> skip({bool saveCompletedFocus = true}) async {
    final active = activeSeconds;
    final paused = pausedSeconds;
    if (saveCompletedFocus && active >= 15) {
      await _studyRepo.logSession(
        nodeId: _linkedNodeId,
        courseId: _linkedCourseId,
        sessionType: _sessionTypeKey,
        startedAt: (_sessionStartedAt ?? DateTime.now())
            .toUtc()
            .toIso8601String(),
        endedAt: Formatters.nowIso(),
        activeSeconds: active,
        pausedSeconds: paused,
        plannedSeconds: plannedSeconds,
        completed: false,
      );
      onSessionLogged?.call();
    }
    _advancePhase();
    await _persist();
    notifyListeners();
  }

  void _advancePhase() {
    _ticker?.cancel();
    if (_phase == PomodoroPhase.focus) {
      _completedFocusRounds += 1;
      if (_completedFocusRounds % _roundsBeforeLong == 0) {
        _phase = PomodoroPhase.longBreak;
      } else {
        _phase = PomodoroPhase.shortBreak;
      }
    } else {
      _phase = PomodoroPhase.focus;
    }
    _state = PomodoroState.idle;
    _sessionStartedAt = null;
    _segmentResumedAt = null;
    _pausedAt = null;
    _accumulatedActiveSeconds = 0;
    _accumulatedPausedSeconds = 0;
    NotificationService.instance.cancelPomodoroOngoing();
  }

  Future<void> _completeCurrentPhase({bool autoStartNext = false}) async {
    if (_completing) return;
    _completing = true;
    _ticker?.cancel();
    try {
      final recordedActive = plannedSeconds;
      final recordedPaused = pausedSeconds;
      final completedLabel = phaseLabel;
      await _studyRepo.logSession(
        nodeId: _linkedNodeId,
        courseId: _linkedCourseId,
        sessionType: _sessionTypeKey,
        startedAt: (_sessionStartedAt ?? DateTime.now())
            .toUtc()
            .toIso8601String(),
        endedAt: Formatters.nowIso(),
        activeSeconds: recordedActive,
        pausedSeconds: recordedPaused,
        plannedSeconds: plannedSeconds,
        completed: true,
      );
      onSessionLogged?.call();
      _advancePhase();
      await _persist();
      await NotificationService.instance.showPomodoroFinished(
        title: '$completedLabel completed',
        body: _linkedNodeTitle != null
            ? 'Session logged for $_linkedNodeTitle. Ready for $phaseLabel.'
            : 'Ready for $phaseLabel.',
      );
      if (autoStartNext) {
        await start();
      } else {
        notifyListeners();
      }
    } finally {
      _completing = false;
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_state != PomodoroState.running) return;
      if (remainingSeconds <= 0) {
        _completeCurrentPhase();
      } else {
        if (remainingSeconds % 15 == 0) {
          _pushOngoingNotification();
        }
        notifyListeners();
      }
    });
  }

  void _pushOngoingNotification() {
    NotificationService.instance.showPomodoroOngoing(
      title: '$phaseLabel · ${Formatters.timerClock(remainingSeconds)}',
      body: _linkedNodeTitle ?? 'FINX study timer active',
    );
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('pomo_focus_min', _focusMinutes);
    await prefs.setInt('pomo_short_min', _shortBreakMinutes);
    await prefs.setInt('pomo_long_min', _longBreakMinutes);
    await prefs.setInt('pomo_rounds_long', _roundsBeforeLong);
    await prefs.setInt('pomo_phase', _phase.index);
    await prefs.setInt('pomo_state', _state.index);
    await prefs.setInt('pomo_completed_rounds', _completedFocusRounds);
    if (_linkedNodeId != null) {
      await prefs.setString('pomo_node_id', _linkedNodeId!);
    } else {
      await prefs.remove('pomo_node_id');
    }
    if (_linkedNodeTitle != null) {
      await prefs.setString('pomo_node_title', _linkedNodeTitle!);
    } else {
      await prefs.remove('pomo_node_title');
    }
    if (_linkedCourseId != null) {
      await prefs.setString('pomo_course_id', _linkedCourseId!);
    } else {
      await prefs.remove('pomo_course_id');
    }
    await prefs.setInt('pomo_acc_active', _accumulatedActiveSeconds);
    await prefs.setInt('pomo_acc_paused', _accumulatedPausedSeconds);
    if (_sessionStartedAt != null) {
      await prefs.setString(
        'pomo_started_at',
        _sessionStartedAt!.toIso8601String(),
      );
    } else {
      await prefs.remove('pomo_started_at');
    }
    if (_segmentResumedAt != null) {
      await prefs.setString(
        'pomo_resumed_at',
        _segmentResumedAt!.toIso8601String(),
      );
    } else {
      await prefs.remove('pomo_resumed_at');
    }
    if (_pausedAt != null) {
      await prefs.setString('pomo_paused_at', _pausedAt!.toIso8601String());
    } else {
      await prefs.remove('pomo_paused_at');
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
