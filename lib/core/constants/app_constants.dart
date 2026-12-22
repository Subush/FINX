/// Core application constants, status enums, and attribution.
library;

class AppConstants {
  static const String appName = 'FINX';
  static const String appSubtitle = 'Study Management & Syllabus Tracker';
  static const String appVersion = '1.0.0';
  static const String attribution = 'Made by Subash';
  static const String driveVaultFolderName = 'FINX Study Vault';
  static const String dbFileName = 'finx_study.db';
  static const int dbVersion = 1;
  static const String seedVersion = '1.0.0';

  // Default Pomodoro durations (minutes)
  static const int defaultFocusMinutes = 25;
  static const int defaultShortBreakMinutes = 5;
  static const int defaultLongBreakMinutes = 15;
  static const int defaultRoundsBeforeLongBreak = 4;

  // Default study goals (minutes)
  static const int defaultDailyGoalMinutes = 180;
  static const int defaultWeeklyGoalMinutes = 1260;

  // Default spaced revision intervals (days)
  static const List<int> defaultRevisionIntervals = [1, 3, 7, 14, 30];

  // Customizable node types available in the editor
  static const List<String> defaultNodeTypes = [
    'course',
    'programme',
    'system',
    'unit',
    'category',
    'subject',
    'chapter',
    'topic',
    'subtopic',
    'custom',
  ];

  // Priority levels
  static const List<String> priorities = ['A+', 'A', 'B', 'C'];
}

enum TopicStatus {
  notStarted('not_started', 'Not started'),
  learning('learning', 'Learning'),
  needsRevision('needs_revision', 'Needs revision'),
  wellPrepared('well_prepared', 'Well prepared'),
  completed('completed', 'Completed');

  const TopicStatus(this.key, this.label);
  final String key;
  final String label;

  static TopicStatus fromKey(String? key) {
    return TopicStatus.values.firstWhere(
      (e) => e.key == key,
      orElse: () => TopicStatus.notStarted,
    );
  }
}

enum QuestionStatus {
  notAttempted('not_attempted', 'Not attempted'),
  attempted('attempted', 'Attempted'),
  needsImprovement('needs_improvement', 'Needs improvement'),
  revised('revised', 'Revised'),
  completed('completed', 'Completed');

  const QuestionStatus(this.key, this.label);
  final String key;
  final String label;

  static QuestionStatus fromKey(String? key) {
    return QuestionStatus.values.firstWhere(
      (e) => e.key == key,
      orElse: () => QuestionStatus.notAttempted,
    );
  }
}

enum PracticalStatus {
  notStudied('not_studied', 'Not studied'),
  identified('identified', 'Identified'),
  featuresRevised('features_revised', 'Features revised'),
  vivaPractised('viva_practised', 'Viva practised'),
  completed('completed', 'Completed');

  const PracticalStatus(this.key, this.label);
  final String key;
  final String label;

  static PracticalStatus fromKey(String? key) {
    return PracticalStatus.values.firstWhere(
      (e) => e.key == key,
      orElse: () => PracticalStatus.notStudied,
    );
  }
}

enum QuestionCollectionType {
  actualPyq('actual_pyq', 'Actual PYQ'),
  groupedPattern('grouped_pyq_pattern', 'Grouped Pattern'),
  userCreated('user_created', 'My Question'),
  practiceQuestion('practice_question', 'Practice');

  const QuestionCollectionType(this.key, this.label);
  final String key;
  final String label;

  static QuestionCollectionType fromKey(String? key) {
    return QuestionCollectionType.values.firstWhere(
      (e) => e.key == key,
      orElse: () => QuestionCollectionType.groupedPattern,
    );
  }
}

enum QuestionFormat {
  shortAnswer('short_answer', 'Short answer'),
  shortNote('short_note', 'Short note'),
  longQuestion('long_question', 'Long question'),
  viva('viva', 'Viva'),
  spotter('spotter', 'Spotter'),
  diagramLabel('diagram_label', 'Diagram labelling'),
  matching('matching', 'Matching'),
  ordering('ordering', 'Ordering');

  const QuestionFormat(this.key, this.label);
  final String key;
  final String label;

  static QuestionFormat fromKey(String? key) {
    return QuestionFormat.values.firstWhere(
      (e) => e.key == key,
      orElse: () => QuestionFormat.shortNote,
    );
  }
}
