// Tests for the accounting additions: entry numbering, draft/post flow,
// reversal entries, account ledger running balances and the day book.

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:cold_storage_wms/models/finance_models.dart';
import 'package:cold_storage_wms/services/chart_of_accounts_service.dart';
import 'package:cold_storage_wms/services/journal_entry_service.dart';
import 'package:cold_storage_wms/services/financial_report_service.dart';
import 'helpers/test_db.dart';

void main() {
  group('Accounts journal services', () {
    late Database db;
    late ChartOfAccountsService chart;
    late JournalEntryService journal;
    late JournalEntryLineService lines;
    late FinancialReportService reports;

    late int cashId;
    late int rentId;

    final day1 = DateTime.utc(2026, 1, 5).millisecondsSinceEpoch;
    final day2 = DateTime.utc(2026, 1, 6).millisecondsSinceEpoch;
    final day3 = DateTime.utc(2026, 1, 7).millisecondsSinceEpoch;

    setUp(() async {
      db = await createTestDatabase();
      chart = ChartOfAccountsService(db);
      journal = JournalEntryService(db);
      lines = JournalEntryLineService(db);
      reports = FinancialReportService(db);
      cashId = await chart.createAccount(ChartOfAccount(code: '1001', name: 'Cash in Hand', type: 'ASSET', openingBalance: 10000));
      rentId = await chart.createAccount(ChartOfAccount(code: '5001', name: 'Godown Rent', type: 'EXPENSE'));
    });

    tearDown(() async {
      await db.close();
    });

    Future<int> createEntry({
      required int dateMs,
      required List<JournalEntryLine> entryLines,
      String narration = 'test entry',
    }) async {
      final number = await journal.generateEntryNumber(DateTime.fromMillisecondsSinceEpoch(dateMs, isUtc: true));
      final id = await journal.createJournalEntry(
        JournalEntry(entryNumber: number, entryDate: dateMs, narration: narration, status: 'DRAFT'),
      );
      await lines.addJournalEntryLines(id, entryLines);
      return id;
    }

    Future<int> postedRentEntry(int dateMs, double amount, {String narration = 'Rent paid'}) {
      return createEntry(dateMs: dateMs, narration: narration, entryLines: [
        JournalEntryLine(entryId: 0, accountId: rentId, debit: amount),
        JournalEntryLine(entryId: 0, accountId: cashId, credit: amount),
      ]).then((id) async {
        await journal.postJournalEntry(id, 1);
        return id;
      });
    }

    test('generateEntryNumber sequences per day', () async {
      final first = await journal.generateEntryNumber(DateTime.utc(2026, 1, 5));
      expect(first, 'JE-20260105-001');
      await createEntry(dateMs: day1, entryLines: [
        JournalEntryLine(entryId: 0, accountId: rentId, debit: 100),
        JournalEntryLine(entryId: 0, accountId: cashId, credit: 100),
      ]);
      final second = await journal.generateEntryNumber(DateTime.utc(2026, 1, 5));
      expect(second, 'JE-20260105-002');
      final nextDay = await journal.generateEntryNumber(DateTime.utc(2026, 1, 6));
      expect(nextDay, 'JE-20260106-001');
    });

    test('draft entries do not affect trial balance, posted entries do', () async {
      final trialBefore = await reports.getTrialBalance(DateTime.utc(2100).millisecondsSinceEpoch);
      expect(trialBefore['1001'], closeTo(10000, 0.01)); // opening only

      final id = await createEntry(dateMs: day1, entryLines: [
        JournalEntryLine(entryId: 0, accountId: rentId, debit: 2000),
        JournalEntryLine(entryId: 0, accountId: cashId, credit: 2000),
      ]);
      final trialDraft = await reports.getTrialBalance(DateTime.utc(2100).millisecondsSinceEpoch);
      expect(trialDraft['1001'], closeTo(10000, 0.01), reason: 'DRAFT must not count');

      await journal.postJournalEntry(id, 1);
      final trialPosted = await reports.getTrialBalance(DateTime.utc(2100).millisecondsSinceEpoch);
      expect(trialPosted['1001'], closeTo(8000, 0.01));
      expect(trialPosted['5001'], closeTo(2000, 0.01));
    });

    test('reverseJournalEntry posts a mirror entry and nets to zero', () async {
      final id = await postedRentEntry(day1, 2000);
      final reversalId = await journal.reverseJournalEntry(id, userId: 1);
      expect(reversalId, isNot(id));

      final reversal = await journal.getJournalEntry(reversalId);
      expect(reversal!.status, 'POSTED');
      expect(reversal.referenceType, 'REVERSAL');
      expect(reversal.referenceId, id);
      expect(reversal.narration, contains('Reversal of'));

      final reversalLines = await lines.getJournalEntryLines(reversalId);
      expect(reversalLines.length, 2);
      final rentLine = reversalLines.firstWhere((l) => l.accountId == rentId);
      final cashLine = reversalLines.firstWhere((l) => l.accountId == cashId);
      expect(rentLine.credit, 2000);
      expect(rentLine.debit, 0);
      expect(cashLine.debit, 2000);
      expect(cashLine.credit, 0);

      final trial = await reports.getTrialBalance(DateTime.utc(2100).millisecondsSinceEpoch);
      expect(trial['1001'], closeTo(10000, 0.01), reason: 'original + reversal must net out');
      expect(trial['5001'] ?? 0, closeTo(0, 0.01));
    });

    test('reversing a draft entry is rejected', () async {
      final id = await createEntry(dateMs: day1, entryLines: [
        JournalEntryLine(entryId: 0, accountId: rentId, debit: 100),
        JournalEntryLine(entryId: 0, accountId: cashId, credit: 100),
      ]);
      await expectLater(journal.reverseJournalEntry(id), throwsStateError);
    });

    test('account ledger carries opening and running balances', () async {
      await postedRentEntry(day1, 2000);
      await postedRentEntry(day2, 500);
      await postedRentEntry(day3, 100);

      // Full ledger: opening 10,000 -> 8,000 -> 7,500 -> 7,400.
      final full = await reports.getAccountLedger(cashId);
      expect(full['openingBalance'], closeTo(10000, 0.01));
      final fullLines = (full['lines'] as List).cast<Map<String, dynamic>>();
      expect(fullLines.map((l) => l['balance']), [8000.0, 7500.0, 7400.0]);
      expect(full['closingBalance'], closeTo(7400, 0.01));

      // From day2: opening must include day1 movement (8,000), lines day2+day3.
      final partial = await reports.getAccountLedger(cashId, fromDate: day2);
      expect(partial['openingBalance'], closeTo(8000, 0.01));
      final partialLines = (partial['lines'] as List).cast<Map<String, dynamic>>();
      expect(partialLines.length, 2);
      expect(partial['closingBalance'], closeTo(7400, 0.01));
    });

    test('day book returns posted entries in range with totals', () async {
      await postedRentEntry(day1, 2000);
      await postedRentEntry(day2, 500);
      await postedRentEntry(day3, 100);
      // A draft on day2 must not appear.
      await createEntry(dateMs: day2, entryLines: [
        JournalEntryLine(entryId: 0, accountId: rentId, debit: 999),
        JournalEntryLine(entryId: 0, accountId: cashId, credit: 999),
      ]);

      final book = await reports.getDayBook(fromDate: day1, toDate: day2);
      expect(book.length, 2);
      // Newest first.
      expect(book.first['totalDebit'], closeTo(500, 0.01));
      expect(book.first['totalCredit'], closeTo(500, 0.01));
      expect(book.first['lineCount'], 2);
      expect(book.last['totalDebit'], closeTo(2000, 0.01));
    });
  });
}
