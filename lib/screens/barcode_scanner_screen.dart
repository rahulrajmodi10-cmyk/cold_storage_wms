// lib/screens/barcode_scanner_screen.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/barcode_definition_service.dart';
import '../services/barcode_service.dart';
import '../services/barcode_scan_service.dart';
import '../services/batch_scan_session_service.dart';
import '../services/batch_scan_item_service.dart';
import '../services/label_print_service.dart';
import '../services/printer_config_service.dart';
import '../services/inventory_service.dart';
import '../services/gatepass_service.dart';
import '../services/dispatch_service.dart';
import '../services/picking_service.dart';
import '../models/gatepass_barcode_models.dart';
import '../models/inventory_item.dart';
import 'dart:io';
import '../services/bluetooth_print_service.dart';
import '../utils/bluetooth_printer_dialog.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
class BarcodeScannerScreen extends StatefulWidget {
  final BarcodeDefinitionService barcodeDefinitionService;
  final BarcodeService barcodeService;
  final BarcodeScanService barcodeScanService;
  final BatchScanSessionService batchScanSessionService;
  final BatchScanItemService batchScanItemService;
  final LabelPrintJobService labelPrintJobService;
  final PrinterConfigService printerConfigService;
  final InventoryService? inventoryService;
  final GatepassService? gatepassService;
  final DispatchService? dispatchService;
  final PickingService? pickingService;
  final int userId;

  const BarcodeScannerScreen({
    super.key,
    required this.barcodeDefinitionService,
    required this.barcodeService,
    required this.barcodeScanService,
    required this.batchScanSessionService,
    required this.batchScanItemService,
    required this.labelPrintJobService,
    required this.printerConfigService,
    this.inventoryService,
    this.gatepassService,
    this.dispatchService,
    this.pickingService,
    this.userId = 1,
  });

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<BarcodeDefinition> _definitions = [];
  List<BatchScanSession> _batchSessions = [];
  List<LabelPrintJob> _printJobs = [];
  List<PrinterConfig> _printers = [];
  bool _loading = true;

  // Single scan
  BarcodeScan? _lastScanResult;
  String _scanType = 'RECEIVING';
  int? _scanLocationId;
  InventoryItem? _lastItem;
  Gatepass? _lastGatepass;

