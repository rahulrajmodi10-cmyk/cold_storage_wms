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
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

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
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: AppColors.line)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      AppIconTile(Icons.handyman_rounded, AppColors.teal, size: 38),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Warehouse operations', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2)),
                            Text('Receive, pick, dispatch and monitor — all in one place', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F7FB),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: TabBar(
                      controller: _tabs,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      dividerColor: Colors.transparent,
                      indicatorSize: TabBarIndicatorSize.tab,
                      indicator: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: [
                          BoxShadow(color: AppColors.navy.withValues(alpha: 0.08), blurRadius: 8, offset: const Offset(0, 2)),
                        ],
                      ),
                      labelColor: AppColors.teal,
                      unselectedLabelColor: AppColors.muted,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.all(3),
                      tabs: const [
                        _OpTab(icon: Icons.call_received_rounded, label: 'Receiving'),
                        _OpTab(icon: Icons.playlist_add_check_rounded, label: 'Picking'),
                        _OpTab(icon: Icons.local_shipping_outlined, label: 'Dispatch'),
                        _OpTab(icon: Icons.monitor_heart_outlined, label: 'Monitoring'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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

class _OpTab extends StatelessWidget {
  final IconData icon;
  final String label;
  const _OpTab({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Tab(
      height: 38,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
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
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader('Receive stock', subtitle: 'Log incoming goods, storage location and temperature'),
                const SizedBox(height: 12),
                if (_message != null) ...[
                  InfoBanner(_message!, isError: _message!.startsWith('Error')),
                  const SizedBox(height: 12),
                ],
                SurfaceCard(
                  padding: const EdgeInsets.all(16),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final w = c.maxWidth;
                      final cols = w >= 840 ? 3 : (w >= 520 ? 2 : 1);
                      final fieldWidth = (w - (cols - 1) * 12) / cols;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _fieldBox(fieldWidth, _sku, 'SKU', icon: Icons.qr_code_2_rounded, validator: _req),
                          _fieldBox(fieldWidth, _name, 'Item name', icon: Icons.label_outline_rounded, validator: _req),
                          _fieldBox(fieldWidth, _category, 'Category', icon: Icons.category_outlined, validator: _req),
                          _fieldBox(fieldWidth, _qty, 'Quantity', number: true, icon: Icons.numbers_rounded, validator: _req),
                          _fieldBox(fieldWidth, _unit, 'Unit', icon: Icons.straighten_rounded, validator: _req),
                          _fieldBox(fieldWidth, _locationId, 'Location ID', number: true, icon: Icons.location_on_outlined, validator: _req),
                          _fieldBox(fieldWidth, _temp, 'Temperature (°C)', number: true, icon: Icons.thermostat_outlined, validator: _req),
                          _fieldBox(fieldWidth, _humidity, 'Humidity (%)', number: true, icon: Icons.water_drop_outlined, validator: _req),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 240,
                  child: PrimaryButton(
                    label: 'Receive item',
                    icon: Icons.call_received_rounded,
                    loading: _saving,
                    onPressed: _saving ? null : _submit,
                  ),
                ),
              ],
            ),
          ),
        ),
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
      _itemId.clear();
      _qty.clear();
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
  void dispose() {
    _itemId.dispose();
    _qty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_message != null) ...[
                InfoBanner(_message!, isError: _message!.startsWith('Error')),
                const SizedBox(height: 12),
              ],
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Create pick request', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink)),
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, c) {
                        final narrow = c.maxWidth < 520;
                        final fields = [
                          Expanded(
                            child: TextField(
                              controller: _itemId,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Item ID', prefixIcon: Icon(Icons.inventory_2_outlined, size: 19)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _qty,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Quantity', prefixIcon: Icon(Icons.numbers_rounded, size: 19)),
                            ),
                          ),
                        ];
                        final button = SizedBox(
                          width: narrow ? double.infinity : 150,
                          child: PrimaryButton(
                            label: 'Create pick',
                            icon: Icons.add_task_rounded,
                            height: 48,
                            loading: _busy,
                            onPressed: _busy ? null : _create,
                          ),
                        );
                        if (narrow) {
                          return Column(
                            children: [
                              Row(children: fields),
                              const SizedBox(height: 10),
                              button,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            ...fields,
                            const SizedBox(width: 10),
                            button,
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SectionHeader(
                'Pending picks',
                subtitle: 'Pick requests waiting to be completed',
                trailing: IconButton(
                  tooltip: 'Refresh picks',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded, size: 21),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: FutureBuilder<List<TransferRecord>>(
                  future: _pending,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done && !snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final items = snap.data ?? const <TransferRecord>[];
                    if (items.isEmpty) {
                      return const EmptyState(
                        icon: Icons.playlist_add_check_rounded,
                        title: 'No pending picks',
                        message: 'New pick requests will appear here as soon as they are created.',
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.only(bottom: 20),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final r = items[i];
                        return SurfaceCard(
                          padding: const EdgeInsets.all(13),
                          radius: 18,
                          child: Row(
                            children: [
                              const AppIconTile(Icons.output_rounded, AppColors.cyan, size: 42),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Pick #${r.id}  •  Item ${r.itemId}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink)),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 4,
                                      children: [
                                        _inlineMeta(Icons.numbers_rounded, 'Qty ${r.quantity}'),
                                        _inlineMeta(Icons.location_on_outlined, 'From ${r.fromLocation ?? '-'}'),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: r.id == null ? null : () => _complete(r.id!),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 38),
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                                ),
                                child: const Text('Complete'),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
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
    for (final c in [_itemId, _qty, _recipient, _vehicle, _dest, _gatepassId]) {
      c.dispose();
    }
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
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_message != null) ...[
                InfoBanner(_message!, isError: _message!.startsWith('Error')),
                const SizedBox(height: 12),
              ],
              const SectionHeader('Create dispatch gatepass', subtitle: 'Prepare an outbound dispatch and assign a recipient'),
              const SizedBox(height: 12),
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final cols = w >= 780 ? 3 : (w >= 500 ? 2 : 1);
                    final fieldWidth = (w - (cols - 1) * 12) / cols;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _fieldBox(fieldWidth, _itemId, 'Item ID', number: true, icon: Icons.inventory_2_outlined),
                        _fieldBox(fieldWidth, _qty, 'Quantity', number: true, icon: Icons.numbers_rounded),
                        _fieldBox(fieldWidth, _recipient, 'Recipient', icon: Icons.person_outline_rounded),
                        _fieldBox(fieldWidth, _vehicle, 'Vehicle number', icon: Icons.directions_car_outlined),
                        _fieldBox(fieldWidth, _dest, 'Destination', icon: Icons.place_outlined),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: 230,
                child: PrimaryButton(
                  label: 'Create gatepass',
                  icon: Icons.badge_outlined,
                  loading: _busy,
                  onPressed: _busy ? null : _createGatepass,
                ),
              ),
              const SizedBox(height: 22),
              const SectionHeader('Complete dispatch', subtitle: 'Mark an existing gatepass as dispatched and adjust stock'),
              const SizedBox(height: 12),
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 480;
                    final field = TextField(
                      controller: _gatepassId,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Gatepass ID',
                        prefixIcon: Icon(Icons.confirmation_number_outlined, size: 19),
                      ),
                    );
                    final button = SizedBox(
                      width: narrow ? double.infinity : 190,
                      child: PrimaryButton(
                        label: 'Complete dispatch',
                        icon: Icons.local_shipping_rounded,
                        height: 48,
                        loading: _busy,
                        onPressed: _busy ? null : _complete,
                      ),
                    );
                    if (narrow) {
                      return Column(
                        children: [
                          field,
                          const SizedBox(height: 10),
                          button,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: field),
                        const SizedBox(width: 12),
                        button,
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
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
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SurfaceCard(
                padding: const EdgeInsets.all(14),
                child: LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 540;
                    final heading = Row(
                      children: [
                        const AppIconTile(Icons.monitor_heart_rounded, AppColors.rose, size: 40),
                        const SizedBox(width: 11),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Cold-chain monitoring', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink)),
                              SizedBox(height: 1),
                              Text('Latest temperature & humidity logs', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh logs',
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh_rounded, size: 20),
                        ),
                      ],
                    );
                    final action = FilledButton.icon(
                      onPressed: _running ? null : _runSla,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      icon: _running
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.fact_check_outlined, size: 17),
                      label: Text(_running ? 'Running…' : 'Run SLA checks'),
                    );
                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading,
                          const SizedBox(height: 10),
                          action,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: heading),
                        const SizedBox(width: 8),
                        action,
                      ],
                    );
                  },
                ),
              ),
              if (_message != null) ...[
                const SizedBox(height: 12),
                InfoBanner(_message!, isError: _message!.startsWith('Error')),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: FutureBuilder<List<dynamic>>(
                  future: _logsFuture,
                  builder: (context, snap) {
                    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                    final logs = snap.data!;
                    if (logs.isEmpty) {
                      return const EmptyState(
                        icon: Icons.thermostat_rounded,
                        title: 'No temperature logs yet',
                        message: 'Temperature records captured during receiving will appear here.',
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.only(bottom: 20),
                      itemCount: logs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 9),
                      itemBuilder: (context, i) {
                        final l = logs[i];
                        final ts = DateTime.fromMillisecondsSinceEpoch(l.timestamp as int);
                        final status = (l.status ?? 'NORMAL').toString();
                        final isAlert = status.toUpperCase() != 'NORMAL' && status.toUpperCase() != 'OK';
                        final color = isAlert ? AppColors.danger : AppColors.teal;
                        return SurfaceCard(
                          padding: const EdgeInsets.all(13),
                          radius: 16,
                          child: Row(
                            children: [
                              AppIconTile(Icons.thermostat_rounded, color, size: 40),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${l.temperature}°C  •  ${l.humidity}% RH',
                                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Item ${l.itemId}  •  Location ${l.locationId}  •  ${_fmtDateTime(ts)}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              StatusPill(status, isAlert ? AppColors.danger : AppColors.success, compact: true),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _fmtDateTime(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]}, $hh:$mm';
  }
}

Widget _fieldBox(
  double width,
  TextEditingController c,
  String label, {
  bool number = false,
  IconData? icon,
  String? Function(String?)? validator,
}) {
  return SizedBox(
    width: width,
    child: TextFormField(
      controller: c,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: icon == null ? null : Icon(icon, size: 19),
      ),
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      validator: validator,
    ),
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

String? _req(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
