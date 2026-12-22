# FINX — Phase 0 Import & Validation Report

- **Generated:** `2026-12-22T10:04:48.848183+00:00`
- **Source file:** `source/MBBS_First_Year_Master_Syllabus_PYQ_Practical_Index.md`
- **Source size:** 99,379 bytes, 1,273 lines
- **Source SHA-256:** `83d6ba4558cfd05e620861bd7e95275829dddc293307e4fbc71e020cf257255c`

## 1. Reconciliation Summary

| Metric | Source Count | Extracted Count | Status |
| --- | ---: | ---: | --- |
| Syllabus bullet entries (Parts I & II) | 328 | 328 | PASS (100%) |
| Priority table rows (Part III) | 58 | 58 | PASS (100%) |
| Practical table rows (Part V) | 69 | 93 | Reconciled (histology rows expanded per slide) |
| Practical bullet entries (Part V) | 62 | Included across items, priority notes & unverified gaps | Reconciled |
| Duplicate subtopics (same parent + text) | — | 0 | PASS (none) |
| Unmatched lines in Part V tables | — | 0 | PASS (none) |

## 2. Hierarchy Breakdown (`MASTER_SYLLABUS.json`)

| Node Type | Count |
| --- | ---: |
| `course` | 1 |
| `programme` | 2 |
| `system` | 3 |
| `unit` | 7 |
| `subject` | 19 |
| `topic` | 56 |
| `subtopic` | 328 |
| **Total nodes** | **416** |

### System / Unit Breakdown

| Programme | System / Unit | Subjects | Topics | Subtopics |
| --- | --- | ---: | ---: | ---: |
| IBMS (Integrated Basic Medical Sciences) | IBMS General | 7 | 11 | 83 |
| IBMS (Integrated Basic Medical Sciences) | Musculoskeletal System (MSK) | 6 | 8 | 58 |
| IBMS (Integrated Basic Medical Sciences) | Neurosensory System (Neuro) | 6 | 13 | 87 |
| Community Medicine | Demography | 0 | 5 | 16 |
| Community Medicine | Health Promotion and Education | 0 | 4 | 15 |
| Community Medicine | Medical Sociology and Anthropology | 0 | 3 | 11 |
| Community Medicine | Environmental and Occupational Health | 0 | 5 | 19 |
| Community Medicine | Family Health and Nutrition | 0 | 4 | 21 |
| Community Medicine | Epidemiology | 0 | 2 | 12 |
| Community Medicine | Biostatistics — question-bank cross-reference | 0 | 1 | 6 |

## 3. PYQ Pattern Breakdown (`MASTER_PYQ.json`)

- **Total grouped patterns:** 58
- **Linked to syllabus nodes (conservative keyword match):** 58
- **Unlinked (manual review/tagging inside FINX):** 0
- **Patterns with explicit year labels:** 40
- **Patterns flagged for OCR/year uncertainty:** 16
- **Marks:** `null` on all imported patterns because the supplied Markdown index does not contain per-question marks (not fabricated).

| Priority | Count |
| --- | ---: |
| **A+** | 12 |
| **A** | 29 |
| **B** | 16 |
| **C** | 1 |

| System / Block | Count |
| --- | ---: |
| IBMS General | 14 |
| MSK | 13 |
| Neuro | 14 |
| Community Medicine | 17 |

## 4. Practical Index Breakdown (`MASTER_PRACTICALS.json`)

- **Anatomy OSPE station groups:** 9
- **Individual practical items / slides / spotters / tasks:** 112
- **Practical priority notes:** 17

| Subject | Practical Items |
| --- | ---: |
| Anatomy | 43 |
| Pathology | 15 |
| Pharmacology | 13 |
| Microbiology | 33 |
| Community Medicine | 8 |

## 5. Preserved Source Qualifications & Boundary Notes

All of the following uncertainties are explicitly preserved inside the JSON files and flagged for review — none were silently discarded or filled in with invented data:

- The 30-page IBMS and 12-page Community Medicine scans are syllabus pages, not complete past-paper compilations. The question-bank analysis uses the earlier 91-page TU question-bank transcription.
- The earlier question-bank OCR contains recognition errors, especially in some year labels, marks and question wording. Only clearly legible year labels have been quoted; some entries are grouped without a year where the label is unclear.
- The visible question-bank years extend through 2079, but this does not establish that every year or every examination sitting is represented.
- Page 6 of the Community Medicine scan is largely blank/poorly captured. The other visible pages support the six-unit outline listed above.
- Biostatistics is included as a question-bank cross-reference because it recurs in the older question bank; it is not shown as a separate unit in the newly uploaded 12-page syllabus extract.
- The General Pathology note is similarly a source-boundary warning: the 30-page IBMS scan does not show a distinct General Pathology block, although general-pathology topics appear in the earlier question-bank material.

## 6. Verification Checklist

- [x] Every Part I (IBMS) and Part II (Community Medicine) bullet extracted.
- [x] Every Part III priority/PYQ table row extracted.
- [x] Anatomy OSPE station groups, histology slides, bone/muscle/nerve/brain/embryo/genetics spotters extracted.
- [x] Pathology microscopy/specimen slides and priority notes extracted.
- [x] Pharmacology graphs, clinical cases, and focus notes extracted.
- [x] Microbiology culture media, biochemical tests, spotters, instruments, and priority notes extracted.
- [x] Community Medicine applied/numerical practice tasks flagged as non-OSPE tasks.
- [x] General Pathology boundary note preserved and flagged.
- [x] Biostatistics cross-reference boundary note preserved and flagged.
- [x] Missing Physiology, Biochemistry, and Community Medicine practical manuals documented.
- [x] Zero fabricated answers, explanations, marks, years, or fake completion progress.
