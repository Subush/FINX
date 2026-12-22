# FINX — First-Year MBBS Study Management Application

An offline-first, native Android study-management, syllabus-tracking, and educational storage application built with **Flutter**, **Dart**, **Material 3**, and **SQLite**.

> **Made by Subash**

## Core Philosophy
- **Not an AI tutor.** Zero prewritten answers, explanations, fabricated questions, sample notes, or fake progress.
- **100% customizable.** Add new courses, programmes, systems, units, subjects, topics, subtopics, or custom hierarchy levels directly inside FINX.
- **Offline-first.** Full functionality without internet or Google Drive.
- **Immutable source archive.** The verified Phase 0 master dataset (`MASTER_SYLLABUS.json`, `MASTER_PYQ.json`, `MASTER_PRACTICALS.json`, `SOURCE_MANIFEST.json`) is stored safely inside SQLite's `source_archive` table so original entries can always be recovered without wiping your personal notes, attachments, or progress.

## Verified Phase 0 Master Dataset
Extracted deterministically via `tools/extract_master_data.py` from `source/MBBS_First_Year_Master_Syllabus_PYQ_Practical_Index.md`:
- **416 hierarchy nodes** (1 course, 2 programmes, 3 IBMS systems, 7 CM units, 19 subjects, 56 topics, **328/328** syllabus bullets — 0 missing, 0 duplicate)
- **58 grouped PYQ patterns** (**58/58** linked to syllabus nodes; marks preserved as `null` when absent; OCR/year uncertainty flagged)
- **9 Anatomy OSPE station groups** and **112 individual practical items** across Anatomy, Pathology, Pharmacology, Microbiology, and Community Medicine

See [`IMPORT_REPORT.md`](IMPORT_REPORT.md) for full reconciliation details.

## Primary Navigation
1. **Home** — Daily goal, independent progress trio (Syllabus / PYQ / Practicals), Study Next, weak topics, recently opened, Quick Capture.
2. **Syllabus** — Arbitrary-depth expandable tree with progress bars at every level, search, filters, and full CRUD/move/duplicate/archive/undo menus.
3. **Study** — Persistent Pomodoro timer (25/5/15 customizable, excludes paused time), manual logging, PYQ bank (4 separate collections), Question-Only Recall practice, Practical OSPE tracker.
4. **Progress** — Independent progress bars across the entire hierarchy, 7-day active study chart, daily/weekly/monthly totals, average session duration, most studied topics, and session history.
5. **Vault** — Typed autosave notes, offline handwritten sketch notes, camera/gallery/PDF/document attachments (SHA-256 deduplicated), bookmarks, Recycle Bin, and optional Google Drive sync (`My Drive/FINX Study Vault`).

## Setup & Build

### Prerequisites
- Flutter SDK `3.50.x` (Dart `3.14.x`)
- Java 17/21
- Android SDK (API 34–36)

### Run & Verify
```bash
flutter pub get
flutter analyze
flutter test
```

### Build Android APK
```bash
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
```

### Re-extract Master Dataset (Optional)
```bash
python3 tools/extract_master_data.py
cp MASTER_SYLLABUS.json MASTER_PYQ.json MASTER_PRACTICALS.json SOURCE_MANIFEST.json assets/master/
```

## Optional Google Drive Sync Setup
Google Drive sync uses official Google Sign-In with the minimum `drive.file` scope and creates a visible `My Drive/FINX Study Vault` folder.
To enable OAuth on your own device/release build:
1. Create an Android OAuth client ID in Google Cloud Console matching package `com.subash.finx` and your signing SHA-1 fingerprint.
2. Enable the **Google Drive API**.
3. Do **not** commit `google-services.json`, API keys, tokens, or keystores to Git.

## Documentation Map
- [`AGENTS.md`](AGENTS.md) — Permanent instructions for AI coding agents
- [`ARCHITECTURE.md`](ARCHITECTURE.md) — Layered offline-first architecture
- [`DATA_DICTIONARY.md`](DATA_DICTIONARY.md) — SQLite v1 schema
- [`ROADMAP.md`](ROADMAP.md) — Phase 0–8 progress
- [`IMPORT_REPORT.md`](IMPORT_REPORT.md) — Phase 0 source validation
- [`CHANGELOG.md`](CHANGELOG.md) — Release & milestone log
- [`HANDOFF.md`](HANDOFF.md) — Current project state & next steps
