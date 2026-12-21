// Utility for formatting date & time from epoch milliseconds.
// Uses the same month list as [InventoryDashboard._formatDate] and the
// 12-/24‑hour logic from [InventoryDashboard._formatTime], keeping a single
// source of truth for the app.

/// Formats [ms] (epoch milliseconds) as "dd MMM yyyy HH:MM" (24‑hour) or
/// "dd MMM yyyy h:mm AM/PM" (12‑hour, default).
String formatDateTime(int ms, {bool is24h = false}) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final date = '${d.day} ${months[d.month - 1]} ${d.year}';
  if (is24h) {
    return '$date ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }
  final hour = d.hour % 12;
  final amPm = d.hour < 12 ? 'AM' : 'PM';
  return '$date ${hour == 0 ? 12 : hour}.${d.minute.toString().padLeft(2, '0')} $amPm';
}