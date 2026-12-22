# FINX — Project Handoff

- **Last updated:** 2026-12-22
- **Current milestone:** Audit cleanup complete — application code analyzed cleanly (0 issues), tests pass (15/15).
- **GitHub repo:** `https://github.com/Subush/FINX` (branch `main`)

## Completed Work
- **Phase 0 — Complete syllabus extraction and reconciliation:**
  - Source archived at `source/MBBS_First_Year_Master_Syllabus_PYQ_Practical_Index.md`.
  - Extractor at `tools/extract_master_data.py`.
  - Verified exports at repo root:
    - `MASTER_SYLLABUS.md`
    - `MASTER_SYLLABUS.json` (416 nodes: 1 course, 2 programmes, 3 IBMS systems, 7 CM units, 19 subjects, 56 topics, 328 subtopics)
    - `MASTER_PYQ.json` (58 grouped patterns, 58/58 conservatively linked to syllabus nodes, A+:12, A:29, B:16, C:1)
    - `MASTER_PRACTICALS.json` (9 OSPE station groups, 112 items, 17 priority notes, 5 unverified gaps)
    - `IMPORT_REPORT.md`
    - `SOURCE_MANIFEST.json`
- **Build & Static Analysis Fixes (2026-12-22):**
  - Migrated 28 `package:flutter/material.dart` imports in `lib/` to `package:material_ui/material_ui.dart`.
  - Fixed unused variable in `lib/data/services/seed_importer.dart`.
  - Fixed null-aware map element lints in `lib/data/repositories/vault_repository.dart`.
  - Fixed `use_build_context_synchronously` in `lib/ui/screens/syllabus/syllabus_screen.dart`.
  - Updated `compileSdk = 37` in `android/app/build.gradle.kts` for `flutter_local_notifications` and `androidx.core:1.19.0`.
  - Verified `flutter analyze` (0 issues), `flutter test` (3/3 passed), and `flutter build apk --release` (60.9 MB APK).
- **Audit Cleanup & Refactoring (2026-12-22):**
  - Fixed duplicate attachment import leak by hashing before copying into the vault (`LocalStorageService.computeSha256` + `VaultController.importAttachment`).
  - Added full attachment Recycle Bin support (`getDeletedAttachments`, `restoreAttachment`, `permanentlyDeleteAttachment`) in `VaultRepository`, `VaultController`, and `RecycleBinScreen`.
  - Eliminated unnecessary 1 Hz Pomodoro rebuilds in `HomeScreen`, `StudyScreen`, and `TopicWorkspaceScreen`, and guarded `PomodoroController._completeCurrentPhase` against re-entrant ticks.
  - Wired `onMutationError` rollback callbacks to `FinxApp.scaffoldMessengerKey`.
  - Wrapped permanent delete methods in transactions cleaning up `entity_tags` and `checklists` across `SyllabusRepository`, `VaultRepository`, and `PracticalRepository`.
  - Preserved `last_attempted_at` on status reset in `QuestionRepository.updateStatus`; parallelized `SyllabusController.loadAll` with `Future.wait`; routed checklist CRUD in `TopicWorkspaceScreen` through `SyllabusController`.
  - Disposed local dialog `TextEditingController`s in `finally` blocks across 6 screens/widgets.
  - Removed unused `cupertino_icons` dependency and dead `SyllabusRepository.getTagUsageCounts()`.
  - Streamed ZIP backups via `ZipFileEncoder` in `ExportService.createFullZipBackup`.
  - Added `test/audit_cleanup_test.dart` (4 new tests; 15/15 total passing).

## Environment & Toolchain
- Flutter `3.50.0` (channel stable), Dart `3.14.0`
- Java `21` (`JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64`)
- Android SDK platforms `android-34`, `android-35`, `android-36`, `android-37.0`; build-tools `33.0.2`, `34.0.0`, `35.0.0`, `36.0.0`; NDK `28.2`; CMake `3.22.1`
- Python `3.12`

## Unfinished Work / Notes
- Release APK is currently signed with the Android **debug** signing config in `android/app/build.gradle.kts`; configure a proper release keystore before store/public distribution.
- Runtime verification on a physical Android device/emulator has not been performed in this headless environment.
- Google Drive sync requires user-supplied OAuth / `google-services.json` configuration (never commit credentials to Git).

## Known Issues / Source Limitations
- Source Markdown does not list per-question marks (kept as `null`).
- Community Medicine scan page 6 is largely blank/poorly captured (flagged).
- General Pathology and Biostatistics are source-boundary notes (flagged).
- No Physiology, Biochemistry, or Community Medicine practical OSPE manuals were supplied (documented in `MASTER_PRACTICALS.json`).

## Next Steps
1. Install and smoke-test `build/app/outputs/flutter-apk/app-release.apk` on an Android device/emulator.
2. Add widget/integration tests covering UI screens, Pomodoro background recovery, and backup/restore.
3. Configure a release keystore (outside Git) for signed production releases.
