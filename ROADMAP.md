# FINX — Development Roadmap

| Phase | Work | Status | Notes |
| --- | --- | --- | --- |
| 0 | Complete syllabus extraction, structured exports & validation | DONE | 416 syllabus nodes (328/328 bullets), 58/58 PYQ patterns (58/58 linked), 9 OSPE groups, 112 practical items, 0 unmatched table rows |
| 1 | Flutter foundation, database & application architecture | DONE | Material 3 dark/light theme, SQLite v2 (`migrateV1ToV2`), optimistic controllers, immutable master seed import |
| 2 | Editable hierarchy, content creation, progress bars & topic workspaces | DONE | Arbitrary-depth CRUD, move/reorder/duplicate/archive/restore, multi-select bulk ops, bulk-add subtopics, inline quick add, Data Manager & strict JSON v1 |
| 3 | Notes, photographs, attachments & local storage | DONE | Shared `NoteEditorScreen` (linked & unlinked), `ImageViewerEditorScreen` (zoom/pan/swipe/annotate/rotate/crop), Vault search & `#tag` filters |
| 4 | Pomodoro, study tracking & analytics | DONE | 25/5/15 customizable timer, background state recovery, Android notification, paused-time exclusion, charts |
| 5 | PYQs, recall, quizzes & practical tracking | DONE | Full `QuestionEditorScreen`, multi-topic linker, tags, offline scheduled revision reminders, practical stations |
| 6 | Planner & quality-of-life features | DONE | Daily/weekly goals, separate due Syllabus Topics & due PYQs, Mark Revised / Snooze 1d, Daily Revision Digest, Tag Manager, Quick Capture inline tags |
| 7 | Google Drive sync & backup/restore | IN PROGRESS | Sync queue, conflict preservation, retry, local ZIP/JSON backup & restore; requires user-supplied OAuth / `google-services.json` |
| 8 | Testing, documentation & APK release | IN PROGRESS | Updating verification results in `HANDOFF.md`; physical device smoke test & production keystore still pending |
