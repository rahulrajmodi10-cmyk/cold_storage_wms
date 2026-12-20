// lib/services/journal_entry_service.dart

import 'package:sqflite/sqflite.dart';
import '../models/finance_models.dart';
import 'base_repository.dart';
import '../constants/entity_types.dart';
import 'query_builder.dart';

class JournalEntryService extends BaseRepository<JournalEntry> {
  JournalEntryService(Database db, {super.auditService})
        : super(
          db: db,
          tableName: 'journal_entries',
          entityType: EntityTypes.journalEntry,
          fromMap: (m) => JournalEntry.fromMap(m),
        );

  @override
  Map<String, dynamic> toMap(JournalEntry entity) => entity.toMap();

  @override
  int? getId(JournalEntry entity) => entity.id;

  @override
  JournalEntry setId(JournalEntry entity, int id) => entity..id = id;

  Future<JournalEntry?> getJournalEntry(int id) async => getById(id);

  Future<List<JournalEntry>> getJournalEntries({
    String? status,
    int? fromDate,
    int? toDate,
    int limit = 100,
    int offset = 0,
  }) async {
    final query = QueryBuilder.where();
    if (status != null) query.eq('status', status);
    if (fromDate != null) query.gte('entry_date', fromDate);
    if (toDate != null) query.lte('entry_date', toDate);
    query.orderBy('entry_date', descending: true);
    query.limit(limit);
    query.offset(offset);
    final queryMap = query.build();
    return list(
      where: queryMap['where'],
      whereArgs: queryMap['whereArgs'],
      orderBy: queryMap['orderBy'],
      limit: queryMap['limit'],
      offset: queryMap['offset'],
    );
  }

  Future<int> createJournalEntry(JournalEntry entry, {int? userId}) async {
    return await create(entry,
        action: 'create_journal_entry',
        detail: 'Created journal entry ${entry.entryNumber}',
        userId: userId);
  }

  Future<int> updateJournalEntry(JournalEntry entry, {int? userId}) async {
    return await update(entry,
        action: 'update_journal_entry',
        detail: 'Updated journal entry ${entry.entryNumber}',
        userId: userId);
  }

