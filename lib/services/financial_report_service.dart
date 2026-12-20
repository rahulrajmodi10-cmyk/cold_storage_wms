// lib/services/financial_report_service.dart

import 'package:sqflite/sqflite.dart';
import 'chart_of_accounts_service.dart';
import 'accounts_receivable_payable_service.dart';

class FinancialReportService {
  final Database db;
  final ChartOfAccountsService chartOfAccountsService;
  final AccountsReceivableService accountsReceivableService;
  final AccountsPayableService accountsPayableService;

  FinancialReportService(this.db, {
    ChartOfAccountsService? chartOfAccountsService,
    AccountsReceivableService? accountsReceivableService,
    AccountsPayableService? accountsPayableService,
  })  : chartOfAccountsService = chartOfAccountsService ?? ChartOfAccountsService(db),
        accountsReceivableService = accountsReceivableService ?? AccountsReceivableService(db),
        accountsPayableService = accountsPayableService ?? AccountsPayableService(db);

  // ============ Reports ============

  Future<Map<String, double>> getProfitLoss(int fromDate, int toDate) async {
    // Reports must include inactive accounts: deactivating an account
    // mid-period must not erase its historical movements.
    final accounts = await chartOfAccountsService.getAccounts(type: 'REVENUE', activeOnly: false);
    accounts.addAll(await chartOfAccountsService.getAccounts(type: 'EXPENSE', activeOnly: false));

    final Map<String, double> results = {'revenue': 0.0, 'expense': 0.0};

    for (final account in accounts) {
      final result = await db.rawQuery('''
        SELECT
          SUM(jel.debit) as total_debit,
          SUM(jel.credit) as total_credit
        FROM journal_entry_lines jel
        JOIN journal_entries je ON jel.entry_id = je.id
        WHERE jel.account_id = ? AND je.entry_date BETWEEN ? AND ? AND je.status = 'POSTED'
      ''', [account.id, fromDate, toDate]);

      if (result.isNotEmpty) {
        final debit = (result.first['total_debit'] as num?)?.toDouble() ?? 0.0;
        final credit = (result.first['total_credit'] as num?)?.toDouble() ?? 0.0;
        double balance = account.type == 'REVENUE' ? credit - debit : debit - credit;

        if (account.type == 'REVENUE') {
          results['revenue'] = (results['revenue'] ?? 0.0) + balance;
        } else {
          results['expense'] = (results['expense'] ?? 0.0) + balance;
        }
      }
    }

    results['net_profit'] = (results['revenue'] ?? 0.0) - (results['expense'] ?? 0.0);
    return results;
  }

  Future<Map<String, dynamic>> getBalanceSheet(int asOfDate) async {
    // Inactive accounts still carry balances — include them.
    final accounts = await chartOfAccountsService.getAccounts(activeOnly: false);

    double totalAssets = 0.0;
    double totalLiabilities = 0.0;
    double totalEquity = 0.0;

    for (final account in accounts) {
      double balance = account.openingBalance;

      final result = await db.rawQuery('''
        SELECT
          SUM(jel.debit) as total_debit,
          SUM(jel.credit) as total_credit
        FROM journal_entry_lines jel
        JOIN journal_entries je ON jel.entry_id = je.id
        WHERE jel.account_id = ? AND je.entry_date <= ? AND je.status = 'POSTED'
      ''', [account.id, asOfDate]);

      if (result.isNotEmpty) {
        final debit = (result.first['total_debit'] as num?)?.toDouble() ?? 0.0;
        final credit = (result.first['total_credit'] as num?)?.toDouble() ?? 0.0;

        if (['ASSET', 'EXPENSE'].contains(account.type)) {
          balance += debit - credit;
        } else {
          balance += credit - debit;
        }
      }

      if (account.type == 'ASSET') {
        totalAssets += balance;
      } else if (account.type == 'LIABILITY') {
        totalLiabilities += balance;
      } else if (account.type == 'EQUITY') {
        totalEquity += balance;
      }
    }

    // Retained earnings = cumulative net profit from the beginning of
    // time up to the as-of date (P&L accounts are not part of the equity
    // loop above). Using only the current year dropped prior years'
    // profits and made the balance sheet look unbalanced.
    final pl = await getProfitLoss(0, asOfDate);
    totalEquity += pl['net_profit'] ?? 0.0;

    final balanced = (totalAssets - (totalLiabilities + totalEquity)).abs() < 0.01;

    return {
      'total_assets': totalAssets,
      'total_liabilities': totalLiabilities,
      'total_equity': totalEquity,
      'balanced': balanced,
    };
  }

