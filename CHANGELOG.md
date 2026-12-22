# FINX — Changelog

## [3.0.0] — 2026-12-22
### Added
- **Optimistic In-Place Updates:** `SyllabusController`, `PyqController`, and `VaultController` now mutate items and recompute progress in memory without flipping `loading = true`, eliminating screen flicker and scroll resets. Added `PageStorageKey` on scrollable lists.
- **Shared `NoteEditorScreen`:** Extracted from `topic_workspace_screen.dart` to work for both linked and unlinked Vault notes with autosave, topic linker, tag chips, and tappable attachments gallery strip.
- **Pure-Flutter `ImageViewerEditorScreen`:** Pinch/double-tap zoom (`0.5x–6x`), swipe gallery, drawing tools (pen, highlighter, arrow, rectangle, oval, movable text labels), 6-color palette, stroke width slider, undo/redo/clear, rotate 90°, corner/move crop, and Save as Copy / Replace Original (recomputes SHA-256 & updates `sync_queue`).
- **Global Tags Engine & `TagManagerScreen`:** Cached `entity_tags` in memory inside `SyllabusController`, color-coded tag badges, create/rename/recolor/merge/delete/cleanup unused, usage breakdown, and `#tag` search + multi-select `TagFilterBar` across Syllabus, Vault, PYQs, and Quick Capture.
- **Strict Versioned JSON Schemas & `DataManagerScreen`:** Added `IMPORT_SCHEMAS.md`, `JsonSchemaService` (`finx.syllabus.v1`, `finx.pyq.v1`, `finx.tags.v1`) with exact field-path error reporting, built-in Legacy `MASTER_SYLLABUS.json` and Markdown/bullet outline converters, 4 import modes (`Add under parent`, `Merge / Update`, `Replace subtree`, `Replace entire syllabus`), bulk delete tools, blank templates, and round-trip JSON export.
- **Syllabus Creation & Multi-Select:** Multi-select bulk Tag/Priority/Move/Export/Archive/Delete, Bulk Add Subtopics dialog, inline Quick Add (`+`), and Up/Down sibling reorder.
- **SQLite v1 -> v2 Migration:** Added `next_revision_at` and `revision_count` to `questions` via non-destructive, idempotent `SchemaSql.migrateV1ToV2`.
- **Full `QuestionEditorScreen` & Offline Notifications:** All PYQ fields, multi-topic linker, tags, revision reminder picker, `timezone` direct dependency, `zonedSchedule` with exact-to-inexact fallback, Android boot/alarm receivers, Daily Revision Digest toggle, and separate Due Syllabus Topics / Due PYQs sections in `PlannerScreen`.

### Verified
- Added `test/v3_features_test.dart` covering DB v1→v2 migration, optimistic updates, tags/merge, strict JSON rejection, legacy & Markdown converters, merge/replace import, and deterministic notification IDs.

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
