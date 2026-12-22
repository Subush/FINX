/// Complete SQLite v1 DDL for FINX.
/// Separates immutable `source_archive` from live editable tables.
class SchemaSql {
  static const List<String> createStatements = [
    '''
    CREATE TABLE IF NOT EXISTS source_archive (
      entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      payload_json TEXT NOT NULL,
      source_file TEXT,
      imported_at TEXT NOT NULL,
      PRIMARY KEY (entity_type, entity_id)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS hierarchy_nodes (
      id TEXT PRIMARY KEY,
      parent_id TEXT,
      node_type TEXT NOT NULL,
      title TEXT NOT NULL,
      description TEXT,
      order_index INTEGER NOT NULL DEFAULT 0,
      priority TEXT,
      status TEXT NOT NULL DEFAULT 'not_started',
      is_original_source INTEGER NOT NULL DEFAULT 0,
      is_bookmarked INTEGER NOT NULL DEFAULT 0,
      is_archived INTEGER NOT NULL DEFAULT 0,
      deleted_at TEXT,
      source_file TEXT,
      source_line_start INTEGER,
      source_line_end INTEGER,
      qualification TEXT,
      flags_json TEXT NOT NULL DEFAULT '[]',
      meta_json TEXT NOT NULL DEFAULT '{}',
      custom_fields_json TEXT NOT NULL DEFAULT '{}',
      last_studied_at TEXT,
      last_opened_at TEXT,
      next_revision_at TEXT,
      revision_count INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_nodes_parent ON hierarchy_nodes(parent_id)',
    'CREATE INDEX IF NOT EXISTS idx_nodes_status ON hierarchy_nodes(status)',
    'CREATE INDEX IF NOT EXISTS idx_nodes_deleted ON hierarchy_nodes(deleted_at)',
    '''
    CREATE TABLE IF NOT EXISTS questions (
      id TEXT PRIMARY KEY,
      collection_type TEXT NOT NULL,
      question_format TEXT NOT NULL DEFAULT 'short_note',
      programme TEXT,
      system_or_unit TEXT,
      section_heading TEXT,
      question_text TEXT NOT NULL,
      evidence_text TEXT,
      years_json TEXT NOT NULL DEFAULT '[]',
      year_uncertain INTEGER NOT NULL DEFAULT 0,
      marks REAL,
      priority TEXT,
      study_direction TEXT,
      user_answer TEXT,
      status TEXT NOT NULL DEFAULT 'not_attempted',
      is_original_source INTEGER NOT NULL DEFAULT 0,
      is_bookmarked INTEGER NOT NULL DEFAULT 0,
      is_archived INTEGER NOT NULL DEFAULT 0,
      deleted_at TEXT,
      source_file TEXT,
      source_line INTEGER,
      flags_json TEXT NOT NULL DEFAULT '[]',
      attempt_count INTEGER NOT NULL DEFAULT 0,
      last_attempted_at TEXT,
      next_revision_at TEXT,
      revision_count INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_questions_collection ON questions(collection_type)',
    'CREATE INDEX IF NOT EXISTS idx_questions_priority ON questions(priority)',
    'CREATE INDEX IF NOT EXISTS idx_questions_status ON questions(status)',
    '''
    CREATE TABLE IF NOT EXISTS question_node_links (
      question_id TEXT NOT NULL,
      node_id TEXT NOT NULL,
      PRIMARY KEY (question_id, node_id)
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_qnl_node ON question_node_links(node_id)',
    '''
    CREATE TABLE IF NOT EXISTS practical_station_groups (
      id TEXT PRIMARY KEY,
      subject TEXT NOT NULL,
      group_name TEXT NOT NULL,
      checklist_text TEXT,
      order_index INTEGER NOT NULL DEFAULT 0,
      is_original_source INTEGER NOT NULL DEFAULT 0,
      source_line INTEGER,
      deleted_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS practical_items (
      id TEXT PRIMARY KEY,
      node_id TEXT,
      subject TEXT NOT NULL,
      category TEXT NOT NULL,
      title TEXT NOT NULL,
      source_checklist_json TEXT NOT NULL DEFAULT '[]',
      user_notes TEXT,
      priority TEXT,
      related_pyq_evidence TEXT,
      related_pyq_years_json TEXT NOT NULL DEFAULT '[]',
      qualification TEXT,
      status TEXT NOT NULL DEFAULT 'not_studied',
      is_original_source INTEGER NOT NULL DEFAULT 0,
      is_bookmarked INTEGER NOT NULL DEFAULT 0,
      is_archived INTEGER NOT NULL DEFAULT 0,
      deleted_at TEXT,
      source_ref TEXT,
      source_file TEXT,
      source_line INTEGER,
      flags_json TEXT NOT NULL DEFAULT '[]',
      meta_json TEXT NOT NULL DEFAULT '{}',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_practicals_subject ON practical_items(subject)',
    'CREATE INDEX IF NOT EXISTS idx_practicals_status ON practical_items(status)',
    '''
    CREATE TABLE IF NOT EXISTS notes (
      id TEXT PRIMARY KEY,
      node_id TEXT,
      question_id TEXT,
      practical_id TEXT,
      title TEXT NOT NULL,
      content TEXT NOT NULL DEFAULT '',
      note_type TEXT NOT NULL DEFAULT 'note',
      strokes_json TEXT,
      is_bookmarked INTEGER NOT NULL DEFAULT 0,
      deleted_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_notes_node ON notes(node_id)',
    '''
    CREATE TABLE IF NOT EXISTS attachments (
      id TEXT PRIMARY KEY,
      node_id TEXT,
      question_id TEXT,
      practical_id TEXT,
      note_id TEXT,
      file_name TEXT NOT NULL,
      local_path TEXT NOT NULL,
      vault_rel_path TEXT NOT NULL,
      mime_type TEXT NOT NULL,
      file_size INTEGER NOT NULL DEFAULT 0,
      sha256 TEXT NOT NULL,
      category TEXT NOT NULL DEFAULT 'document',
      drive_file_id TEXT,
      sync_status TEXT NOT NULL DEFAULT 'local_only',
      deleted_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_attachments_sha ON attachments(sha256)',
    'CREATE INDEX IF NOT EXISTS idx_attachments_node ON attachments(node_id)',
    '''
    CREATE TABLE IF NOT EXISTS checklists (
      id TEXT PRIMARY KEY,
      node_id TEXT,
      practical_id TEXT,
      text TEXT NOT NULL,
      is_checked INTEGER NOT NULL DEFAULT 0,
      order_index INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_checklists_node ON checklists(node_id)',
    '''
    CREATE TABLE IF NOT EXISTS tags (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL UNIQUE,
      color_hex TEXT NOT NULL DEFAULT '#64A6AB',
      created_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS entity_tags (
      tag_id TEXT NOT NULL,
      entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      PRIMARY KEY (tag_id, entity_type, entity_id)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS study_sessions (
      id TEXT PRIMARY KEY,
      node_id TEXT,
      course_id TEXT,
      session_type TEXT NOT NULL DEFAULT 'pomodoro',
      started_at TEXT NOT NULL,
      ended_at TEXT,
      active_seconds INTEGER NOT NULL DEFAULT 0,
      paused_seconds INTEGER NOT NULL DEFAULT 0,
      planned_seconds INTEGER,
      completed INTEGER NOT NULL DEFAULT 0,
      note TEXT,
      created_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_sessions_node ON study_sessions(node_id)',
    'CREATE INDEX IF NOT EXISTS idx_sessions_started ON study_sessions(started_at)',
    '''
    CREATE TABLE IF NOT EXISTS sync_queue (
      id TEXT PRIMARY KEY,
      entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      action TEXT NOT NULL,
      local_path TEXT,
      drive_rel_path TEXT NOT NULL,
      sha256 TEXT,
      status TEXT NOT NULL DEFAULT 'pending',
      retry_count INTEGER NOT NULL DEFAULT 0,
      last_error TEXT,
      conflict_drive_file_id TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_meta (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
  ];

  /// Non-destructive migration from SQLite schema v1 to v2.
  /// Adds `next_revision_at` and `revision_count` columns to `questions`.
  static Future<void> migrateV1ToV2(dynamic db) async {
    final cols = await db.rawQuery('PRAGMA table_info(questions)') as List<Object?>;
    final names = cols
        .whereType<Map<Object?, Object?>>()
        .map((c) => c['name']?.toString() ?? '')
        .toSet();
    if (!names.contains('next_revision_at')) {
      await db.execute('ALTER TABLE questions ADD COLUMN next_revision_at TEXT');
    }
    if (!names.contains('revision_count')) {
      await db.execute('ALTER TABLE questions ADD COLUMN revision_count INTEGER NOT NULL DEFAULT 0');
    }
  }
}
