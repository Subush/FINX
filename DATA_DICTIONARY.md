# FINX — Data Dictionary (SQLite Schema v2)

Database file: `finx_study.db` (managed by `lib/data/db/app_database.dart`).
Foreign keys enabled (`PRAGMA foreign_keys = ON`).
Non-destructive upgrade `v1 -> v2` via `SchemaSql.migrateV1ToV2`.

## Tables

### 1. `source_archive`
Immutable snapshot of Phase 0 imported records for safe recovery.
- `entity_type` TEXT NOT NULL (`node` | `question` | `practical` | `manifest`)
- `entity_id` TEXT NOT NULL
- `payload_json` TEXT NOT NULL
- `source_file` TEXT
- `imported_at` TEXT NOT NULL
- Primary key: `(entity_type, entity_id)`

### 2. `hierarchy_nodes`
Arbitrary-depth syllabus/content tree (supports imported MBBS AND unlimited user-created courses/subjects/levels).
- `id` TEXT PRIMARY KEY
- `parent_id` TEXT NULL (self-FK logic; NULL = root course)
- `node_type` TEXT NOT NULL (`course`, `programme`, `system`, `unit`, `subject`, `chapter`, `topic`, `subtopic`, or custom user label)
- `title` TEXT NOT NULL
- `description` TEXT NULL
- `order_index` INTEGER NOT NULL DEFAULT 0
- `priority` TEXT NULL (`A+`, `A`, `B`, `C`, or NULL)
- `status` TEXT NOT NULL DEFAULT `not_started` (`not_started` | `learning` | `needs_revision` | `well_prepared` | `completed`)
- `is_original_source` INTEGER NOT NULL DEFAULT 0
- `is_bookmarked` INTEGER NOT NULL DEFAULT 0
- `is_archived` INTEGER NOT NULL DEFAULT 0
- `deleted_at` TEXT NULL (soft delete -> Recycle Bin)
- `source_file` TEXT NULL
- `source_line_start` INTEGER NULL
- `source_line_end` INTEGER NULL
- `qualification` TEXT NULL
- `flags_json` TEXT NOT NULL DEFAULT `[]`
- `meta_json` TEXT NOT NULL DEFAULT `{}`
- `custom_fields_json` TEXT NOT NULL DEFAULT `{}`
- `last_studied_at` TEXT NULL
- `last_opened_at` TEXT NULL
- `next_revision_at` TEXT NULL
- `revision_count` INTEGER NOT NULL DEFAULT 0
- `created_at` TEXT NOT NULL
- `updated_at` TEXT NOT NULL

### 3. `questions`
Separate collections for `grouped_pyq_pattern`, `actual_pyq`, `user_created`, and `practice_question`.
- `id` TEXT PRIMARY KEY
- `collection_type` TEXT NOT NULL (`grouped_pyq_pattern` | `actual_pyq` | `user_created` | `practice_question`)
- `question_format` TEXT NOT NULL DEFAULT `short_note` (`short_answer` | `short_note` | `long_question` | `viva` | `spotter` | `diagram_label` | `matching` | `ordering`)
- `programme` TEXT NULL
- `system_or_unit` TEXT NULL
- `section_heading` TEXT NULL
- `question_text` TEXT NOT NULL
- `evidence_text` TEXT NULL
- `years_json` TEXT NOT NULL DEFAULT `[]`
- `year_uncertain` INTEGER NOT NULL DEFAULT 0
- `marks` REAL NULL (never fabricated; NULL when source omits)
- `priority` TEXT NULL (`A+` | `A` | `B` | `C`)
- `study_direction` TEXT NULL
- `user_answer` TEXT NULL (written ONLY by the user)
- `status` TEXT NOT NULL DEFAULT `not_attempted` (`not_attempted` | `attempted` | `needs_improvement` | `revised` | `completed`)
- `is_original_source` INTEGER NOT NULL DEFAULT 0
- `is_bookmarked` INTEGER NOT NULL DEFAULT 0
- `is_archived` INTEGER NOT NULL DEFAULT 0
- `deleted_at` TEXT NULL
- `source_file` TEXT NULL
- `source_line` INTEGER NULL
- `flags_json` TEXT NOT NULL DEFAULT `[]`
- `attempt_count` INTEGER NOT NULL DEFAULT 0
- `last_attempted_at` TEXT NULL
- `next_revision_at` TEXT NULL (added in SQLite v2; scheduled offline notification target)
- `revision_count` INTEGER NOT NULL DEFAULT 0 (added in SQLite v2)
- `created_at` TEXT NOT NULL
- `updated_at` TEXT NOT NULL

### 4. `question_node_links`
Many-to-many link between questions and hierarchy nodes.
- `question_id` TEXT NOT NULL
- `node_id` TEXT NOT NULL
- Primary key: `(question_id, node_id)`

### 5. `practical_station_groups`
Top-level OSPE groups (e.g., Anatomy station groups, plus user-created groups).
- `id` TEXT PRIMARY KEY
- `subject` TEXT NOT NULL
- `group_name` TEXT NOT NULL
- `checklist_text` TEXT NULL
- `order_index` INTEGER NOT NULL DEFAULT 0
- `is_original_source` INTEGER NOT NULL DEFAULT 0
- `source_line` INTEGER NULL
- `deleted_at` TEXT NULL
- `created_at` TEXT NOT NULL
- `updated_at` TEXT NOT NULL

