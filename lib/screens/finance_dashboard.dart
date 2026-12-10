// lib/screens/finance_dashboard.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/chart_of_accounts_service.dart';
import '../services/finance_service.dart';
import '../services/tax_rate_service.dart';
import '../services/invoice_service.dart';
import '../services/payment_service.dart';
import '../services/accounts_receivable_payable_service.dart';
import '../services/journal_entry_service.dart';
import '../services/gst_return_service.dart';
import '../services/purchase_order_service.dart';
import '../services/sales_order_service.dart';
import '../services/financial_report_service.dart';
import 'parties_screen.dart';
import 'stock_loans_screen.dart';
import 'accounts_screen.dart';
import '../service_locator.dart';
import '../services/stock_loan_service.dart';
import 'package:sqflite/sqflite.dart' show Database;
import 'gst_returns_screen.dart';
import '../utils/export_helper.dart';
import '../services/bluetooth_print_service.dart';
import '../utils/bluetooth_printer_dialog.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';

class FinanceDashboard extends StatefulWidget {
  final ChartOfAccountsService chartOfAccountsService;
  final FinanceService financeService;
  final TaxRateService taxRateService;
  final InvoiceService invoiceService;
  final PaymentService paymentService;
  final AccountsReceivableService accountsReceivableService;
  final AccountsPayableService accountsPayableService;
  final JournalEntryService journalEntryService;
  final GSTReturnService gstReturnService;
  final PurchaseOrderService purchaseOrderService;
  final SalesOrderService salesOrderService;
  final FinancialReportService financialReportService;

  const FinanceDashboard({
    super.key,
    required this.chartOfAccountsService,
    required this.financeService,
    required this.taxRateService,
    required this.invoiceService,
    required this.paymentService,
    required this.accountsReceivableService,
    required this.accountsPayableService,
    required this.journalEntryService,
    required this.gstReturnService,
    required this.purchaseOrderService,
    required this.salesOrderService,
    required this.financialReportService,
  });

  @override
  State<FinanceDashboard> createState() => _FinanceDashboardState();
}

class _FinanceDashboardState extends State<FinanceDashboard> {
  Map<String, double>? _trialBalance;
  Map<String, dynamic>? _profitLoss;
  Map<String, dynamic>? _balanceSheet;
  List<Map<String, dynamic>> _agedReceivables = [];
  List<Map<String, dynamic>> _agedPayables = [];
  bool _loading = true;
  int _selectedPeriod = 0; // 0: This Month, 1: Last Month, 2: This Quarter, 3: This Year

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final now = DateTime.now();
    int fromDate, toDate;

    switch (_selectedPeriod) {
      case 0: // This Month
        fromDate = DateTime(now.year, now.month, 1).millisecondsSinceEpoch;
        toDate = now.millisecondsSinceEpoch;
        break;
      case 1: // Last Month
        fromDate = DateTime(now.year, now.month - 1, 1).millisecondsSinceEpoch;
        toDate = DateTime(now.year, now.month, 0).millisecondsSinceEpoch;
        break;
      case 2: // This Quarter
        int quarterStart = ((now.month - 1) ~/ 3) * 3 + 1;
        fromDate = DateTime(now.year, quarterStart, 1).millisecondsSinceEpoch;
        toDate = now.millisecondsSinceEpoch;
        break;
      case 3: // This Year
        fromDate = DateTime(now.year, 1, 1).millisecondsSinceEpoch;
        toDate = now.millisecondsSinceEpoch;
        break;
      default:
        fromDate = DateTime(now.year, now.month, 1).millisecondsSinceEpoch;
        toDate = now.millisecondsSinceEpoch;
    }

    final results = await Future.wait([
      widget.financialReportService.getTrialBalance(toDate),
      widget.financialReportService.getProfitLoss(fromDate, toDate),
      widget.financialReportService.getBalanceSheet(toDate),
      widget.financialReportService.getAgedReceivables(toDate),
      widget.financialReportService.getAgedPayables(toDate),
    ]);

