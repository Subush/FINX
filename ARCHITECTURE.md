# FINX — Architecture

## Design Philosophy
- **Offline-first native Android** application built with Flutter & Dart (Material 3).
- **Clean layered separation** designed for future Flutter Web compatibility:
  1. `lib/core/` — Theme, colors, constants, formatters, ID utilities.
  2. `lib/data/` — SQLite schema, immutable source archive vs. editable user tables, models, repositories, services (storage, notifications, Pomodoro state, Google Drive sync, export/backup).
  3. `lib/state/` — `ChangeNotifier` controllers exposed via `provider`. Zero SQL in widgets.
  4. `lib/ui/` — Material 3 screens, shell navigation, reusable widgets, dialogs/sheets.
- **No AI tutor content.** Zero prewritten answers, explanations, fabricated questions, sample notes, or fake progress.

## Layer Responsibilities

```
UI (Widgets / Screens)
        │  observes & dispatches
        ▼
State Controllers (Provider / ChangeNotifier)
        │  calls domain operations
        ▼
Repositories (Syllabus, Question, Practical, Vault, Study, Planner, Backup)
        │  executes transactional SQL / file I/O
        ▼
Data Sources
  ├── SQLite (AppDatabase: schema v1, local-only, source archive preserved)
  ├── Local Vault Storage (<appDocs>/FINX_Study_Vault/)
  ├── SharedPreferences (UI theme, Pomodoro persisted timer state, goals)
  └── Optional External Sync (GoogleDriveService -> My Drive/FINX Study Vault)
```

## Immutable Source Archive vs. Editable Live Tables
- On first launch, `SeedImporter` loads `assets/master/*.json` inside a single SQLite transaction.
- Raw baseline records are stored in `source_archive` (keyed by `(entity_type, entity_id)`).
- Editable records live in `hierarchy_nodes`, `questions`, and `practical_items`.
- Users can add, rename, edit, move, reorder, duplicate, archive, restore, or soft-delete any entry.
- Because `notes`, `attachments`, `checklists`, `study_sessions`, `node_tags`, and `questions` link strictly by **stable internal IDs**, renaming or moving a node never destroys associated data.
- Users can recover any original imported syllabus entry from `source_archive` inside Settings without wiping personal notes or study history.

## Progress Calculation Rule (Zero Double Counting)
- Every node has its own `status`: `not_started`, `learning`, `needs_revision`, `well_prepared`, `completed`.
- When aggregating progress for a parent node:
  - A node with active (non-archived, non-deleted) child nodes computes its progress strictly from its **leaf descendant nodes** (unique set via recursive traversal).
  - A leaf node counts as completed iff `status == 'completed'`.
  - Question progress and practical progress are tracked **independently** with their own dedicated status sets.

## Navigation Shell
Five primary destinations:
1. **Home** — Daily goal, Study Next recommendations, weak topics, quick access to PYQs/Practicals/Planner, Quick Capture FAB.
2. **Syllabus** — Arbitrary-depth expandable tree with progress bars at every level, search, filter, Add/Edit/Move/Archive menus.
3. **Study** — Pomodoro timer, Recall (question-only) practice, PYQ browser, Practical OSPE tracker.
4. **Progress** — Independent progress bars across Course → Programme → System/Unit → Subject → Topic → Subtopic, PYQs, Practicals, plus Study Analytics (daily/weekly/monthly, by subject/topic, session history, most/least studied).
5. **Vault** — Personal notes, handwritten notes, answers, photos, PDFs, documents, bookmarks, tags, Recycle Bin, and Google Drive sync status.

A persistent **Mini Pomodoro Bar** stays docked above the bottom navigation bar whenever a timer is active or paused.

## Future Web Compatibility Notes
- Keep business logic, models, serialization, JSON backup, and progress calculation pure Dart.
- Isolate file system (`local_storage_service.dart`), SQLite (`app_database.dart`), and notifications (`notification_service.dart`) behind clean service classes so web implementations (IndexedDB/Drift/OPFS) can be swapped without touching UI or state controllers.
