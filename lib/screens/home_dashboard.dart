import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../service_locator.dart';
import '../services/inventory_service.dart';
import '../services/location_service.dart';
import '../services/sync_service.dart';
import 'dart:async';
import '../services/temperature_service.dart';
import '../services/finance_service.dart';
import '../services/logistics_service.dart';
import '../services/camera_ai_service.dart';
import '../services/gatepass_service.dart';
import '../services/gatepass_type_service.dart';
import '../services/gatepass_item_service.dart';
import '../services/security_gate_service.dart';
import '../services/gatepass_vehicle_log_service.dart';
import '../services/gatepass_approval_service.dart';
import '../services/dispatch_schedule_service.dart';
import '../services/loading_bay_service.dart';
import '../services/barcode_definition_service.dart';
import '../services/barcode_scan_service.dart';
import '../services/barcode_service.dart';
import '../services/batch_scan_session_service.dart';
import '../services/batch_scan_item_service.dart';
import '../services/label_print_service.dart';
import '../services/printer_config_service.dart';
import '../services/receiving_service.dart';
import '../services/picking_service.dart';
import '../services/dispatch_service.dart';
import '../services/sla_service.dart';
import '../services/audit_service.dart';
import '../services/chart_of_accounts_service.dart';
import '../services/tax_rate_service.dart';
import '../services/invoice_service.dart';
import '../services/payment_service.dart';
import '../services/accounts_receivable_payable_service.dart';
import '../services/journal_entry_service.dart';
import '../services/gst_return_service.dart';
import '../services/purchase_order_service.dart';
import '../services/sales_order_service.dart';
import '../services/financial_report_service.dart';
import '../services/carrier_vehicle_service.dart';
import '../services/freight_service.dart';
import '../services/shipment_service.dart';
import '../services/logistics_analytics_service.dart';
import '../services/auth_service.dart';
import 'inventory_dashboard.dart';
import 'finance_dashboard.dart';
import 'logistics_dashboard.dart';
import 'gatepass_screen.dart';
import 'barcode_scanner_screen.dart';
import 'camera_counting_screen.dart';
import 'parties_screen.dart';
import 'alerts_screen.dart';
import 'operations_screen.dart';
import 'storage_map_screen.dart';
import 'accounts_screen.dart';
import 'login_screen.dart';
import 'settings_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';
import 'package:sqflite/sqflite.dart';

class HomeDashboard extends StatefulWidget {
  final int userId;
  final String username;
  final String role;
  final InventoryService inventoryService;
  final LocationService locationService;
  final TemperatureService temperatureService;
  final FinanceService financeService;
  final LogisticsService logisticsService;
  final CameraAIService cameraService;
  final GatepassService gatepassService;
  final ReceivingService receivingService;
  final PickingService pickingService;
  final DispatchService dispatchService;
  final SLAService slaService;
  final AuditService auditService;
  final ChartOfAccountsService chartOfAccountsService;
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
  final CarrierService carrierService;
  final VehicleService vehicleService;
  final ShipmentService shipmentService;
  final ShipmentItemService shipmentItemService;
  final ShipmentTrackingService shipmentTrackingService;
  final FreightRateService freightRateService;
  final FreightBillService freightBillService;
  final LoadPlanService loadPlanService;
  final LoadPlanItemService loadPlanItemService;
  final VehicleMaintenanceService vehicleMaintenanceService;
  final LogisticsAnalyticsService logisticsAnalyticsService;
  final GatepassTypeService gatepassTypeService;
  final GatepassItemService gatepassItemService;
  final SecurityGateService securityGateService;
  final GatepassVehicleLogService gatepassVehicleLogService;
  final GatepassApprovalService gatepassApprovalService;
  final DispatchScheduleService dispatchScheduleService;
  final LoadingBayService loadingBayService;
  final BarcodeDefinitionService barcodeDefinitionService;
  final BarcodeService barcodeService;
  final BarcodeScanService barcodeScanService;
  final BatchScanSessionService batchScanSessionService;
  final BatchScanItemService batchScanItemService;
  final LabelPrintJobService labelPrintJobService;
  final PrinterConfigService printerConfigService;