  /// Next free entry number for [date], e.g. JE-20261210-001.
  Future<String> generateEntryNumber(DateTime date) async {
    String two(int n) => n.toString().padLeft(2, '0');
    final prefix = 'JE-${date.year}${two(date.month)}${two(date.day)}-';
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM journal_entries WHERE entry_number LIKE ?",
      ['$prefix%'],
    );
    final count = (rows.first['c'] as num?)?.toInt() ?? 0;
    return '$prefix${(count + 1).toString().padLeft(3, '0')}';
  }

  /// Creates and posts a mirror entry reversing [entryId] (debits and
  /// credits swapped, dated today). The original entry is untouched.
  Future<int> reverseJournalEntry(int entryId, {int? userId}) async {
    return await transaction((txn) async {
      final originalRows = await txn.query(tableName, where: 'id = ?', whereArgs: [entryId]);
      if (originalRows.isEmpty) throw StateError('Journal entry not found');
      final original = JournalEntry.fromMap(originalRows.first);
      if (original.status != 'POSTED') {
        throw StateError('Only POSTED entries can be reversed (current status: ${original.status})');
      }
      final lines = await txn.query('journal_entry_lines', where: 'entry_id = ?', whereArgs: [entryId], orderBy: 'id ASC');
      if (lines.isEmpty) throw StateError('Journal entry has no lines to reverse');

      final now = DateTime.now();
      final nowMs = now.millisecondsSinceEpoch;
      String two(int n) => n.toString().padLeft(2, '0');
      final prefix = 'JE-${now.year}${two(now.month)}${two(now.day)}-';
      final countRows = await txn.rawQuery(
        "SELECT COUNT(*) AS c FROM journal_entries WHERE entry_number LIKE ?",
        ['$prefix%'],
      );
      final count = (countRows.first['c'] as num?)?.toInt() ?? 0;
      final newNumber = '$prefix${(count + 1).toString().padLeft(3, '0')}';

      final newId = await txn.insert(tableName, {
        'entry_number': newNumber,
        'entry_date': nowMs,
        'narration': 'Reversal of ${original.entryNumber}',
        'reference_type': 'REVERSAL',
        'reference_id': entryId,
        'status': 'POSTED',
        'posted_at': nowMs,
        'posted_by': userId,
        'created_by': userId,
        'created_at': nowMs,
        'updated_at': nowMs,
      });
      for (final line in lines) {
        await txn.insert('journal_entry_lines', {
          'entry_id': newId,
          'account_id': line['account_id'],
          'debit': (line['credit'] as num?)?.toDouble() ?? 0,
          'credit': (line['debit'] as num?)?.toDouble() ?? 0,
          'narration': line['narration'],
          'created_at': nowMs,
          'updated_at': nowMs,
        });
      }
      await auditService.logInTransaction(
        txn,
        action: 'reverse_journal_entry',
        detail: 'Reversed journal entry ${original.entryNumber} as $newNumber',
        entityType: EntityTypes.journalEntry,
        entityId: newId,
        userId: userId,
      );
      return newId;
    });
  }

  /// Validate that [entryId] has lines and that debits equal credits.
  /// Throws [StateError] for empty or unbalanced entries. Shared with
  /// [FinanceService.postJournalEntry] so both posting paths enforce
  /// double-entry bookkeeping.
  static Future<void> validateBalanced(Transaction txn, int entryId) async {
    final lineRows = await txn.query('journal_entry_lines', where: 'entry_id = ?', whereArgs: [entryId]);
    if (lineRows.isEmpty) throw StateError('Journal entry has no lines and cannot be posted');
    var totalDebit = 0.0;
    var totalCredit = 0.0;
    for (final line in lineRows) {
      totalDebit += (line['debit'] as num?)?.toDouble() ?? 0;
      totalCredit += (line['credit'] as num?)?.toDouble() ?? 0;
    }
    if ((totalDebit - totalCredit).abs() > 0.01) {
      throw StateError(
        'Unbalanced journal entry: Dr ${totalDebit.toStringAsFixed(2)} vs Cr ${totalCredit.toStringAsFixed(2)} — posting blocked',
      );
    }
  }

  Future<int> postJournalEntry(int entryId, int postedBy, {int? userId}) async {
    return await transaction((txn) async {
      // Double-entry rule: never post an entry whose debits and credits
      // do not balance (or that has no lines at all).
      await JournalEntryService.validateBalanced(txn, entryId);
      final count = await txn.update(tableName, {
        'status': 'POSTED',
        'posted_at': DateTime.now().millisecondsSinceEpoch,
        'posted_by': postedBy,
      }, where: 'id = ?', whereArgs: [entryId]);
      if (count == 0) throw StateError('Journal entry not found');
      await auditService.logInTransaction(
        txn,
        action: 'post_journal_entry',
        detail: 'Posted journal entry $entryId',
        entityType: EntityTypes.journalEntry,
        entityId: entryId,
        userId: userId ?? postedBy,
      );
      return entryId;
    });
  }
}

class JournalEntryLineService extends BaseRepository<JournalEntryLine> {
  JournalEntryLineService(Database db, {super.auditService})
        : super(
          db: db,
          tableName: 'journal_entry_lines',
          entityType: EntityTypes.journalEntryLine,
          fromMap: (m) => JournalEntryLine.fromMap(m),
        );

  @override
  Map<String, dynamic> toMap(JournalEntryLine entity) => entity.toMap();

  @override
  int? getId(JournalEntryLine entity) => entity.id;

  @override
  JournalEntryLine setId(JournalEntryLine entity, int id) => entity..id = id;

  Future<List<JournalEntryLine>> getJournalEntryLines(int entryId) async {
    final query = QueryBuilder.where().eq('entry_id', entryId);
    final queryMap = query.build();
    return list(
      where: queryMap['where'],
      whereArgs: queryMap['whereArgs'],
      orderBy: queryMap['orderBy'],
      limit: queryMap['limit'],
      offset: queryMap['offset'],
    );
  }

  Future<int> addJournalEntryLine(JournalEntryLine line, {int? userId}) async {
    return await create(line,
        action: 'add_journal_entry_line',
        detail: 'Added line to journal entry ${line.entryId}',
        userId: userId);
  }

  Future<void> addJournalEntryLines(int entryId, List<JournalEntryLine> lines, {int? userId}) async {
    await transaction((txn) async {
      for (final line in lines) {
        final map = line.toMap();
        map['entry_id'] = entryId;
        await txn.insert(tableName, map);
      }
      await auditService.logInTransaction(
        txn,
        action: 'add_journal_entry_lines',
        detail: 'Added ${lines.length} lines to journal entry $entryId',
        entityType: EntityTypes.journalEntryLine,
        entityId: entryId,
        userId: userId,
      );
    });
  }

  Future<int> updateJournalEntryLine(JournalEntryLine line, {int? userId}) async {
    return await update(line,
        action: 'update_journal_entry_line',
        detail: 'Updated journal entry line',
        userId: userId);
  }
}