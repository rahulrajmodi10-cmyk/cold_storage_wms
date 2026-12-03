// lib/db/migrations/migration_006_schema_alignment.dart

import 'package:sqflite/sqflite.dart';

/// Aligns existing tables with the columns the services/models actually use.
///
/// Migration 001 created a legacy `gatepass` table, so migration 005's
/// `CREATE TABLE IF NOT EXISTS gatepass` was a no-op on fresh installs and the
/// richer gatepass schema never applied. This migration adds the missing
/// columns to `gatepass` (and a few other tables) via guarded ALTER TABLE
/// statements, so it is safe on both fresh installs and upgrades.
class Migration006SchemaAlignment {
  static const int version = 6;

  static Future<void> up(Database db) async {
    await _addColumns(db, 'gatepass', {
      'gatepass_number': 'TEXT',
      'gatepass_type_id': 'INTEGER',
      'reference_type': 'TEXT',
      'reference_id': 'INTEGER',
      'party_id': 'INTEGER',
      'priority': "TEXT DEFAULT 'NORMAL'",
      'vehicle_id': 'INTEGER',
      'vehicle_type': 'TEXT',
      'driver_name': 'TEXT',
      'driver_phone': 'TEXT',
      'driver_license': 'TEXT',
      'driver_photo_path': 'TEXT',
      'requested_date': 'INTEGER',
      'approved_date': 'INTEGER',
      'valid_from': 'INTEGER',
      'valid_to': 'INTEGER',
      'actual_entry_time': 'INTEGER',
      'actual_exit_time': 'INTEGER',
      'entry_gate_id': 'INTEGER',
      'exit_gate_id': 'INTEGER',
      'origin_location': 'TEXT',
      'destination_location': 'TEXT',
      'security_officer_id': 'INTEGER',
      'security_check_status': 'TEXT',
      'security_notes': 'TEXT',
      'seal_number': 'TEXT',
      'seal_intact': 'INTEGER DEFAULT 1',
      'qr_code_data': 'TEXT',
      'qr_code_image_path': 'TEXT',
      'qr_generated_at': 'INTEGER',
      'total_items': 'INTEGER DEFAULT 0',
      'total_quantity': 'REAL DEFAULT 0',
      'total_weight': 'REAL DEFAULT 0',
      'total_packages': 'INTEGER DEFAULT 0',
      'verified_by': 'INTEGER',
      'verified_at': 'INTEGER',
      'verification_method': 'TEXT',
      'discrepancy_notes': 'TEXT',
      'approved_by': 'INTEGER',
      'approved_at': 'INTEGER',
      'rejection_reason': 'TEXT',
      'completion_notes': 'TEXT',
      'created_by': 'INTEGER',
      'updated_at': 'INTEGER',
    });

    await _addColumns(db, 'chart_of_accounts', {
      'opening_balance': 'REAL DEFAULT 0',
    });

    await _addColumns(db, 'otps', {
      'user_id': 'INTEGER',
    });

    await _addColumns(db, 'accounts_receivable', {
      'ar_number': 'TEXT',
      'invoice_amount': 'REAL',
      'narration': 'TEXT',
    });

    await _addColumns(db, 'accounts_payable', {
      'ap_number': 'TEXT',
      'invoice_amount': 'REAL',
      'narration': 'TEXT',
    });

    await _addColumns(db, 'payment_allocations', {
      'amount': 'REAL',
      'narration': 'TEXT',
    });

    await _addColumns(db, 'temperature_log', {
      'status': 'TEXT',
    });

    // Ensure every table has the base timestamp columns used by BaseRepository.
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
    );
    for (final t in tables) {
      await _addColumns(db, t['name'] as String, {
        'created_at': 'INTEGER',
        'updated_at': 'INTEGER',
      });
    }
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
    // Column additions are additive and safe to keep; nothing to revert.
  }
}
