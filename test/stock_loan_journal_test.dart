// Tests that stock-loan ledger entries post balanced journal entries
// which flow into the trial balance / P&L / balance sheet.

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:cold_storage_wms/models/stock_loan.dart';
import 'package:cold_storage_wms/services/stock_loan_service.dart';
import 'package:cold_storage_wms/services/financial_report_service.dart';
import 'helpers/test_db.dart';

void main() {
  group('Stock loan journal posting', () {
    late Database db;
    late StockLoanService service;
    late int partyId;
    final disburseDate = DateTime.utc(2026, 1, 1);

    Future<int> addStock({required int qty}) {
      return db.insert('inventory_item', {
        'sku': 'SKU-${DateTime.now().microsecondsSinceEpoch}',
        'name': 'Apples',
        'category': 'Fruit',
        'quantity': qty,
        'unit': 'carton',
        'party_id': partyId,
        'status': 'IN_STOCK',
      });
    }

    Future<double> accountNet(String code) async {
      final rows = await db.rawQuery(
        'SELECT COALESCE(SUM(jel.debit - jel.credit), 0) AS net '
        'FROM journal_entry_lines jel '
        'JOIN chart_of_accounts coa ON coa.id = jel.account_id '
        'JOIN journal_entries je ON je.id = jel.entry_id '
        "WHERE coa.code = ? AND je.status = 'POSTED'",
        [code],
      );
      return (rows.first['net'] as num?)?.toDouble() ?? 0;
    }

    setUp(() async {
      db = await createTestDatabase();
      service = StockLoanService(db);
      partyId = await db.insert('parties', {'name': 'Test Party', 'type': 'CUSTOMER'});
    });

    tearDown(() async {
      await db.close();
    });

    test('disbursement posts a balanced journal (Receivable / Bank)', () async {
      final itemId = await addStock(qty: 100);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 75000,
        interestRatePercent: 12,
        tenureMonths: 6,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
      );
      expect(loan.status, 'ACTIVE');
      // Dr Stock Loans Receivable 75,000 / Cr Bank (Loans) 75,000
      expect(await accountNet('LOAN-REC'), closeTo(75000, 0.01));
      expect(await accountNet('LOAN-BANK'), closeTo(-75000, 0.01));

      final reports = FinancialReportService(db);
      final trial = await reports.getTrialBalance(DateTime.utc(2100).millisecondsSinceEpoch);
      expect(trial['LOAN-REC'], closeTo(75000, 0.01));
      // Credited on disbursement with zero opening balance -> negative (money out).
      expect(trial['LOAN-BANK'], closeTo(-75000, 0.01));
    });

    test('repayment journal credits interest income and receivable', () async {
      final itemId = await addStock(qty: 200);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 100000,
        interestRatePercent: 12,
        tenureMonths: 24,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 200, assessedRate: 1000)],
      );
      // One year later: interest due 12,000; repay 20,000 -> 12,000 interest + 8,000 principal.
      await service.recordRepayment(
        loan.id!,
        amount: 20000,
        date: DateTime.utc(2027, 1, 1),
        paymentMode: 'BANK',
      );
      expect(await accountNet('LOAN-INT'), closeTo(-12000, 0.01)); // credit balance
      expect(await accountNet('LOAN-REC'), closeTo(92000, 0.01));
      expect(await accountNet('LOAN-BANK'), closeTo(-80000, 0.01));

      final reports = FinancialReportService(db);
      final pl = await reports.getProfitLoss(
        disburseDate.millisecondsSinceEpoch,
        DateTime.utc(2027, 1, 2).millisecondsSinceEpoch,
      );
      expect(pl['revenue'], closeTo(12000, 0.01));
    });

    test('charge journals to receivable/income and repayment recovers it there', () async {
      final itemId = await addStock(qty: 100);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 10000,
        interestRatePercent: 0,
        tenureMonths: 6,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
      );
      await service.addCharge(loan.id!, amount: 500, date: disburseDate, narration: 'Processing fee');
      // Dr Receivable 500 / Cr Charges Income 500 at charge time.
      expect(await accountNet('LOAN-REC'), closeTo(10500, 0.01));
      expect(await accountNet('LOAN-CHG'), closeTo(-500, 0.01));

      await service.recordRepayment(loan.id!, amount: 10500, date: disburseDate, paymentMode: 'BANK');
      // Repayment: Dr Bank 10,500 / Cr Receivable 10,500 (10,000 principal + 500 charge recovery).
      expect(await accountNet('LOAN-REC'), closeTo(0, 0.01));
      expect(await accountNet('LOAN-BANK'), closeTo(500, 0.01));
      expect(await accountNet('LOAN-INT'), closeTo(0, 0.01));

      final reports = FinancialReportService(db);
      // Balance-sheet P&L window is the current calendar year, so as-of must
      // fall in the same year as the entries (2026).
      final bs = await reports.getBalanceSheet(DateTime.utc(2026, 12, 31).millisecondsSinceEpoch);
      expect(bs['balanced'], isTrue);
    });

    test('waiver reverses only the journalized charge part', () async {
      final itemId = await addStock(qty: 100);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 10000,
        interestRatePercent: 0,
        tenureMonths: 6,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
      );
      await service.addCharge(loan.id!, amount: 500, date: disburseDate);
      await service.waiveAmount(loan.id!, amount: 200, date: disburseDate);
      // Charges income net credit 300; receivable includes remaining 300 charge.
      expect(await accountNet('LOAN-CHG'), closeTo(-300, 0.01));
      expect(await accountNet('LOAN-REC'), closeTo(10300, 0.01));
    });

    test('cash disbursement uses a cash account, not bank', () async {
      final itemId = await addStock(qty: 100);
      await service.createLoan(
        partyId: partyId,
        principalAmount: 10000,
        interestRatePercent: 10,
        tenureMonths: 6,
        disbursementDate: disburseDate,
        paymentMode: 'CASH',
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
      );
      expect(await accountNet('LOAN-CASH'), closeTo(-10000, 0.01));
      expect(await accountNet('LOAN-BANK'), closeTo(0, 0.01));
    });
  });
}
