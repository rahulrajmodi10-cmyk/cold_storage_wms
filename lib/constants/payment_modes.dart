// Payment mode constants used across the app (cash, UPI, card, cheque, bank).
// Keep in sync with the `mode` field in [Payment] and the dropdown items in
// [StockLoanService.recordDisbursement] / [PaymentService.createPayment].

enum class PaymentMode {
  cash('CASH'),
  bank('BANK'),
  upi('UPI'),
  card('CARD'),
  cheque('CHEQUE');

  final String label;

  const PaymentMode(this.label);

  @override
  String toString() => label;
}

// Convenience: human-readable list for UI dropdowns.
extension PaymentModeList on PaymentMode {
  static const List<PaymentMode> values = [
    PaymentMode.cash,
    PaymentMode.bank,
    PaymentMode.upi,
    PaymentMode.card,
    PaymentMode.cheque,
  ];
}

// Resolve a [PaymentMode] from a string (e.g. from DB or form input).
PaymentMode fromString(String label) {
  for (final m in PaymentMode.values) {
    if (m.label == label) return m;
  }
  return PaymentMode.cash; // fallback
}

// Return the label string (what's stored in DB / shown in UI).
String getLabel() => label;