  // Batch scan
  BatchScanSession? _activeBatchSession;
  final List<BatchScanItem> _batchItems = [];
  String _batchSessionType = 'RECEIVING';
  int? _batchReferenceId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final results = await Future.wait([
      widget.barcodeDefinitionService.getBarcodeDefinitions(),
      widget.batchScanSessionService.getBatchScanSessions(),
      widget.labelPrintJobService.getLabelPrintJobs(),
      widget.printerConfigService.getPrinterConfigs(),
    ]);
    setState(() {
      _definitions = results[0] as List<BarcodeDefinition>;
      _batchSessions = results[1] as List<BatchScanSession>;
      _printJobs = results[2] as List<LabelPrintJob>;
      _printers = results[3] as List<PrinterConfig>;
      _loading = false;
    });
  }



  Future<void> _quickItemAction(String action) async {
    final item = _lastItem;
    if (item == null || item.id == null) return;
    final qtyController = TextEditingController(text: '1');
    final recipientController = TextEditingController(text: 'Customer');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(action == 'pick' ? 'Create Pick Request' : 'Create Dispatch Gatepass'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Item: ${item.sku} (${item.name})'),
            TextField(controller: qtyController, decoration: const InputDecoration(labelText: 'Quantity'), keyboardType: TextInputType.number),
            if (action == 'dispatch')
              TextField(controller: recipientController, decoration: const InputDecoration(labelText: 'Recipient')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (ok != true) return;
    final qty = int.tryParse(qtyController.text.trim()) ?? 0;
    if (qty <= 0) return;
    try {
      final itemId = item.id!;
      if (action == 'pick') {
        if (widget.pickingService == null) throw StateError('Picking service unavailable');
        final id = await widget.pickingService!.createPickRequest(
          itemId: itemId,
          quantity: qty,
          operatorId: widget.userId,
          userId: widget.userId,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pick request created (ID: $id) for ${item.sku}')));
      } else {
        if (widget.dispatchService == null) throw StateError('Dispatch service unavailable');
        final id = await widget.dispatchService!.createDispatchGatepass(
          itemId: itemId,
          quantity: qty,
          operatorId: widget.userId,
          recipient: recipientController.text.trim().isEmpty ? 'Customer' : recipientController.text.trim(),
          userId: widget.userId,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Dispatch gatepass created (ID: $id) for ${item.sku}')));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Action failed: $e')));
    }
  }
  Future<void> _quickGatepassAction(String action) async {
    final gp = _lastGatepass;
    if (gp?.id == null || widget.gatepassService == null) return;
    try {
      if (action == 'activate') {
        await widget.gatepassService!.activateGatepass(gp!.id!, widget.userId);
      } else if (action == 'complete') {
        await widget.gatepassService!.completeGatepass(gp!.id!, widget.userId, notes: 'Completed via barcode scan');
      }
      final refreshed = await widget.gatepassService!.getGatepass(gp!.id!);
      if (!mounted) return;
      setState(() => _lastGatepass = refreshed ?? gp);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gatepass ${gp.gatepassNumber} updated')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Action failed: $e')));
    }
  }
  Future<void> _simulateScan(String value) async {
    // In real app, this would use mobile_scanner or similar package
    final barcode = await widget.barcodeService.getBarcodeByValue(value);
    InventoryItem? item;
    Gatepass? gatepass;

    if (barcode != null) {
      if (barcode.entityType == 'INVENTORY_ITEM' && widget.inventoryService != null) {
        item = await widget.inventoryService!.getItemById(barcode.entityId);
      } else if (barcode.entityType == 'GATEPASS' && widget.gatepassService != null) {
        gatepass = await widget.gatepassService!.getGatepass(barcode.entityId);
      }
    }

    final scan = BarcodeScan(
      barcodeValue: value,
      barcodeId: barcode?.id,
      entityType: barcode?.entityType,
      entityId: barcode?.entityId,
      scanType: _scanType,
      locationId: _scanLocationId,
      scannedBy: 1,
      deviceId: 'mobile_scanner_001',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: barcode != null ? 'SUCCESS' : 'NOT_FOUND',
    );

    await widget.barcodeScanService.logBarcodeScan(scan);
    if (!mounted) return;

    setState(() {
      _lastScanResult = scan;
      _lastItem = item;
      _lastGatepass = gatepass;
    });

    if (barcode != null) {
      final label = item != null
          ? 'Item ${item.sku} (${item.name})'
          : gatepass != null
              ? 'Gatepass ${gatepass.gatepassNumber}'
              : '${barcode.entityType} #${barcode.entityId}';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Scanned: $label')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Barcode not found in system'), backgroundColor: Colors.orange),
      );
    }
  }

  Future<void> _startBatchSession() async {
    final session = BatchScanSession(
      sessionNumber: 'BATCH-${DateTime.now().millisecondsSinceEpoch}',
      sessionType: _batchSessionType,
      referenceId: _batchReferenceId,
      locationId: _scanLocationId,
      operatorId: 1,
      totalExpected: 0, // Will be updated as items are added
    );

    final id = await widget.batchScanSessionService.createBatchScanSession(session);
    final created = await widget.batchScanSessionService.getBatchScanSession(id);
    setState(() => _activeBatchSession = created);
  }

  Future<void> _addToBatchScan(String value) async {
    if (_activeBatchSession == null) return;

    final barcode = await widget.barcodeService.getBarcodeByValue(value);
    final item = BatchScanItem(
      sessionId: _activeBatchSession!.id!,
      barcodeValue: value,
      barcodeId: barcode?.id,
      itemId: barcode?.entityId,
      expectedQuantity: 1,
      status: barcode != null ? 'SCANNED' : 'EXCEPTION',
      mismatchReason: barcode == null ? 'NOT_FOUND' : null,
      scannedAt: DateTime.now().millisecondsSinceEpoch,
    );

    await widget.batchScanItemService.addBatchScanItem(item);

    setState(() {
      _batchItems.add(item);
      _activeBatchSession = BatchScanSession(
        id: _activeBatchSession!.id,
        sessionNumber: _activeBatchSession!.sessionNumber,
        sessionType: _activeBatchSession!.sessionType,
        referenceType: _activeBatchSession!.referenceType,
        referenceId: _activeBatchSession!.referenceId,
        locationId: _activeBatchSession!.locationId,
        operatorId: _activeBatchSession!.operatorId,
        status: _activeBatchSession!.status,
        totalExpected: _activeBatchSession!.totalExpected,
        totalScanned: _activeBatchSession!.totalScanned + 1,
        totalMatched: _activeBatchSession!.totalMatched + (barcode != null ? 1 : 0),
        totalMismatched: _activeBatchSession!.totalMismatched + (barcode == null ? 1 : 0),
        startedAt: _activeBatchSession!.startedAt,
        completedAt: _activeBatchSession!.completedAt,
        notes: _activeBatchSession!.notes,
      );
    });
  }

  Future<void> _completeBatchSession() async {
    if (_activeBatchSession == null) return;

    await widget.batchScanSessionService.updateBatchScanSession(BatchScanSession(
      id: _activeBatchSession!.id,
      sessionNumber: _activeBatchSession!.sessionNumber,
      sessionType: _activeBatchSession!.sessionType,
      referenceType: _activeBatchSession!.referenceType,
      referenceId: _activeBatchSession!.referenceId,
      locationId: _activeBatchSession!.locationId,
      operatorId: _activeBatchSession!.operatorId,
      status: 'COMPLETED',
      totalExpected: _activeBatchSession!.totalExpected,
      totalScanned: _activeBatchSession!.totalScanned,
      totalMatched: _activeBatchSession!.totalMatched,
      totalMismatched: _activeBatchSession!.totalMismatched,
      startedAt: _activeBatchSession!.startedAt,
      completedAt: DateTime.now().millisecondsSinceEpoch,
      notes: _activeBatchSession!.notes,
    ));

    setState(() => _activeBatchSession = null);
    _batchItems.clear();
    _loadData();
  }

  Future<void> _testWifiPrinter() async {
    final printers = await widget.printerConfigService.getPrinterConfigs(activeOnly: false);
    PrinterConfig? printer;
    for (final p in printers) {
      if (p.connectionType == 'NETWORK' && (p.ipAddress ?? '').isNotEmpty) { printer = p; break; }
    }
    printer ??= printers.isNotEmpty ? printers.first : null;
    final ip = printer?.ipAddress;
    final port = printer?.port ?? 9100;
    if (ip == null || ip.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No Wi‑Fi printer configured. Add it in Settings.')));
      return;
    }
    try {
      final socket = await Socket.connect(ip, port, timeout: const Duration(seconds: 4));
      socket.add([0x1B, 0x40]);
      socket.add('Cold Storage WMS\nLabel/Receipt test\n\n'.codeUnits);
      await socket.flush();
      await socket.close();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Test print sent to $ip:$port')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Wi‑Fi print failed: $e')));
    }
  }

  Future<void> _bluetoothPrintLabel() async {
    try {
      final item = _lastItem;
      final code = item?.sku ?? _lastScanResult?.barcodeValue ?? '';
      if (code.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Scan an item/barcode first (then tap Bluetooth Label).')));
        return;
      }
      final bt = BluetoothPrintService();
      final device = await BluetoothPrinterDialog.pickAndConnect(context, bt);
      if (device == null) return;
      final bytes = await bt.buildBarcodeLabel(
        sku: item?.sku ?? code,
        name: item?.name ?? 'Inventory Item',
        batch: null,
        location: item?.locationId?.toString(),
        qty: item != null ? '${item.quantity} ${item.unit}' : null,
        barcodeData: code,
        paper: PaperSize.mm58,
      );
      await bt.printBytes(bytes);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Barcode label printed to ${device.name}')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Bluetooth print failed: $e')));
    }
  }

  Future<void> _createPrintJob() async {
    // Show dialog to select definition and entities
    showDialog(
      context: context,
      builder: (context) => _PrintJobDialog(
        definitions: _definitions,
        printers: _printers,
        labelPrintJobService: widget.labelPrintJobService,
        onCreated: _loadData,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Barcode Scanner'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Scan', icon: Icon(Icons.qr_code_scanner)),
            Tab(text: 'Batch', icon: Icon(Icons.inventory_2)),
            Tab(text: 'Print Labels', icon: Icon(Icons.print)),
            Tab(text: 'History', icon: Icon(Icons.history)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildSingleScanTab(),
                _buildBatchScanTab(),
                _buildPrintLabelsTab(),
                _buildHistoryTab(),
              ],
            ),
    );
  }

  Widget _buildSingleScanTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Scan Area
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Text('Scan Barcode / QR Code', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    height: 200,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.qr_code_scanner, size: 64, color: Colors.grey),
                          SizedBox(height: 16),
                          Text('Camera Preview Area', style: TextStyle(color: Colors.grey)),
                          SizedBox(height: 8),
                          Text('Use mobile_scanner package', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Simulated scan input for demo
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Enter Barcode Value (Demo)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.input),
                    ),
                    onFieldSubmitted: _simulateScan,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _scanType,
                    decoration: const InputDecoration(labelText: 'Scan Type', border: OutlineInputBorder()),
                    items: ['RECEIVING', 'PICKING', 'PACKING', 'DISPATCH', 'TRANSFER', 'CYCLE_COUNT', 'GATEPASS_VERIFY']
                        .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                    onChanged: (v) => setState(() => _scanType = v!),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Last Scan Result
          if (_lastScanResult != null)
            Card(
              color: _lastScanResult!.status == 'SUCCESS' ? Colors.green.withValues(alpha: 0.1) : Colors.orange.withValues(alpha: 0.1),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _lastScanResult!.status == 'SUCCESS' ? Icons.check_circle : Icons.warning,
                          color: _lastScanResult!.status == 'SUCCESS' ? Colors.green : Colors.orange,
                        ),
                        const SizedBox(width: 8),
                        const Text('Last Scan Result', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildDetailRow('Barcode', _lastScanResult!.barcodeValue),
                    _buildDetailRow('Status', _lastScanResult!.status),
                    if (_lastScanResult!.entityType != null)
                      _buildDetailRow('Entity Type', _lastScanResult!.entityType!),
                    if (_lastScanResult!.entityId != null)
                      _buildDetailRow('Entity ID', _lastScanResult!.entityId.toString()),
                    _buildDetailRow('Scan Type', _lastScanResult!.scanType ?? 'N/A'),
                    _buildDetailRow('Time', DateFormat('HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch(_lastScanResult!.timestamp))),
                    if (_lastItem != null) ...[
                      const Divider(height: 20),
                      const Text('Linked Inventory Item', style: TextStyle(fontWeight: FontWeight.bold)),
                      _buildDetailRow('SKU', _lastItem!.sku),
                      _buildDetailRow('Name', _lastItem!.name),
                      _buildDetailRow('Qty', '${_lastItem!.quantity} ${_lastItem!.unit}'),
                      _buildDetailRow('Status', _lastItem!.status),
                      _buildDetailRow('Location', _lastItem!.locationId?.toString() ?? 'N/A'),
                    ],
                    if (_lastGatepass != null) ...[
                      const Divider(height: 20),
                      const Text('Linked Gatepass', style: TextStyle(fontWeight: FontWeight.bold)),
                      _buildDetailRow('Number', _lastGatepass!.gatepassNumber),
                      _buildDetailRow('Status', _lastGatepass!.status),
                      _buildDetailRow('Vehicle', _lastGatepass!.vehicleNumber ?? 'N/A'),
                      _buildDetailRow('Driver', _lastGatepass!.driverName ?? 'N/A'),
                    ],
                    if (_lastItem != null || _lastGatepass != null) ...[
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        if (_lastGatepass != null && widget.gatepassService != null && _lastGatepass!.status == 'APPROVED')
                          ElevatedButton.icon(
                            icon: const Icon(Icons.login),
                            label: const Text('Mark Entry'),
                            onPressed: () => _quickGatepassAction('activate'),
                          ),
                        if (_lastGatepass != null && widget.gatepassService != null && (_lastGatepass!.status == 'ACTIVE' || _lastGatepass!.status == 'APPROVED'))
                          ElevatedButton.icon(
                            icon: const Icon(Icons.logout),
                            label: const Text('Complete/Exit'),
                            onPressed: () => _quickGatepassAction('complete'),
                          ),
                        if (_lastItem != null) ...[
                          OutlinedButton.icon(
                            icon: const Icon(Icons.playlist_add),
                            label: const Text('Pick Request'),
                            onPressed: () => _quickItemAction('pick'),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.local_shipping),
                            label: const Text('Dispatch Gatepass'),
                            onPressed: () => _quickItemAction('dispatch'),
                          ),
                        ],
                      ]),
                    ],
                  ],
                ),
              ),
            ),

          const SizedBox(height: 24),

          // Quick Actions
          const Text('Quick Actions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _buildActionButton('Generate Barcode', Icons.add, () {}),
              _buildActionButton('Print Labels', Icons.print, _createPrintJob),
              _buildActionButton('Test Wi‑Fi Printer', Icons.wifi_tethering, _testWifiPrinter),
              _buildActionButton('Bluetooth Label', Icons.bluetooth, _bluetoothPrintLabel),
              _buildActionButton('View Definitions', Icons.list, () {}),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBatchScanTab() {
    return Column(
      children: [
        if (_activeBatchSession == null) ...[
          // Start new batch session
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Start New Batch Scan Session', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: _batchSessionType,
                    decoration: const InputDecoration(labelText: 'Session Type', border: OutlineInputBorder()),
                    items: ['RECEIVING', 'DISPATCH', 'TRANSFER', 'INVENTORY', 'GATEPASS']
                        .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                    onChanged: (v) => setState(() => _batchSessionType = v!),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    decoration: const InputDecoration(labelText: 'Reference ID (Gatepass/Shipment ID)', border: OutlineInputBorder()),
                    keyboardType: TextInputType.number,
                    onChanged: (v) => _batchReferenceId = int.tryParse(v),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Start Batch Session'),
                      onPressed: _startBatchSession,
                      style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          // Active batch session
          Card(
            margin: const EdgeInsets.all(16),
            color: Colors.blue.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Active Session: ${_activeBatchSession!.sessionNumber}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text('Type: ${_activeBatchSession!.sessionType} | Scanned: ${_activeBatchSession!.totalScanned} | Matched: ${_activeBatchSession!.totalMatched} | Mismatched: ${_activeBatchSession!.totalMismatched}'),
                        ],
                      ),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.check),
                        label: const Text('Complete'),
                        onPressed: _completeBatchSession,
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Scan input for batch
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Scan Barcode',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.qr_code_scanner),
                    ),
                    onFieldSubmitted: _addToBatchScan,
                    autofocus: true,
                  ),
                  const SizedBox(height: 16),
                  // Scanned items list
                  const Text('Scanned Items', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _batchItems.length,
                      itemBuilder: (context, index) {
                        final item = _batchItems[index];
                        return ListTile(
                          leading: Icon(
                            item.matched == 1 ? Icons.check_circle : Icons.error,
                            color: item.matched == 1 ? Colors.green : Colors.red,
                          ),
                          title: Text(item.barcodeValue ?? 'N/A'),
                          subtitle: Text('Expected: ${item.expectedQuantity} | Scanned: ${item.scannedQuantity}'),
                          trailing: Chip(
                            label: Text(item.status, style: const TextStyle(fontSize: 10, color: Colors.white)),
                            backgroundColor: item.matched == 1 ? Colors.green : Colors.red,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        // Past sessions
        Expanded(
          child: Card(
            margin: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Recent Batch Sessions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: _batchSessions.length,
                    itemBuilder: (context, index) {
                      final s = _batchSessions[index];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: _getBatchStatusColor(s.status).withValues(alpha: 0.2),
                          child: Icon(Icons.inventory_2, color: _getBatchStatusColor(s.status)),
                        ),
                        title: Text(s.sessionNumber, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${s.sessionType} | Scanned: ${s.totalScanned}/${s.totalExpected} | ${DateFormat('MMM dd, HH:mm').format(DateTime.fromMillisecondsSinceEpoch(s.startedAt ?? 0))}'),
                        trailing: Chip(
                          label: Text(s.status, style: const TextStyle(fontSize: 10, color: Colors.white)),
                          backgroundColor: _getBatchStatusColor(s.status),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPrintLabelsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Label Printing', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('New Print Job'),
                onPressed: _createPrintJob,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _printJobs.length,
            itemBuilder: (context, index) {
              final job = _printJobs[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: _getPrintJobStatusColor(job.status).withValues(alpha: 0.2),
                    child: Icon(Icons.print, color: _getPrintJobStatusColor(job.status)),
                  ),
                  title: Text(job.jobNumber, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Type: ${job.entityType} | Copies: ${job.copies} | Printer: ${job.printerName ?? 'Default'}'),
                      Text('Printed: ${job.printedCount} | Failed: ${job.failedCount}'),
                    ],
                  ),
                  trailing: Chip(
                    label: Text(job.status, style: const TextStyle(fontSize: 10, color: Colors.white)),
                    backgroundColor: _getPrintJobStatusColor(job.status),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: DropdownButtonFormField<String>(
            value: _scanType,
            decoration: const InputDecoration(labelText: 'Filter by Scan Type', border: OutlineInputBorder()),
            items: ['ALL', 'RECEIVING', 'PICKING', 'PACKING', 'DISPATCH', 'TRANSFER', 'CYCLE_COUNT', 'GATEPASS_VERIFY']
                .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
            onChanged: (v) => setState(() => _scanType = v!),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<BarcodeScan>>(
            future: widget.barcodeScanService.getBarcodeScans(
              scanType: _scanType == 'ALL' ? null : _scanType,
              fromDate: DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch,
              toDate: DateTime.now().millisecondsSinceEpoch,
            ),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final scans = snapshot.data!;
              return ListView.builder(
                itemCount: scans.length,
                itemBuilder: (context, index) {
                  final scan = scans[index];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: scan.status == 'SUCCESS' ? Colors.green.withValues(alpha: 0.2) : Colors.red.withValues(alpha: 0.2),
                      child: Icon(Icons.qr_code, color: scan.status == 'SUCCESS' ? Colors.green : Colors.red),
                    ),
                    title: Text(scan.barcodeValue, style: const TextStyle(fontWeight: FontWeight.w600, fontFamily: 'monospace')),
                    subtitle: Text('${scan.entityType ?? 'N/A'} | ${scan.scanType ?? 'N/A'} | ${DateFormat('MMM dd, HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch(scan.timestamp))}'),
                    trailing: Chip(
                      label: Text(scan.status, style: const TextStyle(fontSize: 10, color: Colors.white)),
                      backgroundColor: scan.status == 'SUCCESS' ? Colors.green : Colors.red,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton(String label, IconData icon, VoidCallback onPressed) {
    return ElevatedButton.icon(
      icon: Icon(icon),
      label: Text(label),
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 100, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w500, color: Colors.grey))),
          Expanded(child: Text(value, style: const TextStyle(fontFamily: 'monospace'))),
        ],
      ),
    );
  }

  Color _getBatchStatusColor(String status) {
    switch (status) {
      case 'COMPLETED': return Colors.green;
      case 'IN_PROGRESS': return Colors.blue;
      case 'CANCELLED': return Colors.red;
      default: return Colors.grey;
    }
  }

  Color _getPrintJobStatusColor(String status) {
    switch (status) {
      case 'COMPLETED': return Colors.green;
      case 'PRINTING': return Colors.blue;
      case 'QUEUED': return Colors.orange;
      case 'FAILED': return Colors.red;
      case 'CANCELLED': return Colors.grey;
      default: return Colors.grey;
    }
  }
}

class _PrintJobDialog extends StatefulWidget {
  final List<BarcodeDefinition> definitions;
  final List<PrinterConfig> printers;
  final LabelPrintJobService labelPrintJobService;
  final VoidCallback onCreated;

  const _PrintJobDialog({
    required this.definitions,
    required this.printers,
    required this.labelPrintJobService,
    required this.onCreated,
  });

  @override
  State<_PrintJobDialog> createState() => _PrintJobDialogState();
}

class _PrintJobDialogState extends State<_PrintJobDialog> {
  BarcodeDefinition? _selectedDefinition;
  String _entityType = 'ITEM';
  String _entityIds = '[]'; // JSON array
  int _copies = 1;
  PrinterConfig? _selectedPrinter;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create Print Job'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<BarcodeDefinition>(
              value: _selectedDefinition,
              decoration: const InputDecoration(labelText: 'Label Template', border: OutlineInputBorder()),
              items: widget.definitions.map((d) => DropdownMenuItem(value: d, child: Text(d.name))).toList(),
              onChanged: (v) => setState(() => _selectedDefinition = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _entityType,
              decoration: const InputDecoration(labelText: 'Entity Type', border: OutlineInputBorder()),
              items: ['ITEM', 'GATEPASS', 'SHIPMENT', 'LOCATION', 'PALLET', 'BATCH', 'VEHICLE']
                  .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _entityType = v!),
            ),
            const SizedBox(height: 12),
            TextFormField(
              decoration: const InputDecoration(
                labelText: 'Entity IDs (JSON Array)',
                border: OutlineInputBorder(),
                hintText: '[1, 2, 3]',
              ),
              onChanged: (v) => _entityIds = v,
            ),
            const SizedBox(height: 12),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Copies', border: OutlineInputBorder()),
              keyboardType: TextInputType.number,
              initialValue: '1',
              onChanged: (v) => _copies = int.tryParse(v) ?? 1,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<PrinterConfig>(
              value: _selectedPrinter,
              decoration: const InputDecoration(labelText: 'Printer', border: OutlineInputBorder()),
              items: widget.printers.map((p) => DropdownMenuItem(value: p, child: Text(p.name))).toList(),
              onChanged: (v) => setState(() => _selectedPrinter = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () async {
            if (_selectedDefinition == null) return;
            final navigator = Navigator.of(context);
            await widget.labelPrintJobService.createLabelPrintJob(LabelPrintJob(
              jobNumber: 'PRINT-${DateTime.now().millisecondsSinceEpoch}',
              barcodeDefinitionId: _selectedDefinition!.id!,
              entityType: _entityType,
              entityIds: _entityIds,
              copies: _copies,
              printerName: _selectedPrinter?.name,
              printerType: _selectedPrinter?.printerType,
              status: 'QUEUED',
              requestedBy: 1,
            ));
            widget.onCreated();
            if (!mounted) return;
            navigator.pop();
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}