# FINX — Permanent Instructions for AI Agents

## Project Identity
- **App:** FINX — First-Year MBBS Study Management Application (native Android, Flutter/Dart, Material 3, offline-first SQLite).
- **Creator attribution:** Include a subtle `"Made by Subash"` in Settings / About (and optional discreet footer).
- **Repository:** `https://github.com/Subush/FINX`

## Non-Negotiable Principles
1. **NOT an AI tutor.** Never populate the database or UI with prewritten answers, explanations, fabricated questions, sample notes, or fake progress.
2. **All progress must start at 0%.** Every imported syllabus node starts as `not_started`, every PYQ pattern as `not_attempted`, every practical item as `not_studied`. Zero fake study sessions.
3. **Preserve original source integrity.** The verified Phase 0 master dataset (`MASTER_SYLLABUS.json`, `MASTER_PYQ.json`, `MASTER_PRACTICALS.json`, `SOURCE_MANIFEST.json`, `source/MBBS_First_Year_Master_Syllabus_PYQ_Practical_Index.md`) is the immutable baseline archive. Personal edits must never overwrite the source archive tables.
4. **Arbitrary-depth data-driven hierarchy.** Never hardcode the database around only MBBS categories. Any node can hold child nodes of any depth (`course`, `programme`, `system`, `unit`, `subject`, `chapter`, `topic`, `subtopic`, or custom types).
5. **Data preservation on rename/move.** Stable internal IDs link notes, attachments, questions, checklists, tags, study sessions, and statuses. Renaming or reparenting a node must never delete linked data.
6. **No double-counting in progress.** Parent completion aggregates from leaf/child nodes strictly without double-counting. Track topics, PYQs, and practicals independently.
7. **Exclude paused time** from active study durations in Pomodoro and session analytics.
8. **Never fabricate missing source fields.** If marks or exact exam years are absent in the source, store `null` and preserve uncertainty flags.
9. **Offline-first.** The app must function completely without internet or Google Drive connectivity. Cloud sync is separate from SQLite.
10. **Never commit credentials, API keys, tokens, keystores, or `google-services.json`.**
11. **Do not claim zero errors.** Run `flutter analyze`, `flutter test`, and builds honestly and document unresolved issues in `HANDOFF.md`.

## Required Documentation Maintenance
After every major milestone/phase, update:
- `ROADMAP.md`
- `CHANGELOG.md`
- `HANDOFF.md`
- Relevant architecture/data docs (`ARCHITECTURE.md`, `DATA_DICTIONARY.md`) if changed.

## Source Re-extraction
If the source Markdown changes, re-run:
```bash
python3 tools/extract_master_data.py
```
and copy updated JSON files to `assets/master/` before building.
