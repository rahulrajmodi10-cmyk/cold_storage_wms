// lib/screens/gatepass_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/gatepass_service.dart';
import '../services/gatepass_item_service.dart';
import '../services/security_gate_service.dart';
import '../services/gatepass_vehicle_log_service.dart';
import '../services/gatepass_approval_service.dart';
import '../services/gatepass_type_service.dart';
import '../services/dispatch_schedule_service.dart';
import '../services/loading_bay_service.dart';
import '../services/inventory_service.dart';
import '../services/barcode_service.dart';
import '../models/gatepass_barcode_models.dart';
import '../utils/export_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class GatepassScreen extends StatefulWidget {
  final GatepassTypeService gatepassTypeService;
  final GatepassService gatepassService;
  final GatepassItemService gatepassItemService;
  final SecurityGateService securityGateService;
  final GatepassVehicleLogService gatepassVehicleLogService;
  final GatepassApprovalService gatepassApprovalService;
  final DispatchScheduleService dispatchScheduleService;
  final LoadingBayService loadingBayService;
  final InventoryService inventoryService;
  final BarcodeService barcodeService;

  final int userId;

  const GatepassScreen({
    super.key,
    required this.gatepassTypeService,
    required this.gatepassService,
    required this.gatepassItemService,
    required this.securityGateService,
    required this.gatepassVehicleLogService,
    required this.gatepassApprovalService,
    required this.dispatchScheduleService,
    required this.loadingBayService,
    required this.inventoryService,
    required this.barcodeService,
    this.userId = 1,
  });

  @override
  State<GatepassScreen> createState() => _GatepassScreenState();
}

