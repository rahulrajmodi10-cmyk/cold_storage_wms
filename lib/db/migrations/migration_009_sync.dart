import 'package:sqflite/sqflite.dart';

/// Migration 009: Offline-first multi-device sync infrastructure.
///
/// Creates:
///  * `sync_outbox` — queue of local changes waiting to be pushed.
///    Database triggers (below) append one row for every INSERT /
///    UPDATE / DELETE on synced tables, so *every* screen/service
///    entry is captured automatically with no per-call-site wiring.
///  * `sync_guard` — a one-row flag the sync engine sets while
///    applying remote changes, so pulled rows don't re-enter the
///    outbox and loop.
///
/// Tables synced: every table at v8 with an integer `id` primary key,
/// except `otps` (short-lived secrets) and `settings` (per-device
/// configuration such as printers). Tables created by *future*
/// migrations must add the same triggers (or just include them here
/// by re-running the table scan in a later migration).
class Migration009Sync {
  static const int version = 9;

  static const Set<String> _excluded = {
    'sync_outbox',
    'sync_guard',
    'otps',
    'settings',
    'sqlite_sequence',
  };

  static Future<void> up(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_outbox (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity TEXT,
        entity_id INTEGER,
        operation TEXT,
        changed_at INTEGER,
        synced INTEGER DEFAULT 0
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sync_outbox_synced ON sync_outbox(synced, id)');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_guard (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        suppressed INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('INSERT OR IGNORE INTO sync_guard(id, suppressed) VALUES(1, 0)');

    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
    );
    for (final row in tables) {
      final table = row['name'] as String;
      if (_excluded.contains(table)) continue;
      final cols = await db.rawQuery('PRAGMA table_info($table)');
      final hasIdPk = cols.any((c) => c['name'] == 'id' && ((c['pk'] as num?)?.toInt() ?? 0) > 0);
      if (!hasIdPk) continue;
      await _createTriggers(db, table);
    }
  }

  static Future<void> _createTriggers(Database db, String table) async {
    String trigger(String suffix, String timing, String ref, String op) {
      final name = 'trg_sync_${table}_$suffix';
      return '''
        CREATE TRIGGER IF NOT EXISTS $name AFTER $timing ON $table BEGIN
          INSERT INTO sync_outbox(entity, entity_id, operation, changed_at, synced)
          SELECT '$table', $ref.id, '$op', CAST(strftime('%s', 'now') AS INTEGER) * 1000, 0
          WHERE COALESCE((SELECT suppressed FROM sync_guard WHERE id = 1), 0) = 0;
        END
      ''';
    }

    await db.execute(trigger('ai', 'INSERT', 'NEW', 'I'));
    await db.execute(trigger('au', 'UPDATE', 'NEW', 'U'));
    await db.execute(trigger('ad', 'DELETE', 'OLD', 'D'));
  }

  static Future<void> down(Database db) async {
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'trigger'",
    );
    for (final row in tables) {
      final name = row['name'] as String;
      if (name.startsWith('trg_sync_')) {
        await db.execute('DROP TRIGGER IF EXISTS $name');
      }
    }
    await db.execute('DROP TABLE IF EXISTS sync_outbox');
    await db.execute('DROP TABLE IF EXISTS sync_guard');
  }
}
