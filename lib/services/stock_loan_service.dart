// lib/services/stock_loan_service.dart
//
// Loans against stored material (warehouse-receipt finance): parties
// deposit goods in the cold storage and borrow against their assessed
// value. The lendable amount is capped by a margin (haircut) on the
// assessed collateral value. Interest is simple interest on the
// outstanding principal (actual/365); repayments are allocated
// interest-first, then principal. Collateral coverage is revalued
// from current stock quantities so withdrawals shrinking the pledge
// surface as low-coverage warnings. Balances are always computed
// from the loan_transactions ledger.

import 'package:sqflite/sqflite.dart';
import 'audit_service.dart';
import '../models/inventory_item.dart';
import '../models/stock_loan.dart';

/// One of a party's stock lines with pledged/available quantities.
class PartyStockLine {
  final InventoryItem item;
  final double pledgedQty;
  final double availableQty;

  PartyStockLine({required this.item, required this.pledgedQty, required this.availableQty});
}

/// Computed position of a loan at a point in time.
class StockLoanSummary {
  final StockLoan loan;
  final List<LoanCollateral> collateral;
  final List<LoanTransaction> transactions;
  final double disbursedTotal;
  final double principalRepaid;
  final double outstandingPrincipal;
  final double accruedInterest;
  final double interestPaid;
  final double chargesTotal; // charges minus waivers
  final double interestPayable; // accrued + charges - interest paid (>= 0)
  final double outstandingTotal; // principal + interest payable
  final double currentCollateralValue;
  final DateTime asOf;

  StockLoanSummary({
    required this.loan,
    required this.collateral,
    required this.transactions,
    required this.disbursedTotal,
    required this.principalRepaid,
    required this.outstandingPrincipal,
    required this.accruedInterest,
    required this.interestPaid,
    required this.chargesTotal,
    required this.interestPayable,
    required this.outstandingTotal,
    required this.currentCollateralValue,
    required this.asOf,
  });

  /// Collateral value covering each rupee outstanding. Infinite when
  /// nothing is outstanding.
  double get coverageRatio => outstandingTotal > 0 ? currentCollateralValue / outstandingTotal : double.infinity;

  /// Coverage required by the loan's margin (e.g. 25% margin -> 1.25x).
  double get requiredCoverage => 1 + loan.marginPercent / 100;

  bool get needsMarginCall => !loan.isClosed && outstandingTotal > 0 && coverageRatio < requiredCoverage;

  bool get isOverdue =>
      !loan.isClosed && outstandingTotal > 0.005 && asOf.millisecondsSinceEpoch > loan.dueDate;

  int get daysOverdue {
    if (!isOverdue) return 0;
    return (asOf.millisecondsSinceEpoch - loan.dueDate) ~/ Duration.millisecondsPerDay;
  }

  String get statusLabel {
    if (loan.isClosed) return 'CLOSED';
    if (isOverdue) return 'OVERDUE';
    if (needsMarginCall) return 'LOW COVERAGE';
    return 'ACTIVE';
  }
}

class StockLoanService {
  final Database db;
  final AuditService auditService;

  StockLoanService(this.db, {AuditService? auditService}) : auditService = auditService ?? AuditService(db);

  static DateTime addMonths(DateTime dt, int months) {
    if (dt.isUtc) {
      return DateTime.utc(dt.year, dt.month + months, dt.day, dt.hour, dt.minute, dt.second);
    }
    return DateTime(dt.year, dt.month + months, dt.day, dt.hour, dt.minute, dt.second);
  }

  // -------------------------------------------------------------------------
  // Party stock available for pledging
  // -------------------------------------------------------------------------

  /// Stock owned by [partyId] with quantities already pledged to open
  /// loans deducted from the available quantity.
  Future<List<PartyStockLine>> getPartyStock(int partyId) async {
    final itemMaps = await db.query(
      'inventory_item',
      where: 'party_id = ? AND quantity > 0',
      whereArgs: [partyId],
      orderBy: 'name ASC',
    );
    final items = itemMaps.map(InventoryItem.fromMap).toList();
    if (items.isEmpty) return [];

    final pledgedRows = await db.rawQuery('''
      SELECT lc.inventory_item_id AS item_id, SUM(lc.quantity) AS qty
      FROM loan_collateral lc
      JOIN stock_loans sl ON sl.id = lc.loan_id
      WHERE sl.status != 'CLOSED'
      GROUP BY lc.inventory_item_id
    ''');
    final pledged = {
      for (final r in pledgedRows) (r['item_id'] as num).toInt(): (r['qty'] as num?)?.toDouble() ?? 0.0,
    };

    return [
      for (final item in items)
        PartyStockLine(
          item: item,
          pledgedQty: pledged[item.id] ?? 0,
          availableQty: (item.quantity.toDouble() - (pledged[item.id] ?? 0)).clamp(0, double.infinity),
        ),
    ];
  }