class _GatepassScreenState extends State<GatepassScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Gatepass> _gatepasses = [];
  List<GatepassType> _gatepassTypes = [];
  bool _loading = true;
  String _filterStatus = 'ALL';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      widget.gatepassService.getGatepasses(status: _filterStatus == 'ALL' ? null : _filterStatus),
      widget.gatepassTypeService.getGatepassTypes(),
    ]);
    setState(() {
      _gatepasses = results[0] as List<Gatepass>;
      _gatepassTypes = results[1] as List<GatepassType>;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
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
            const Text('Gatepass Management', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3)),
            Text('Approvals, vehicle movement and dispatch exits', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted.withValues(alpha: 0.95))),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'List', icon: Icon(Icons.list_rounded)),
            Tab(text: 'Create', icon: Icon(Icons.add_rounded)),
            Tab(text: 'Dispatch', icon: Icon(Icons.local_shipping_rounded)),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.download_rounded, size: 21), tooltip: 'Export CSV', onPressed: _exportCsv),
          IconButton(icon: const Icon(Icons.picture_as_pdf_rounded, size: 21), tooltip: 'Export PDF', onPressed: _exportPdf),
          PopupMenuButton<String>(
            initialValue: _filterStatus,
            tooltip: 'Filter by status',
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (value) {
              setState(() => _filterStatus = value);
              _loadData();
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'ALL', child: Text('All')),
              const PopupMenuItem(value: 'DRAFT', child: Text('Draft')),
              const PopupMenuItem(value: 'SUBMITTED', child: Text('Submitted')),
              const PopupMenuItem(value: 'APPROVED', child: Text('Approved')),
              const PopupMenuItem(value: 'ACTIVE', child: Text('Active')),
              const PopupMenuItem(value: 'COMPLETED', child: Text('Completed')),
              const PopupMenuItem(value: 'CANCELLED', child: Text('Cancelled')),
            ],
            child: Container(
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F7FB),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.filter_list_rounded, size: 17, color: AppColors.slate),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 84),
                    child: Text(
                      _filterStatus.replaceAll('_', ' '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.slate),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: AppBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                controller: _tabController,
                children: [
                  _buildGatepassList(),
                  _buildCreateGatepass(),
                  _buildDispatchSchedule(),
                ],
              ),
      ),
    );
  }

  Widget _buildGatepassList() {
    return RefreshIndicator(
      color: AppColors.teal,
      onRefresh: _loadData,
      child: _gatepasses.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 48),
                EmptyState(
                  icon: Icons.badge_outlined,
                  title: 'No gatepasses yet',
                  message: 'Gatepasses you create will appear here with their approval status, vehicle details and dispatch progress.',
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              itemCount: _gatepasses.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) => _gatepassCard(_gatepasses[index]),
            ),
    );
  }

  Widget _gatepassCard(Gatepass gp) {
    final color = _getStatusColor(gp.status);
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      onTap: () => _showGatepassDetails(gp),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIconTile(Icons.receipt_long_rounded, color, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      gp.gatepassNumber,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.1),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_getTypeName(gp.gatepassTypeId)}  •  ${DateFormat('MMM dd, yyyy HH:mm').format(DateTime.fromMillisecondsSinceEpoch(gp.requestedDate ?? 0))}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill.forStatus(gp.status, compact: true),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _metaChip(Icons.directions_car_outlined, gp.vehicleNumber ?? 'No vehicle', AppColors.ink),
              if (gp.partyId != null) _metaChip(Icons.groups_outlined, 'Party ${gp.partyId}', AppColors.muted),
              if (gp.driverName != null) _metaChip(Icons.person_outline, gp.driverName!, AppColors.muted),
              _metaChip(Icons.inventory_2_outlined, '${gp.totalItems} items', AppColors.muted),
              _metaChip(Icons.format_list_numbered, '${gp.totalQuantity} qty', AppColors.muted),
              _metaChip(Icons.monitor_weight_outlined, '${gp.totalWeight.toStringAsFixed(1)} kg', AppColors.teal),
            ],
          ),
          if (gp.status == 'DRAFT' || gp.status == 'SUBMITTED') ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _showGatepassActions(gp),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.more_horiz_rounded, size: 18),
                label: const Text('Actions', style: TextStyle(fontSize: 12.5)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaChip(IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.muted),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
      ],
    );
  }

  Widget _buildCreateGatepass() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: _GatepassForm(
            gatepassTypeService: widget.gatepassTypeService,
            gatepassService: widget.gatepassService,
            gatepassItemService: widget.gatepassItemService,
            gatepassTypes: _gatepassTypes,
            inventoryService: widget.inventoryService,
            onSaved: _loadData,
          ),
        ),
      ),
    );
  }

  Widget _buildDispatchSchedule() {
    return _DispatchScheduleTab(
      dispatchScheduleService: widget.dispatchScheduleService,
      loadingBayService: widget.loadingBayService,
    );
  }

  void _showGatepassDetails(Gatepass gp) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.5,
        builder: (context, scrollController) => _GatepassDetailSheet(
          gatepass: gp,
          gatepassService: widget.gatepassService,
          gatepassItemService: widget.gatepassItemService,
          scrollController: scrollController,
        ),
      ),
    );
  }

  Future<void> _runGatepassAction(Future<int> Function() action, String successLabel) async {
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(successLabel)));
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Action failed: $e')));
    }
  }

  void _showGatepassActions(Gatepass gp) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Row(
                children: [
                  AppIconTile(Icons.receipt_long_rounded, _getStatusColor(gp.status), size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Gatepass ${gp.gatepassNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
                        ),
                        const SizedBox(height: 5),
                        StatusPill.forStatus(gp.status, compact: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (gp.status == 'DRAFT')
              ListTile(
                leading: const Icon(Icons.send_rounded, color: AppColors.teal),
                title: const Text('Submit for Approval'),
                onTap: () async {
                  Navigator.pop(context);
                  await _runGatepassAction(
                    () => widget.gatepassService.submitGatepass(gp.id!, widget.userId),
                    'Gatepass ${gp.gatepassNumber} submitted for approval',
                  );
                },
              ),
            if (gp.status == 'SUBMITTED')
              ListTile(
                leading: const Icon(Icons.check_circle_rounded, color: AppColors.success),
                title: const Text('Approve'),
                onTap: () async {
                  Navigator.pop(context);
                  await _runGatepassAction(
                    () => widget.gatepassService.approveGatepass(gp.id!, widget.userId),
                    'Gatepass ${gp.gatepassNumber} approved',
                  );
                },
              ),
            if (gp.status == 'SUBMITTED')
              ListTile(
                leading: const Icon(Icons.cancel_rounded, color: AppColors.danger),
                title: const Text('Reject'),
                onTap: () => _showRejectDialog(gp),
              ),
            if (gp.status == 'APPROVED')
              ListTile(
                leading: const Icon(Icons.directions_car_rounded, color: AppColors.cyan),
                title: const Text('Activate (Vehicle Entry)'),
                onTap: () async {
                  Navigator.pop(context);
                  await _runGatepassAction(
                    () => widget.gatepassService.activateGatepass(gp.id!, widget.userId),
                    'Gatepass ${gp.gatepassNumber} activated',
                  );
                },
              ),
            if (gp.status == 'ACTIVE')
              ListTile(
                leading: const Icon(Icons.check_rounded, color: AppColors.success),
                title: const Text('Complete (Vehicle Exit)'),
                onTap: () => _showCompleteDialog(gp),
              ),
            ListTile(
              leading: const Icon(Icons.qr_code_2_rounded),
              title: const Text('Generate QR Code'),
              onTap: () => _showQRCode(gp),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_rounded),
              title: const Text('Export/Share Gatepass PDF'),
              onTap: () async {
                Navigator.pop(context);
                final file = await ExportHelper.saveSimplePdf(
                  'gatepass_${gp.gatepassNumber}',
                  'Gatepass ${gp.gatepassNumber}',
                  [
                    'Number: ${gp.gatepassNumber}',
                    'Status: ${gp.status}',
                    'Vehicle: ${gp.vehicleNumber ?? '-'}',
                    'Driver: ${gp.driverName ?? '-'}',
                    'Items: ${gp.totalItems}',
                    'Quantity: ${gp.totalQuantity}',
                    'Weight: ${gp.totalWeight}',
                  ],
                );
                await ExportHelper.shareFile(file, subject: 'Gatepass ${gp.gatepassNumber}', text: 'Gatepass ${gp.gatepassNumber}');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showRejectDialog(Gatepass gp) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject Gatepass'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Rejection Reason'),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _runGatepassAction(
                () => widget.gatepassService.rejectGatepass(gp.id!, widget.userId, controller.text),
                'Gatepass ${gp.gatepassNumber} rejected',
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }

  void _showCompleteDialog(Gatepass gp) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Complete Gatepass'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Completion Notes'),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _runGatepassAction(
                () => widget.gatepassService.completeGatepass(gp.id!, widget.userId, notes: controller.text),
                'Gatepass ${gp.gatepassNumber} completed',
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
            child: const Text('Complete'),
          ),
        ],
      ),
    );
  }


  Future<void> _exportCsv() async {
    final file = await ExportHelper.saveCsv(
      'gatepasses',
      ['id','number','status','vehicle','driver','items','qty','weight','requestedDate'],
      _gatepasses.map((g) => [g.id, g.gatepassNumber, g.status, g.vehicleNumber ?? '', g.driverName ?? '', g.totalItems, g.totalQuantity, g.totalWeight, g.requestedDate ?? '']).toList(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('CSV saved: ${file.path}')));
    await ExportHelper.shareFile(file, subject: 'Gatepass CSV export');
  }

  Future<void> _exportPdf() async {
    final lines = _gatepasses.take(200).map((g) => '${g.gatepassNumber} | ${g.status} | ${g.vehicleNumber ?? '-'} | items:${g.totalItems} qty:${g.totalQuantity}').toList();
    final file = await ExportHelper.saveSimplePdf('gatepasses', 'Gatepass Report', lines.isEmpty ? ['No gatepasses'] : lines);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF saved: ${file.path}')));
    await ExportHelper.shareFile(file, subject: 'Gatepass PDF report');
  }
  void _showQRCode(Gatepass gp) {
    final qrData = widget.barcodeService.generateGatepassQR(gp);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('QR Code: ${gp.gatepassNumber}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // QR code would be displayed here using a QR code widget
            Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                color: AppColors.frost,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.qr_code_2_rounded, size: 48, color: AppColors.muted),
                    SizedBox(height: 8),
                    Text('QR Code\n(Use qr_flutter package)', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            SelectableText(qrData),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }

  String _getTypeName(int typeId) {
    return _gatepassTypes.firstWhere((t) => t.id == typeId, orElse: () => GatepassType(code: '', name: 'Unknown')).name;
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'COMPLETED': return AppColors.success;
      case 'ACTIVE': return AppColors.cyan;
      case 'APPROVED': return AppColors.violet;
      case 'SUBMITTED': return AppColors.amber;
      case 'REJECTED': return AppColors.danger;
      case 'CANCELLED': return AppColors.muted;
      case 'DRAFT': return AppColors.slate;
      case 'EXPIRED': return AppColors.rose;
      default: return AppColors.muted;
    }
  }
}

