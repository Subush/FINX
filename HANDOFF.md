# FINX — Project Handoff

- **Last updated:** 2026-12-22
- **Current milestone:** Phase 0 complete; ready to begin Phase 1 (Flutter foundation & SQLite architecture).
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

## Environment & Toolchain
- Flutter `3.50.0` (channel stable), Dart `3.14.0`
- Java `21` (`JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64`)
- Android SDK platforms `android-34`, `android-35`, `android-36`; build-tools `33.0.2`, `34.0.0`, `35.0.0`
- Python `3.12`

## Unfinished Work
- Phases 1–8 (Flutter app, SQLite schema, UI, Pomodoro, PYQ/recall, practicals, planner, Google Drive sync, backup/restore, APK build).

## Known Issues / Source Limitations
- Source Markdown does not list per-question marks (kept as `null`).
- Community Medicine scan page 6 is largely blank/poorly captured (flagged).
- General Pathology and Biostatistics are source-boundary notes (flagged).
- No Physiology, Biochemistry, or Community Medicine practical OSPE manuals were supplied (documented in `MASTER_PRACTICALS.json`).

## Next Steps
1. Scaffold native Android Flutter project (`com.subash.finx`).
2. Bundle Phase 0 JSON files into `assets/master/`.
3. Implement SQLite schema, repositories, theme, navigation shell, and seed importer.
