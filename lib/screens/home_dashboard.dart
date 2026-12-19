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
    final useRail = width >= 900;
    final body = _buildBody();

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
      appBar: AppBar(
        elevation: 0,
        titleSpacing: 16,
        title: Text(_index == 0 ? 'Cold Storage WMS' : _tabs[_index].label),
        actions: [
          IconButton(
            tooltip: 'Sync now',
            onPressed: _manualSync,
            icon: Badge(
              isLabelVisible: _syncPending > 0,
              label: Text(_syncPending > 99 ? '99+' : '$_syncPending'),
              child: const Icon(Icons.cloud_sync_outlined),
            ),
          ),
          IconButton(
            tooltip: 'Alerts',
            onPressed: () => _go(9),
            icon: Badge(
              isLabelVisible: _unreadAlerts > 0,
              label: Text(_unreadAlerts > 99 ? '99+' : '$_unreadAlerts'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: _logout,
            icon: const Icon(Icons.logout),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Text(widget.username, style: const TextStyle(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
      body: useRail
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: _go,
                  labelType: NavigationRailLabelType.all,
                  destinations: [for (final t in _tabs) NavigationRailDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: Text(t.label))],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              selectedIndex: const {0: 0, 1: 1, 8: 2, 6: 3}.containsKey(_index) ? const {0: 0, 1: 1, 8: 2, 6: 3}[_index]! : 0,
              onDestinationSelected: (i) {
                const map = [0, 1, 8, 6];
                if (i == 4) {
                  _showMoreSheet();
                } else {
                  _go(map[i]);
                }
              },
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Inventory'),
                NavigationDestination(icon: Icon(Icons.handyman_outlined), selectedIcon: Icon(Icons.handyman), label: 'Operations'),
                NavigationDestination(icon: Icon(Icons.qr_code_scanner), label: 'Scan'),
                NavigationDestination(icon: Icon(Icons.menu), label: 'More'),
              ],
            ),
      ),
    );
  }

  void _showMoreSheet() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final entry in [
              (2, 'Finance', Icons.account_balance),
              (3, 'Logistics', Icons.local_shipping),
              (4, 'AI Camera', Icons.videocam),
              (5, 'Gatepass', Icons.badge),
              (7, 'Parties', Icons.people),
              (9, 'Alerts', Icons.notifications),
              (-2, 'Storage Map', Icons.map_outlined),
              (-1, 'Settings / Backup', Icons.settings),
            ])
              ListTile(
                leading: Icon(entry.$3),
                title: Text(entry.$2),
                trailing: entry.$1 == 9 && _unreadAlerts > 0 ? CircleAvatar(radius: 12, child: Text('$_unreadAlerts', style: const TextStyle(fontSize: 11))) : null,
                onTap: () {
                  Navigator.pop(context);
                  if (entry.$1 == -1) {
                    _openSettings();
                  } else if (entry.$1 == -2) {
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => StorageMapScreen(role: widget.role, userId: widget.userId)));
                  } else {
                    _go(entry.$1);
                  }
                },
              ),
          ],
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
      CameraCountingScreen(cameraService: widget.cameraService, gatepassService: widget.gatepassService),
      GatepassScreen(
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

  Widget _buildHome() {
    return FutureBuilder<DashboardStats>(
      future: _statsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final stats = snapshot.data;
        return RefreshIndicator(
          onRefresh: () async {
            setState(() { _statsFuture = _loadStats(); });
            await _loadUnreadAlerts();
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _welcomeCard(),
              const SizedBox(height: 16),
              Text('Overview', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              if (stats == null)
                const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('Could not load stats. Pull to refresh.')))
              else
                LayoutBuilder(builder: (context, c) {
                  final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 600 ? 3 : 2);
                  return GridView.count(
                    crossAxisCount: cols,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.4,
                    children: [
                      _stat('Total Items', '${stats.totalInventoryItems}', Icons.inventory_2, Colors.blue, () => _go(1)),
                      _stat('In Stock', '${stats.inStockItems}', Icons.check_circle, Colors.green, () => _go(1)),
                      _stat('Expiring Soon', '${stats.expiringSoon}', Icons.warning_amber, Colors.orange, () => _go(1)),
                      _stat('Full Locations', '${stats.fullLocations}/${stats.totalLocations}', Icons.storage, Colors.red, () => _go(1)),
                      _stat('Gatepasses', '${stats.pendingGatepasses}', Icons.badge, Colors.purple, () => _go(5)),
                      _stat('Invoices', '${stats.pendingInvoices}', Icons.receipt_long, Colors.indigo, () => _go(2)),
                    ],
                  );
                }),
              const SizedBox(height: 20),
              Text('Quick actions', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _action('Scan', Icons.qr_code_scanner, Colors.blue, () => _go(6)),
                  _action('Receive / Pick / Dispatch', Icons.handyman, Colors.teal, () => _go(8)),
                  _action('Add Item', Icons.add_box, Colors.green, () => _go(1)),
                  _action('Gatepass', Icons.badge, Colors.orange, () => _go(5)),
                  _action('Finance / GST', Icons.account_balance, Colors.indigo, () => _go(2)),
                  _action('Parties', Icons.people, Colors.brown, () => _go(7)),
                  _action('Camera Count', Icons.videocam, Colors.purple, () => _go(4)),
                  _action('Storage Map', Icons.map_outlined, Colors.teal.shade700,
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StorageMapScreen(role: widget.role, userId: widget.userId)))),
                  _action('Accounts', Icons.account_balance_wallet_outlined, Colors.indigo,
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AccountsScreen(role: widget.role, userId: widget.userId)))),
                  _action('Settings', Icons.settings, Colors.blueGrey, _openSettings),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _welcomeCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(radius: 24, child: Text(widget.username.isNotEmpty ? widget.username[0].toUpperCase() : 'U')),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Welcome, ${widget.username}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                Text('Role: ${widget.role} • Tap Settings for backup, GST/WhatsApp/Email config', style: const TextStyle(color: Colors.grey)),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String title, String value, IconData icon, Color color, VoidCallback onTap) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: color),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ),
    );
  }

  Widget _action(String label, IconData icon, Color color, VoidCallback onTap) {
    return SizedBox(
      width: 170,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis)),
            ]),
          ),
        ),
      ),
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