class _GatepassForm extends StatefulWidget {
  final GatepassTypeService gatepassTypeService;
  final GatepassService gatepassService;
  final GatepassItemService gatepassItemService;
  final List<GatepassType> gatepassTypes;
  final InventoryService inventoryService;
  final VoidCallback onSaved;

  const _GatepassForm({
    required this.gatepassTypeService,
    required this.gatepassService,
    required this.gatepassItemService,
    required this.gatepassTypes,
    required this.inventoryService,
    required this.onSaved,
  });

  @override
  State<_GatepassForm> createState() => _GatepassFormState();
}

class _GatepassFormState extends State<_GatepassForm> {
  final _formKey = GlobalKey<FormState>();
  GatepassType? _selectedType;
  String _referenceType = 'SALES_ORDER';
  int? _referenceId;
  int? _partyId;
  String _priority = 'NORMAL';
  String _vehicleNumber = '';
  String _vehicleType = '';
  String _driverName = '';
  String _driverPhone = '';
  String _driverLicense = '';
  DateTime? _validFrom;
  DateTime? _validTo;
  int? _entryGateId;
  int? _exitGateId;
  String _originLocation = '';
  String _destinationLocation = '';
  final List<_GatepassItemForm> _items = [];

  @override
  void initState() {
    super.initState();
    _items.add(_GatepassItemForm(inventoryService: widget.inventoryService));
  }

