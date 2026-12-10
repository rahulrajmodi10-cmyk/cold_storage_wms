// lib/screens/operations_screen.dart

import 'package:flutter/material.dart';
import '../services/receiving_service.dart';
import '../services/picking_service.dart';
import '../services/dispatch_service.dart';
import '../services/temperature_service.dart';
import '../services/location_service.dart';
import '../services/inventory_service.dart';
import '../services/sla_service.dart';
import '../models/transfer_record.dart';

class OperationsScreen extends StatefulWidget {
  final ReceivingService receivingService;
  final PickingService pickingService;
  final DispatchService dispatchService;
  final TemperatureService temperatureService;
  final LocationService locationService;
  final InventoryService inventoryService;
  final SLAService slaService;
  final int userId;

  const OperationsScreen({
    super.key,
    required this.receivingService,
    required this.pickingService,
    required this.dispatchService,
    required this.temperatureService,
    required this.locationService,
    required this.inventoryService,
    required this.slaService,
    required this.userId,
  });

  @override
  State<OperationsScreen> createState() => _OperationsScreenState();
}

class _OperationsScreenState extends State<OperationsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Colors.white,
          child: Align(
            alignment: Alignment.centerLeft,
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: const Color(0xFF0F766E),
              indicatorColor: const Color(0xFF0F766E),
              tabs: const [
                Tab(icon: Icon(Icons.call_received), text: 'Receiving'),
                Tab(icon: Icon(Icons.playlist_add_check), text: 'Picking'),
                Tab(icon: Icon(Icons.local_shipping_outlined), text: 'Dispatch'),
                Tab(icon: Icon(Icons.monitor_heart_outlined), text: 'Monitoring'),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _ReceivingTab(
                receivingService: widget.receivingService,
                locationService: widget.locationService,
                userId: widget.userId,
              ),
              _PickingTab(
                pickingService: widget.pickingService,
                inventoryService: widget.inventoryService,
                temperatureService: widget.temperatureService,
                userId: widget.userId,
              ),
              _DispatchTab(
                dispatchService: widget.dispatchService,
                inventoryService: widget.inventoryService,
                userId: widget.userId,
              ),
              _MonitoringTab(
                temperatureService: widget.temperatureService,
                slaService: widget.slaService,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReceivingTab extends StatefulWidget {
  final ReceivingService receivingService;
  final LocationService locationService;
  final int userId;
  const _ReceivingTab({required this.receivingService, required this.locationService, required this.userId});

  @override
  State<_ReceivingTab> createState() => _ReceivingTabState();
}

class _ReceivingTabState extends State<_ReceivingTab> {
  final _formKey = GlobalKey<FormState>();
  final _sku = TextEditingController();
  final _name = TextEditingController();
  final _category = TextEditingController(text: 'GENERAL');
  final _qty = TextEditingController();
  final _unit = TextEditingController(text: 'pcs');
  final _locationId = TextEditingController();
  final _temp = TextEditingController();
  final _humidity = TextEditingController();
  bool _saving = false;
  String? _message;

  @override
  void dispose() {
    for (final c in [_sku, _name, _category, _qty, _unit, _locationId, _temp, _humidity]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _saving = true; _message = null; });
    try {
      final id = await widget.receivingService.processReceiving(
        sku: _sku.text.trim(),
        name: _name.text.trim(),
        category: _category.text.trim(),
        quantity: int.parse(_qty.text.trim()),
        unit: _unit.text.trim(),
        locationId: int.parse(_locationId.text.trim()),
        temperature: double.parse(_temp.text.trim()),
        humidity: double.parse(_humidity.text.trim()),
        operatorId: widget.userId,
        userId: widget.userId,
      );
      setState(() => _message = 'Received item created (ID: $id)');
      _formKey.currentState!.reset();
    } catch (e) {
      setState(() => _message = 'Error: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Receive goods into inventory', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (_message != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_message!, style: TextStyle(color: _message!.startsWith('Error') ? Colors.red : Colors.green))),
          Wrap(spacing: 12, runSpacing: 12, children: [
            _field(_sku, 'SKU', validator: _req),
            _field(_name, 'Name', validator: _req),
            _field(_category, 'Category', validator: _req),
            _field(_qty, 'Quantity', number: true, validator: _req),
            _field(_unit, 'Unit', validator: _req),
            _field(_locationId, 'Location ID', number: true, validator: _req),
            _field(_temp, 'Temperature (°C)', number: true, validator: _req),
            _field(_humidity, 'Humidity (%)', number: true, validator: _req),
          ]),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _saving ? null : _submit, child: Text(_saving ? 'Saving...' : 'Receive Item')),
        ]),
      ),
    );
  }
}