    setState(() {
      _trialBalance = results[0] as Map<String, double>;
      _profitLoss = results[1] as Map<String, dynamic>;
      _balanceSheet = results[2] as Map<String, dynamic>;
      _agedReceivables = results[3] as List<Map<String, dynamic>>;
      _agedPayables = results[4] as List<Map<String, dynamic>>;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Finance Dashboard'),
        actions: [
          // Period selector - using PopupMenuButton for better AppBar compatibility
          PopupMenuButton<int>(
            icon: Icon(
              _selectedPeriod == 0
                  ? Icons.calendar_today
                  : _selectedPeriod == 1
                      ? Icons.calendar_month
                      : _selectedPeriod == 2
                          ? Icons.view_quilt
                          : Icons.event,
            ),
            tooltip: 'Select Period',
            itemBuilder: (context) => const [
              PopupMenuItem(value: 0, child: Text('This Month')),
              PopupMenuItem(value: 1, child: Text('Last Month')),
              PopupMenuItem(value: 2, child: Text('This Quarter')),
              PopupMenuItem(value: 3, child: Text('This Year')),
            ],
            onSelected: (value) {
              setState(() => _selectedPeriod = value);
              _loadData();
            },
          ),
          IconButton(
            icon: const Icon(Icons.handshake_outlined),
            tooltip: 'Loans against stock',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => const StockLoansScreen()),
              ).then((_) => _loadData());
            },
          ),
          PopupMenuButton<String>(
            tooltip: 'More finance actions',
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              switch (value) {
                case 'parties':
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => PartiesScreen(financeService: widget.financeService),
                    ),
                  );
                  break;
                case 'gst':
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => GstReturnsScreen(
                        gstReturnService: widget.gstReturnService,
                        financeService: widget.financeService,
                      ),
                    ),
                  );
                  break;
                case 'print':
                  _bluetoothPrintInvoice();
                  break;
                case 'export':
                  _exportSummary();
                  break;
                case 'accounts':
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (context) => const AccountsScreen()),
                  ).then((_) => _loadData());
                  break;
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'parties', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.people), title: Text('Parties'))),
              PopupMenuItem(value: 'gst', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.receipt_long), title: Text('GST Returns'))),
              PopupMenuItem(value: 'print', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.print), title: Text('Bluetooth POS print'))),
              PopupMenuItem(value: 'export', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.download), title: Text('Export finance summary'))),
              PopupMenuItem(value: 'accounts', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.account_balance_wallet_outlined), title: Text('Accounts & Ledgers'))),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // P&L Summary Cards
                    _buildPLSummary(),
                    const SizedBox(height: 16),
                    _buildStockLoansCard(),
                    const SizedBox(height: 16),
                    _buildAccountsCard(),
                    const SizedBox(height: 16),
                    // Balance Sheet Summary
                    _buildBalanceSheetSummary(),
                    const SizedBox(height: 16),
                    // Aged Receivables/Payables
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _buildAgedReceivables()),
                        const SizedBox(width: 16),
                        Expanded(child: _buildAgedPayables()),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Trial Balance
                    _buildTrialBalance(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildAccountsCard() {
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.account_balance_wallet_outlined)),
        title: const Text('Accounts & Ledgers'),
        subtitle: const Text('Chart of accounts • Journal • Day book • Reports'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (context) => const AccountsScreen()),
          ).then((_) => _loadData());
        },
      ),
    );
  }

  Widget _buildStockLoansCard() {
    return FutureBuilder<List<StockLoanSummary>>(
      future: () async {
        try {
          final service = getIt.isRegistered<StockLoanService>()
              ? getIt<StockLoanService>()
              : StockLoanService(getIt<Database>());
          return await service.listSummaries();
        } catch (_) {
          return <StockLoanSummary>[];
        }
      }(),
      builder: (context, snapshot) {
        final summaries = snapshot.data ?? const <StockLoanSummary>[];
        final open = summaries.where((x) => !x.loan.isClosed).toList();
        final outstanding = open.fold(0.0, (s, x) => s + x.outstandingTotal);
        final overdue = open.where((x) => x.isOverdue).length;
        final lowCover = open.where((x) => x.needsMarginCall && !x.isOverdue).length;
        return Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.handshake_outlined)),
            title: const Text('Loans against stored stock'),
            subtitle: Text(
              '${open.length} open loan(s) • outstanding ${NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(outstanding)}'
              '${overdue > 0 ? ' • $overdue overdue' : ''}'
              '${lowCover > 0 ? ' • $lowCover low cover' : ''}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => const StockLoansScreen()),
              ).then((_) => _loadData());
            },
          ),
        );
      },
    );
  }

  Widget _buildPLSummary() {
    final revenue = _profitLoss?['revenue'] as double? ?? 0;
    final expenses = _profitLoss?['expense'] as double? ?? 0;
    final netProfit = _profitLoss?['net_profit'] as double? ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Profit & Loss Summary', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildSummaryCard('Revenue', revenue, Colors.green, Icons.trending_up)),
            const SizedBox(width: 12),
            Expanded(child: _buildSummaryCard('Expenses', expenses, Colors.red, Icons.trending_down)),
            const SizedBox(width: 12),
            Expanded(
              child: _buildSummaryCard(
                'Net Profit',
                netProfit,
                netProfit >= 0 ? Colors.green : Colors.red,
                netProfit >= 0 ? Icons.check_circle : Icons.cancel,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSummaryCard(String title, double value, Color color, IconData icon) {
    return Card(
      color: color.withValues(alpha: 0.1),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 8),
                Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(value),
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceSheetSummary() {
    final totalAssets = _balanceSheet?['total_assets'] as double? ?? 0;
    final totalLiabilities = _balanceSheet?['total_liabilities'] as double? ?? 0;
    final totalEquity = _balanceSheet?['total_equity'] as double? ?? 0;
    final balanced = _balanceSheet?['balanced'] as bool? ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Balance Sheet Summary', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            Chip(
              label: Text(balanced ? 'Balanced' : 'Unbalanced', style: const TextStyle(color: Colors.white)),
              backgroundColor: balanced ? Colors.green : Colors.red,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildSummaryCard('Total Assets', totalAssets, Colors.blue, Icons.account_balance)),
            const SizedBox(width: 12),
            Expanded(child: _buildSummaryCard('Total Liabilities', totalLiabilities, Colors.orange, Icons.warning)),
            const SizedBox(width: 12),
            Expanded(child: _buildSummaryCard('Total Equity', totalEquity, Colors.purple, Icons.people)),
          ],
        ),
      ],
    );
  }

  Widget _buildAgedReceivables() {
    Map<String, double> aging = {'NOT_DUE': 0, '0-30': 0, '31-60': 0, '61-90': 0, '90+': 0};
    for (var item in _agedReceivables) {
      aging[item['aging_bucket']] = (aging[item['aging_bucket']] ?? 0) + (item['outstanding_amount'] as num).toDouble();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Aged Receivables', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...aging.entries.map((e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(e.key),
                  Text(
                    NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(e.value),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            )),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total', style: TextStyle(fontWeight: FontWeight.bold)),
                Text(
                  NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(aging.values.fold(0.0, (a, b) => a + b)),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAgedPayables() {
    Map<String, double> aging = {'NOT_DUE': 0, '0-30': 0, '31-60': 0, '61-90': 0, '90+': 0};
    for (var item in _agedPayables) {
      aging[item['aging_bucket']] = (aging[item['aging_bucket']] ?? 0) + (item['outstanding_amount'] as num).toDouble();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Aged Payables', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...aging.entries.map((e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(e.key),
                  Text(
                    NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(e.value),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            )),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total', style: TextStyle(fontWeight: FontWeight.bold)),
                Text(
                  NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(aging.values.fold(0.0, (a, b) => a + b)),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }


  Future<void> _exportSummary() async {
    final revenue = _profitLoss?['revenue'] as double? ?? 0;
    final expenses = _profitLoss?['expense'] as double? ?? 0;
    final netProfit = _profitLoss?['net_profit'] as double? ?? 0;
    final totalAssets = _balanceSheet?['total_assets'] as double? ?? 0;
    final totalLiabilities = _balanceSheet?['total_liabilities'] as double? ?? 0;
    final totalEquity = _balanceSheet?['total_equity'] as double? ?? 0;
    final lines = [
      'Revenue: ₹${revenue.toStringAsFixed(2)}',
      'Expenses: ₹${expenses.toStringAsFixed(2)}',
      'Net Profit: ₹${netProfit.toStringAsFixed(2)}',
      'Total Assets: ₹${totalAssets.toStringAsFixed(2)}',
      'Total Liabilities: ₹${totalLiabilities.toStringAsFixed(2)}',
      'Total Equity: ₹${totalEquity.toStringAsFixed(2)}',
      'Aged Receivables buckets: ${_agedReceivables.length}',
      'Aged Payables buckets: ${_agedPayables.length}',
    ];
    final file = await ExportHelper.saveSimplePdf('finance_summary', 'Finance Summary', lines);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF saved: ${file.path}')));
    await ExportHelper.shareFile(file, subject: 'Finance Summary', text: 'Finance summary report');
  }

  Future<void> _bluetoothPrintInvoice() async {
    try {
      final invoices = await widget.invoiceService.getInvoices();
      final sales = invoices.where((i) => i.type == 'SALES').toList();
      if (sales.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No SALES invoices to print.')));
        return;
      }
      final inv = sales.first;
      List<List<String>> items = [
        ['Invoice ${inv.invoiceNumber}', '1', inv.totalAmount.toStringAsFixed(2), inv.totalAmount.toStringAsFixed(2)],
      ];
      final bt = BluetoothPrintService();
      if (!mounted) return;
      final device = await BluetoothPrinterDialog.pickAndConnect(context, bt);
      if (device == null) return;
      final bytes = await bt.buildPosInvoice(
        title: 'COLD STORAGE WMS',
        invoiceNo: inv.invoiceNumber,
        date: DateFormat('dd-MM-yyyy').format(DateTime.fromMillisecondsSinceEpoch(inv.invoiceDate)),
        party: inv.partyId.toString(),
        items: items,
        subtotal: inv.subtotal.toStringAsFixed(2),
        tax: inv.taxAmount.toStringAsFixed(2),
        total: inv.totalAmount.toStringAsFixed(2),
        footer: 'POS Invoice • ${inv.status}',
        paper: PaperSize.mm58,
      );
      await bt.printBytes(bytes);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('POS invoice printed to ${device.name}')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Bluetooth print failed: $e')));
    }
  }
  Widget _buildTrialBalance() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Trial Balance', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 18,
                horizontalMargin: 12,
                headingRowHeight: 34,
                dataRowMinHeight: 30,
                dataRowMaxHeight: 34,
                columns: const [
                  DataColumn(label: Text('Account')),
                  DataColumn(label: Text('Debit'), numeric: true),
                  DataColumn(label: Text('Credit'), numeric: true),
                  DataColumn(label: Text('Balance'), numeric: true),
                ],
                rows: _trialBalance!.entries.map((e) {
                  // This is simplified - in reality you'd show debit/credit separately
                  double balance = e.value;
                  return DataRow(cells: [
                    DataCell(Text(e.key.split(' - ').last)),
                    DataCell(Text(balance > 0 ? NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(balance) : '')),
                    DataCell(Text(balance < 0 ? NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(-balance) : '')),
                    DataCell(Text(NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(balance))),
                  ]);
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}