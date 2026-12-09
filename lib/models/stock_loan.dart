// lib/models/stock_loan.dart
//
// Warehouse-receipt financing: a party stores material in the cold
// storage and borrows money against its assessed value ("loans against
// stock"). Balances are computed from the loan_transactions ledger by
// StockLoanService; nothing here stores running balances.

import 'base_model.dart';

/// A loan sanctioned to a party against pledged stored material.
class StockLoan with BaseModel {
  @override
  int? id;
  final String loanNumber;
  final int partyId;
  final double principalAmount;
  final double interestRatePercent; // per annum, simple interest
  final int tenureMonths;
  final int disbursementDate; // epoch ms
  final int dueDate; // epoch ms (disbursement + tenure)
  final double marginPercent; // haircut %, e.g. 25 = lend max 75% of value
  final double collateralValue; // assessed value snapshot at sanction
  final String status; // ACTIVE, CLOSED
  final String? narration;
  final int? createdBy;
  @override
  int? createdAt;
  @override
  int? updatedAt;

  StockLoan({
    this.id,
    required this.loanNumber,
    required this.partyId,
    required this.principalAmount,
    required this.interestRatePercent,
    required this.tenureMonths,
    required this.disbursementDate,
    required this.dueDate,
    this.marginPercent = 25,
    this.collateralValue = 0,
    this.status = 'ACTIVE',
    this.narration,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  /// Maximum principal lendable against [collateralValue] after margin.
  double get maxLendable => collateralValue * (1 - marginPercent / 100);

  bool get isClosed => status == 'CLOSED';

  Map<String, dynamic> toMap() {
    return {
      ...baseToMap(),
      'loan_number': loanNumber,
      'party_id': partyId,
      'principal_amount': principalAmount,
      'interest_rate': interestRatePercent,
      'tenure_months': tenureMonths,
      'disbursement_date': disbursementDate,
      'due_date': dueDate,
      'margin_percent': marginPercent,
      'collateral_value': collateralValue,
      'status': status,
      'narration': narration,
      'created_by': createdBy,
    };
  }

  factory StockLoan.fromMap(Map<String, dynamic> m) {
    return StockLoan(
      id: m['id'] as int?,
      loanNumber: (m['loan_number'] as String?) ?? '',
      partyId: (m['party_id'] as num?)?.toInt() ?? 0,
      principalAmount: (m['principal_amount'] as num?)?.toDouble() ?? 0,
      interestRatePercent: (m['interest_rate'] as num?)?.toDouble() ?? 0,
      tenureMonths: (m['tenure_months'] as num?)?.toInt() ?? 0,
      disbursementDate: (m['disbursement_date'] as num?)?.toInt() ?? 0,
      dueDate: (m['due_date'] as num?)?.toInt() ?? 0,
      marginPercent: (m['margin_percent'] as num?)?.toDouble() ?? 25,
      collateralValue: (m['collateral_value'] as num?)?.toDouble() ?? 0,
      status: (m['status'] as String?) ?? 'ACTIVE',
      narration: m['narration'] as String?,
      createdBy: (m['created_by'] as num?)?.toInt(),
      createdAt: m['created_at'] as int?,
      updatedAt: m['updated_at'] as int?,
    );
  }
}

/// One stock line pledged as collateral for a loan.
class LoanCollateral with BaseModel {
  @override
  int? id;
  final int loanId;
  final int inventoryItemId;
  final double quantity; // pledged qty, in the item's unit
  final double assessedRate; // assessed value per unit (Rs)
  final double assessedValue; // quantity * assessedRate snapshot
  @override
  int? createdAt;
  @override
  int? updatedAt;

  LoanCollateral({
    this.id,
    this.loanId = 0,
    required this.inventoryItemId,
    required this.quantity,
    required this.assessedRate,
    double? assessedValue,
    this.createdAt,
    this.updatedAt,
  }) : assessedValue = assessedValue ?? quantity * assessedRate;

  Map<String, dynamic> toMap() {
    return {
      ...baseToMap(),
      'loan_id': loanId,
      'inventory_item_id': inventoryItemId,
      'quantity': quantity,
      'assessed_rate': assessedRate,
      'assessed_value': assessedValue,
    };
  }

  factory LoanCollateral.fromMap(Map<String, dynamic> m) {
    return LoanCollateral(
      id: m['id'] as int?,
      loanId: (m['loan_id'] as num?)?.toInt() ?? 0,
      inventoryItemId: (m['inventory_item_id'] as num?)?.toInt() ?? 0,
      quantity: (m['quantity'] as num?)?.toDouble() ?? 0,
      assessedRate: (m['assessed_rate'] as num?)?.toDouble() ?? 0,
      assessedValue: (m['assessed_value'] as num?)?.toDouble(),
      createdAt: m['created_at'] as int?,
      updatedAt: m['updated_at'] as int?,
    );
  }
}

/// One ledger entry on a loan: money out (disbursement), money in
/// (repayment, split into interest/principal), extra charges, waivers.
class LoanTransaction with BaseModel {
  static const String typeDisbursement = 'DISBURSEMENT';
  static const String typeRepayment = 'REPAYMENT';
  static const String typeCharge = 'CHARGE';
  static const String typeWaiver = 'WAIVER';

  @override
  int? id;
  final int loanId;
  final String type;
  final double amount;
  final double principalComponent;
  final double interestComponent;
  final int txnDate; // epoch ms
  final String? paymentMode; // CASH, BANK, UPI, CHEQUE...
  final String? reference; // cheque no / UTR / receipt no
  final String? narration;
  final int? createdBy;
  @override
  int? createdAt;
  @override
  int? updatedAt;

  LoanTransaction({
    this.id,
    required this.loanId,
    required this.type,
    required this.amount,
    this.principalComponent = 0,
    this.interestComponent = 0,
    required this.txnDate,
    this.paymentMode,
    this.reference,
    this.narration,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      ...baseToMap(),
      'loan_id': loanId,
      'type': type,
      'amount': amount,
      'principal_component': principalComponent,
      'interest_component': interestComponent,
      'txn_date': txnDate,
      'payment_mode': paymentMode,
      'reference': reference,
      'narration': narration,
      'created_by': createdBy,
    };
  }

  factory LoanTransaction.fromMap(Map<String, dynamic> m) {
    return LoanTransaction(
      id: m['id'] as int?,
      loanId: (m['loan_id'] as num?)?.toInt() ?? 0,
      type: (m['type'] as String?) ?? '',
      amount: (m['amount'] as num?)?.toDouble() ?? 0,
      principalComponent: (m['principal_component'] as num?)?.toDouble() ?? 0,
      interestComponent: (m['interest_component'] as num?)?.toDouble() ?? 0,
      txnDate: (m['txn_date'] as num?)?.toInt() ?? 0,
      paymentMode: m['payment_mode'] as String?,
      reference: m['reference'] as String?,
      narration: m['narration'] as String?,
      createdBy: (m['created_by'] as num?)?.toInt(),
      createdAt: m['created_at'] as int?,
      updatedAt: m['updated_at'] as int?,
    );
  }
}