  void _addItem() => setState(() => _items.add(_GatepassItemForm(inventoryService: widget.inventoryService)));
  void _removeItem(int index) => setState(() => _items.removeAt(index));

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final gatepass = Gatepass(
      gatepassNumber: 'GP-${DateTime.now().millisecondsSinceEpoch}',
      gatepassTypeId: _selectedType!.id!,
      referenceType: _referenceType,
      referenceId: _referenceId,
      partyId: _partyId,
      priority: _priority,
      vehicleNumber: _vehicleNumber,
      vehicleType: _vehicleType,
      driverName: _driverName,
      driverPhone: _driverPhone,
      driverLicense: _driverLicense,
      requestedDate: DateTime.now().millisecondsSinceEpoch,
      validFrom: _validFrom?.millisecondsSinceEpoch,
      validTo: _validTo?.millisecondsSinceEpoch,
      entryGateId: _entryGateId,
      exitGateId: _exitGateId,
      originLocation: _originLocation,
      destinationLocation: _destinationLocation,
      totalItems: _items.length,
      totalQuantity: _items.fold(0, (sum, i) => sum + i.quantity),
      totalWeight: _items.fold(0, (sum, i) => sum + (i.totalWeight ?? 0)),
      totalPackages: _items.fold(0, (sum, i) => sum + i.packages),
      createdBy: 1,
    );

    final gatepassId = await widget.gatepassService.createGatepass(gatepass);