  Future<double> _pledgedQtyForItem(int itemId, {int? excludeLoanId, DatabaseExecutor? exec}) async {
    final rows = await (exec ?? db).rawQuery('''
      SELECT COALESCE(SUM(lc.quantity), 0) AS qty
      FROM loan_collateral lc
      JOIN stock_loans sl ON sl.id = lc.loan_id
      WHERE lc.inventory_item_id = ? AND sl.status != 'CLOSED' AND (? IS NULL OR lc.loan_id != ?)
    ''', [itemId, excludeLoanId, excludeLoanId]);
    return (rows.first['qty'] as num?)?.toDouble() ?? 0;
  }

  // -------------------------------------------------------------------------
  // Loan creation / disbursement
  // -------------------------------------------------------------------------

  /// Sanction a loan against pledged stock and disburse the principal.
  ///
  /// Throws [ArgumentError] when the principal exceeds the lendable
  /// value (assessed collateral value less the margin %), when a
  /// pledged line is not owned by the party, or when the pledged
  /// quantity exceeds the stock available to pledge.
  Future<StockLoan> createLoan({
    required int partyId,
    required double principalAmount,
    required double interestRatePercent,
    required int tenureMonths,
    required DateTime disbursementDate,
    double marginPercent = 25,
    required List<LoanCollateral> collateral,
    String paymentMode = 'BANK',
    String? reference,
    String? narration,
    int? createdBy,
  }) async {
    if (principalAmount <= 0) throw ArgumentError('principal amount must be positive');
    if (interestRatePercent < 0) throw ArgumentError('interest rate must not be negative');
    if (tenureMonths < 1) throw ArgumentError('tenure must be at least 1 month');
    if (marginPercent < 0 || marginPercent >= 100) throw ArgumentError('margin must be between 0 and 100%');
    if (collateral.isEmpty) throw ArgumentError('at least one collateral stock line is required');

    final partyRows = await db.query('parties', where: 'id = ?', whereArgs: [partyId]);
    if (partyRows.isEmpty) throw ArgumentError('party not found');

    // Merge duplicate item lines (same assessed rate required).
    final merged = <int, LoanCollateral>{};
    for (final line in collateral) {
      if (line.quantity <= 0) throw ArgumentError('pledged quantity must be positive');
      if (line.assessedRate < 0) throw ArgumentError('assessed rate must not be negative');
      final existing = merged[line.inventoryItemId];
      if (existing == null) {
        merged[line.inventoryItemId] = LoanCollateral(
          inventoryItemId: line.inventoryItemId,
          quantity: line.quantity,
          assessedRate: line.assessedRate,
        );
      } else {
        if (existing.assessedRate != line.assessedRate) {
          throw ArgumentError('conflicting assessed rates for the same stock line');
        }
        merged[line.inventoryItemId] = LoanCollateral(
          inventoryItemId: line.inventoryItemId,
          quantity: existing.quantity + line.quantity,
          assessedRate: line.assessedRate,
        );
      }
    }
    final lines = merged.values.toList();

    final dueDate = addMonths(disbursementDate, tenureMonths);
    final now = DateTime.now().millisecondsSinceEpoch;
    final year = disbursementDate.year;

    return db.transaction((txn) async {
      // Validate ownership and availability *inside* the write
      // transaction so a concurrent pledge/disbursement cannot slip
      // between the check and the insert.
      var assessedTotal = 0.0;
      for (final line in lines) {
        final rows = await txn.query('inventory_item', where: 'id = ?', whereArgs: [line.inventoryItemId]);
        if (rows.isEmpty) throw ArgumentError('stock item ${line.inventoryItemId} not found');
        final item = InventoryItem.fromMap(rows.first);
        if (item.partyId != partyId) {
          throw ArgumentError('stock "${item.name}" does not belong to this party; assign the party to the stock line first');
        }
        final pledged = await _pledgedQtyForItem(line.inventoryItemId, exec: txn);
        final available = item.quantity.toDouble() - pledged;
        if (line.quantity > available + 1e-9) {
          throw ArgumentError('pledged quantity ${line.quantity} exceeds available stock ${available.clamp(0, double.infinity)} for "${item.name}"');
        }
        assessedTotal += line.assessedValue;
      }

      final lendable = assessedTotal * (1 - marginPercent / 100);
      if (principalAmount > lendable + 0.01) {
        throw ArgumentError(
          'principal exceeds lendable value against pledged stock: '
          'assessed ₹${assessedTotal.toStringAsFixed(0)} less ${marginPercent.toStringAsFixed(0)}% margin '
          '= max ₹${lendable.toStringAsFixed(0)}',
        );
      }

      final countRows = await txn.rawQuery(
        "SELECT COUNT(*) AS c FROM stock_loans WHERE loan_number LIKE ?",
        ['LN-$year-%'],
      );
      final seq = ((countRows.first['c'] as num?)?.toInt() ?? 0) + 1;
      final loanNumber = 'LN-$year-${seq.toString().padLeft(3, '0')}';

      final loan = StockLoan(
        loanNumber: loanNumber,
        partyId: partyId,
        principalAmount: principalAmount,
        interestRatePercent: interestRatePercent,
        tenureMonths: tenureMonths,
        disbursementDate: disbursementDate.millisecondsSinceEpoch,
        dueDate: dueDate.millisecondsSinceEpoch,
        marginPercent: marginPercent,
        collateralValue: assessedTotal,
        status: 'ACTIVE',
        narration: narration,
        createdBy: createdBy,
      );
      final loanId = await txn.insert('stock_loans', {...loan.toMap(), 'created_at': now, 'updated_at': now});

      for (final line in lines) {
        await txn.insert('loan_collateral', {
          'loan_id': loanId,
          'inventory_item_id': line.inventoryItemId,
          'quantity': line.quantity,
          'assessed_rate': line.assessedRate,
          'assessed_value': line.assessedValue,
          'created_at': now,
          'updated_at': now,
        });
      }

      final disbursementTxnId = await txn.insert('loan_transactions', {
        'loan_id': loanId,
        'type': LoanTransaction.typeDisbursement,
        'amount': principalAmount,
        'principal_component': principalAmount,
        'interest_component': 0,
        'txn_date': disbursementDate.millisecondsSinceEpoch,
        'payment_mode': paymentMode,
        'reference': reference,
        'narration': narration ?? 'Initial disbursement',
        'created_by': createdBy,
        'created_at': now,
        'updated_at': now,
      });
      await _postJournal(
        txn,
        loan: StockLoan(
          id: loanId,
          loanNumber: loanNumber,
          partyId: partyId,
          principalAmount: principalAmount,
          interestRatePercent: interestRatePercent,
          tenureMonths: tenureMonths,
          disbursementDate: disbursementDate.millisecondsSinceEpoch,
          dueDate: dueDate.millisecondsSinceEpoch,
          marginPercent: marginPercent,
          collateralValue: assessedTotal,
        ),
        loanTxn: LoanTransaction(
          id: disbursementTxnId,
          loanId: loanId,
          type: LoanTransaction.typeDisbursement,
          amount: principalAmount,
          principalComponent: principalAmount,
          txnDate: disbursementDate.millisecondsSinceEpoch,
          paymentMode: paymentMode,
          createdBy: createdBy,
        ),
      );

      await auditService.logInTransaction(
        txn,
        action: 'create_stock_loan',
        detail: 'Created loan $loanNumber: principal ₹${principalAmount.toStringAsFixed(0)} '
            'at $interestRatePercent% p.a. for $tenureMonths months, '
            'stock assessed ₹${assessedTotal.toStringAsFixed(0)} (margin ${marginPercent.toStringAsFixed(0)}%)',
        entityType: 'stock_loan',
        entityId: loanId,
        userId: createdBy,
      );

      final saved = await txn.query('stock_loans', where: 'id = ?', whereArgs: [loanId]);
      return StockLoan.fromMap(saved.first);
    });
  }

