// lib/screens/home_dashboard.dart

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../service_locator.dart';
import '../services/inventory_service.dart';
import '../services/location_service.dart';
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

  // Finance services required by FinanceDashboard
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

  // Logistics services required by LogisticsDashboard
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

  // Gatepass services required by GatepassScreen and GatepassBarcodeService
  final GatepassTypeService gatepassTypeService;
  final GatepassItemService gatepassItemService;
  final SecurityGateService securityGateService;
  final GatepassVehicleLogService gatepassVehicleLogService;
  final GatepassApprovalService gatepassApprovalService;
  final DispatchScheduleService dispatchScheduleService;
  final LoadingBayService loadingBayService;

  // Barcode services required by BarcodeScannerScreen and GatepassScreen
  final BarcodeDefinitionService barcodeDefinitionService;
  final BarcodeService barcodeService;
  final BarcodeScanService barcodeScanService;
  final BatchScanSessionService batchScanSessionService;
  final BatchScanItemService batchScanItemService;

  // Printing services required by BarcodeScannerScreen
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
    // Gatepass services
    required this.gatepassTypeService,
    required this.gatepassItemService,
    required this.securityGateService,
    required this.gatepassVehicleLogService,
    required this.gatepassApprovalService,
    required this.dispatchScheduleService,
    required this.loadingBayService,
    // Barcode services
    required this.barcodeDefinitionService,
    required this.barcodeService,
    required this.barcodeScanService,
    required this.batchScanSessionService,
    required this.batchScanItemService,
    // Printing services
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
  int _currentIndex = 0;
  late Future<DashboardStats> _statsFuture;
  int _unreadAlerts = 0;

  @override
  void initState() {
    super.initState();
    _statsFuture = _loadDashboardStats();
    _loadUnreadAlerts();
  }

  Future<DashboardStats> _loadDashboardStats() async {
    // Inventory stats
    final inventoryItems = await widget.inventoryService.getAllItems();
    final totalItems = inventoryItems.length;
    final inStockItems = inventoryItems.where((i) => i.status == 'IN_STOCK').length;
    final expiringSoon = inventoryItems.where((i) {
      if (i.expiryDate == null) return false;
      final expiry = DateTime.fromMillisecondsSinceEpoch(i.expiryDate!);
      final now = DateTime.now();
      return expiry.difference(now).inDays <= 7 && expiry.isAfter(now);
    }).length;

    // Location stats
    final locations = await widget.locationService.getAllLocations();
    final fullLocations = locations.where((l) => l.currentUtilization >= l.capacity * 0.85).length;

    // Finance stats
    int pendingInvoices = 0;
    try {
      final invoices = await widget.financeService.getAllInvoices();
      pendingInvoices = invoices.where((i) => i.status == 'DRAFT' || i.status == 'PENDING').length;
    } catch (_) {
      // Handle gracefully if finance module not initialized
    }

    // Gatepass stats
    int pendingGatepasses = 0;
    try {
      final gatepasses = await widget.gatepassService.getGatepasses();
      pendingGatepasses = gatepasses.where((g) => g.status == 'PENDING' || g.status == 'APPROVED').length;
    } catch (_) {
      // Handle gracefully
    }

    return DashboardStats(
      totalInventoryItems: totalItems,
      inStockItems: inStockItems,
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
      if (mounted) {
        setState(() {
          _unreadAlerts = unread;
        });
      }
    } catch (_) {
      // Handle gracefully
    }
  }

  void _navigateToScreen(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(db: getIt<Database>(), role: widget.role),
      ),
    );
  }

  Widget _buildSummaryCard({
    required BuildContext context,
    required String title,
    required dynamic value,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 4,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      value is int
                          ? value.toString()
                          : value.toString(),
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickAction({
    required BuildContext context,
    required String title,
    required IconData icon,
    required VoidCallback onTap,
    Color? color,
  }) {
    return Card(
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 32, color: color ?? Theme.of(context).primaryColor),
              const SizedBox(height: 8),
              Text(title, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAlertBadge() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Icon(Icons.notifications_outlined),
        if (_unreadAlerts > 0)
          Positioned(
            top: 4,
            right: 4,
            child: Container(
              width: 16,
              height: 16,
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  _unreadAlerts > 99 ? '99+' : _unreadAlerts.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cold Storage WMS'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12.0),
            child: Builder(
              builder: (context) => IconButton(
                icon: _buildAlertBadge(),
                onPressed: () {
                  _navigateToScreen(9);
                },
              ),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'settings') {
                _openSettings();
                return;
              }
              if (v == 'logout') {
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('logged_in_user_id');
                await prefs.remove('logged_in_username');
                await prefs.remove('logged_in_role');
                if (!context.mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) => LoginScreen(
                      db: getIt<Database>(),
                      authService: getIt.isRegistered<AuthService>() ? getIt<AuthService>() : null,
                    ),
                  ),
                  (route) => false,
                );
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                enabled: false,
                value: 'user',
                child: Text('${widget.username} (${widget.role})'),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'settings',
                child: Text('Settings / Backup'),
              ),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Text('Logout'),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: CircleAvatar(child: Text(widget.username[0].toUpperCase())),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          // Navigation Rail
          NavigationRail(
            selectedIndex: _currentIndex,
            onDestinationSelected: _navigateToScreen,
            labelType: NavigationRailLabelType.all,
            minWidth: 100,
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.dashboard),
                label: Text('Dashboard'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.inventory_2_outlined),
                label: Text('Inventory'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.account_balance_outlined),
                label: Text('Finance'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.local_shipping_outlined),
                label: Text('Logistics'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.videocam_outlined),
                label: Text('AI Camera'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.badge_outlined),
                label: Text('Gatepass'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.qr_code_scanner_outlined),
                label: Text('Scanner'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.people_outline),
                label: Text('Parties'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.handyman_outlined),
                label: Text('Operations'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.notifications),
                label: Text('Alerts'),
              ),
            ],
          ),
          // Main Content
          Expanded(
            child: _currentIndex == 0
                ? _buildDashboardContent()
                : _buildMainContent(),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardContent() {
    return FutureBuilder<DashboardStats>(
      future: _statsFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final stats = snapshot.data!;

        return RefreshIndicator(
          onRefresh: () async {
            setState(() {
              _statsFuture = _loadDashboardStats();
              _loadUnreadAlerts();
            });
          },
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Overview',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),

                // Summary Cards Row
                GridView.count(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.0,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildSummaryCard(
                      context: context,
                      title: 'Total Items',
                      value: stats.totalInventoryItems,
                      icon: Icons.inventory,
                      color: Colors.blue,
                      onTap: () => _navigateToScreen(1),
                    ),
                    _buildSummaryCard(
                      context: context,
                      title: 'In Stock',
                      value: stats.inStockItems,
                      icon: Icons.check_circle,
                      color: Colors.green,
                      onTap: () => _navigateToScreen(1),
                    ),
                    _buildSummaryCard(
                      context: context,
                      title: 'Expiring Soon',
                      value: stats.expiringSoon,
                      icon: Icons.warning,
                      color: Colors.orange,
                      onTap: () => _navigateToScreen(1),
                    ),
                    _buildSummaryCard(
                      context: context,
                      title: 'Full Locations',
                      value: '${stats.fullLocations}/${stats.totalLocations}',
                      icon: Icons.storage,
                      color: Colors.red,
                      onTap: () {},
                    ),
                    _buildSummaryCard(
                      context: context,
                      title: 'Pending Gatepasses',
                      value: stats.pendingGatepasses,
                      icon: Icons.drive_eta,
                      color: Colors.purple,
                      onTap: () => _navigateToScreen(5),
                    ),
                    _buildSummaryCard(
                      context: context,
                      title: 'Pending Invoices',
                      value: stats.pendingInvoices,
                      icon: Icons.receipt_long,
                      color: Colors.indigo,
                      onTap: () => _navigateToScreen(2),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Quick Actions
                Text(
                  'Quick Actions',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 0.9,
                  children: [
                    _buildQuickAction(
                      context: context,
                      title: 'Scan Item',
                      icon: Icons.qr_code,
                      onTap: () => _navigateToScreen(6),
                      color: Colors.blue,
                    ),
                    _buildQuickAction(
                      context: context,
                      title: 'Add Item',
                      icon: Icons.add_box,
                      onTap: () => _navigateToScreen(1),
                      color: Colors.green,
                    ),
                    _buildQuickAction(
                      context: context,
                      title: 'Camera Count',
                      icon: Icons.videocam,
                      onTap: () => _navigateToScreen(4),
                      color: Colors.purple,
                    ),
                    _buildQuickAction(
                      context: context,
                      title: 'Create Gatepass',
                      icon: Icons.drive_eta,
                      onTap: () => _navigateToScreen(5),
                      color: Colors.orange,
                    ),
                    _buildQuickAction(
                      context: context,
                      title: 'Create Invoice',
                      icon: Icons.receipt,
                      onTap: () => _navigateToScreen(2),
                      color: Colors.indigo,
                    ),
                    _buildQuickAction(
                      context: context,
                      title: 'Add Party',
                      icon: Icons.person_add,
                      onTap: () => _navigateToScreen(7),
                      color: Colors.teal,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMainContent() {
    final screens = [
      const SizedBox.shrink(), // Dashboard - handled above
      InventoryDashboard(
        inventoryService: widget.inventoryService,
        locationService: widget.locationService,
      ),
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
      CameraCountingScreen(
        cameraService: widget.cameraService,
        gatepassService: widget.gatepassService,
      ),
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
      PartiesScreen(
        financeService: widget.financeService,
      ),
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
      AlertsScreen(
        auditService: widget.auditService,
        onUnreadChanged: (n) {
          if (mounted) setState(() => _unreadAlerts = n);
        },
      ),
    ];

    return screens[_currentIndex];
  }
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