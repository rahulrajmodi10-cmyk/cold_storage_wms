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
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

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
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        toolbarHeight: 66,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Finance Dashboard', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3)),
            Text('P&L, balance sheet, aged reports & stock loans', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
          ],
        ),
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
          : AppBackground(
              child: RefreshIndicator(
                onRefresh: _loadData,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // P&L Summary Cards
                          _buildPLSummary(),
                          const SizedBox(height: 14),
                          _buildStockLoansCard(),
                          const SizedBox(height: 12),
                          _buildAccountsCard(),
                          const SizedBox(height: 18),
                          // Balance Sheet Summary
                          _buildBalanceSheetSummary(),
                          const SizedBox(height: 18),
                          // Aged Receivables/Payables
                          _buildAgedRow(),
                          const SizedBox(height: 18),
                          // Trial Balance
                          _buildTrialBalance(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildAccountsCard() {
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (context) => const AccountsScreen()),
        ).then((_) => _loadData());
      },
      child: const Row(
        children: [
          AppIconTile(Icons.account_balance_wallet_outlined, AppColors.indigo, size: 44),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Accounts & Ledgers', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink)),
                SizedBox(height: 2),
                Text('Chart of accounts • Journal • Day book • Reports', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
              ],
            ),
          ),
          SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 22),
        ],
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
        return SurfaceCard(
          padding: const EdgeInsets.all(14),
          radius: 18,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (context) => const StockLoansScreen()),
            ).then((_) => _loadData());
          },
          child: Row(
            children: [
              const AppIconTile(Icons.handshake_outlined, AppColors.teal, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Loans against stored stock', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink)),
                    const SizedBox(height: 2),
                    Text(
                      '${open.length} open loan(s) • outstanding ${NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(outstanding)}'
                      '${overdue > 0 ? ' • $overdue overdue' : ''}'
                      '${lowCover > 0 ? ' • $lowCover low cover' : ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 22),
            ],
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
        const SectionHeader('Profit & Loss summary', subtitle: 'Revenue, expenses and net profit for the selected period'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildSummaryCard('Revenue', revenue, AppColors.success, Icons.trending_up_rounded)),
            const SizedBox(width: 10),
            Expanded(child: _buildSummaryCard('Expenses', expenses, AppColors.danger, Icons.trending_down_rounded)),
            const SizedBox(width: 10),
            Expanded(
              child: _buildSummaryCard(
                'Net Profit',
                netProfit,
                netProfit >= 0 ? AppColors.success : AppColors.danger,
                netProfit >= 0 ? Icons.check_circle_rounded : Icons.cancel_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSummaryCard(String title, double value, Color color, IconData icon) {
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      color: color.withValues(alpha: 0.06),
      border: Border.all(color: color.withValues(alpha: 0.18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconTile(icon, color, size: 36),
          const SizedBox(height: 10),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 3),
          Text(
            NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(value),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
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
        SectionHeader(
          'Balance Sheet Summary',
          trailing: StatusPill(
            balanced ? 'Balanced' : 'Unbalanced',
            balanced ? AppColors.success : AppColors.danger,
            icon: balanced ? Icons.check_circle_rounded : Icons.error_rounded,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildSummaryCard('Total Assets', totalAssets, AppColors.cyan, Icons.account_balance_rounded)),
            const SizedBox(width: 10),
            Expanded(child: _buildSummaryCard('Total Liabilities', totalLiabilities, AppColors.amber, Icons.warning_rounded)),
            const SizedBox(width: 10),
            Expanded(child: _buildSummaryCard('Total Equity', totalEquity, AppColors.violet, Icons.people_rounded)),
          ],
        ),
      ],
    );
  }

  Widget _buildAgedRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildAgedReceivables(),
              const SizedBox(height: 12),
              _buildAgedPayables(),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _buildAgedReceivables()),
            const SizedBox(width: 12),
            Expanded(child: _buildAgedPayables()),
          ],
        );
      },
    );
  }

  Widget _buildAgedReceivables() {
    Map<String, double> aging = {'NOT_DUE': 0, '0-30': 0, '31-60': 0, '61-90': 0, '90+': 0};
    for (var item in _agedReceivables) {
      aging[item['aging_bucket']] = (aging[item['aging_bucket']] ?? 0) + (item['outstanding_amount'] as num).toDouble();
    }

    return _agingCard('Aged Receivables', Icons.call_received_rounded, AppColors.cyan, aging);
  }

  Widget _buildAgedPayables() {
    Map<String, double> aging = {'NOT_DUE': 0, '0-30': 0, '31-60': 0, '61-90': 0, '90+': 0};
    for (var item in _agedPayables) {
      aging[item['aging_bucket']] = (aging[item['aging_bucket']] ?? 0) + (item['outstanding_amount'] as num).toDouble();
    }

    return _agingCard('Aged Payables', Icons.call_made_rounded, AppColors.amber, aging);
  }

  Widget _agingCard(String title, IconData icon, Color color, Map<String, double> aging) {
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconTile(icon, color, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...aging.entries.map((e) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3.5),
            child: Row(
              children: [
                Expanded(
                  child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted)),
                ),
                Text(
                  NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(e.value),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.slate),
                ),
              ],
            ),
          )),
          const Divider(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text('Total', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink)),
              ),
              Text(
                NumberFormat.currency(symbol: '₹', decimalDigits: 0).format(aging.values.fold(0.0, (a, b) => a + b)),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink),
              ),
            ],
          ),
        ],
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
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader('Trial Balance', subtitle: 'Debit / credit positions by account'),
          const SizedBox(height: 6),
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
    );
  }
}