import 'package:sqflite/sqflite.dart';

/// Migration 008: Loans against stored material (warehouse-receipt finance).
///
/// Parties deposit material in the cold storage and borrow against its
/// assessed value. This adds:
///  * `inventory_item.party_id` — which party owns a stock line, so stock
///    can be pledged as collateral. Nullable: house stock has no party.
///  * `stock_loans` — one loan per party, with principal, annual interest
///    rate, tenure/maturity, margin (haircut %) and the assessed
///    collateral value captured at sanction time.
///  * `loan_collateral` — stock lines pledged against a loan, with the
///    pledged quantity and assessed rate/value snapshot.
///  * `loan_transactions` — disbursements, repayments (split into
///    interest/principal), charges and waivers. Balances are always
///    computed from this ledger, never stored.
class Migration008StockLoans {
  static const int version = 8;

  static Future<void> up(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_loans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loan_number TEXT,
        party_id INTEGER,
        principal_amount REAL,
        interest_rate REAL,
        tenure_months INTEGER,
        disbursement_date INTEGER,
        due_date INTEGER,
        margin_percent REAL,
        collateral_value REAL,
        status TEXT,
        narration TEXT,
        created_by INTEGER,
        created_at INTEGER,
        updated_at INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS loan_collateral (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loan_id INTEGER,
        inventory_item_id INTEGER,
        quantity REAL,
        assessed_rate REAL,
        assessed_value REAL,
        created_at INTEGER,
        updated_at INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS loan_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loan_id INTEGER,
        type TEXT,
        amount REAL,
        principal_component REAL,
        interest_component REAL,
        txn_date INTEGER,
        payment_mode TEXT,
        reference TEXT,
        narration TEXT,
        created_by INTEGER,
        created_at INTEGER,
        updated_at INTEGER
      )
    ''');

    await _addColumns(db, 'inventory_item', {
      'party_id': 'INTEGER',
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
    await db.execute('DROP TABLE IF EXISTS loan_transactions');
    await db.execute('DROP TABLE IF EXISTS loan_collateral');
    await db.execute('DROP TABLE IF EXISTS stock_loans');
    // inventory_item.party_id is additive and safe to keep.
  }
}
