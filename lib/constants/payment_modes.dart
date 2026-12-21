// Payment mode constants used across the app (cash, UPI, card, cheque, bank).
// Keep in sync with the `mode` field in [Payment] and the dropdown items in
// [StockLoanService.recordDisbursement] / [PaymentService.createPayment].

enum PaymentMode {
  cash('CASH'),
  bank('BANK'),
  upi('UPI'),
  card('CARD'),
  cheque('CHEQUE');

  final String label;

  const PaymentMode(this.label);

  @override
  String toString() => label;

  /// Resolve a [PaymentMode] from a string label (falls back to cash).
  static PaymentMode fromString(String? label) {
    final normalized = (label ?? '').trim().toUpperCase();
    for (final mode in PaymentMode.values) {
      if (mode.label == normalized) return mode;
    }
    return PaymentMode.cash;
  }
}