  Future<void> recordDisbursement(
    int loanId, {
    required double amount,
    required DateTime date,
    String paymentMode = 'BANK',
    String? reference,
    String? narration,
    int? createdBy,
  }) async {
    final loan = await getLoan(loanId);
    if (loan == null) throw StateError('Loan not found');
    if (loan.isClosed) throw StateError('Loan is closed');
    if (amount <= 0) throw ArgumentError('disbursement amount must be positive');
    if (date.millisecondsSinceEpoch < loan.disbursementDate) {
      throw ArgumentError('disbursement date is before the loan disbursement date');
    }
    // Coverage guard: total principal must stay within the lendable
    // value of the (currently held) pledged stock.
    final summary = await getSummary(loanId, asOf: date);
    final lendable = summary.currentCollateralValue * (1 - loan.marginPercent / 100);
    if (summary.outstandingPrincipal + amount > lendable + 0.01) {
      throw ArgumentError(
        'disbursement would breach the ${loan.marginPercent.toStringAsFixed(0)}% margin against pledged stock '
        '(lendable max ₹${lendable.toStringAsFixed(0)})',
      );
    }
    await _insertTransaction(
      loanId: loanId,
      type: LoanTransaction.typeDisbursement,
      amount: amount,
      principalComponent: amount,
      interestComponent: 0,
      date: date,
      paymentMode: paymentMode,
      reference: reference,
      narration: narration ?? 'Top-up disbursement',
      createdBy: createdBy,
      auditAction: 'loan_disbursement',
    );
  }

