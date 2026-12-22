# FINX — Changelog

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
