# FINX — Changelog

## [1.0.0-build] — 2026-12-22
### Fixed
- Migrated all 28 `package:flutter/material.dart` imports in `lib/` to `package:material_ui/material_ui.dart` for Flutter 3.50 compatibility.
- Removed unused `manifest` variable in `lib/data/services/seed_importer.dart`.
- Adopted Dart null-aware map elements in `lib/data/repositories/vault_repository.dart`.
- Read `revisionIntervals` before the async gap in `lib/ui/screens/syllabus/syllabus_screen.dart` to resolve `use_build_context_synchronously`.
- Updated Android `compileSdk` from `flutter.compileSdkVersion` (36) to `37` in `android/app/build.gradle.kts` to satisfy `flutter_local_notifications` and `androidx.core:1.19.0`.

### Verified
- `flutter analyze`: 0 issues found.
- `flutter test`: 3/3 unit tests passing.
- `flutter build apk --release`: built `build/app/outputs/flutter-apk/app-release.apk` (60.9 MB, signed with debug key).

## [0.1.0-phase0] — 2026-12-22
### Added
- Copied primary source `source/MBBS_First_Year_Master_Syllabus_PYQ_Practical_Index.md` (1,273 lines, SHA-256 verified).
- Added deterministic Phase 0 extractor/verifier `tools/extract_master_data.py`.
- Generated and reconciled:
  - `MASTER_SYLLABUS.md`
  - `MASTER_SYLLABUS.json` (416 nodes; 328/328 Part I & II bullets; 0 missing, 0 duplicate)
  - `MASTER_PYQ.json` (58/58 grouped PYQ patterns; 58/58 linked to syllabus nodes; marks preserved as `null`; OCR/year uncertainty flags retained)
  - `MASTER_PRACTICALS.json` (9 Anatomy OSPE station groups, 112 practical items, 17 priority notes, 4 usage guidelines, 5 unverified gaps, 4 appendix source refs)
  - `IMPORT_REPORT.md`
  - `SOURCE_MANIFEST.json`
- Added `AGENTS.md`, `ROADMAP.md`, `CHANGELOG.md`, `HANDOFF.md`, and `.gitignore`.
