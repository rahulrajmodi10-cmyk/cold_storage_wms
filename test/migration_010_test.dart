// Tests for Migration 010: sync hardening + security defaults.
//  * default gatepass types are seeded
//  * accounts still on the factory default password get flagged
//  * the users table stops feeding the sync outbox

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:cold_storage_wms/db/migrations/migration_010_sync_hardening.dart';
import 'package:cold_storage_wms/db/migrations/migration_registry.dart';
import 'helpers/test_db.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('Migration010', () {
    test('fresh database seeds default gatepass types', () async {
      final db = await createTestDatabase();
      addTearDown(db.close);
      final rows = await db.query('gatepass_types', columns: ['code'], orderBy: 'code ASC');
      final codes = rows.map((r) => r['code'] as String).toList();
      expect(codes, containsAll(['GATE-IN', 'GATE-OUT', 'SAMPLE', 'VEHICLE']));
    });

    test('seeding is idempotent (INSERT OR IGNORE keeps edits)', () async {
      final db = await createTestDatabase();
      addTearDown(db.close);
      await db.update('gatepass_types', where: 'code = ?', whereArgs: ['GATE-IN'],
          {'name': 'My Custom Inward'});
      await Migration010SyncHardening.up(db); // re-run
      final rows = await db.query('gatepass_types', where: 'code = ?', whereArgs: ['GATE-IN']);
      expect(rows.single['name'], 'My Custom Inward');
      final count = await db.query('gatepass_types');
      expect(count.length, 4, reason: 're-running must not duplicate seeds');
    });

    test('default-password users are flagged, custom-password users are not', () async {
      // Build a v9 database (before migration 010 exists).
      final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await MigrationRegistry.runMigrationsUpTo(db, 9);

      const defaultPw = 'admin123';
      const customPw = 'Str0ng!Passw0rd';
      await db.insert('users', {
        'username': 'admin',
        'password_hash': _hash(defaultPw),
        'role': 'ADMIN',
      });
      await db.insert('users', {
        'username': 'mgr',
        'password_hash': _hash(customPw),
        'role': 'MANAGER',
      });

      await Migration010SyncHardening.up(db);

      final admin = await db.query('users', where: 'username = ?', whereArgs: ['admin']);
      final mgr = await db.query('users', where: 'username = ?', whereArgs: ['mgr']);
      expect((admin.single['must_change_password'] as num).toInt(), 1);
      expect((mgr.single['must_change_password'] as num).toInt(), 0);
    });

    test('users changes no longer enter the sync outbox', () async {
      final db = await createTestDatabase();
      addTearDown(db.close);
      await db.insert('users', {'username': 'op1', 'password_hash': 'x', 'role': 'OPERATOR'});
      await db.update('users', where: 'username = ?', whereArgs: ['op1'], {'role': 'ADMIN'});
      await db.delete('users', where: 'username = ?', whereArgs: ['op1']);
      final rows = await db.query('sync_outbox', where: 'entity = ?', whereArgs: ['users']);
      expect(rows, isEmpty);
    });

    test('sync_id_map table exists with the expected shape', () async {
      final db = await createTestDatabase();
      addTearDown(db.close);
      final cols = await db.rawQuery('PRAGMA table_info(sync_id_map)');
      final names = cols.map((c) => c['name'] as String).toSet();
      expect(names, containsAll(['entity', 'remote_key', 'local_id']));
    });
  });
}

/// PBKDF2-HMAC-SHA256 hash in the `iterations:salt:hash` storage format.
String _hash(String password) {
  const iterations = 10000;
  final salt = base64Decode('c3RvcmFnZV9zYWx0'); // fixed salt for determinism
  final hmacSha256 = Hmac(sha256, utf8.encode(password));
  final result = <int>[];
  final blockCount = (32 / 32).ceil();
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
  return '$iterations:${base64Encode(salt)}:${base64Encode(result.sublist(0, 32))}';
}