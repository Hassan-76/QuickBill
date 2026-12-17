import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Database version 8: the AI layer's own tables (Phase 4).
///
/// - `ai_log`: one row per assistant run (question, tools used, tokens,
///   cost, outcome). Kept on the PC for the owner's own records; never sent.
/// - `ai_suggestions`: changes the AI proposes. Nothing is applied until the
///   owner approves with the admin PIN and a code check passes (ADR-010).
Future<void> createV8Tables(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS ai_log (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      created_at TEXT NOT NULL,
      kind TEXT NOT NULL,
      question TEXT NOT NULL,
      tools TEXT NOT NULL DEFAULT '',
      steps INTEGER NOT NULL DEFAULT 0,
      input_tokens INTEGER NOT NULL DEFAULT 0,
      output_tokens INTEGER NOT NULL DEFAULT 0,
      cache_read_tokens INTEGER NOT NULL DEFAULT 0,
      cache_write_tokens INTEGER NOT NULL DEFAULT 0,
      cost_usd REAL,
      model TEXT,
      outcome TEXT NOT NULL,
      ms INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS ai_suggestions (
      id TEXT PRIMARY KEY,
      type TEXT NOT NULL,
      title TEXT NOT NULL,
      details_json TEXT NOT NULL,
      reason TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending',
      created_at TEXT NOT NULL,
      decided_at TEXT,
      result_note TEXT
    )
  ''');
  await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ai_suggestions_status ON ai_suggestions(status)');
}