    for (var itemForm in _items) {
      if (itemForm.itemId != null) {
        await widget.gatepassItemService.addGatepassItem(GatepassItem(
          gatepassId: gatepassId,
          itemId: itemForm.itemId,
          description: itemForm.description,
          quantity: itemForm.quantity,
          unit: itemForm.unit,
          weightPerUnit: itemForm.weightPerUnit,
          totalWeight: itemForm.totalWeight,
          packages: itemForm.packages,
          packageType: itemForm.packageType,
        ));
      }
    }

    widget.onSaved();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gatepass created: ${gatepass.gatepassNumber}')),
      );
      _formKey.currentState!.reset();
      setState(() {
        _items.clear();
        _items.add(_GatepassItemForm(inventoryService: widget.inventoryService));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader('Create new gatepass', subtitle: 'Reference, vehicle, validity and item details in one pass'),
          const SizedBox(height: 14),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Gatepass details', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink)),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final cols = w >= 620 ? 2 : 1;
                    final fieldWidth = (w - (cols - 1) * 12) / cols;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: fieldWidth,
                          child: DropdownButtonFormField<GatepassType>(
                            value: _selectedType,
                            decoration: const InputDecoration(labelText: 'Gatepass Type *', prefixIcon: Icon(Icons.category_outlined, size: 19)),
                            items: widget.gatepassTypes.map((t) => DropdownMenuItem(value: t, child: Text(t.name))).toList(),
                            onChanged: (v) => setState(() => _selectedType = v),
                            validator: (v) => v == null ? 'Required' : null,
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: DropdownButtonFormField<String>(
                            value: _referenceType,
                            decoration: const InputDecoration(labelText: 'Reference Type', prefixIcon: Icon(Icons.confirmation_number_outlined, size: 19)),
                            items: ['SALES_ORDER', 'PURCHASE_ORDER', 'TRANSFER', 'RETURN', 'SCRAP', 'OTHER']
                                .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                            onChanged: (v) => setState(() => _referenceType = v!),
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            decoration: const InputDecoration(labelText: 'Reference ID', prefixIcon: Icon(Icons.tag_outlined, size: 19)),
                            keyboardType: TextInputType.number,
                            onChanged: (v) => _referenceId = int.tryParse(v),
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: DropdownButtonFormField<String>(
                            value: _priority,
                            decoration: const InputDecoration(labelText: 'Priority', prefixIcon: Icon(Icons.flag_outlined, size: 19)),
                            items: ['LOW', 'NORMAL', 'HIGH', 'URGENT'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                            onChanged: (v) => setState(() => _priority = v!),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Vehicle & driver', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink)),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final cols = w >= 620 ? 2 : 1;
                    final fieldWidth = (w - (cols - 1) * 12) / cols;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            decoration: const InputDecoration(labelText: 'Vehicle Number *', prefixIcon: Icon(Icons.directions_car_outlined, size: 19)),
                            onChanged: (v) => _vehicleNumber = v,
                            validator: (v) => v!.isEmpty ? 'Required' : null,
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            decoration: const InputDecoration(labelText: 'Vehicle Type', prefixIcon: Icon(Icons.local_shipping_outlined, size: 19)),
                            onChanged: (v) => _vehicleType = v,
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            decoration: const InputDecoration(labelText: 'Driver Name *', prefixIcon: Icon(Icons.person_outline, size: 19)),
                            onChanged: (v) => _driverName = v,
                            validator: (v) => v!.isEmpty ? 'Required' : null,
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            decoration: const InputDecoration(labelText: 'Driver Phone', prefixIcon: Icon(Icons.call_outlined, size: 19)),
                            keyboardType: TextInputType.phone,
                            onChanged: (v) => _driverPhone = v,
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            decoration: const InputDecoration(labelText: 'Driver License', prefixIcon: Icon(Icons.badge_outlined, size: 19)),
                            onChanged: (v) => _driverLicense = v,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Validity & locations', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        decoration: const InputDecoration(labelText: 'Valid From', prefixIcon: Icon(Icons.event_available_outlined, size: 19)),
                        readOnly: true,
                        onTap: () async {
                          final date = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                          if (date != null) setState(() => _validFrom = date);
                        },
                        controller: TextEditingController(text: _validFrom != null ? DateFormat('yyyy-MM-dd').format(_validFrom!) : ''),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        decoration: const InputDecoration(labelText: 'Valid To', prefixIcon: Icon(Icons.event_outlined, size: 19)),
                        readOnly: true,
                        onTap: () async {
                          final date = await showDatePicker(context: context, initialDate: DateTime.now().add(const Duration(days: 1)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                          if (date != null) setState(() => _validTo = date);
                        },
                        controller: TextEditingController(text: _validTo != null ? DateFormat('yyyy-MM-dd').format(_validTo!) : ''),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final cols = w >= 620 ? 2 : 1;
                    final fieldWidth = (w - (cols - 1) * 12) / cols;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            decoration: const InputDecoration(labelText: 'Origin Location', prefixIcon: Icon(Icons.trip_origin, size: 19)),
                            onChanged: (v) => _originLocation = v,
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            decoration: const InputDecoration(labelText: 'Destination Location', prefixIcon: Icon(Icons.place_outlined, size: 19)),
                            onChanged: (v) => _destinationLocation = v,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SectionHeader('Items', subtitle: 'Add every stock item leaving the facility'),
          const SizedBox(height: 10),
          ..._items.asMap().entries.map((entry) {
            int index = entry.key;
            var itemForm = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SurfaceCard(
                padding: const EdgeInsets.all(13),
                radius: 18,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const AppIconTile(Icons.inventory_2_outlined, AppColors.teal, size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('Item ${index + 1}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink)),
                        ),
                        if (_items.length > 1)
                          IconButton(
                            tooltip: 'Remove item',
                            onPressed: () => _removeItem(index),
                            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 20),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    itemForm.buildForm(),
                  ],
                ),
              ),
            );
          }),
          TextButton.icon(
            icon: const Icon(Icons.add_rounded, size: 19),
            label: const Text('Add Item'),
            onPressed: _addItem,
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: 260,
            child: PrimaryButton(
              label: 'Create Gatepass',
              icon: Icons.save_rounded,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    );
  }
}

class _GatepassItemForm {
  final InventoryService inventoryService;
  int? itemId;
  String description = '';
  double quantity = 0;
  String unit = 'PCS';
  double? weightPerUnit;
  double? totalWeight;
  int packages = 1;
  String? packageType;

  _GatepassItemForm({required this.inventoryService});

  Widget buildForm() {
    return Column(
      children: [
        TextFormField(
          decoration: const InputDecoration(labelText: 'Description / SKU', prefixIcon: Icon(Icons.label_outline_rounded, size: 19)),
          onChanged: (v) => description = v,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                decoration: const InputDecoration(labelText: 'Quantity', prefixIcon: Icon(Icons.numbers_rounded, size: 19)),
                keyboardType: TextInputType.number,
                onChanged: (v) => quantity = double.tryParse(v) ?? 0,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextFormField(
                decoration: const InputDecoration(labelText: 'Unit', prefixIcon: Icon(Icons.straighten_rounded, size: 19)),
                onChanged: (v) => unit = v,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                decoration: const InputDecoration(labelText: 'Weight/Unit (kg)', prefixIcon: Icon(Icons.monitor_weight_outlined, size: 19)),
                keyboardType: TextInputType.number,
                onChanged: (v) => weightPerUnit = double.tryParse(v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextFormField(
                decoration: const InputDecoration(labelText: 'Packages', prefixIcon: Icon(Icons.widgets_outlined, size: 19)),
                keyboardType: TextInputType.number,
                onChanged: (v) => packages = int.tryParse(v) ?? 1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextFormField(
          decoration: const InputDecoration(labelText: 'Package Type', prefixIcon: Icon(Icons.inventory_2_outlined, size: 19)),
          onChanged: (v) => packageType = v,
        ),
      ],
    );
  }
}

class _DispatchScheduleTab extends StatefulWidget {
  final DispatchScheduleService dispatchScheduleService;
  final LoadingBayService loadingBayService;

  const _DispatchScheduleTab({
    required this.dispatchScheduleService,
    required this.loadingBayService,
  });

  @override
  State<_DispatchScheduleTab> createState() => _DispatchScheduleTabState();
}

class _DispatchScheduleTabState extends State<_DispatchScheduleTab> {
  List<DispatchSchedule> _schedules = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final today = DateTime.now().millisecondsSinceEpoch;
    final schedules = await widget.dispatchScheduleService.getDispatchSchedules(date: today);
    await widget.loadingBayService.getLoadingBays();
    setState(() {
      _schedules = schedules;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return _loading
        ? const Center(child: CircularProgressIndicator())
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: SectionHeader(
                  'Today\'s dispatch schedule',
                  subtitle: '${_schedules.length} schedule${_schedules.length == 1 ? '' : 's'} planned for today',
                  trailing: FilledButton.icon(
                    onPressed: _showScheduleDialog,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Schedule'),
                  ),
                ),
              ),
              Expanded(
                child: _schedules.isEmpty
                    ? const EmptyState(
                        icon: Icons.event_available_outlined,
                        title: 'No dispatches scheduled',
                        message: 'Use "Schedule Dispatch" to plan loading bay slots for today.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: _schedules.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) => _scheduleCard(_schedules[index]),
                      ),
              ),
            ],
          );
  }

  Widget _scheduleCard(DispatchSchedule s) {
    final color = _getStatusColor(s.status);
    final start = DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(s.scheduledStart ?? 0));
    final end = DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(s.scheduledEnd ?? 0));
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconTile(Icons.schedule_outlined, color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.scheduleNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(s.status, color, compact: true),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$start - $end',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.teal),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _inlineMeta(Icons.confirmation_number_outlined, 'Gatepass ${s.gatepassId ?? '-'}'),
                    _inlineMeta(Icons.warehouse_outlined, 'Bay ${s.loadingBayId ?? '-'}'),
                  ],
                ),
              ],
            ),
          ),
        ],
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

  void _showScheduleDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create Dispatch Schedule'),
        content: const Text('Dispatch scheduling form would go here'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('Create')),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'COMPLETED': return AppColors.success;
      case 'IN_PROGRESS': return AppColors.cyan;
      case 'SCHEDULED': return AppColors.amber;
      case 'DELAYED': return AppColors.danger;
      case 'CANCELLED': return AppColors.muted;
      default: return AppColors.muted;
    }
  }
}