  const HomeDashboard({
    super.key,
    required this.userId,
    required this.username,
    required this.role,
    required this.inventoryService,
    required this.locationService,
    required this.temperatureService,
    required this.financeService,
    required this.logisticsService,
    required this.cameraService,
    required this.gatepassService,
    required this.receivingService,
    required this.pickingService,
    required this.dispatchService,
    required this.slaService,
    required this.auditService,
    required this.chartOfAccountsService,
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
    required this.carrierService,
    required this.vehicleService,
    required this.shipmentService,
    required this.shipmentItemService,
    required this.shipmentTrackingService,
    required this.freightRateService,
    required this.freightBillService,
    required this.loadPlanService,
    required this.loadPlanItemService,
    required this.vehicleMaintenanceService,
    required this.logisticsAnalyticsService,
    required this.gatepassTypeService,
    required this.gatepassItemService,
    required this.securityGateService,
    required this.gatepassVehicleLogService,
    required this.gatepassApprovalService,
    required this.dispatchScheduleService,
    required this.loadingBayService,
    required this.barcodeDefinitionService,
    required this.barcodeService,
    required this.barcodeScanService,
    required this.batchScanSessionService,
    required this.batchScanItemService,
    required this.labelPrintJobService,
    required this.printerConfigService,
  });

  factory HomeDashboard.fromLocator({
    required int userId,
    required String username,
    required String role,
  }) {
    return HomeDashboard(
      userId: userId,
      username: username,
      role: role,
      inventoryService: getIt<InventoryService>(),
      locationService: getIt<LocationService>(),
      temperatureService: getIt<TemperatureService>(),
      financeService: getIt<FinanceService>(),
      logisticsService: getIt<LogisticsService>(),
      cameraService: getIt<CameraAIService>(),
      gatepassService: getIt<GatepassService>(),
      receivingService: getIt<ReceivingService>(),
      pickingService: getIt<PickingService>(),
      dispatchService: getIt<DispatchService>(),
      slaService: getIt<SLAService>(),
      auditService: getIt<AuditService>(),
      chartOfAccountsService: getIt<ChartOfAccountsService>(),
      taxRateService: getIt<TaxRateService>(),
      invoiceService: getIt<InvoiceService>(),
      paymentService: getIt<PaymentService>(),
      accountsReceivableService: getIt<AccountsReceivableService>(),
      accountsPayableService: getIt<AccountsPayableService>(),
      journalEntryService: getIt<JournalEntryService>(),
      gstReturnService: getIt<GSTReturnService>(),
      purchaseOrderService: getIt<PurchaseOrderService>(),
      salesOrderService: getIt<SalesOrderService>(),
      financialReportService: getIt<FinancialReportService>(),
      carrierService: getIt<CarrierService>(),
      vehicleService: getIt<VehicleService>(),
      shipmentService: getIt<ShipmentService>(),
      shipmentItemService: getIt<ShipmentItemService>(),
      shipmentTrackingService: getIt<ShipmentTrackingService>(),
      freightRateService: getIt<FreightRateService>(),
      freightBillService: getIt<FreightBillService>(),
      loadPlanService: getIt<LoadPlanService>(),
      loadPlanItemService: getIt<LoadPlanItemService>(),
      vehicleMaintenanceService: getIt<VehicleMaintenanceService>(),
      logisticsAnalyticsService: getIt<LogisticsAnalyticsService>(),
      gatepassTypeService: getIt<GatepassTypeService>(),
      gatepassItemService: getIt<GatepassItemService>(),
      securityGateService: getIt<SecurityGateService>(),
      gatepassVehicleLogService: getIt<GatepassVehicleLogService>(),
      gatepassApprovalService: getIt<GatepassApprovalService>(),
      dispatchScheduleService: getIt<DispatchScheduleService>(),
      loadingBayService: getIt<LoadingBayService>(),
      barcodeDefinitionService: getIt<BarcodeDefinitionService>(),
      barcodeService: getIt<BarcodeService>(),
      barcodeScanService: getIt<BarcodeScanService>(),
      batchScanSessionService: getIt<BatchScanSessionService>(),
      batchScanItemService: getIt<BatchScanItemService>(),
      labelPrintJobService: getIt<LabelPrintJobService>(),
      printerConfigService: getIt<PrinterConfigService>(),
    );
  }

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  int _index = 0;
  late Future<DashboardStats> _statsFuture;
  int _unreadAlerts = 0;
  SyncService? _syncService;
  StreamSubscription<SyncStatus>? _syncSub;
  int _syncPending = 0;

