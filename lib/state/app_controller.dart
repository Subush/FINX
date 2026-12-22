import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../data/db/app_database.dart';
import '../data/services/notification_service.dart';
import '../data/services/seed_importer.dart';

class AppController extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.dark;
  bool _initialized = false;
  String? _initError;
  int _dailyGoalMinutes = AppConstants.defaultDailyGoalMinutes;
  int _weeklyGoalMinutes = AppConstants.defaultWeeklyGoalMinutes;
  List<int> _revisionIntervals = List<int>.from(AppConstants.defaultRevisionIntervals);
  bool _dailyDigestEnabled = false;
  int _dailyDigestHour = 9;
  int _dailyDigestMinute = 0;
  int _tabIndex = 0;

  ThemeMode get themeMode => _themeMode;
  bool get initialized => _initialized;
  String? get initError => _initError;
  int get dailyGoalMinutes => _dailyGoalMinutes;
  int get weeklyGoalMinutes => _weeklyGoalMinutes;
  List<int> get revisionIntervals => _revisionIntervals;
  bool get dailyDigestEnabled => _dailyDigestEnabled;
  int get dailyDigestHour => _dailyDigestHour;
  int get dailyDigestMinute => _dailyDigestMinute;
  int get tabIndex => _tabIndex;

  void setTab(int index) {
    if (_tabIndex == index) return;
    _tabIndex = index;
    notifyListeners();
  }

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeStr = prefs.getString('finx_theme_mode');
      if (themeStr == 'light') {
        _themeMode = ThemeMode.light;
      } else {
        _themeMode = ThemeMode.dark;
      }
      _dailyGoalMinutes = prefs.getInt('finx_daily_goal_min') ?? AppConstants.defaultDailyGoalMinutes;
      _weeklyGoalMinutes = prefs.getInt('finx_weekly_goal_min') ?? AppConstants.defaultWeeklyGoalMinutes;
      _dailyDigestEnabled = prefs.getBool('finx_digest_enabled') ?? false;
      _dailyDigestHour = prefs.getInt('finx_digest_hour') ?? 9;
      _dailyDigestMinute = prefs.getInt('finx_digest_min') ?? 0;
      final savedIntervals = prefs.getString('finx_revision_intervals');
      if (savedIntervals != null && savedIntervals.isNotEmpty) {
        final parsed = savedIntervals
            .split(',')
            .map((e) => int.tryParse(e.trim()))
            .whereType<int>()
            .where((n) => n > 0)
            .toList();
        if (parsed.isNotEmpty) _revisionIntervals = parsed;
      }

      final db = await AppDatabase.instance.database;
      await SeedImporter.seedIfNeeded(db);
      await NotificationService.instance.init();

      _initialized = true;
      _initError = null;
      notifyListeners();
    } catch (e) {
      _initError = e.toString();
      _initialized = true;
      notifyListeners();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('finx_theme_mode', mode == ThemeMode.light ? 'light' : 'dark');
  }

  Future<void> setGoals({required int dailyMinutes, required int weeklyMinutes}) async {
    _dailyGoalMinutes = dailyMinutes.clamp(15, 960);
    _weeklyGoalMinutes = weeklyMinutes.clamp(60, 6720);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('finx_daily_goal_min', _dailyGoalMinutes);
    await prefs.setInt('finx_weekly_goal_min', _weeklyGoalMinutes);
  }

  Future<void> setRevisionIntervals(List<int> intervals) async {
    final cleaned = intervals.where((d) => d > 0).toList()..sort();
    if (cleaned.isEmpty) return;
    _revisionIntervals = cleaned;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('finx_revision_intervals', cleaned.join(','));
  }

  Future<void> setDailyDigest({
    required bool enabled,
    int? hour,
    int? minute,
    int dueCount = 0,
  }) async {
    _dailyDigestEnabled = enabled;
    if (hour != null) _dailyDigestHour = hour.clamp(0, 23);
    if (minute != null) _dailyDigestMinute = minute.clamp(0, 59);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('finx_digest_enabled', _dailyDigestEnabled);
    await prefs.setInt('finx_digest_hour', _dailyDigestHour);
    await prefs.setInt('finx_digest_min', _dailyDigestMinute);
    await NotificationService.instance.scheduleDailyDigest(
      enabled: _dailyDigestEnabled,
      hour: _dailyDigestHour,
      minute: _dailyDigestMinute,
      dueCount: dueCount,
    );
  }
}
