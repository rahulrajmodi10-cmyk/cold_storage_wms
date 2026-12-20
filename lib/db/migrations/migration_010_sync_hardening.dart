import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import 'migration_009_sync.dart';

/// Migration 010: sync hardening + security/schema fixes.
///
///  * `sync_id_map` — maps each canonical remote key (`deviceId:rowId`)
///    to the local row id. When two devices create rows with the same
///    auto-increment id, the pull applier keeps both: the remote row is
///    inserted under a fresh local id and the mapping is recorded, so
///    later pushes/updates still resolve to the same canonical row.
///  * `users` stops syncing: password hashes and face embeddings never
///    leave the device again. The v9 outbox triggers for `users` are
///    dropped and any queued `users` changes are discarded.
///  * `users.must_change_password` — accounts still using the seeded
///    default password (`admin123`) are flagged so the login flow can
///    force a password change.
///  * Seeds the default `gatepass_types` so the gatepass workflow is
///    usable out of the box (previously the table was empty and no UI
///    existed to create types).
class Migration010SyncHardening {
  static const int version = 10;

  static Future<void> up(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_id_map (
        entity TEXT NOT NULL,
        remote_key TEXT NOT NULL,
        local_id INTEGER NOT NULL,
        PRIMARY KEY (entity, remote_key)
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sync_id_map_local ON sync_id_map(entity, local_id)');

    // Stop queuing user rows (password hashes / face embeddings).
    await db.execute('DROP TRIGGER IF EXISTS trg_sync_users_ai');
    await db.execute('DROP TRIGGER IF EXISTS trg_sync_users_au');
    await db.execute('DROP TRIGGER IF EXISTS trg_sync_users_ad');
    await db.execute("DELETE FROM sync_outbox WHERE entity = 'users'");

    // Force-change flag for default-credential accounts.
    final userCols = await db.rawQuery('PRAGMA table_info(users)');
    final hasFlag = userCols.any((c) => c['name'] == 'must_change_password');
    if (!hasFlag) {
      await db.execute('ALTER TABLE users ADD COLUMN must_change_password INTEGER NOT NULL DEFAULT 0');
    }
    await _flagDefaultPasswordUsers(db);

    // Default gatepass types (INSERT OR IGNORE keeps user edits safe).
    final now = DateTime.now().millisecondsSinceEpoch;
    const defaults = <({String code, String name, String description, String workflow, String color})>[
      (code: 'GATE-IN', name: 'Material Inward', description: 'Goods and materials entering the cold storage', workflow: 'SIMPLE', color: '#16A34A'),
      (code: 'GATE-OUT', name: 'Material Outward', description: 'Goods and materials leaving the cold storage', workflow: 'APPROVAL_REQUIRED', color: '#DC2626'),
      (code: 'SAMPLE', name: 'Sample Release', description: 'Temporary sample release against return', workflow: 'SIMPLE', color: '#0891B2'),
      (code: 'VEHICLE', name: 'Vehicle Movement', description: 'Vehicle entry/exit for loading and unloading', workflow: 'SIMPLE', color: '#7C3AED'),
    ];
    for (final t in defaults) {
      await db.rawInsert(
        'INSERT OR IGNORE INTO gatepass_types'
        '(code, name, description, workflow_type, requires_vehicle, requires_driver, '
        'requires_security_check, validity_hours, color_code, is_active, created_at, updated_at) '
        'VALUES (?, ?, ?, ?, 1, 1, 1, 24, ?, 1, ?, ?)',
        [t.code, t.name, t.description, t.workflow, t.color, now, now],
      );
    }
  }

  /// Flag every user whose stored hash verifies against the seeded
  /// default password, so first login forces a change.
  static Future<void> _flagDefaultPasswordUsers(Database db) async {
    const defaultPassword = 'admin123';
    final rows = await db.query('users', columns: ['id', 'password_hash']);
    for (final row in rows) {
      final hash = row['password_hash'] as String?;
      if (hash == null) continue;
      final parts = hash.split(':');
      if (parts.length != 3) continue;
      final iterations = int.tryParse(parts[0]);
      if (iterations == null || iterations <= 0) continue;
      try {
        final salt = base64Decode(parts[1]);
        final expected = base64Decode(parts[2]);
        final computed = _pbkdf2(utf8.encode(defaultPassword), salt, iterations, expected.length);
        if (computed.length == expected.length && _sameBytes(computed, expected)) {
          await db.update('users', {'must_change_password': 1}, where: 'id = ?', whereArgs: [row['id']]);
        }
      } catch (_) {
        // Malformed hash — leave the flag untouched.
      }
    }
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// PBKDF2-HMAC-SHA256 (same construction as AuthService/seed).
  static List<int> _pbkdf2(List<int> password, List<int> salt, int iterations, int length) {
    final hmacSha256 = Hmac(sha256, password);
    final result = <int>[];
    final blockCount = (length / 32).ceil();
    for (var block = 1; block <= blockCount; block++) {
      List<int> u = hmacSha256.convert([...salt, (block >> 24) & 0xFF, (block >> 16) & 0xFF, (block >> 8) & 0xFF, block & 0xFF]).bytes;
      var f = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = hmacSha256.convert(u).bytes;
        for (var j = 0; j < f.length; j++) {
          f[j] = f[j] ^ u[j];
        }
      }
      result.addAll(f);
    }
    return result.sublist(0, length);
  }

  static Future<void> down(Database db) async {
    await db.execute('DROP TABLE IF EXISTS sync_id_map');
    // Re-create the users outbox triggers by re-running the (idempotent)
    // v9 scan; the extra column on users is left in place (harmless).
    await Migration009Sync.up(db);
  }
}