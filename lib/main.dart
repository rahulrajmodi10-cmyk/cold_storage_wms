// lib/main.dart

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart';
import 'service_locator.dart';
import 'screens/login_screen.dart';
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
import 'services/auth_service.dart';
import 'db/migrations/migration_registry.dart';
import 'services/sla_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  bool dbInitSuccess = false;
  try {
    final db = await _initDatabase();
    setupServiceLocator(db);
    // Start background SLA/expiry checks (safe no-op if already started).
    try { getIt<SLAService>().start(); } catch (_) {}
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
      home: dbInitSuccess ? const AuthGate() : const DatabaseErrorScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Future<void> _ready;

  @override
  void initState() {
    super.initState();
    _ready = _ensureDefaultAdmin();
  }

  Future<void> _ensureDefaultAdmin() async {
    final db = getIt<Database>();
    final rows = await db.query('users', columns: ['id'], limit: 1);
    if (rows.isNotEmpty) return;
    // Default local admin for first run (change after login in real deployments).
    const password = 'admin123';
    const salt = 'c3RvcmFnZV9zYWx0'; // fixed salt for bootstrap only
    final hash = _pbkdf2Hash(password, salt, 10000, 32);
    await db.insert('users', {
      'username': 'admin',
      'password_hash': '10000:$salt:$hash',
      'role': 'ADMIN',
    });
  }

  static String _pbkdf2Hash(String password, String saltBase64, int iterations, int length) {
    // Minimal PBKDF2-HMAC-SHA256 for bootstrap (matches AuthService format).
    final salt = base64Decode(saltBase64);
    final passwordBytes = utf8.encode(password);
    final hmacSha256 = Hmac(sha256, passwordBytes);
    final result = <int>[];
    final blockCount = (length / 32).ceil();
    for (int blockIndex = 1; blockIndex <= blockCount; blockIndex++) {
      final blockInput = <int>[...salt, ..._intToBytes(blockIndex)];
      List<int> u = hmacSha256.convert(blockInput).bytes;
      var f = List<int>.from(u);
      for (int i = 1; i < iterations; i++) {
        u = hmacSha256.convert(u).bytes;
        f = _xor(f, u);
      }
      result.addAll(f);
    }
    return base64Encode(result.sublist(0, length));
  }

  static List<int> _xor(List<int> a, List<int> b) {
    final out = <int>[];
    for (int i = 0; i < a.length && i < b.length; i++) {
      out.add(a[i] ^ b[i]);
    }
    return out;
  }

  static List<int> _intToBytes(int value) => [
        (value >> 24) & 0xFF,
        (value >> 16) & 0xFF,
        (value >> 8) & 0xFF,
        value & 0xFF,
      ];

  @override
  Widget build(BuildContext context) {
    final db = getIt<Database>();
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Scaffold(body: Center(child: Text('Startup error: ${snapshot.error}')));
        }
        return LoginScreen(
          db: db,
          authService: getIt.isRegistered<AuthService>() ? getIt<AuthService>() : null,
        );
      },
    );
  }
}

class DatabaseErrorScreen extends StatefulWidget {
  const DatabaseErrorScreen({super.key});

  @override
  State<DatabaseErrorScreen> createState() => _DatabaseErrorScreenState();
}

class _DatabaseErrorScreenState extends State<DatabaseErrorScreen> {
  bool _starting = false;
  String? _error;

  Future<void> _continueInLimitedMode() async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      // Use an in-memory database so the app can run without persistent storage.
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: MigrationRegistry.currentVersion,
        onCreate: (db, version) async {
          await MigrationRegistry.runMigrationsUpTo(db, version);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await MigrationRegistry.runMigrationsFromTo(db, oldVersion, newVersion);
        },
      );
      if (getIt.isRegistered<Database>()) {
        await getIt.reset();
      }
      setupServiceLocator(db);
      if (!mounted) return;
      runApp(const ColdStorageWMS(dbInitSuccess: true));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = 'Limited mode failed to start: $e';
      });
    }
  }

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
                'You can continue in limited mode (data will not persist).',
                textAlign: TextAlign.center,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
              ],
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _starting ? null : _continueInLimitedMode,
                child: Text(_starting ? 'Starting...' : 'Continue (Limited Mode)'),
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