// test/helpers/test_db.dart
// Shared in-memory database for tests: opens an sqflite FFI database and
// applies the real production migrations so tests always match the schema
// that the services expect.

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:cold_storage_wms/db/migrations/migration_registry.dart';

Future<Database> createTestDatabase() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
  await MigrationRegistry.runMigrationsUpTo(db, MigrationRegistry.currentVersion);
  return db;
}