  /// Records a repayment, allocating it interest-first (interest
  /// accrued up to [date] plus charges, then principal). Returns the
  /// created transaction with the applied split.
  Future<LoanTransaction> recordRepayment(
    int loanId, {
    required double amount,
    required DateTime date,
    String paymentMode = 'BANK',
    String? reference,
    String? narration,
    int? createdBy,
  }) async {
    final loan = await getLoan(loanId);
    if (loan == null) throw StateError('Loan not found');
    if (loan.isClosed) throw StateError('Loan is closed');
    if (amount <= 0) throw ArgumentError('repayment amount must be positive');
    if (date.millisecondsSinceEpoch < loan.disbursementDate) {
      throw ArgumentError('repayment date is before the loan disbursement date');
    }

    final txns = await _transactions(loanId);
    final asOfMs = date.millisecondsSinceEpoch;
    final accrued = _accruedInterestAt(loan, txns, asOfMs);
    final charges = _chargesAt(txns, asOfMs);
    final interestPaidBefore = txns
        .where((t) => t.type == LoanTransaction.typeRepayment && t.txnDate <= asOfMs)
        .fold(0.0, (s, t) => s + t.interestComponent);
    var interestDue = accrued + charges - interestPaidBefore;
    if (interestDue < 0) interestDue = 0;

    final interestPortion = amount < interestDue ? amount : interestDue;
    final principalPortion = amount - interestPortion;
    final outstandingPrincipal = _outstandingPrincipalAt(txns, asOfMs);
    if (principalPortion > outstandingPrincipal + 0.005) {
      throw ArgumentError(
        'repayment exceeds outstanding loan amount '
        '(principal outstanding ₹${outstandingPrincipal.toStringAsFixed(0)})',
      );
    }

    // Split the interest portion between charge recovery (credits the
    // receivable booked at charge time) and pure interest income, for
    // the journal posting.
    final chargeOutstanding = _chargeOutstandingAt(txns, asOfMs);
    final chargeRecovered = interestPortion < chargeOutstanding ? interestPortion : chargeOutstanding;

    final created = await _insertTransaction(
      loanId: loanId,
      type: LoanTransaction.typeRepayment,
      amount: amount,
      principalComponent: principalPortion,
      interestComponent: interestPortion,
      date: date,
      paymentMode: paymentMode,
      reference: reference,
      narration: narration,
      createdBy: createdBy,
      auditAction: 'loan_repayment',
      chargeRecovered: chargeRecovered,
    );

    // Auto-close when fully settled at the repayment date.
    final after = await getSummary(loanId, asOf: date);
    if (after.outstandingTotal < 0.005 && after.outstandingPrincipal < 0.005) {
      await db.update(
        'stock_loans',
        {'status': 'CLOSED', 'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [loanId],
      );
    }
    return created;
  }

  Future<void> addCharge(
    int loanId, {
    required double amount,
    required DateTime date,
    String? narration,
    int? createdBy,
  }) async {
    final loan = await getLoan(loanId);
    if (loan == null) throw StateError('Loan not found');
    if (loan.isClosed) throw StateError('Loan is closed');
    if (amount <= 0) throw ArgumentError('charge amount must be positive');
    await _insertTransaction(
      loanId: loanId,
      type: LoanTransaction.typeCharge,
      amount: amount,
      date: date,
      narration: narration ?? 'Charge',
      createdBy: createdBy,
      auditAction: 'loan_charge',
    );
  }

  Future<void> waiveAmount(
    int loanId, {
    required double amount,
    required DateTime date,
    String? narration,
    int? createdBy,
  }) async {
    final loan = await getLoan(loanId);
    if (loan == null) throw StateError('Loan not found');
    if (loan.isClosed) throw StateError('Loan is closed');
    if (amount <= 0) throw ArgumentError('waiver amount must be positive');
    // Only the still-outstanding charge part was ever journalized
    // (as receivable + income); waiving interest that was never booked
    // needs no journal. Journalize reversing the charge part only.
    final txns = await _transactions(loanId);
    final outstanding = _chargeOutstandingAt(txns, date.millisecondsSinceEpoch);
    final journalAmount = amount < outstanding ? amount : outstanding;
    await _insertTransaction(
      loanId: loanId,
      type: LoanTransaction.typeWaiver,
      amount: amount,
      date: date,
      narration: narration ?? 'Waiver',
      createdBy: createdBy,
      auditAction: 'loan_waiver',
      waiverJournalAmount: journalAmount,
    );
  }

  Future<LoanTransaction> _insertTransaction({
    required int loanId,
    required String type,
    required double amount,
    double principalComponent = 0,
    double interestComponent = 0,
    required DateTime date,
    String? paymentMode,
    String? reference,
    String? narration,
    int? createdBy,
    required String auditAction,
    double chargeRecovered = 0,
    double waiverJournalAmount = 0,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    late LoanTransaction created;
    await db.transaction((txn) async {
      final id = await txn.insert('loan_transactions', {
        'loan_id': loanId,
        'type': type,
        'amount': amount,
        'principal_component': principalComponent,
        'interest_component': interestComponent,
        'txn_date': date.millisecondsSinceEpoch,
        'payment_mode': paymentMode,
        'reference': reference,
        'narration': narration,
        'created_by': createdBy,
        'created_at': now,
        'updated_at': now,
      });
      created = LoanTransaction(
        id: id,
        loanId: loanId,
        type: type,
        amount: amount,
        principalComponent: principalComponent,
        interestComponent: interestComponent,
        txnDate: date.millisecondsSinceEpoch,
        paymentMode: paymentMode,
        reference: reference,
        narration: narration,
        createdBy: createdBy,
        createdAt: now,
        updatedAt: now,
      );
      // Post the matching journal entry in the same transaction so
      // the loan ledger and the trial balance can never diverge.
      final loanRows = await txn.query('stock_loans', where: 'id = ?', whereArgs: [loanId]);
      if (loanRows.isNotEmpty) {
        await _postJournal(
          txn,
          loan: StockLoan.fromMap(loanRows.first),
          loanTxn: created,
          chargeRecovered: chargeRecovered,
          waiverJournalAmount: waiverJournalAmount,
        );
      }

      await auditService.logInTransaction(
        txn,
        action: auditAction,
        detail: '$type ₹${amount.toStringAsFixed(0)} on loan id=$loanId'
            '${principalComponent > 0 || interestComponent > 0 ? ' (principal ₹${principalComponent.toStringAsFixed(0)}, interest ₹${interestComponent.toStringAsFixed(0)})' : ''}',
        entityType: 'stock_loan',
        entityId: loanId,
        userId: createdBy,
      );
    });
    return created;
  }

  // -------------------------------------------------------------------------
  // Queries & computed summaries
  // -------------------------------------------------------------------------

  Future<StockLoan?> getLoan(int id) async {
    final rows = await db.query('stock_loans', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return StockLoan.fromMap(rows.first);
  }

  Future<List<LoanCollateral>> getCollateral(int loanId) async {
    final rows = await db.query('loan_collateral', where: 'loan_id = ?', whereArgs: [loanId]);
    return rows.map(LoanCollateral.fromMap).toList();
  }

  Future<List<LoanTransaction>> getTransactions(int loanId) => _transactions(loanId);

  Future<List<LoanTransaction>> _transactions(int loanId) async {
    final rows = await db.query(
      'loan_transactions',
      where: 'loan_id = ?',
      whereArgs: [loanId],
      orderBy: 'txn_date ASC, id ASC',
    );
    return rows.map(LoanTransaction.fromMap).toList();
  }

  Future<List<StockLoan>> listLoans({int? partyId, String? status}) async {
    final whereParts = <String>[];
    final args = <Object?>[];
    if (partyId != null) {
      whereParts.add('party_id = ?');
      args.add(partyId);
    }
    if (status != null) {
      whereParts.add('status = ?');
      args.add(status);
    }
    final rows = await db.query(
      'stock_loans',
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'disbursement_date DESC, id DESC',
    );
    return rows.map(StockLoan.fromMap).toList();
  }

  Future<StockLoanSummary> getSummary(int loanId, {DateTime? asOf}) async {
    final loan = await getLoan(loanId);
    if (loan == null) throw StateError('Loan not found');
    return _summarize(loan, asOf ?? DateTime.now());
  }

  Future<List<StockLoanSummary>> listSummaries({int? partyId, String? status}) async {
    final loans = await listLoans(partyId: partyId, status: status);
    return [for (final loan in loans) await _summarize(loan, DateTime.now())];
  }

  Future<StockLoanSummary> _summarize(StockLoan loan, DateTime asOf) async {
    final asOfMs = asOf.millisecondsSinceEpoch;
    final txns = await _transactions(loan.id!);
    final collateral = await getCollateral(loan.id!);

    final disbursed = txns
        .where((t) => t.type == LoanTransaction.typeDisbursement && t.txnDate <= asOfMs)
        .fold(0.0, (s, t) => s + t.principalComponent);
    final principalRepaid = txns
        .where((t) => t.type == LoanTransaction.typeRepayment && t.txnDate <= asOfMs)
        .fold(0.0, (s, t) => s + t.principalComponent);
    final outstandingPrincipal = disbursed - principalRepaid;
    final interestPaid = txns
        .where((t) => t.type == LoanTransaction.typeRepayment && t.txnDate <= asOfMs)
        .fold(0.0, (s, t) => s + t.interestComponent);
    final charges = _chargesAt(txns, asOfMs);
    final accrued = _accruedInterestAt(loan, txns, asOfMs);
    var interestPayable = accrued + charges - interestPaid;
    if (interestPayable < 0) interestPayable = 0;

    // Current collateral value: pledged qty capped at today's stock
    // quantity (withdrawals shrink the pledge), at assessed rates.
    var currentValue = 0.0;
    for (final line in collateral) {
      final rows = await db.query('inventory_item', where: 'id = ?', whereArgs: [line.inventoryItemId]);
      final currentQty = rows.isEmpty ? 0.0 : ((rows.first['quantity'] as num?)?.toDouble() ?? 0);
      final held = line.quantity < currentQty ? line.quantity : currentQty;
      currentValue += held * line.assessedRate;
    }

    return StockLoanSummary(
      loan: loan,
      collateral: collateral,
      transactions: txns,
      disbursedTotal: disbursed,
      principalRepaid: principalRepaid,
      outstandingPrincipal: outstandingPrincipal < 0 ? 0 : outstandingPrincipal,
      accruedInterest: accrued,
      interestPaid: interestPaid,
      chargesTotal: charges,
      interestPayable: interestPayable,
      outstandingTotal: (outstandingPrincipal < 0 ? 0 : outstandingPrincipal) + interestPayable,
      currentCollateralValue: currentValue,
      asOf: asOf,
    );
  }

  double _chargesAt(List<LoanTransaction> txns, int asOfMs) {
    var total = 0.0;
    for (final t in txns) {
      if (t.txnDate > asOfMs) continue;
      if (t.type == LoanTransaction.typeCharge) total += t.amount;
      if (t.type == LoanTransaction.typeWaiver) total -= t.amount;
    }
    return total;
  }

  double _outstandingPrincipalAt(List<LoanTransaction> txns, int asOfMs) {
    var principal = 0.0;
    for (final t in txns) {
      if (t.txnDate > asOfMs) continue;
      if (t.type == LoanTransaction.typeDisbursement) principal += t.principalComponent;
      if (t.type == LoanTransaction.typeRepayment) principal -= t.principalComponent;
    }
    return principal < 0 ? 0 : principal;
  }

  /// Simple interest (actual/365) on outstanding principal, walking
  /// the disbursement/repayment timeline up to [asOfMs].
  double _accruedInterestAt(StockLoan loan, List<LoanTransaction> txns, int asOfMs) {
    final events = txns
        .where((t) =>
            (t.type == LoanTransaction.typeDisbursement || t.type == LoanTransaction.typeRepayment) &&
            t.txnDate <= asOfMs)
        .toList()
      ..sort((a, b) {
        final byDate = a.txnDate.compareTo(b.txnDate);
        return byDate != 0 ? byDate : (a.id ?? 0).compareTo(b.id ?? 0);
      });
    if (events.isEmpty || loan.interestRatePercent <= 0) return 0;

    var principal = 0.0;
    var interest = 0.0;
    var last = events.first.txnDate;
    for (final e in events) {
      if (principal > 0 && e.txnDate > last) {
        final days = (e.txnDate - last) ~/ Duration.millisecondsPerDay;
        interest += principal * loan.interestRatePercent / 100 * days / 365;
      }
      principal += e.type == LoanTransaction.typeDisbursement ? e.principalComponent : -e.principalComponent;
      if (principal < 0) principal = 0;
      last = e.txnDate;
    }
    if (principal > 0 && asOfMs > last) {
      final days = (asOfMs - last) ~/ Duration.millisecondsPerDay;
      interest += principal * loan.interestRatePercent / 100 * days / 365;
    }
    return interest;
  }
  // -------------------------------------------------------------------------
  // Journal posting (trial balance integration)
  // -------------------------------------------------------------------------

  static const String accountReceivableCode = 'LOAN-REC';
  static const String accountInterestIncomeCode = 'LOAN-INT';
  static const String accountChargesIncomeCode = 'LOAN-CHG';
  static const String accountCashCode = 'LOAN-CASH';
  static const String accountBankCode = 'LOAN-BANK';

  /// Charge amount already recovered through past repayments up to
  /// [asOfMs], walking repayments chronologically (each repayment's
  /// interest portion first satisfies charges outstanding at its date).
  double _chargeRecoveredAt(List<LoanTransaction> txns, int asOfMs) {
    final repayments = txns
        .where((t) => t.type == LoanTransaction.typeRepayment && t.txnDate <= asOfMs)
        .toList()
      ..sort((a, b) {
        final byDate = a.txnDate.compareTo(b.txnDate);
        return byDate != 0 ? byDate : (a.id ?? 0).compareTo(b.id ?? 0);
      });
    var recovered = 0.0;
    for (final rep in repayments) {
      final chargesCum = _chargesAt(txns, rep.txnDate);
      var outstanding = chargesCum - recovered;
      if (outstanding < 0) outstanding = 0;
      recovered += rep.interestComponent < outstanding ? rep.interestComponent : outstanding;
    }
    return recovered;
  }

  double _chargeOutstandingAt(List<LoanTransaction> txns, int asOfMs) {
    final outstanding = _chargesAt(txns, asOfMs) - _chargeRecoveredAt(txns, asOfMs);
    return outstanding < 0 ? 0 : outstanding;
  }

  Future<int> _ensureAccount(Transaction txn, {required String code, required String name, required String type}) async {
    final rows = await txn.query('chart_of_accounts', where: 'code = ?', whereArgs: [code]);
    if (rows.isNotEmpty) {
      final existingType = rows.first['type'] as String?;
      if (existingType != type) {
        throw StateError('Account $code already exists with type $existingType (expected $type); please fix the chart of accounts');
      }
      return (rows.first['id'] as num).toInt();
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    return txn.insert('chart_of_accounts', {
      'code': code,
      'name': name,
      'type': type,
      'parent_id': null,
      'is_active': 1,
      'gst_applicable': 0,
      'gst_rate': 0,
      'opening_balance': 0,
      'created_at': now,
      'updated_at': now,
    });
  }

  /// Existing cash/bank asset account if the user already has one,
  /// otherwise a dedicated loan cash/bank account.
  Future<int> _cashOrBankAccountId(Transaction txn, String? mode) async {
    final isCash = (mode ?? '').toUpperCase() == 'CASH';
    final rows = await txn.rawQuery(
      "SELECT id FROM chart_of_accounts WHERE is_active = 1 AND type = 'ASSET' "
      "AND (LOWER(name) LIKE ? OR code = ?) ORDER BY id ASC LIMIT 1",
      [isCash ? '%cash%' : '%bank%', isCash ? '1001' : '1002'],
    );
    if (rows.isNotEmpty) return (rows.first['id'] as num).toInt();
    return isCash
        ? _ensureAccount(txn, code: accountCashCode, name: 'Cash in Hand (Loans)', type: 'ASSET')
        : _ensureAccount(txn, code: accountBankCode, name: 'Bank Account (Loans)', type: 'ASSET');
  }

  /// Posts the balanced journal entry for a loan ledger transaction
  /// inside the caller's transaction:
  ///  DISBURSEMENT: Dr Loans Receivable / Cr Cash-Bank
  ///  REPAYMENT:    Dr Cash-Bank / Cr Loans Receivable (principal +
  ///                charge recovery) / Cr Interest Income (pure interest)
  ///  CHARGE:       Dr Loans Receivable / Cr Loan Charges Income
  ///  WAIVER:       Dr Loan Charges Income / Cr Loans Receivable
  ///                (only the journalized charge part)
  /// Interest income is recognised on receipt (cash basis); charges
  /// are booked when levied. Entries are POSTED immediately so the
  /// trial balance / P&L / balance sheet include them.
  Future<void> _postJournal(
    Transaction txn, {
    required StockLoan loan,
    required LoanTransaction loanTxn,
    double chargeRecovered = 0,
    double waiverJournalAmount = 0,
  }) async {
    final receivableId = await _ensureAccount(
      txn,
      code: accountReceivableCode,
      name: 'Stock Loans Receivable',
      type: 'ASSET',
    );

    final lines = <({int accountId, double debit, double credit})>[];
    String narration;
    switch (loanTxn.type) {
      case LoanTransaction.typeDisbursement:
        final bankId = await _cashOrBankAccountId(txn, loanTxn.paymentMode);
        lines.add((accountId: receivableId, debit: loanTxn.amount, credit: 0));
        lines.add((accountId: bankId, debit: 0, credit: loanTxn.amount));
        narration = 'Loan ${loan.loanNumber} disbursed';
        break;
      case LoanTransaction.typeRepayment:
        final bankId = await _cashOrBankAccountId(txn, loanTxn.paymentMode);
        final interestId = await _ensureAccount(
          txn,
          code: accountInterestIncomeCode,
          name: 'Interest Income (Stock Loans)',
          type: 'REVENUE',
        );
        lines.add((accountId: bankId, debit: loanTxn.amount, credit: 0));
        final receivableCredit = loanTxn.principalComponent + chargeRecovered;
        if (receivableCredit > 0) {
          lines.add((accountId: receivableId, debit: 0, credit: receivableCredit));
        }
        final interestCredit = loanTxn.interestComponent - chargeRecovered;
        if (interestCredit > 0) {
          lines.add((accountId: interestId, debit: 0, credit: interestCredit));
        }
        narration = 'Loan ${loan.loanNumber} repayment';
        break;
      case LoanTransaction.typeCharge:
        final chargesId = await _ensureAccount(
          txn,
          code: accountChargesIncomeCode,
          name: 'Loan Charges Income',
          type: 'REVENUE',
        );
        lines.add((accountId: receivableId, debit: loanTxn.amount, credit: 0));
        lines.add((accountId: chargesId, debit: 0, credit: loanTxn.amount));
        narration = 'Loan ${loan.loanNumber} charge';
        break;
      case LoanTransaction.typeWaiver:
        if (waiverJournalAmount <= 0) return; // nothing was journalized for this part
        final chargesId = await _ensureAccount(
          txn,
          code: accountChargesIncomeCode,
          name: 'Loan Charges Income',
          type: 'REVENUE',
        );
        lines.add((accountId: chargesId, debit: waiverJournalAmount, credit: 0));
        lines.add((accountId: receivableId, debit: 0, credit: waiverJournalAmount));
        narration = 'Loan ${loan.loanNumber} charge waived';
        break;
      default:
        return;
    }

    final totalDebit = lines.fold(0.0, (s, l) => s + l.debit);
    final totalCredit = lines.fold(0.0, (s, l) => s + l.credit);
    if ((totalDebit - totalCredit).abs() > 0.01) {
      throw StateError('Journal for loan transaction ${loanTxn.id} is unbalanced: Dr $totalDebit vs Cr $totalCredit');
    }

    String partyLabel = 'Party #${loan.partyId}';
    final partyRows = await txn.query('parties', where: 'id = ?', whereArgs: [loan.partyId]);
    if (partyRows.isNotEmpty && partyRows.first['name'] != null) {
      partyLabel = partyRows.first['name'] as String;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final entryId = await txn.insert('journal_entries', {
      'entry_number': 'JE/STOCKLOAN/${loanTxn.id}',
      'entry_date': loanTxn.txnDate,
      'narration': '$narration - $partyLabel',
      'reference_type': 'STOCK_LOAN',
      'reference_id': loan.id,
      'status': 'POSTED',
      'posted_at': now,
      'posted_by': loanTxn.createdBy,
      'created_by': loanTxn.createdBy,
      'created_at': now,
      'updated_at': now,
    });
    for (final line in lines) {
      await txn.insert('journal_entry_lines', {
        'entry_id': entryId,
        'account_id': line.accountId,
        'debit': line.debit,
        'credit': line.credit,
        'narration': '$narration - $partyLabel',
        'created_at': now,
        'updated_at': now,
      });
    }
  }
}