  Future<Map<String, double>> getTrialBalance(int asOfDate) async {
    final accounts = await chartOfAccountsService.getAccounts(activeOnly: false);
    final Map<String, double> balances = {};

    for (final account in accounts) {
      double balance = account.balance;

      final result = await db.rawQuery('''
        SELECT
          SUM(jel.debit) as total_debit,
          SUM(jel.credit) as total_credit
        FROM journal_entry_lines jel
        JOIN journal_entries je ON jel.entry_id = je.id
        WHERE jel.account_id = ? AND je.entry_date <= ? AND je.status = 'POSTED'
      ''', [account.id, asOfDate]);

      if (result.isNotEmpty) {
        final debit = (result.first['total_debit'] as num?)?.toDouble() ?? 0.0;
        final credit = (result.first['total_credit'] as num?)?.toDouble() ?? 0.0;

        if (['ASSET', 'EXPENSE'].contains(account.type)) {
          balance += debit - credit;
        } else {
          balance += credit - debit;
        }
      }

      if (balance != 0) {
        balances[account.code] = balance;
      }
    }

    return balances;
  }

  Future<List<Map<String, dynamic>>> getAgedReceivables(int asOfDate) async {
    return await db.rawQuery('''
      SELECT
        p.name as party_name,
        p.type as party_type,
        ar.outstanding_amount,
        ar.due_date,
        CASE
          WHEN ar.due_date IS NULL THEN 'NO_DUE_DATE'
          WHEN ar.due_date > ? THEN 'NOT_DUE'
          WHEN ar.due_date > ? - 30*24*60*60*1000 THEN '0-30'
          WHEN ar.due_date > ? - 60*24*60*60*1000 THEN '31-60'
          WHEN ar.due_date > ? - 90*24*60*60*1000 THEN '61-90'
          ELSE '90+'
        END as aging_bucket
      FROM accounts_receivable ar
      JOIN parties p ON ar.party_id = p.id
      WHERE ar.status IN ('OPEN', 'PARTIAL') AND ar.outstanding_amount > 0
      ORDER BY ar.due_date
    ''', [asOfDate, asOfDate, asOfDate, asOfDate]);
  }

  Future<List<Map<String, dynamic>>> getAgedPayables(int asOfDate) async {
    return await db.rawQuery('''
      SELECT
        p.name as party_name,
        p.type as party_type,
        ap.outstanding_amount,
        ap.due_date,
        CASE
          WHEN ap.due_date IS NULL THEN 'NO_DUE_DATE'
          WHEN ap.due_date > ? THEN 'NOT_DUE'
          WHEN ap.due_date > ? - 30*24*60*60*1000 THEN '0-30'
          WHEN ap.due_date > ? - 60*24*60*60*1000 THEN '31-60'
          WHEN ap.due_date > ? - 90*24*60*60*1000 THEN '61-90'
          ELSE '90+'
        END as aging_bucket
      FROM accounts_payable ap
      JOIN parties p ON ap.party_id = p.id
      WHERE ap.status IN ('OPEN', 'PARTIAL') AND ap.outstanding_amount > 0
      ORDER BY ap.due_date
    ''', [asOfDate, asOfDate, asOfDate, asOfDate]);
  }

