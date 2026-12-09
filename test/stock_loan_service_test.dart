// Tests for loans against stored material: sanction margin guard,
// simple-interest accrual, interest-first repayment allocation,
// collateral coverage and pledge availability.

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:cold_storage_wms/models/stock_loan.dart';
import 'package:cold_storage_wms/services/stock_loan_service.dart';
import 'helpers/test_db.dart';

void main() {
  group('StockLoanService', () {
    late Database db;
    late StockLoanService service;
    late int partyId;

    final disburseDate = DateTime.utc(2026, 1, 1);

    Future<int> addStock({required int qty, int? party, String name = 'Apples'}) {
      return db.insert('inventory_item', {
        'sku': 'SKU-${DateTime.now().microsecondsSinceEpoch}',
        'name': name,
        'category': 'Fruit',
        'quantity': qty,
        'unit': 'carton',
        'party_id': party,
        'status': 'IN_STOCK',
      });
    }

    setUp(() async {
      db = await createTestDatabase();
      service = StockLoanService(db);
      partyId = await db.insert('parties', {'name': 'Test Party', 'type': 'CUSTOMER'});
    });

    tearDown(() async {
      await db.close();
    });

    test('createLoan rejects principal above margin-adjusted lendable value', () async {
      final itemId = await addStock(qty: 100, party: partyId);
      // Assessed 100 x Rs1000 = 100,000; 25% margin -> max lendable 75,000.
      await expectLater(
        service.createLoan(
          partyId: partyId,
          principalAmount: 80000,
          interestRatePercent: 12,
          tenureMonths: 6,
          disbursementDate: disburseDate,
          collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
        ),
        throwsArgumentError,
      );
    });

    test('createLoan sanctions, disburses and numbers the loan', () async {
      final itemId = await addStock(qty: 100, party: partyId);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 75000,
        interestRatePercent: 12,
        tenureMonths: 6,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
      );
      expect(loan.loanNumber, startsWith('LN-2026-'));
      expect(loan.collateralValue, 100000);
      expect(loan.dueDate, DateTime.utc(2026, 7, 1).millisecondsSinceEpoch);
      expect(loan.status, 'ACTIVE');

      final summary = await service.getSummary(loan.id!, asOf: disburseDate);
      expect(summary.disbursedTotal, 75000);
      expect(summary.outstandingPrincipal, 75000);
      expect(summary.outstandingTotal, 75000); // no interest on day 0
    });

    test('ownership guard: stock must belong to the borrowing party', () async {
      final houseStock = await addStock(qty: 10); // no party
      await expectLater(
        service.createLoan(
          partyId: partyId,
          principalAmount: 1000,
          interestRatePercent: 12,
          tenureMonths: 3,
          disbursementDate: disburseDate,
          collateral: [LoanCollateral(inventoryItemId: houseStock, quantity: 10, assessedRate: 500)],
        ),
        throwsArgumentError,
      );
    });

    test('simple interest accrues on outstanding principal (actual/365)', () async {
      final itemId = await addStock(qty: 200, party: partyId);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 100000,
        interestRatePercent: 12,
        tenureMonths: 12,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 200, assessedRate: 1000)],
      );
      final afterOneYear = await service.getSummary(loan.id!, asOf: DateTime.utc(2027, 1, 1));
      expect(afterOneYear.accruedInterest, closeTo(12000, 0.01));
      expect(afterOneYear.interestPayable, closeTo(12000, 0.01));
      expect(afterOneYear.outstandingTotal, closeTo(112000, 0.01));
    });

    test('repayments allocate interest first, then principal', () async {
      final itemId = await addStock(qty: 200, party: partyId);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 100000,
        interestRatePercent: 12,
        tenureMonths: 24,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 200, assessedRate: 1000)],
      );
      final oneYearLater = DateTime.utc(2027, 1, 1);

      final first = await service.recordRepayment(
        loan.id!,
        amount: 5000,
        date: oneYearLater,
        paymentMode: 'BANK',
      );
      expect(first.interestComponent, closeTo(5000, 0.01));
      expect(first.principalComponent, closeTo(0, 0.01));

      final second = await service.recordRepayment(
        loan.id!,
        amount: 20000,
        date: oneYearLater,
        paymentMode: 'BANK',
      );
      // Remaining interest 7,000 first, then 13,000 principal.
      expect(second.interestComponent, closeTo(7000, 0.01));
      expect(second.principalComponent, closeTo(13000, 0.01));

      final summary = await service.getSummary(loan.id!, asOf: oneYearLater);
      expect(summary.outstandingPrincipal, closeTo(87000, 0.01));
      expect(summary.interestPayable, closeTo(0, 0.01));
      expect(summary.interestPaid, closeTo(12000, 0.01));
    });

    test('overpayment beyond outstanding is rejected', () async {
      final itemId = await addStock(qty: 100, party: partyId);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 10000,
        interestRatePercent: 0,
        tenureMonths: 3,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
      );
      await expectLater(
        service.recordRepayment(loan.id!, amount: 10001, date: disburseDate),
        throwsArgumentError,
      );
    });

    test('full repayment closes the loan', () async {
      final itemId = await addStock(qty: 100, party: partyId);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 10000,
        interestRatePercent: 0,
        tenureMonths: 3,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
      );
      await service.recordRepayment(loan.id!, amount: 10000, date: disburseDate);
      final saved = await service.getLoan(loan.id!);
      expect(saved!.status, 'CLOSED');
      final summary = await service.getSummary(loan.id!, asOf: disburseDate);
      expect(summary.outstandingTotal, closeTo(0, 0.005));
    });

    test('coverage falls when pledged stock is withdrawn (margin call)', () async {
      final itemId = await addStock(qty: 100, party: partyId);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 75000,
        interestRatePercent: 10,
        tenureMonths: 12,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
      );
      var summary = await service.getSummary(loan.id!, asOf: disburseDate);
      expect(summary.currentCollateralValue, 100000);
      expect(summary.needsMarginCall, isFalse);

      // Party withdraws 40 units: pledge value drops to 60,000.
      await db.update('inventory_item', {'quantity': 60}, where: 'id = ?', whereArgs: [itemId]);
      summary = await service.getSummary(loan.id!, asOf: disburseDate);
      expect(summary.currentCollateralValue, 60000);
      expect(summary.coverageRatio, closeTo(60000 / 75000, 0.001));
      expect(summary.needsMarginCall, isTrue);
      expect(summary.statusLabel, 'LOW COVERAGE');
    });

    test('pledged quantity is not available for a second loan', () async {
      final itemId = await addStock(qty: 100, party: partyId);
      await service.createLoan(
        partyId: partyId,
        principalAmount: 50000,
        interestRatePercent: 10,
        tenureMonths: 6,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 80, assessedRate: 1000)],
      );
      final stock = await service.getPartyStock(partyId);
      expect(stock.single.pledgedQty, 80);
      expect(stock.single.availableQty, 20);

      await expectLater(
        service.createLoan(
          partyId: partyId,
          principalAmount: 10000,
          interestRatePercent: 10,
          tenureMonths: 6,
          disbursementDate: disburseDate,
          collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 30, assessedRate: 1000)],
        ),
        throwsArgumentError,
      );
    });

    test('charges increase the amount payable', () async {
      final itemId = await addStock(qty: 100, party: partyId);
      final loan = await service.createLoan(
        partyId: partyId,
        principalAmount: 10000,
        interestRatePercent: 0,
        tenureMonths: 6,
        disbursementDate: disburseDate,
        collateral: [LoanCollateral(inventoryItemId: itemId, quantity: 100, assessedRate: 1000)],
      );
      await service.addCharge(loan.id!, amount: 500, date: disburseDate, narration: 'Processing fee');
      final summary = await service.getSummary(loan.id!, asOf: disburseDate);
      expect(summary.chargesTotal, 500);
      expect(summary.outstandingTotal, closeTo(10500, 0.01));
    });
  });
}