class _GatepassDetailSheet extends StatelessWidget {
  final Gatepass gatepass;
  final GatepassService gatepassService;
  final GatepassItemService gatepassItemService;
  final ScrollController scrollController;

  const _GatepassDetailSheet({
    required this.gatepass,
    required this.gatepassService,
    required this.gatepassItemService,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final color = _getStatusColor(gatepass.status);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIconTile(Icons.receipt_long_rounded, color, size: 50),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      gatepass.gatepassNumber,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2),
                    ),
                    const SizedBox(height: 6),
                    StatusPill.forStatus(gatepass.status),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: ListView(
              controller: scrollController,
              children: [
                SurfaceCard(
                  padding: const EdgeInsets.all(14),
                  radius: 18,
                  child: Column(
                    children: [
                      _buildDetailRow(Icons.category_outlined, 'Type', 'N/A'),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.directions_car_outlined, 'Vehicle', gatepass.vehicleNumber ?? 'N/A'),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.person_outline, 'Driver', gatepass.driverName ?? 'N/A'),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.call_outlined, 'Driver Phone', gatepass.driverPhone ?? 'N/A'),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.flag_outlined, 'Status', gatepass.status),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.priority_high_outlined, 'Priority', gatepass.priority),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.schedule_outlined, 'Requested', DateFormat('MMM dd, yyyy HH:mm').format(DateTime.fromMillisecondsSinceEpoch(gatepass.requestedDate ?? 0))),
                      if (gatepass.validFrom != null) ...[
                        const Divider(height: 20),
                        _buildDetailRow(Icons.event_available_outlined, 'Valid From', DateFormat('MMM dd, yyyy').format(DateTime.fromMillisecondsSinceEpoch(gatepass.validFrom!))),
                      ],
                      if (gatepass.validTo != null) ...[
                        const Divider(height: 20),
                        _buildDetailRow(Icons.event_outlined, 'Valid To', DateFormat('MMM dd, yyyy').format(DateTime.fromMillisecondsSinceEpoch(gatepass.validTo!))),
                      ],
                      if (gatepass.actualEntryTime != null) ...[
                        const Divider(height: 20),
                        _buildDetailRow(Icons.login, 'Entry Time', DateFormat('MMM dd, yyyy HH:mm').format(DateTime.fromMillisecondsSinceEpoch(gatepass.actualEntryTime!))),
                      ],
                      if (gatepass.actualExitTime != null) ...[
                        const Divider(height: 20),
                        _buildDetailRow(Icons.logout, 'Exit Time', DateFormat('MMM dd, yyyy HH:mm').format(DateTime.fromMillisecondsSinceEpoch(gatepass.actualExitTime!))),
                      ],
                      const Divider(height: 20),
                      _buildDetailRow(Icons.trip_origin, 'Origin', gatepass.originLocation ?? 'N/A'),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.place_outlined, 'Destination', gatepass.destinationLocation ?? 'N/A'),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.inventory_2_outlined, 'Total Items', gatepass.totalItems.toString()),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.format_list_numbered, 'Total Quantity', gatepass.totalQuantity.toString()),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.monitor_weight_outlined, 'Total Weight', '${gatepass.totalWeight.toStringAsFixed(1)} kg'),
                      const Divider(height: 20),
                      _buildDetailRow(Icons.widgets_outlined, 'Total Packages', gatepass.totalPackages.toString()),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const SectionHeader('Items'),
                const SizedBox(height: 10),
                FutureBuilder<List<GatepassItem>>(
                  future: gatepassItemService.getGatepassItems(gatepass.id!),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final items = snapshot.data!;
                    if (items.isEmpty) {
                      return const EmptyState(
                        icon: Icons.inventory_2_outlined,
                        title: 'No items on this gatepass',
                        message: 'Line items added to this gatepass will be listed here.',
                      );
                    }
                    return Column(
                      children: items.map((item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SurfaceCard(
                          padding: const EdgeInsets.all(12),
                          radius: 16,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.description ?? 'Item ${item.itemId}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Qty: ${item.quantity} ${item.unit}  •  Weight: ${item.totalWeight?.toStringAsFixed(1) ?? '0'} kg  •  Packages: ${item.packages}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              StatusPill(item.verificationStatus, _getVerificationColor(item.verificationStatus), compact: true),
                            ],
                          ),
                        ),
                      )).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 19, color: AppColors.teal),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.muted))),
        const SizedBox(width: 8),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
      ],
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'COMPLETED': return AppColors.success;
      case 'ACTIVE': return AppColors.cyan;
      case 'APPROVED': return AppColors.violet;
      case 'SUBMITTED': return AppColors.amber;
      case 'REJECTED': return AppColors.danger;
      case 'CANCELLED': return AppColors.muted;
      case 'DRAFT': return AppColors.slate;
      case 'EXPIRED': return AppColors.rose;
      default: return AppColors.muted;
    }
  }

  Color _getVerificationColor(String status) {
    switch (status) {
      case 'VERIFIED': return AppColors.success;
      case 'SHORT': return AppColors.amber;
      case 'EXCESS': return AppColors.danger;
      case 'DAMAGED': return AppColors.rose;
      default: return AppColors.muted;
    }
  }
}