class _PickingTab extends StatefulWidget {
  final PickingService pickingService;
  final InventoryService inventoryService;
  final TemperatureService temperatureService;
  final int userId;
  const _PickingTab({required this.pickingService, required this.inventoryService, required this.temperatureService, required this.userId});

  @override
  State<_PickingTab> createState() => _PickingTabState();
}

class _PickingTabState extends State<_PickingTab> {
  final _itemId = TextEditingController();
  final _qty = TextEditingController();
  bool _busy = false;
  String? _message;
  late Future<List<TransferRecord>> _pending;

  @override
  void initState() {
    super.initState();
    _pending = widget.pickingService.getPendingPicks();
  }

  void _refresh() => setState(() { _pending = widget.pickingService.getPendingPicks(); });

  Future<void> _create() async {
    setState(() { _busy = true; _message = null; });
    try {
      final id = await widget.pickingService.createPickRequest(
        itemId: int.parse(_itemId.text.trim()),
        quantity: int.parse(_qty.text.trim()),
        operatorId: widget.userId,
        userId: widget.userId,
      );
      setState(() => _message = 'Pick request created (ID: $id)');
      _refresh();
    } catch (e) {
      setState(() => _message = 'Error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _complete(int id) async {
    try {
      await widget.pickingService.completePick(id, operatorId: widget.userId, userId: widget.userId);
      setState(() => _message = 'Pick $id completed');
      _refresh();
    } catch (e) {
      setState(() => _message = 'Error: $e');
    }
  }

  @override
  void dispose() { _itemId.dispose(); _qty.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Create pick request', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        if (_message != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_message!, style: TextStyle(color: _message!.startsWith('Error') ? Colors.red : Colors.green))),
        Row(children: [
          Expanded(child: TextField(controller: _itemId, decoration: const InputDecoration(labelText: 'Item ID'), keyboardType: TextInputType.number)),
          const SizedBox(width: 12),
          Expanded(child: TextField(controller: _qty, decoration: const InputDecoration(labelText: 'Quantity'), keyboardType: TextInputType.number)),
          const SizedBox(width: 12),
          ElevatedButton(onPressed: _busy ? null : _create, child: const Text('Create')),
        ]),
        const SizedBox(height: 16),
        const Text('Pending picks', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Expanded(
          child: FutureBuilder<List<TransferRecord>>(
            future: _pending,
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final items = snap.data!;
              if (items.isEmpty) return const Center(child: Text('No pending pick requests'));
              return ListView.builder(
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final r = items[i];
                  return ListTile(
                    title: Text('Pick #${r.id} - item ${r.itemId}'),
                    subtitle: Text('Qty: ${r.quantity}  From location: ${r.fromLocation ?? '-'}'),
                    trailing: TextButton(onPressed: () => _complete(r.id!), child: const Text('Complete')),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _DispatchTab extends StatefulWidget {
  final DispatchService dispatchService;
  final InventoryService inventoryService;
  final int userId;
  const _DispatchTab({required this.dispatchService, required this.inventoryService, required this.userId});

  @override
  State<_DispatchTab> createState() => _DispatchTabState();
}

class _DispatchTabState extends State<_DispatchTab> {
  final _itemId = TextEditingController();
  final _qty = TextEditingController();
  final _recipient = TextEditingController();
  final _vehicle = TextEditingController();
  final _dest = TextEditingController();
  final _gatepassId = TextEditingController();
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_itemId, _qty, _recipient, _vehicle, _dest, _gatepassId]) { c.dispose(); }
    super.dispose();
  }

  Future<void> _createGatepass() async {
    setState(() { _busy = true; _message = null; });
    try {
      final id = await widget.dispatchService.createDispatchGatepass(
        itemId: int.parse(_itemId.text.trim()),
        quantity: int.parse(_qty.text.trim()),
        operatorId: widget.userId,
        recipient: _recipient.text.trim(),
        vehicleNumber: _vehicle.text.trim().isEmpty ? null : _vehicle.text.trim(),
        destination: _dest.text.trim().isEmpty ? null : _dest.text.trim(),
        userId: widget.userId,
      );
      setState(() => _message = 'Dispatch gatepass created (ID: $id)');
    } catch (e) {
      setState(() => _message = 'Error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _complete() async {
    setState(() { _busy = true; _message = null; });
    try {
      await widget.dispatchService.completeDispatch(int.parse(_gatepassId.text.trim()), operatorId: widget.userId, userId: widget.userId);
      setState(() => _message = 'Dispatch completed for gatepass ${_gatepassId.text.trim()}');
    } catch (e) {
      setState(() => _message = 'Error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Create dispatch gatepass', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        if (_message != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_message!, style: TextStyle(color: _message!.startsWith('Error') ? Colors.red : Colors.green))),
        Wrap(spacing: 12, runSpacing: 12, children: [
          _field(_itemId, 'Item ID', number: true),
          _field(_qty, 'Quantity', number: true),
          _field(_recipient, 'Recipient'),
          _field(_vehicle, 'Vehicle #'),
          _field(_dest, 'Destination'),
        ]),
        const SizedBox(height: 12),
        ElevatedButton(onPressed: _busy ? null : _createGatepass, child: const Text('Create Gatepass')),
        const Divider(height: 32),
        const Text('Complete dispatch', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: TextField(controller: _gatepassId, decoration: const InputDecoration(labelText: 'Gatepass ID'), keyboardType: TextInputType.number)),
          const SizedBox(width: 12),
          ElevatedButton(onPressed: _busy ? null : _complete, child: const Text('Complete Dispatch')),
        ]),
      ]),
    );
  }
}

class _MonitoringTab extends StatefulWidget {
  final TemperatureService temperatureService;
  final SLAService slaService;
  const _MonitoringTab({required this.temperatureService, required this.slaService});

  @override
  State<_MonitoringTab> createState() => _MonitoringTabState();
}

class _MonitoringTabState extends State<_MonitoringTab> {
  late Future<List<dynamic>> _logsFuture;
  String? _message;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _logsFuture = widget.temperatureService.getRecentLogs(limit: 50);
  }

  void _refresh() {
    setState(() {
      _logsFuture = widget.temperatureService.getRecentLogs(limit: 50);
    });
  }

  Future<void> _runSla() async {
    setState(() { _running = true; _message = null; });
    try {
      await widget.slaService.runChecks();
      setState(() => _message = 'SLA/expiry checks completed.');
    } catch (e) {
      setState(() => _message = 'Error: $e');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Temperature logs (recent)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold))),
          TextButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
          const SizedBox(width: 8),
          ElevatedButton(onPressed: _running ? null : _runSla, child: Text(_running ? 'Running...' : 'Run SLA Checks')),
        ]),
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_message!)),
        const SizedBox(height: 8),
        Expanded(
          child: FutureBuilder<List<dynamic>>(
            future: _logsFuture,
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final logs = snap.data!;
              if (logs.isEmpty) return const Center(child: Text('No temperature logs yet'));
              return ListView.separated(
                itemCount: logs.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final l = logs[i];
                  final ts = DateTime.fromMillisecondsSinceEpoch(l.timestamp as int);
                  return ListTile(
                    dense: true,
                    title: Text('Item ${l.itemId} @ Loc ${l.locationId} — ${l.temperature}°C / ${l.humidity}%'),
                    subtitle: Text('${l.status} • $ts'),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

Widget _field(TextEditingController c, String label, {bool number = false, String? Function(String?)? validator}) {
  return SizedBox(
    width: 260,
    child: TextFormField(
      controller: c,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      keyboardType: number ? TextInputType.number : TextInputType.text,
      validator: validator,
    ),
  );
}

String? _req(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
