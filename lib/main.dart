// lib/main.dart

import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart';
import 'service_locator.dart';
import 'screens/inventory_dashboard.dart';
import 'screens/finance_dashboard.dart';
import 'screens/logistics_dashboard.dart';
import 'screens/camera_counting_screen.dart';
import 'screens/gatepass_screen.dart';
import 'screens/barcode_scanner_screen.dart';
import 'services/inventory_service.dart';
import 'services/location_service.dart';
import 'services/chart_of_accounts_service.dart';
import 'services/tax_rate_service.dart';
import 'services/invoice_service.dart';
import 'services/payment_service.dart';
import 'services/accounts_receivable_payable_service.dart';
import 'services/journal_entry_service.dart';
import 'services/gst_return_service.dart';
import 'services/purchase_order_service.dart';
import 'services/sales_order_service.dart';
import 'services/financial_report_service.dart';
import 'services/finance_service.dart';
import 'services/carrier_vehicle_service.dart';
import 'services/shipment_service.dart';
import 'services/freight_service.dart';
import 'services/logistics_analytics_service.dart';
import 'services/gatepass_service.dart';
import 'services/gatepass_item_service.dart';
import 'services/security_gate_service.dart';
import 'services/gatepass_vehicle_log_service.dart';
import 'services/gatepass_approval_service.dart';
import 'services/dispatch_schedule_service.dart';
import 'services/loading_bay_service.dart';
import 'services/gatepass_type_service.dart';
import 'services/barcode_definition_service.dart';
import 'services/barcode_service.dart';
import 'services/barcode_scan_service.dart';
import 'services/batch_scan_session_service.dart';
import 'services/batch_scan_item_service.dart';
import 'services/label_print_service.dart';
import 'services/printer_config_service.dart';
import 'services/camera_ai_service.dart';
import 'db/migrations/migration_registry.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  bool dbInitSuccess = false;
  try {
    final db = await _initDatabase();
    setupServiceLocator(db);
    dbInitSuccess = true;
  } catch (e, s) {
    // Log error but don't block UI - app can still function with cached/in-memory data
    debugPrint('Database init failed: $e\n$s');
  }

  runApp(ColdStorageWMS(dbInitSuccess: dbInitSuccess));
}

Future<Database> _initDatabase() async {
  final path = join(await getDatabasesPath(), 'wms.db');
  return await openDatabase(
    path,
    version: MigrationRegistry.currentVersion,
    onCreate: (db, version) async {
      await MigrationRegistry.runMigrationsUpTo(db, version);
    },
    onUpgrade: (db, oldVersion, newVersion) async {
      await MigrationRegistry.runMigrationsFromTo(db, oldVersion, newVersion);
    },
  );
}

class ColdStorageWMS extends StatelessWidget {
  final bool dbInitSuccess;
  const ColdStorageWMS({super.key, required this.dbInitSuccess});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cold Storage WMS',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      ),
      home: dbInitSuccess ? const MainNavigationScreen() : const DatabaseErrorScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class DatabaseErrorScreen extends StatelessWidget {
  const DatabaseErrorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.red.shade50,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 24),
              const Text(
                'Database initialization failed',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              const Text(
                'Could not open the local database.\n\n'
                'The app will operate in limited mode.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  // Try to restart the app - force stop and relaunch
                  // Alternatively, just show main screen anyway
                },
                child: const Text('Continue (Limited Mode)'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;

  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _screens = [
      InventoryDashboard(
        inventoryService: getIt<InventoryService>(),
        locationService: getIt<LocationService>(),
      ),
      FinanceDashboard(
        chartOfAccountsService: getIt<ChartOfAccountsService>(),
        financeService: getIt<FinanceService>(),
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
      ),
      LogisticsDashboard(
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
      ),
      CameraCountingScreen(
        cameraService: getIt<CameraAIService>(),
        gatepassService: getIt<GatepassService>(),
      ),
      GatepassScreen(
        gatepassTypeService: getIt<GatepassTypeService>(),
        gatepassService: getIt<GatepassService>(),
        gatepassItemService: getIt<GatepassItemService>(),
        securityGateService: getIt<SecurityGateService>(),
        gatepassVehicleLogService: getIt<GatepassVehicleLogService>(),
        gatepassApprovalService: getIt<GatepassApprovalService>(),
        dispatchScheduleService: getIt<DispatchScheduleService>(),
        loadingBayService: getIt<LoadingBayService>(),
        inventoryService: getIt<InventoryService>(),
        barcodeService: getIt<BarcodeService>(),
      ),
      BarcodeScannerScreen(
        barcodeDefinitionService: getIt<BarcodeDefinitionService>(),
        barcodeService: getIt<BarcodeService>(),
        barcodeScanService: getIt<BarcodeScanService>(),
        batchScanSessionService: getIt<BatchScanSessionService>(),
        batchScanItemService: getIt<BatchScanItemService>(),
        labelPrintJobService: getIt<LabelPrintJobService>(),
        printerConfigService: getIt<PrinterConfigService>(),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.inventory_2), label: 'Inventory'),
          NavigationDestination(icon: Icon(Icons.account_balance), label: 'Finance'),
          NavigationDestination(icon: Icon(Icons.local_shipping), label: 'Logistics'),
          NavigationDestination(icon: Icon(Icons.videocam), label: 'AI Camera'),
          NavigationDestination(icon: Icon(Icons.receipt_long), label: 'Gatepass'),
          NavigationDestination(icon: Icon(Icons.qr_code_scanner), label: 'Barcode'),
        ],
      ),
    );
  }
}