  /// Ledger for one account: opening balance (chart opening balance plus
  /// net posted movement before [fromDate]), every posted line in the
  /// period with a running balance, and the closing balance.
  /// Sign convention matches the trial balance: ASSET/EXPENSE are
  /// debit-normal, everything else credit-normal.
  Future<Map<String, dynamic>> getAccountLedger(
    int accountId, {
    int? fromDate,
    int? toDate,
  }) async {
    final account = await chartOfAccountsService.getAccount(accountId);
    if (account == null) throw StateError('Account not found');
    final from = fromDate ?? 0;
    final to = toDate ?? DateTime.now().millisecondsSinceEpoch;
    final debitNormal = account.type == 'ASSET' || account.type == 'EXPENSE';

    double net(num? debit, num? credit) {
      final d = debit?.toDouble() ?? 0;
      final c = credit?.toDouble() ?? 0;
      return debitNormal ? d - c : c - d;
    }

    final pre = await db.rawQuery('''
      SELECT COALESCE(SUM(jel.debit), 0) AS d, COALESCE(SUM(jel.credit), 0) AS c
      FROM journal_entry_lines jel
      JOIN journal_entries je ON je.id = jel.entry_id
      WHERE jel.account_id = ? AND je.status = 'POSTED' AND je.entry_date < ?
    ''', [accountId, from]);
    var running = account.openingBalance + net(pre.first['d'] as num?, pre.first['c'] as num?);
    final openingBalance = running;

    final rows = await db.rawQuery('''
      SELECT je.id AS entry_id, je.entry_number, je.entry_date,
             je.narration AS entry_narration, jel.narration AS line_narration,
             jel.debit, jel.credit
      FROM journal_entry_lines jel
      JOIN journal_entries je ON je.id = jel.entry_id
      WHERE jel.account_id = ? AND je.status = 'POSTED'
        AND je.entry_date >= ? AND je.entry_date <= ?
      ORDER BY je.entry_date ASC, je.id ASC, jel.id ASC
    ''', [accountId, from, to]);

    final lines = <Map<String, dynamic>>[];
    for (final row in rows) {
      final debit = (row['debit'] as num?)?.toDouble() ?? 0;
      final credit = (row['credit'] as num?)?.toDouble() ?? 0;
      running += net(debit, credit);
      lines.add({
        'entryId': (row['entry_id'] as num).toInt(),
        'entryNumber': row['entry_number'],
        'entryDate': (row['entry_date'] as num).toInt(),
        'narration': (row['line_narration'] as String?)?.isNotEmpty == true
            ? row['line_narration']
            : row['entry_narration'],
        'debit': debit,
        'credit': credit,
        'balance': running,
      });
    }

    return {
      'account': account,
      'openingBalance': openingBalance,
      'closingBalance': running,
      'lines': lines,
    };
  }

  /// Posted journal entries in a date range with per-entry totals,
  /// newest first (the classic day book).
  Future<List<Map<String, dynamic>>> getDayBook({required int fromDate, required int toDate}) async {
    final rows = await db.rawQuery('''
      SELECT je.id, je.entry_number, je.entry_date, je.narration,
             je.reference_type, je.reference_id, je.status,
             COALESCE(SUM(jel.debit), 0) AS total_debit,
             COALESCE(SUM(jel.credit), 0) AS total_credit,
             COUNT(jel.id) AS line_count
      FROM journal_entries je
      LEFT JOIN journal_entry_lines jel ON jel.entry_id = je.id
      WHERE je.status = 'POSTED' AND je.entry_date >= ? AND je.entry_date <= ?
      GROUP BY je.id
      ORDER BY je.entry_date DESC, je.id DESC
    ''', [fromDate, toDate]);
    return rows.map((r) => <String, dynamic>{
          'id': (r['id'] as num).toInt(),
          'entryNumber': r['entry_number'],
          'entryDate': (r['entry_date'] as num).toInt(),
          'narration': r['narration'],
          'referenceType': r['reference_type'],
          'referenceId': (r['reference_id'] as num?)?.toInt(),
          'status': r['status'],
          'totalDebit': (r['total_debit'] as num?)?.toDouble() ?? 0,
          'totalCredit': (r['total_credit'] as num?)?.toDouble() ?? 0,
          'lineCount': (r['line_count'] as num?)?.toInt() ?? 0,
        }).toList();
  }
}