### 6. `practical_items`
Individual practical stations, histology slides, bone/muscle/nerve spotters, pathology slides, pharma graphs/cases, micro media/tests/instruments, CM applied tasks, and user-created stations.
- `id` TEXT PRIMARY KEY
- `node_id` TEXT NULL (optional link to syllabus node)
- `subject` TEXT NOT NULL
- `category` TEXT NOT NULL
- `title` TEXT NOT NULL
- `source_checklist_json` TEXT NOT NULL DEFAULT `[]`
- `user_notes` TEXT NULL
- `priority` TEXT NULL
- `related_pyq_evidence` TEXT NULL
- `related_pyq_years_json` TEXT NOT NULL DEFAULT `[]`
- `qualification` TEXT NULL
- `status` TEXT NOT NULL DEFAULT `not_studied` (`not_studied` | `identified` | `features_revised` | `viva_practised` | `completed`)
- `is_original_source` INTEGER NOT NULL DEFAULT 0
- `is_bookmarked` INTEGER NOT NULL DEFAULT 0
- `is_archived` INTEGER NOT NULL DEFAULT 0
- `deleted_at` TEXT NULL
- `source_ref` TEXT NULL
- `source_file` TEXT NULL
- `source_line` INTEGER NULL
- `flags_json` TEXT NOT NULL DEFAULT `[]`
- `meta_json` TEXT NOT NULL DEFAULT `{}`
- `created_at` TEXT NOT NULL
- `updated_at` TEXT NOT NULL

### 7. `notes`
Personal typed notes, written answers, and handwritten sketch notes (JSON stroke paths).
- `id` TEXT PRIMARY KEY
- `node_id` TEXT NULL
- `question_id` TEXT NULL
- `practical_id` TEXT NULL
- `title` TEXT NOT NULL
- `content` TEXT NOT NULL DEFAULT `''`
- `note_type` TEXT NOT NULL DEFAULT `note` (`note` | `answer` | `handwritten` | `quick_capture`)
- `strokes_json` TEXT NULL (for handwritten sketch canvas)
- `is_bookmarked` INTEGER NOT NULL DEFAULT 0
- `deleted_at` TEXT NULL
- `created_at` TEXT NOT NULL
- `updated_at` TEXT NOT NULL

### 8. `attachments`
Local photos, PDFs, documents stored inside `<appDocs>/FINX_Study_Vault/`.
- `id` TEXT PRIMARY KEY
- `node_id` TEXT NULL
- `question_id` TEXT NULL
- `practical_id` TEXT NULL
- `note_id` TEXT NULL
- `file_name` TEXT NOT NULL
- `local_path` TEXT NOT NULL
- `vault_rel_path` TEXT NOT NULL (relative path inside `FINX Study Vault`)
- `mime_type` TEXT NOT NULL
- `file_size` INTEGER NOT NULL DEFAULT 0
- `sha256` TEXT NOT NULL (duplicate prevention & integrity)
- `category` TEXT NOT NULL DEFAULT `document` (`photo` | `pdf` | `document` | `handwritten_export` | `answer_photo`)
- `drive_file_id` TEXT NULL
- `sync_status` TEXT NOT NULL DEFAULT `local_only` (`local_only` | `pending` | `synced` | `conflict` | `error`)
- `deleted_at` TEXT NULL
- `created_at` TEXT NOT NULL
- `updated_at` TEXT NOT NULL

### 9. `checklists`
Editable checklists attached to any syllabus node or practical station.
- `id` TEXT PRIMARY KEY
- `node_id` TEXT NULL
- `practical_id` TEXT NULL
- `text` TEXT NOT NULL
- `is_checked` INTEGER NOT NULL DEFAULT 0
- `order_index` INTEGER NOT NULL DEFAULT 0
- `created_at` TEXT NOT NULL
- `updated_at` TEXT NOT NULL

### 10. `tags` & `entity_tags`
Custom user tags/labels usable across nodes, questions, practicals, and notes.
- `tags`: `id`, `name` UNIQUE, `color_hex`, `created_at`
- `entity_tags`: `tag_id`, `entity_type`, `entity_id`

### 11. `study_sessions`
Pomodoro and stopwatch/manual study sessions linked to a node/topic.
- `id` TEXT PRIMARY KEY
- `node_id` TEXT NULL
- `course_id` TEXT NULL
- `session_type` TEXT NOT NULL DEFAULT `pomodoro` (`pomodoro` | `focus` | `manual` | `short_break` | `long_break`)
- `started_at` TEXT NOT NULL
- `ended_at` TEXT NULL
- `active_seconds` INTEGER NOT NULL DEFAULT 0 (strictly excludes paused time)
- `paused_seconds` INTEGER NOT NULL DEFAULT 0
- `planned_seconds` INTEGER NULL
- `completed` INTEGER NOT NULL DEFAULT 0
- `note` TEXT NULL
- `created_at` TEXT NOT NULL

### 12. `sync_queue`
Offline Google Drive sync queue & conflict records.
- `id` TEXT PRIMARY KEY
- `entity_type` TEXT NOT NULL (`attachment` | `backup` | `note_export`)
- `entity_id` TEXT NOT NULL
- `action` TEXT NOT NULL (`upload` | `update` | `delete`)
- `local_path` TEXT NULL
- `drive_rel_path` TEXT NOT NULL
- `sha256` TEXT NULL
- `status` TEXT NOT NULL DEFAULT `pending` (`pending` | `in_progress` | `synced` | `conflict` | `failed`)
- `retry_count` INTEGER NOT NULL DEFAULT 0
- `last_error` TEXT NULL
- `conflict_drive_file_id` TEXT NULL
- `created_at` TEXT NOT NULL
- `updated_at` TEXT NOT NULL

### 13. `app_meta`
Key-value metadata (e.g., `seed_version`, `last_synced_at`, `source_sha256`).
- `key` TEXT PRIMARY KEY
- `value` TEXT NOT NULL
- `updated_at` TEXT NOT NULL
