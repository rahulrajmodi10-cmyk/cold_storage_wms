import 'package:sqflite/sqflite.dart';

/// Migration 007: Floor-wise storage map.
///
/// Adds the `storage_block` table used by the interactive storage map:
/// each block is a chamber/hall on a floor with a temperature zone,
/// target temperature range, capacity and a position/size on the
/// floor-plan grid. Existing `storage_location` rows optionally link
/// to a block via the new `block_id` column, so rack/shelf/bin
/// locations keep working exactly as before.
class Migration007StorageMap {
  static const int version = 7;

  static Future<void> up(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS storage_block (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT,
        name TEXT,
        floor TEXT,
        zone TEXT,
        temp_min REAL,
        temp_max REAL,
        capacity REAL,
        current_utilization REAL,
        grid_x INTEGER,
        grid_y INTEGER,
        grid_w INTEGER,
        grid_h INTEGER,
        created_at INTEGER,
        updated_at INTEGER
      )
    ''');

    await _addColumns(db, 'storage_location', {
      'block_id': 'INTEGER',
    });
  }

  /// Add each column only if it does not exist yet (idempotent).
  static Future<void> _addColumns(
    Database db,
    String table,
    Map<String, String> columns,
  ) async {
    final existing = await db.rawQuery('PRAGMA table_info($table)');
    final present = existing.map((c) => c['name'] as String).toSet();
    for (final entry in columns.entries) {
      if (!present.contains(entry.key)) {
        await db.execute(
          'ALTER TABLE $table ADD COLUMN ${entry.key} ${entry.value}',
        );
      }
    }
  }

  static Future<void> down(Database db) async {
    // Dropping the block table reverts the map feature; the additive
    // block_id column on storage_location is safe to keep.
    await db.execute('DROP TABLE IF EXISTS storage_block');
  }
}