  static const _tabs = <_NavTab>[
    _NavTab('Home', Icons.home_outlined, Icons.home),
    _NavTab('Inventory', Icons.inventory_2_outlined, Icons.inventory_2),
    _NavTab('Finance', Icons.account_balance_outlined, Icons.account_balance),
    _NavTab('Logistics', Icons.local_shipping_outlined, Icons.local_shipping),
    _NavTab('Camera', Icons.videocam_outlined, Icons.videocam),
    _NavTab('Gatepass', Icons.badge_outlined, Icons.badge),
    _NavTab('Scanner', Icons.qr_code_scanner, Icons.qr_code_scanner),
    _NavTab('Parties', Icons.people_outline, Icons.people),
    _NavTab('Operations', Icons.handyman_outlined, Icons.handyman),
    _NavTab('Alerts', Icons.notifications_outlined, Icons.notifications),
  ];

  @override
  void initState() {
    super.initState();
    _statsFuture = _loadStats();
    _loadUnreadAlerts();
    _initSyncListener();
  }

  void _initSyncListener() {
    try {
      if (!getIt.isRegistered<SyncService>()) return;
      _syncService = getIt<SyncService>();
      _syncSub = _syncService!.statusStream.listen((st) {
        if (!mounted) return;
        setState(() => _syncPending = st.pending);
        if (st.pulled > 0) {
          setState(() => _statsFuture = _loadStats());
          _loadUnreadAlerts();
        }
      });
      _syncService!.pendingCount().then((n) {
        if (mounted) setState(() => _syncPending = n);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _manualSync() async {
    final service = _syncService;
    if (service == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sync is not available right now.')));
      return;
    }
    final result = await service.syncNow(longPoll: true);
    if (!mounted) return;
    setState(() => _syncPending = result.pending);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.skipped
          ? 'Sync skipped: ${result.reason}'
          : result.ok
              ? 'Synced — pushed ${result.pushed}, pulled ${result.pulled}'
              : 'Offline: ${result.pending} change(s) queued')),
    );
    if (result.pulled > 0) {
      setState(() => _statsFuture = _loadStats());
      _loadUnreadAlerts();
    }
  }

  Future<DashboardStats> _loadStats() async {
    final inventoryItems = await widget.inventoryService.getAllItems();
    final inStock = inventoryItems.where((i) => i.status == 'IN_STOCK').length;
    final expiringSoon = inventoryItems.where((i) {
      if (i.expiryDate == null) return false;
      final expiry = DateTime.fromMillisecondsSinceEpoch(i.expiryDate!);
      final now = DateTime.now();
      return expiry.difference(now).inDays <= 7 && expiry.isAfter(now);
    }).length;
    final locations = await widget.locationService.getAllLocations();
    final fullLocations = locations.where((l) => l.currentUtilization >= l.capacity * 0.85).length;
    int pendingInvoices = 0;
    try {
      final invoices = await widget.financeService.getAllInvoices();
      pendingInvoices = invoices.where((i) => i.status == 'DRAFT' || i.status == 'PENDING').length;
    } catch (_) {}
    int pendingGatepasses = 0;
    try {
      final gatepasses = await widget.gatepassService.getGatepasses();
      pendingGatepasses = gatepasses.where((g) => g.status == 'PENDING' || g.status == 'APPROVED').length;
    } catch (_) {}
    return DashboardStats(
      totalInventoryItems: inventoryItems.length,
      inStockItems: inStock,
      expiringSoon: expiringSoon,
      fullLocations: fullLocations,
      totalLocations: locations.length,
      pendingInvoices: pendingInvoices,
      pendingGatepasses: pendingGatepasses,
    );
  }

  Future<void> _loadUnreadAlerts() async {
    try {
      final alerts = await widget.auditService.getRecentAlerts(limit: 20);
      final unread = alerts.where((a) => !a.acknowledged).length;
      if (mounted) setState(() => _unreadAlerts = unread);
    } catch (_) {}
  }

  void _go(int i) => setState(() => _index = i);

  /// Android/iOS back on this root screen must not exit immediately.
  /// Non-Home tabs return to Home; pressing Back again on Home asks
  /// for confirmation. Pushed routes (Settings/Accounts/Storage Map)
  /// are handled by their own Navigator routes and pop normally.
  Future<bool> _onWillPop() async {
    if (_index != 0) {
      _go(0);
      return false;
    }

    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Exit Cold Storage WMS?'),
        content: const Text('Your work is saved locally and will sync when online.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
    return shouldExit ?? false;
  }

  void _openSettings() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(db: getIt<Database>(), role: widget.role)));
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('logged_in_user_id');
    await prefs.remove('logged_in_username');
    await prefs.remove('logged_in_role');
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => LoginScreen(db: getIt<Database>(), authService: getIt.isRegistered<AuthService>() ? getIt<AuthService>() : null)),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final useRail = width >= 1024;
    final body = _buildBody();
    final hasShellBar = _index == 0 || _index == 8 || _index == 9;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final shouldPop = await _onWillPop();
        if (!mounted || !shouldPop) return;
        navigator.pop();
      },
      child: Scaffold(
        backgroundColor: AppColors.frost,
        appBar: hasShellBar ? _buildShellAppBar(context) : null,
        body: useRail
            ? Row(
                children: [
                  _buildRail(),
                  const VerticalDivider(width: 1),
                  Expanded(child: body),
                ],
              )
            : body,
        bottomNavigationBar: useRail ? null : _buildBottomNav(),
      ),
    );
  }

  PreferredSizeWidget _buildShellAppBar(BuildContext context) {
    return AppBar(
      toolbarHeight: 66,
      titleSpacing: 16,
      title: Row(
        children: [
          const BrandMark(size: 36),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _index == 0 ? 'Cold Storage WMS' : _tabs[_index].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2),
                ),
                Text(
                  _index == 0 ? '${widget.role} workspace' : 'Signed in as ${widget.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 2),
          child: Tooltip(
            message: _syncPending > 0 ? '$_syncPending change(s) pending — sync now' : 'Sync now',
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _manualSync,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: (_syncPending > 0 ? AppColors.warning : AppColors.success).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: (_syncPending > 0 ? AppColors.warning : AppColors.success).withValues(alpha: 0.18)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _syncPending > 0 ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined,
                      size: 16,
                      color: _syncPending > 0 ? AppColors.amber : AppColors.success,
                    ),
                    if (_syncPending > 0) ...[
                      const SizedBox(width: 4),
                      Text('$_syncPending', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.amber)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Alerts',
          onPressed: () => _go(9),
          icon: Badge(
            isLabelVisible: _unreadAlerts > 0,
            backgroundColor: AppColors.danger,
            label: Text(
              _unreadAlerts > 99 ? '99+' : '$_unreadAlerts',
              style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700),
            ),
            child: const Icon(Icons.notifications_none_rounded),
          ),
        ),
        PopupMenuButton<String>(
          tooltip: 'Account',
          offset: const Offset(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          onSelected: (value) {
            switch (value) {
              case 'settings':
                _openSettings();
                break;
              case 'map':
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => StorageMapScreen(role: widget.role, userId: widget.userId)));
                break;
              case 'accounts':
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => AccountsScreen(role: widget.role, userId: widget.userId)));
                break;
              case 'logout':
                _logout();
                break;
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem<String>(
              enabled: false,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: AppColors.teal.withValues(alpha: 0.12),
                    child: Text(
                      widget.username.isNotEmpty ? widget.username[0].toUpperCase() : 'U',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.teal),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(widget.username, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
                        Text(widget.role, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(value: 'settings', child: _MenuRow(icon: Icons.settings_outlined, label: 'Settings & backup')),
            const PopupMenuItem(value: 'map', child: _MenuRow(icon: Icons.map_outlined, label: 'Storage map')),
            const PopupMenuItem(value: 'accounts', child: _MenuRow(icon: Icons.account_balance_wallet_outlined, label: 'Accounts')),
            const PopupMenuDivider(),
            const PopupMenuItem(value: 'logout', child: _MenuRow(icon: Icons.logout_rounded, label: 'Log out', color: AppColors.danger)),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: CircleAvatar(
              radius: 17,
              backgroundColor: AppColors.teal.withValues(alpha: 0.12),
              child: Text(
                widget.username.isNotEmpty ? widget.username[0].toUpperCase() : 'U',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.teal),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
      ],
    );
  }

  Widget _buildRail() {
    return Container(
      width: 104,
      color: Colors.white,
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            const SizedBox(height: 14),
            const BrandMark(size: 42),
            const SizedBox(height: 14),
            const Divider(indent: 20, endIndent: 20),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    for (var i = 0; i < _tabs.length; i++) _railItem(i),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IconButton(
                tooltip: 'Logout',
                onPressed: _logout,
                icon: const Icon(Icons.logout_rounded, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _railItem(int i) {
    final selected = _index == i;
    final color = selected ? AppColors.teal : AppColors.muted;
    return Tooltip(
      message: _tabs[i].label,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _go(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: selected ? AppColors.teal.withValues(alpha: 0.1) : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(selected ? _tabs[i].selectedIcon : _tabs[i].icon, size: 22, color: color),
                const SizedBox(height: 4),
                Text(
                  _tabs[i].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNav() {
    const primaryIdx = {0: 0, 1: 1, 8: 2, 6: 3};
    const map = [0, 1, 8, 6];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: AppColors.navy.withValues(alpha: 0.07), blurRadius: 18, offset: const Offset(0, -4)),
        ],
      ),
      child: NavigationBar(
        selectedIndex: primaryIdx[_index] ?? 0,
        onDestinationSelected: (i) {
          if (i == 4) {
            _showMoreSheet();
          } else {
            _go(map[i]);
          }
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2_rounded), label: 'Inventory'),
          NavigationDestination(icon: Icon(Icons.handyman_outlined), selectedIcon: Icon(Icons.handyman_rounded), label: 'Operations'),
          NavigationDestination(icon: Icon(Icons.qr_code_scanner_rounded), selectedIcon: Icon(Icons.qr_code_scanner_rounded), label: 'Scan'),
          NavigationDestination(icon: Icon(Icons.grid_view_rounded), selectedIcon: Icon(Icons.grid_view_rounded), label: 'More'),
        ],
      ),
    );
  }

  void _showMoreSheet() {
    const entries = <(int, String, String, IconData, Color)>[
      (2, 'Finance', 'Invoices & GST', Icons.account_balance_rounded, AppColors.indigo),
      (3, 'Logistics', 'Shipments & fleet', Icons.local_shipping_rounded, AppColors.cyan),
      (4, 'AI Camera', 'Object counting', Icons.videocam_rounded, AppColors.violet),
      (5, 'Gatepass', 'Entry & exit', Icons.badge_rounded, AppColors.amber),
      (7, 'Parties', 'Customers & vendors', Icons.people_alt_rounded, AppColors.teal),
      (9, 'Alerts', 'Audit notifications', Icons.notifications_active_rounded, AppColors.danger),
      (-2, 'Storage Map', 'Floors & blocks', Icons.map_rounded, AppColors.teal),
      (-1, 'Settings', 'Backup & sync', Icons.settings_rounded, AppColors.slate),
    ];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Explore workspace', style: Theme.of(context).textTheme.titleLarge),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: entries.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 108,
                ),
                itemBuilder: (context, i) {
                  final e = entries[i];
                  return SurfaceCard(
                    padding: const EdgeInsets.all(11),
                    radius: 16,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      if (e.$1 == -1) {
                        _openSettings();
                      } else if (e.$1 == -2) {
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => StorageMapScreen(role: widget.role, userId: widget.userId)));
                      } else {
                        _go(e.$1);
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        AppIconTile(e.$4, e.$5, size: 36),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(e.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink)),
                            Text(e.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.muted)),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_index == 0) return _buildHome();
    final screens = <Widget>[
      const SizedBox.shrink(),
      InventoryDashboard(inventoryService: widget.inventoryService, locationService: widget.locationService),
      FinanceDashboard(
        chartOfAccountsService: widget.chartOfAccountsService,
        financeService: widget.financeService,
        taxRateService: widget.taxRateService,
        invoiceService: widget.invoiceService,
        paymentService: widget.paymentService,
        accountsReceivableService: widget.accountsReceivableService,
        accountsPayableService: widget.accountsPayableService,
        journalEntryService: widget.journalEntryService,
        gstReturnService: widget.gstReturnService,
        purchaseOrderService: widget.purchaseOrderService,
        salesOrderService: widget.salesOrderService,
        financialReportService: widget.financialReportService,
      ),
      LogisticsDashboard(
        carrierService: widget.carrierService,
        vehicleService: widget.vehicleService,
        shipmentService: widget.shipmentService,
        shipmentItemService: widget.shipmentItemService,
        shipmentTrackingService: widget.shipmentTrackingService,
        freightRateService: widget.freightRateService,
        freightBillService: widget.freightBillService,
        loadPlanService: widget.loadPlanService,
        loadPlanItemService: widget.loadPlanItemService,
        vehicleMaintenanceService: widget.vehicleMaintenanceService,
        logisticsAnalyticsService: widget.logisticsAnalyticsService,
      ),
      CameraCountingScreen(cameraService: widget.cameraService, gatepassService: widget.gatepassService, userId: widget.userId),
      GatepassScreen(
        userId: widget.userId,
        gatepassTypeService: widget.gatepassTypeService,
        gatepassService: widget.gatepassService,
        gatepassItemService: widget.gatepassItemService,
        securityGateService: widget.securityGateService,
        gatepassVehicleLogService: widget.gatepassVehicleLogService,
        gatepassApprovalService: widget.gatepassApprovalService,
        dispatchScheduleService: widget.dispatchScheduleService,
        loadingBayService: widget.loadingBayService,
        inventoryService: widget.inventoryService,
        barcodeService: widget.barcodeService,
      ),
      BarcodeScannerScreen(
        barcodeDefinitionService: widget.barcodeDefinitionService,
        barcodeService: widget.barcodeService,
        barcodeScanService: widget.barcodeScanService,
        batchScanSessionService: widget.batchScanSessionService,
        batchScanItemService: widget.batchScanItemService,
        labelPrintJobService: widget.labelPrintJobService,
        printerConfigService: widget.printerConfigService,
        inventoryService: widget.inventoryService,
        gatepassService: widget.gatepassService,
        dispatchService: widget.dispatchService,
        pickingService: widget.pickingService,
        userId: widget.userId,
      ),
      PartiesScreen(financeService: widget.financeService),
      OperationsScreen(
        receivingService: widget.receivingService,
        pickingService: widget.pickingService,
        dispatchService: widget.dispatchService,
        temperatureService: widget.temperatureService,
        locationService: widget.locationService,
        inventoryService: widget.inventoryService,
        slaService: widget.slaService,
        userId: widget.userId,
      ),
      AlertsScreen(auditService: widget.auditService, onUnreadChanged: (n) { if (mounted) setState(() => _unreadAlerts = n); }),
    ];
    return screens[_index];
  }

  Future<void> _refreshDashboard() async {
    setState(() { _statsFuture = _loadStats(); });
    await _loadUnreadAlerts();
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String get _todayLabel {
    final now = DateTime.now();
    const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${weekdays[now.weekday - 1]}, ${now.day} ${months[now.month - 1]} ${now.year}';
  }

  Widget _buildHome() {
    return FutureBuilder<DashboardStats>(
      future: _statsFuture,
      builder: (context, snapshot) {
        final waiting = snapshot.connectionState != ConnectionState.done;
        final stats = snapshot.data;
        return RefreshIndicator(
          color: AppColors.teal,
          onRefresh: _refreshDashboard,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final horizontal = width >= 700 ? 24.0 : 16.0;
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(horizontal, 16, horizontal, 32),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _heroBanner(),
                          if (_unreadAlerts > 0) ...[
                            const SizedBox(height: 12),
                            SurfaceCard(
                              onTap: () => _go(9),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              radius: 16,
                              child: Row(
                                children: [
                                  const AppIconTile(Icons.notifications_active_rounded, AppColors.warning, size: 36),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '$_unreadAlerts unread alert${_unreadAlerts == 1 ? '' : 's'} need attention',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink),
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),
                          SectionHeader(
                            'Operations overview',
                            subtitle: 'A live snapshot of stock, storage and pending work',
                            trailing: IconButton(
                              tooltip: 'Refresh',
                              onPressed: waiting ? null : _refreshDashboard,
                              icon: const Icon(Icons.refresh_rounded, size: 21),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (snapshot.hasError)
                            SurfaceCard(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                children: [
                                  const AppIconTile(Icons.cloud_off_rounded, AppColors.danger, size: 46),
                                  const SizedBox(height: 12),
                                  const Text('Could not load dashboard stats', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
                                  const SizedBox(height: 4),
                                  Text('Pull down to refresh or check your local database.', style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
                                ],
                              ),
                            )
                          else if (waiting && stats == null)
                            const SurfaceCard(
                              padding: EdgeInsets.all(28),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (stats != null)
                            _statsGrid(stats, width),
                          const SizedBox(height: 24),
                          const SectionHeader('Quick actions', subtitle: 'Everything you need, one tap away'),
                          const SizedBox(height: 12),
                          _quickActionsGrid(),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _heroBanner() {
    final pending = _syncPending;
    final hour = DateTime.now().hour;
    final weatherIcon = hour >= 6 && hour < 19 ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded;
    return Container(
      decoration: BoxDecoration(
        gradient: AppGradients.hero,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: AppColors.navy.withValues(alpha: 0.22), blurRadius: 26, offset: const Offset(0, 14)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -36,
            top: -46,
            child: IgnorePointer(
              child: Icon(Icons.ac_unit_rounded, size: 230, color: Colors.white.withValues(alpha: 0.055)),
            ),
          ),
          Positioned(
            right: 70,
            bottom: -90,
            child: IgnorePointer(
              child: Container(
                width: 210,
                height: 210,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [AppColors.sky.withValues(alpha: 0.2), AppColors.sky.withValues(alpha: 0)]),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                      ),
                      child: Icon(weatherIcon, color: AppColors.sky, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_greeting, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.68))),
                          const SizedBox(height: 1),
                          Text(
                            widget.username,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: Colors.white),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${widget.role}  •  $_todayLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.62)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Here is what needs your attention across inventory, gatepasses and finance today.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: Colors.white.withValues(alpha: 0.76)),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: [
                    _heroAction(
                      icon: Icons.qr_code_scanner_rounded,
                      label: 'Scan item',
                      onTap: () => _go(6),
                      emphasized: true,
                    ),
                    _heroAction(
                      icon: Icons.handyman_rounded,
                      label: 'Operations',
                      onTap: () => _go(8),
                    ),
                    _heroAction(
                      icon: pending > 0 ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined,
                      label: pending > 0 ? '$pending pending  •  Sync' : 'All changes synced',
                      onTap: _manualSync,
                      accent: pending > 0 ? AppColors.warning : const Color(0xFF4ADE80),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool emphasized = false,
    Color? accent,
  }) {
    final fg = emphasized ? AppColors.navy : Colors.white;
    return Material(
      color: emphasized ? Colors.white : Colors.white.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: emphasized ? Colors.transparent : Colors.white.withValues(alpha: 0.14)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: accent ?? (emphasized ? AppColors.teal : Colors.white)),
              const SizedBox(width: 7),
              Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: fg)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statsGrid(DashboardStats s, double width) {
    final cols = width >= 1080 ? 6 : (width >= 760 ? 3 : 2);
    final cards = <Widget>[
      StatCard(label: 'Total items', value: '${s.totalInventoryItems}', icon: Icons.inventory_2_rounded, color: AppColors.indigo, hint: 'In catalogue', onTap: () => _go(1)),
      StatCard(label: 'In stock', value: '${s.inStockItems}', icon: Icons.verified_rounded, color: AppColors.success, hint: 'Ready to fulfil', onTap: () => _go(1)),
      StatCard(label: 'Expiring soon', value: '${s.expiringSoon}', icon: Icons.hourglass_bottom_rounded, color: AppColors.warning, hint: 'Within 7 days', onTap: () => _go(1)),
      StatCard(label: 'Storage load', value: '${s.fullLocations}/${s.totalLocations}', icon: Icons.warehouse_rounded, color: AppColors.danger, hint: 'Locations ≥85% full', onTap: () => _go(1)),
      StatCard(label: 'Gatepasses', value: '${s.pendingGatepasses}', icon: Icons.badge_rounded, color: AppColors.violet, hint: 'Pending / approved', onTap: () => _go(5)),
      StatCard(label: 'Invoices', value: '${s.pendingInvoices}', icon: Icons.receipt_long_rounded, color: AppColors.cyan, hint: 'Draft / pending', onTap: () => _go(2)),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: cards.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: 150,
      ),
      itemBuilder: (_, i) => cards[i],
    );
  }

  Widget _quickActionsGrid() {
    final actions = <_QuickAction>[
      _QuickAction('New receipt', 'Receive stock', Icons.call_received_rounded, AppColors.teal, () => _go(8)),
      _QuickAction('Pick items', 'Create pick list', Icons.playlist_add_check_rounded, AppColors.cyan, () => _go(8)),
      _QuickAction('Dispatch', 'Send out goods', Icons.local_shipping_rounded, AppColors.indigo, () => _go(8)),
      _QuickAction('Barcode scan', 'Scan & log', Icons.qr_code_scanner_rounded, AppColors.violet, () => _go(6)),
      _QuickAction('Gatepass', 'Manage entries', Icons.badge_rounded, AppColors.amber, () => _go(5)),
      _QuickAction('Finance & GST', 'Invoices & tax', Icons.account_balance_rounded, AppColors.success, () => _go(2)),
      _QuickAction('Logistics', 'Shipments & fleet', Icons.route_rounded, AppColors.cyan, () => _go(3)),
      _QuickAction('AI camera', 'Count inventory', Icons.videocam_rounded, AppColors.violet, () => _go(4)),
      _QuickAction('Parties', 'Customers & vendors', Icons.people_alt_rounded, AppColors.teal, () => _go(7)),
      _QuickAction('Storage map', 'Floors & blocks', Icons.map_rounded, AppColors.teal, () {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => StorageMapScreen(role: widget.role, userId: widget.userId)));
      }),
      _QuickAction('Accounts', 'Ledgers & journals', Icons.account_balance_wallet_rounded, AppColors.indigo, () {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => AccountsScreen(role: widget.role, userId: widget.userId)));
      }),
      _QuickAction('Settings', 'Backup & sync', Icons.settings_rounded, AppColors.slate, _openSettings),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 1050 ? 4 : (w >= 640 ? 3 : 2);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: actions.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: 84,
          ),
          itemBuilder: (context, i) {
            final a = actions[i];
            return SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              radius: 16,
              onTap: a.onTap,
              child: Row(
                children: [
                  AppIconTile(a.icon, a.color, size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink)),
                        const SizedBox(height: 1),
                        Text(a.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.muted.withValues(alpha: 0.55)),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _QuickAction {
  final String label;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _QuickAction(this.label, this.subtitle, this.icon, this.color, this.onTap);
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  const _MenuRow({required this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: color ?? AppColors.slate),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color ?? AppColors.ink)),
      ],
    );
  }
}

class _NavTab {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  const _NavTab(this.label, this.icon, this.selectedIcon);
}

class DashboardStats {
  final int totalInventoryItems;
  final int inStockItems;
  final int expiringSoon;
  final int fullLocations;
  final int totalLocations;
  final int pendingInvoices;
  final int pendingGatepasses;

  DashboardStats({
    required this.totalInventoryItems,
    required this.inStockItems,
    required this.expiringSoon,
    required this.fullLocations,
    required this.totalLocations,
    required this.pendingInvoices,
    required this.pendingGatepasses,
  });
}
