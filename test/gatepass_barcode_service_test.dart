import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';
import 'helpers/test_db.dart';
import 'package:cold_storage_wms/services/gatepass_barcode_service.dart';
import 'package:cold_storage_wms/models/gatepass_barcode_models.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Database db;
  late GatepassBarcodeService service;

  setUp(() async {
    db = await createTestDatabase();
    service = GatepassBarcodeService(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('Gatepass Types', () {
    test('createGatepassType inserts a gatepass type', () async {
      final type = GatepassType(
        code: 'DRP',
        name: 'Dispatch',
        description: 'Outbound dispatch gatepass',
        isActive: 1,
      );

      final id = await service.createGatepassType(type);

      expect(id, greaterThan(0));

      final maps = await db.query('gatepass_types', where: 'id = ?', whereArgs: [id]);
      expect(maps.first['code'], 'DRP');
      expect(maps.first['name'], 'Dispatch');
      expect(maps.first['is_active'], 1);
    });

    test('getGatepassTypes returns active gatepass types', () async {
      // Migration 010 seeds default types; start from a known-empty table
      // so the filtering behaviour is tested against exactly these rows.
      await db.delete('gatepass_types');
      await db.insert('gatepass_types', {
        'code': 'DRP',
        'name': 'Dispatch',
        'is_active': 1,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
      await db.insert('gatepass_types', {
        'code': 'RET',
        'name': 'Return',
        'is_active': 0,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

      final types = await service.getGatepassTypes(activeOnly: true);

      expect(types.length, 1);
      expect(types.first.code, 'DRP');
    });

    test('getGatepassTypes returns all types when activeOnly is false', () async {
      await db.delete('gatepass_types');
      await db.insert('gatepass_types', {
        'code': 'DRP',
        'name': 'Dispatch',
        'is_active': 1,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
      await db.insert('gatepass_types', {
        'code': 'RET',
        'name': 'Return',
        'is_active': 0,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

      final types = await service.getGatepassTypes(activeOnly: false);

      expect(types.length, 2);
    });

    test('migration 010 default types are seeded and usable', () async {
      final types = await service.getGatepassTypes(activeOnly: true);
      final codes = types.map((t) => t.code).toSet();
      expect(codes, containsAll(['GATE-IN', 'GATE-OUT', 'SAMPLE', 'VEHICLE']));
    });
  });

  group('Gatepass', () {
    test('createGatepass inserts a gatepass', () async {
      final gatepass = Gatepass(
        gatepassNumber: 'GP-001',
        gatepassTypeId: 1,
        status: 'DRAFT',
        totalQuantity: 10,
      );

      final id = await service.createGatepass(gatepass);

      expect(id, greaterThan(0));

      final maps = await db.query('gatepass', where: 'id = ?', whereArgs: [id]);
      expect(maps.first['gatepass_number'], 'GP-001');
      expect(maps.first['status'], 'DRAFT');
    });

    test('getGatepass returns gatepass by id', () async {
      await db.insert('gatepass', {
        'gatepass_number': 'GP-001',
        'gatepass_type_id': 1,
        'status': 'DRAFT',
        'requested_date': DateTime.now().millisecondsSinceEpoch,
      });

      final gatepass = await service.getGatepass(1);

      expect(gatepass, isNotNull);
      expect(gatepass!.gatepassNumber, 'GP-001');
    });

    test('getGatepassByNumber returns gatepass by number', () async {
      await db.insert('gatepass', {
        'gatepass_number': 'GP-001',
        'gatepass_type_id': 1,
        'status': 'DRAFT',
        'requested_date': DateTime.now().millisecondsSinceEpoch,
      });

      final gatepass = await service.getGatepassByNumber('GP-001');

      expect(gatepass, isNotNull);
      expect(gatepass!.gatepassNumber, 'GP-001');
    });

    test('getGatepasses returns list filtered by status', () async {
      await db.insert('gatepass', {
        'gatepass_number': 'GP-001',
        'gatepass_type_id': 1,
        'status': 'PENDING',
        'requested_date': DateTime.now().millisecondsSinceEpoch,
      });
      await db.insert('gatepass', {
        'gatepass_number': 'GP-002',
        'gatepass_type_id': 1,
        'status': 'COMPLETED',
        'requested_date': DateTime.now().millisecondsSinceEpoch,
      });

      final pending = await service.getGatepasses(status: 'PENDING');
      final completed = await service.getGatepasses(status: 'COMPLETED');

      expect(pending.length, 1);
      expect(pending.first.gatepassNumber, 'GP-001');
      expect(completed.length, 1);
      expect(completed.first.gatepassNumber, 'GP-002');
    });

    test('updateGatepassStatus changes gatepass status', () async {
      await db.insert('gatepass', {
        'gatepass_number': 'GP-001',
        'gatepass_type_id': 1,
        'status': 'DRAFT',
        'requested_date': DateTime.now().millisecondsSinceEpoch,
      });

      await service.updateGatepassStatus(1, 'SUBMITTED');

      final maps = await db.query('gatepass', where: 'id = ?', whereArgs: [1]);
      expect(maps.first['status'], 'SUBMITTED');
    });

    test('approveGatepass sets status to APPROVED', () async {
      await db.insert('gatepass', {
        'gatepass_number': 'GP-001',
        'gatepass_type_id': 1,
        'status': 'SUBMITTED',
        'requested_date': DateTime.now().millisecondsSinceEpoch,
      });

      await service.approveGatepass(1, 1);

      final maps = await db.query('gatepass', where: 'id = ?', whereArgs: [1]);
      expect(maps.first['status'], 'APPROVED');
      expect(maps.first['approved_by'], 1);
    });

    test('completeGatepass sets status to COMPLETED', () async {
      await db.insert('gatepass', {
        'gatepass_number': 'GP-001',
        'gatepass_type_id': 1,
        'status': 'ACTIVE',
        'requested_date': DateTime.now().millisecondsSinceEpoch,
      });

      await service.completeGatepass(1, 1, notes: 'Shipment delivered');

      final maps = await db.query('gatepass', where: 'id = ?', whereArgs: [1]);
      expect(maps.first['status'], 'COMPLETED');
      expect(maps.first['completed_by'], 1);
    });

    test('cancelGatepass sets status to CANCELLED', () async {
      await db.insert('gatepass', {
        'gatepass_number': 'GP-001',
        'gatepass_type_id': 1,
        'status': 'PENDING',
        'requested_date': DateTime.now().millisecondsSinceEpoch,
      });

      await service.updateGatepassStatus(1, 'CANCELLED');

      final maps = await db.query('gatepass', where: 'id = ?', whereArgs: [1]);
      expect(maps.first['status'], 'CANCELLED');
    });
  });

  group('Barcode Definitions', () {
    test('createBarcodeDefinition inserts a barcode definition', () async {
      final def = BarcodeDefinition(
        code: 'INV',
        name: 'Inventory Barcode',
        symbology: 'CODE128',
        prefix: 'INV-',
        suffix: '',
        includeText: 1,
      );

      final id = await service.createBarcodeDefinition(def);

      expect(id, greaterThan(0));

      final maps = await db.query('barcode_definitions', where: 'id = ?', whereArgs: [id]);
      expect(maps.first['code'], 'INV');
      expect(maps.first['name'], 'Inventory Barcode');
    });

    test('getBarcodeDefinitions returns active definitions', () async {
      await db.insert('barcode_definitions', {
        'code': 'INV',
        'name': 'Inventory Barcode',
        'symbology': 'CODE128',
        'is_active': 1,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

      final defs = await service.getBarcodeDefinitions(activeOnly: true);

      expect(defs.length, 1);
      expect(defs.first.code, 'INV');
    });
  });

  group('Barcodes', () {
    test('createBarcode inserts a barcode', () async {
      final barcode = Barcode(
        barcodeValue: 'BARCODE123',
        barcodeTypeId: 1,
        entityType: 'inventory_item',
        entityId: 1,
      );

      final id = await service.createBarcode(barcode);

      expect(id, greaterThan(0));

      final maps = await db.query('barcodes', where: 'id = ?', whereArgs: [id]);
      expect(maps.first['barcode_value'], 'BARCODE123');
      expect(maps.first['status'], 'ACTIVE');
    });

    test('getBarcodeByValue returns barcode by value', () async {
      await db.insert('barcodes', {
        'barcode_value': 'BARCODE123',
        'barcode_type_id': 1,
        'entity_type': 'inventory_item',
        'entity_id': 1,
        'status': 'ACTIVE',
      });

      final barcode = await service.getBarcodeByValue('BARCODE123');

      expect(barcode, isNotNull);
      expect(barcode!.barcodeValue, 'BARCODE123');
    });

    test('getBarcodeByEntity returns barcode by entity', () async {
      await db.insert('barcodes', {
        'barcode_value': 'BARCODE123',
        'barcode_type_id': 1,
        'entity_type': 'inventory_item',
        'entity_id': 1,
        'status': 'ACTIVE',
      });

      final barcode = await service.getBarcodeByEntity('inventory_item', 1);

      expect(barcode, isNotNull);
      expect(barcode!.barcodeValue, 'BARCODE123');
    });
  });

  group('Barcode Scans', () {
    test('logBarcodeScan records a barcode scan', () async {
      final scan = BarcodeScan(
        barcodeValue: 'BARCODE123',
        entityType: 'inventory_item',
        entityId: 1,
        scanType: 'RECEIVING',
        locationId: 1,
        scannedBy: 1,
        deviceId: 'CAMERA-001',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );

      final id = await service.logBarcodeScan(scan);

      expect(id, greaterThan(0));

      final maps = await db.query('barcode_scans', where: 'id = ?', whereArgs: [id]);
      expect(maps.first['barcode_value'], 'BARCODE123');
      expect(maps.first['status'], 'SUCCESS');
    });

    test('getBarcodeScans returns scans filtered by criteria', () async {
      await db.insert('barcode_scans', {
        'barcode_value': 'BAR001',
        'scan_type': 'RECEIVING',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'status': 'SUCCESS',
      });
      await db.insert('barcode_scans', {
        'barcode_value': 'BAR002',
        'scan_type': 'DISPATCH',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'status': 'SUCCESS',
      });

      final receivingScans = await service.getBarcodeScans(scanType: 'RECEIVING');
      final dispatchScans = await service.getBarcodeScans(scanType: 'DISPATCH');

      expect(receivingScans.length, 1);
      expect(dispatchScans.length, 1);
    });
  });

  group('Batch Scan Sessions', () {
    test('createBatchScanSession creates a new session', () async {
      final session = BatchScanSession(
        sessionNumber: 'BATCH-001',
        sessionType: 'RECEIVING',
        totalExpected: 100,
        startedAt: DateTime.now().millisecondsSinceEpoch,
      );

      final id = await service.createBatchScanSession(session);

      expect(id, greaterThan(0));

      final maps = await db.query('batch_scan_sessions', where: 'id = ?', whereArgs: [id]);
      expect(maps.first['session_number'], 'BATCH-001');
      expect(maps.first['status'], 'IN_PROGRESS');
    });

    test('getBatchScanSession returns session by id', () async {
      await db.insert('batch_scan_sessions', {
        'session_number': 'BATCH-001',
        'session_type': 'RECEIVING',
        'status': 'IN_PROGRESS',
        'started_at': DateTime.now().millisecondsSinceEpoch,
      });

      final session = await service.getBatchScanSession(1);

      expect(session, isNotNull);
      expect(session!.sessionNumber, 'BATCH-001');
    });

    test('addBatchScanItem adds item to session', () async {
      final sessionId = await service.createBatchScanSession(
        BatchScanSession(
          sessionNumber: 'BATCH-001',
          sessionType: 'RECEIVING',
          startedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      final item = BatchScanItem(
        sessionId: sessionId,
        barcodeValue: 'BARCODE001',
        expectedQuantity: 10,
      );

      final itemId = await service.addBatchScanItem(item);

      expect(itemId, greaterThan(0));

      final items = await db.query('batch_scan_items', where: 'session_id = ?', whereArgs: [sessionId]);
      expect(items.length, 1);
      expect(items.first['barcode_value'], 'BARCODE001');
    });

    test('updateBatchScanItem updates item status', () async {
      final sessionId = await service.createBatchScanSession(
        BatchScanSession(
          sessionNumber: 'BATCH-001',
          sessionType: 'RECEIVING',
          startedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      final itemId = await db.insert('batch_scan_items', {
        'session_id': sessionId,
        'barcode_value': 'BARCODE001',
        'expected_quantity': 10,
        'status': 'PENDING',
      });

      final item = BatchScanItem(
        id: itemId,
        sessionId: sessionId,
        barcodeValue: 'BARCODE001',
        expectedQuantity: 10,
        scannedQuantity: 10,
        status: 'VERIFIED',
      );

      await service.updateBatchScanItem(item);

      final maps = await db.query('batch_scan_items', where: 'id = ?', whereArgs: [itemId]);
      expect(maps.first['status'], 'VERIFIED');
    });

    test('getBatchScanItems returns items for session', () async {
      final sessionId = await service.createBatchScanSession(
        BatchScanSession(
          sessionNumber: 'BATCH-001',
          sessionType: 'RECEIVING',
          startedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      await db.insert('batch_scan_items', {
        'session_id': sessionId,
        'barcode_value': 'BAR001',
        'expected_quantity': 10,
        'status': 'VERIFIED',
      });

      final items = await service.getBatchScanItems(sessionId);

      expect(items.length, 1);
    });

    test('updateBatchScanSession sets status to COMPLETED', () async {
      final sessionId = await service.createBatchScanSession(
        BatchScanSession(
          sessionNumber: 'BATCH-001',
          sessionType: 'RECEIVING',
          startedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      await service.updateBatchScanSession(
        BatchScanSession(
          id: sessionId,
          sessionNumber: 'BATCH-001',
          sessionType: 'RECEIVING',
          status: 'COMPLETED',
          completedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      final maps = await db.query('batch_scan_sessions', where: 'id = ?', whereArgs: [sessionId]);
      expect(maps.first['status'], 'COMPLETED');
    });
  });

  group('Label Print Jobs', () {
    test('createLabelPrintJob creates a print job', () async {
      final defId = await db.insert('barcode_definitions', {
        'code': 'INV',
        'name': 'Inventory Label',
        'symbology': 'CODE128',
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

      final job = LabelPrintJob(
        jobNumber: 'JOB-001',
        barcodeDefinitionId: defId,
        entityType: 'inventory_item',
        copies: 2,
      );

      final id = await service.createLabelPrintJob(job);

      expect(id, greaterThan(0));

      final maps = await db.query('label_print_jobs', where: 'id = ?', whereArgs: [id]);
      expect(maps.first['job_number'], 'JOB-001');
      expect(maps.first['copies'], 2);
      expect(maps.first['status'], 'QUEUED');
    });

    test('getLabelPrintJobs returns jobs filtered by status', () async {
      await db.insert('label_print_jobs', {
        'job_number': 'JOB-001',
        'barcode_definition_id': 1,
        'entity_type': 'inventory_item',
        'status': 'QUEUED',
        'requested_at': DateTime.now().millisecondsSinceEpoch,
      });
      await db.insert('label_print_jobs', {
        'job_number': 'JOB-002',
        'barcode_definition_id': 1,
        'entity_type': 'inventory_item',
        'status': 'COMPLETED',
        'requested_at': DateTime.now().millisecondsSinceEpoch,
      });

      final queued = await service.getLabelPrintJobs(status: 'QUEUED');
      final completed = await service.getLabelPrintJobs(status: 'COMPLETED');

      expect(queued.length, 1);
      expect(completed.length, 1);
    });

    test('updateLabelPrintJobStatus changes job status', () async {
      final jobId = await db.insert('label_print_jobs', {
        'job_number': 'JOB-001',
        'barcode_definition_id': 1,
        'entity_type': 'inventory_item',
        'status': 'QUEUED',
        'requested_at': DateTime.now().millisecondsSinceEpoch,
      });

      await service.updateLabelPrintJobStatus(jobId, 'PRINTING');

      final maps = await db.query('label_print_jobs', where: 'id = ?', whereArgs: [jobId]);
      expect(maps.first['status'], 'PRINTING');
      expect(maps.first['started_at'], greaterThan(0));
    });

    test('cancelLabelPrintJob sets job status to CANCELLED', () async {
      final jobId = await db.insert('label_print_jobs', {
        'job_number': 'JOB-001',
        'barcode_definition_id': 1,
        'entity_type': 'inventory_item',
        'status': 'QUEUED',
        'requested_at': DateTime.now().millisecondsSinceEpoch,
      });

      await service.updateLabelPrintJobStatus(jobId, 'CANCELLED');

      final maps = await db.query('label_print_jobs', where: 'id = ?', whereArgs: [jobId]);
      expect(maps.first['status'], 'CANCELLED');
    });
  });

  group('Printer Configs', () {
    test('getPrinterConfigs returns active printer configs', () async {
      await db.insert('printer_configs', {
        'name': 'Zebra ZP 450',
        'printer_type': 'ZPL',
        'ip_address': '192.168.1.100',
        'port': 9100,
        'is_active': 1,
        'is_default': 1,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

      final configs = await service.getPrinterConfigs(activeOnly: true);

      expect(configs.length, 1);
      expect(configs.first.name, 'Zebra ZP 450');
      expect(configs.first.printerType, 'ZPL');
    });

    test('createPrinterConfig inserts a printer config', () async {
      final config = PrinterConfig(
        name: 'New Printer',
        printerType: 'ZPL',
        ipAddress: '192.168.1.200',
        port: 9100,
      );

      final id = await service.createPrinterConfig(config);

      expect(id, greaterThan(0));

      final maps = await db.query('printer_configs', where: 'id = ?', whereArgs: [id]);
      expect(maps.first['name'], 'New Printer');
      expect(maps.first['printer_type'], 'ZPL');
    });

    test('getDefaultPrinter returns default printer', () async {
      await db.insert('printer_configs', {
        'name': 'Default Printer',
        'printer_type': 'ZPL',
        'is_active': 1,
        'is_default': 1,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

      final printer = await service.getDefaultPrinter();

      expect(printer, isNotNull);
      expect(printer!.name, 'Default Printer');
    });
  });
}