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
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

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
        const SnackBar(content: Text('Barcode not found in system'), backgroundColor: AppColors.amber),
      );
    }
  }

  Future<void> _startBatchSession() async {
    final session = BatchScanSession(
      sessionNumber: 'BATCH-${DateTime.now().millisecondsSinceEpoch}',
      sessionType: _batchSessionType,
      referenceId: _batchReferenceId,
      locationId: _scanLocationId,
      operatorId: widget.userId,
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
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        toolbarHeight: 66,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Barcode Scanner', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3)),
            Text('Scan, batch, print labels and review scan history', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted.withValues(alpha: 0.95))),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Scan', icon: Icon(Icons.qr_code_scanner_rounded)),
            Tab(text: 'Batch', icon: Icon(Icons.inventory_2_rounded)),
            Tab(text: 'Print Labels', icon: Icon(Icons.print_rounded)),
            Tab(text: 'History', icon: Icon(Icons.history_rounded)),
          ],
        ),
      ),
      body: AppBackground(
        child: _loading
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
      ),
    );
  }

  Widget _buildSingleScanTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Scan Area
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader('Scan barcode / QR code', subtitle: 'Point the camera at a code or enter a value manually'),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      height: 200,
                      decoration: BoxDecoration(
                        gradient: AppGradients.soft(AppColors.teal),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.teal.withValues(alpha: 0.2)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const AppIconTile(Icons.qr_code_scanner_rounded, AppColors.teal, size: 54, filled: true),
                          const SizedBox(height: 12),
                          const Text('Camera preview area', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink)),
                          const SizedBox(height: 4),
                          Text(
                            'Use the mobile_scanner package for live scanning',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Simulated scan input for demo
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Enter Barcode Value (Demo)',
                        hintText: 'Type a barcode value and press enter',
                        prefixIcon: Icon(Icons.qr_code_rounded),
                      ),
                      onFieldSubmitted: _simulateScan,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _scanType,
                      decoration: const InputDecoration(labelText: 'Scan Type', prefixIcon: Icon(Icons.category_outlined, size: 19)),
                      items: ['RECEIVING', 'PICKING', 'PACKING', 'DISPATCH', 'TRANSFER', 'CYCLE_COUNT', 'GATEPASS_VERIFY']
                          .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                      onChanged: (v) => setState(() => _scanType = v!),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Last Scan Result
              if (_lastScanResult != null) ...[
                _lastScanCard(),
                const SizedBox(height: 16),
              ],

              // Quick Actions
              const SectionHeader('Quick actions', subtitle: 'Label printing, connectivity tests and templates'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _buildActionButton('Generate Barcode', Icons.add_rounded, () {}),
                  _buildActionButton('Print Labels', Icons.print_rounded, _createPrintJob),
                  _buildActionButton('Test Wi‑Fi Printer', Icons.wifi_tethering_rounded, _testWifiPrinter),
                  _buildActionButton('Bluetooth Label', Icons.bluetooth_rounded, _bluetoothPrintLabel),
                  _buildActionButton('View Definitions', Icons.list_rounded, () {}),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _lastScanCard() {
    final success = _lastScanResult!.status == 'SUCCESS';
    final color = success ? AppColors.success : AppColors.amber;
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconTile(success ? Icons.check_circle_rounded : Icons.warning_rounded, color, size: 42),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Last scan result', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
              ),
              StatusPill(_lastScanResult!.status, color, compact: true),
            ],
          ),
          const SizedBox(height: 14),
          _buildDetailRow('Barcode', _lastScanResult!.barcodeValue),
          _buildDetailRow('Status', _lastScanResult!.status),
          if (_lastScanResult!.entityType != null)
            _buildDetailRow('Entity Type', _lastScanResult!.entityType!),
          if (_lastScanResult!.entityId != null)
            _buildDetailRow('Entity ID', _lastScanResult!.entityId.toString()),
          _buildDetailRow('Scan Type', _lastScanResult!.scanType ?? 'N/A'),
          _buildDetailRow('Time', DateFormat('HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch(_lastScanResult!.timestamp))),
          if (_lastItem != null) ...[
            const Divider(height: 22),
            const Text('Linked inventory item', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
            const SizedBox(height: 6),
            _buildDetailRow('SKU', _lastItem!.sku),
            _buildDetailRow('Name', _lastItem!.name),
            _buildDetailRow('Qty', '${_lastItem!.quantity} ${_lastItem!.unit}'),
            _buildDetailRow('Status', _lastItem!.status),
            _buildDetailRow('Location', _lastItem!.locationId?.toString() ?? 'N/A'),
          ],
          if (_lastGatepass != null) ...[
            const Divider(height: 22),
            const Text('Linked gatepass', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
            const SizedBox(height: 6),
            _buildDetailRow('Number', _lastGatepass!.gatepassNumber),
            _buildDetailRow('Status', _lastGatepass!.status),
            _buildDetailRow('Vehicle', _lastGatepass!.vehicleNumber ?? 'N/A'),
            _buildDetailRow('Driver', _lastGatepass!.driverName ?? 'N/A'),
          ],
          if (_lastItem != null || _lastGatepass != null) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (_lastGatepass != null && widget.gatepassService != null && _lastGatepass!.status == 'APPROVED')
                ElevatedButton.icon(
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text('Mark Entry'),
                  onPressed: () => _quickGatepassAction('activate'),
                ),
              if (_lastGatepass != null && widget.gatepassService != null && (_lastGatepass!.status == 'ACTIVE' || _lastGatepass!.status == 'APPROVED'))
                ElevatedButton.icon(
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Complete/Exit'),
                  onPressed: () => _quickGatepassAction('complete'),
                ),
              if (_lastItem != null) ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.playlist_add_rounded, size: 18),
                  label: const Text('Pick Request'),
                  onPressed: () => _quickItemAction('pick'),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.local_shipping_rounded, size: 18),
                  label: const Text('Dispatch Gatepass'),
                  onPressed: () => _quickItemAction('dispatch'),
                ),
              ],
            ]),
          ],
        ],
      ),
    );
  }

  Widget _buildBatchScanTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_activeBatchSession == null) ...[
          // Start new batch session
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: SurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader('Start new batch scan session', subtitle: 'Scan multiple barcodes against a single session'),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    value: _batchSessionType,
                    decoration: const InputDecoration(labelText: 'Session Type', prefixIcon: Icon(Icons.category_outlined, size: 19)),
                    items: ['RECEIVING', 'DISPATCH', 'TRANSFER', 'INVENTORY', 'GATEPASS']
                        .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                    onChanged: (v) => setState(() => _batchSessionType = v!),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    decoration: const InputDecoration(labelText: 'Reference ID (Gatepass/Shipment ID)', prefixIcon: Icon(Icons.confirmation_number_outlined, size: 19)),
                    keyboardType: TextInputType.number,
                    onChanged: (v) => _batchReferenceId = int.tryParse(v),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 250,
                    child: PrimaryButton(
                      label: 'Start Batch Session',
                      icon: Icons.play_arrow_rounded,
                      height: 48,
                      onPressed: _startBatchSession,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          // Active batch session
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: SurfaceCard(
              gradient: AppGradients.soft(AppColors.teal),
              border: Border.all(color: AppColors.teal.withValues(alpha: 0.25)),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const AppIconTile(Icons.qr_code_scanner_rounded, AppColors.teal, size: 42),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Active session', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted, letterSpacing: 0.3)),
                            const SizedBox(height: 2),
                            Text(
                              _activeBatchSession!.sessionNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _completeBatchSession,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.success,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Complete'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      _inlineMeta(Icons.category_outlined, _activeBatchSession!.sessionType ?? '-'),
                      _inlineMeta(Icons.qr_code, 'Scanned: ${_activeBatchSession!.totalScanned}'),
                      _inlineMeta(Icons.check_circle_rounded, 'Matched: ${_activeBatchSession!.totalMatched}'),
                      _inlineMeta(Icons.error_rounded, 'Mismatched: ${_activeBatchSession!.totalMismatched}'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Scan input for batch
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Scan Barcode',
                      hintText: 'Enter a value and press enter to add it',
                      prefixIcon: Icon(Icons.qr_code_scanner_rounded),
                    ),
                    onFieldSubmitted: _addToBatchScan,
                    autofocus: true,
                  ),
                  const SizedBox(height: 16),
                  // Scanned items list
                  const Text('Scanned Items', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: _batchItems.isEmpty
                        ? Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.line),
                            ),
                            child: Text(
                              'No items scanned yet — enter a barcode above to add it to the session.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: _batchItems.length,
                            itemBuilder: (context, index) => _batchItemRow(_batchItems[index]),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],

        // Past sessions
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
                child: SectionHeader(
                  'Recent batch sessions',
                  subtitle: '${_batchSessions.length} session${_batchSessions.length == 1 ? '' : 's'} recorded',
                ),
              ),
              Expanded(
                child: _batchSessions.isEmpty
                    ? const EmptyState(
                        icon: Icons.inventory_2_outlined,
                        title: 'No batch sessions yet',
                        message: 'Start a batch scan session above to scan multiple barcodes in one go.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: _batchSessions.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) => _batchSessionCard(_batchSessions[index]),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _batchItemRow(BatchScanItem item) {
    final matched = item.matched == 1;
    final color = matched ? AppColors.success : AppColors.danger;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        radius: 14,
        child: Row(
          children: [
            Icon(matched ? Icons.check_circle_rounded : Icons.error_rounded, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.barcodeValue ?? 'N/A',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink, fontFamily: 'monospace'),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Expected: ${item.expectedQuantity}  •  Scanned: ${item.scannedQuantity}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusPill(item.status, color, compact: true),
          ],
        ),
      ),
    );
  }

  Widget _batchSessionCard(BatchScanSession s) {
    final color = _getBatchStatusColor(s.status);
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconTile(Icons.inventory_2_rounded, color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.sessionNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(s.status, color, compact: true),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _inlineMeta(Icons.category_outlined, s.sessionType ?? '-'),
                    _inlineMeta(Icons.qr_code, 'Scanned ${s.totalScanned}/${s.totalExpected}'),
                    _inlineMeta(Icons.schedule_outlined, DateFormat('MMM dd, HH:mm').format(DateTime.fromMillisecondsSinceEpoch(s.startedAt ?? 0))),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrintLabelsTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: SectionHeader(
            'Label printing',
            subtitle: '${_printJobs.length} print job${_printJobs.length == 1 ? '' : 's'} in the queue',
            trailing: FilledButton.icon(
              onPressed: _createPrintJob,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New Job'),
            ),
          ),
        ),
        Expanded(
          child: _printJobs.isEmpty
              ? const EmptyState(
                  icon: Icons.print_outlined,
                  title: 'No print jobs yet',
                  message: 'Create a print job to generate barcode labels for your inventory, gatepasses and shipments.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: _printJobs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) => _printJobCard(_printJobs[index]),
                ),
        ),
      ],
    );
  }

  Widget _printJobCard(LabelPrintJob job) {
    final color = _getPrintJobStatusColor(job.status);
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconTile(Icons.print_rounded, color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        job.jobNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(job.status, color, compact: true),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _inlineMeta(Icons.category_outlined, job.entityType),
                    _inlineMeta(Icons.copy_all_outlined, 'Copies ${job.copies}'),
                    _inlineMeta(Icons.print_outlined, job.printerName ?? 'Default'),
                    _inlineMeta(Icons.check_circle_rounded, 'Printed ${job.printedCount}'),
                    _inlineMeta(Icons.error_rounded, 'Failed ${job.failedCount}'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: SurfaceCard(
            padding: const EdgeInsets.all(14),
            child: DropdownButtonFormField<String>(
              value: _scanType,
              decoration: const InputDecoration(labelText: 'Filter by Scan Type', prefixIcon: Icon(Icons.filter_alt_outlined, size: 19)),
              items: ['ALL', 'RECEIVING', 'PICKING', 'PACKING', 'DISPATCH', 'TRANSFER', 'CYCLE_COUNT', 'GATEPASS_VERIFY']
                  .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _scanType = v!),
            ),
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
              if (scans.isEmpty) {
                return const EmptyState(
                  icon: Icons.history_rounded,
                  title: 'No scans found',
                  message: 'Scans from the last 7 days will appear here once you start scanning barcodes.',
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: scans.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) => _scanHistoryCard(scans[index]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _scanHistoryCard(BarcodeScan scan) {
    final success = scan.status == 'SUCCESS';
    final color = success ? AppColors.success : AppColors.danger;
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      child: Row(
        children: [
          AppIconTile(success ? Icons.check_circle_rounded : Icons.qr_code, color, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scan.barcodeValue,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink, fontFamily: 'monospace'),
                ),
                const SizedBox(height: 4),
                Text(
                  '${scan.entityType ?? 'N/A'}  •  ${scan.scanType ?? 'N/A'}  •  ${DateFormat('MMM dd, HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch(scan.timestamp))}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(scan.status, color, compact: true),
        ],
      ),
    );
  }

  Widget _buildActionButton(String label, IconData icon, VoidCallback onPressed) {
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }

  Widget _inlineMeta(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.muted),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.slate)),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: 'monospace', color: AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }

  Color _getBatchStatusColor(String status) {
    switch (status) {
      case 'COMPLETED': return AppColors.success;
      case 'IN_PROGRESS': return AppColors.cyan;
      case 'CANCELLED': return AppColors.danger;
      default: return AppColors.muted;
    }
  }

  Color _getPrintJobStatusColor(String status) {
    switch (status) {
      case 'COMPLETED': return AppColors.success;
      case 'PRINTING': return AppColors.cyan;
      case 'QUEUED': return AppColors.amber;
      case 'FAILED': return AppColors.danger;
      case 'CANCELLED': return AppColors.muted;
      default: return AppColors.muted;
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
              decoration: const InputDecoration(labelText: 'Label Template', prefixIcon: Icon(Icons.label_outline_rounded, size: 19)),
              items: widget.definitions.map((d) => DropdownMenuItem(value: d, child: Text(d.name))).toList(),
              onChanged: (v) => setState(() => _selectedDefinition = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _entityType,
              decoration: const InputDecoration(labelText: 'Entity Type', prefixIcon: Icon(Icons.category_outlined, size: 19)),
              items: ['ITEM', 'GATEPASS', 'SHIPMENT', 'LOCATION', 'PALLET', 'BATCH', 'VEHICLE']
                  .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _entityType = v!),
            ),
            const SizedBox(height: 12),
            TextFormField(
              decoration: const InputDecoration(
                labelText: 'Entity IDs (JSON Array)',
                prefixIcon: Icon(Icons.data_object_rounded, size: 19),
                hintText: '[1, 2, 3]',
              ),
              onChanged: (v) => _entityIds = v,
            ),
            const SizedBox(height: 12),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Copies', prefixIcon: Icon(Icons.copy_all_outlined, size: 19)),
              keyboardType: TextInputType.number,
              initialValue: '1',
              onChanged: (v) => _copies = int.tryParse(v) ?? 1,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<PrinterConfig>(
              value: _selectedPrinter,
              decoration: const InputDecoration(labelText: 'Printer', prefixIcon: Icon(Icons.print_outlined, size: 19)),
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