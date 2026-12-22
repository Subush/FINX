import 'package:material_ui/material_ui.dart';

/// Restrained, neutral colour palette designed for long focused study sessions.
class AppColors {
  // Dark surface scale
  static const Color darkBg = Color(0xFF0D0F12);
  static const Color darkSurface = Color(0xFF14171C);
  static const Color darkCard = Color(0xFF1A1E24);
  static const Color darkElevated = Color(0xFF21262E);
  static const Color darkBorder = Color(0xFF2A303A);
  static const Color darkTextPrimary = Color(0xFFF2F4F7);
  static const Color darkTextSecondary = Color(0xFF98A2B3);
  static const Color darkTextMuted = Color(0xFF667085);

  // Light surface scale
  static const Color lightBg = Color(0xFFF6F7F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightElevated = Color(0xFFF0F2F5);
  static const Color lightBorder = Color(0xFFE2E6EC);
  static const Color lightTextPrimary = Color(0xFF101828);
  static const Color lightTextSecondary = Color(0xFF475467);
  static const Color lightTextMuted = Color(0xFF667085);

  // Single restrained primary accent (slate teal)
  static const Color accentDark = Color(0xFF64A6AB);
  static const Color accentLight = Color(0xFF2B6F74);

  // Semantic muted tones
  static const Color successDark = Color(0xFF5FB488);
  static const Color successLight = Color(0xFF1E7E52);
  static const Color warningDark = Color(0xFFD6A25E);
  static const Color warningLight = Color(0xFF9F6518);
  static const Color dangerDark = Color(0xFFD47676);
  static const Color dangerLight = Color(0xFFB33939);
  static const Color infoDark = Color(0xFF7CA4CC);
  static const Color infoLight = Color(0xFF2F6296);

  static Color priorityColor(String? priority, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    switch (priority) {
      case 'A+':
        return isDark ? dangerDark : dangerLight;
      case 'A':
        return isDark ? warningDark : warningLight;
      case 'B':
        return isDark ? accentDark : accentLight;
      case 'C':
        return isDark ? darkTextSecondary : lightTextSecondary;
      default:
        return isDark ? darkTextMuted : lightTextMuted;
    }
  }

  static Color topicStatusColor(String statusKey, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    switch (statusKey) {
      case 'completed':
        return isDark ? successDark : successLight;
      case 'well_prepared':
        return isDark ? accentDark : accentLight;
      case 'needs_revision':
        return isDark ? warningDark : warningLight;
      case 'learning':
        return isDark ? infoDark : infoLight;
      default:
        return isDark ? darkTextMuted : lightTextMuted;
    }
  }

  static Color questionStatusColor(String statusKey, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    switch (statusKey) {
      case 'completed':
        return isDark ? successDark : successLight;
      case 'revised':
        return isDark ? accentDark : accentLight;
      case 'needs_improvement':
        return isDark ? dangerDark : dangerLight;
      case 'attempted':
        return isDark ? infoDark : infoLight;
      default:
        return isDark ? darkTextMuted : lightTextMuted;
    }
  }

  static Color practicalStatusColor(String statusKey, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    switch (statusKey) {
      case 'completed':
        return isDark ? successDark : successLight;
      case 'viva_practised':
        return isDark ? accentDark : accentLight;
      case 'features_revised':
        return isDark ? infoDark : infoLight;
      case 'identified':
        return isDark ? warningDark : warningLight;
      default:
        return isDark ? darkTextMuted : lightTextMuted;
    }
  }
}
