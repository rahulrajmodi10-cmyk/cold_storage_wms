// Central service locator (GetIt) shared by all entrypoints and screens.

import 'dart:async';

import 'package:get_it/get_it.dart';
import 'package:sqflite/sqflite.dart';

import 'services/inventory_service.dart';
import 'services/location_service.dart';
import 'services/stock_loan_service.dart';
import 'services/sync_service.dart';
import 'services/storage_map_service.dart';
import 'services/temperature_service.dart';
import 'services/receiving_service.dart';
import 'services/picking_service.dart';
import 'services/dispatch_service.dart';
import 'services/sla_service.dart';
import 'services/chart_of_accounts_service.dart';
import 'services/party_service.dart';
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
import 'services/logistics_service.dart';
import 'services/carrier_vehicle_service.dart';
import 'services/route_service.dart';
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
import 'services/gatepass_analytics_service.dart';
import 'services/camera_ai_service.dart';
import 'services/audit_service.dart';
import 'services/auth_service.dart';

final getIt = GetIt.instance;

/// Register the database and all services as singletons.
void setupServiceLocator(Database db) {
  // Register database
  getIt.registerSingleton<Database>(db);

  // Register services as singletons
  getIt.registerSingleton<InventoryService>(InventoryService(db));
  getIt.registerSingleton<LocationService>(LocationService(db));
  getIt.registerSingleton<StockLoanService>(StockLoanService(db));
  getIt.registerSingleton<SyncService>(SyncService(db));
  unawaited(getIt<SyncService>().startAutoSync());
  getIt.registerSingleton<StorageMapService>(StorageMapService(db));
  getIt.registerSingleton<TemperatureService>(TemperatureService(db));
  getIt.registerSingleton<ReceivingService>(ReceivingService(db));
  getIt.registerSingleton<PickingService>(PickingService(db));
  getIt.registerSingleton<DispatchService>(DispatchService(db));
  getIt.registerSingleton<SLAService>(SLAService(db, interval: const Duration(minutes: 1)));
  getIt.registerSingleton<AuditService>(AuditService(db));
  getIt.registerSingleton<AuthService>(AuthService(db));

  // Finance services (decomposed from FinanceService)
  getIt.registerSingleton<ChartOfAccountsService>(ChartOfAccountsService(db));
  getIt.registerSingleton<PartyService>(PartyService(db));
  getIt.registerSingleton<TaxRateService>(TaxRateService(db));
  getIt.registerSingleton<InvoiceService>(InvoiceService(db));
  getIt.registerSingleton<InvoiceItemService>(InvoiceItemService(db));
  getIt.registerSingleton<PaymentService>(PaymentService(db));
  getIt.registerSingleton<AccountsReceivableService>(AccountsReceivableService(db));
  getIt.registerSingleton<AccountsPayableService>(AccountsPayableService(db));
  getIt.registerSingleton<JournalEntryService>(JournalEntryService(db));
  getIt.registerSingleton<JournalEntryLineService>(JournalEntryLineService(db));
  getIt.registerSingleton<FinanceService>(FinanceService(db));
  getIt.registerSingleton<GSTReturnService>(GSTReturnService(db));
  getIt.registerSingleton<PurchaseOrderService>(PurchaseOrderService(db));
  getIt.registerSingleton<PurchaseOrderItemService>(PurchaseOrderItemService(db));
  getIt.registerSingleton<SalesOrderService>(SalesOrderService(db));
  getIt.registerSingleton<SalesOrderItemService>(SalesOrderItemService(db));
  getIt.registerSingleton<FinancialReportService>(FinancialReportService(db));

  // Logistics services (decomposed from LogisticsService)
  getIt.registerSingleton<LogisticsService>(LogisticsService(db));
  getIt.registerSingleton<CarrierService>(CarrierService(db));
  getIt.registerSingleton<VehicleService>(VehicleService(db));
  getIt.registerSingleton<RouteService>(RouteService(db));
  getIt.registerSingleton<RouteStopService>(RouteStopService(db));
  getIt.registerSingleton<ShipmentService>(ShipmentService(db));
  getIt.registerSingleton<ShipmentItemService>(ShipmentItemService(db));
  getIt.registerSingleton<ShipmentTrackingService>(ShipmentTrackingService(db));
  getIt.registerSingleton<FreightRateService>(FreightRateService(db));
  getIt.registerSingleton<FreightBillService>(FreightBillService(db));
  getIt.registerSingleton<LoadPlanService>(LoadPlanService(db));
  getIt.registerSingleton<LoadPlanItemService>(LoadPlanItemService(db));
  getIt.registerSingleton<VehicleMaintenanceService>(VehicleMaintenanceService(db));
  getIt.registerSingleton<LogisticsAnalyticsService>(LogisticsAnalyticsService(db));

  // Gatepass services (decomposed from GatepassBarcodeService)
  getIt.registerSingleton<GatepassTypeService>(GatepassTypeService(db));
  getIt.registerSingleton<GatepassService>(GatepassService(db));
  getIt.registerSingleton<GatepassItemService>(GatepassItemService(db));
  getIt.registerSingleton<SecurityGateService>(SecurityGateService(db));
  getIt.registerSingleton<GatepassVehicleLogService>(GatepassVehicleLogService(db));
  getIt.registerSingleton<GatepassApprovalService>(GatepassApprovalService(db));
  getIt.registerSingleton<DispatchScheduleService>(DispatchScheduleService(db));
  getIt.registerSingleton<LoadingBayService>(LoadingBayService(db));

  // Barcode services (decomposed from GatepassBarcodeService)
  getIt.registerSingleton<BarcodeDefinitionService>(BarcodeDefinitionService(db));
  getIt.registerSingleton<BarcodeService>(BarcodeService(db));
  getIt.registerSingleton<BarcodeScanService>(BarcodeScanService(db));
  getIt.registerSingleton<BatchScanSessionService>(BatchScanSessionService(db));
  getIt.registerSingleton<BatchScanItemService>(BatchScanItemService(db));
  getIt.registerSingleton<LabelPrintJobService>(LabelPrintJobService(db));
  getIt.registerSingleton<PrinterConfigService>(PrinterConfigService(db));
  getIt.registerSingleton<GatepassAnalyticsService>(GatepassAnalyticsService(db));

  getIt.registerSingleton<CameraAIService>(CameraAIService(db));
}
