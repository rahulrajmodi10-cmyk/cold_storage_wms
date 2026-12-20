// lib/screens/logistics_dashboard.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/carrier_vehicle_service.dart';
import '../services/shipment_service.dart';
import '../services/freight_service.dart';
import '../services/logistics_analytics_service.dart';
import '../models/logistics_models.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class LogisticsDashboard extends StatefulWidget {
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

  const LogisticsDashboard({
    super.key,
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
  });

  @override
  State<LogisticsDashboard> createState() => _LogisticsDashboardState();
}

class _LogisticsDashboardState extends State<LogisticsDashboard> {
  Map<String, dynamic>? _shipmentSummary;
  List<Map<String, dynamic>> _carrierPerformance = [];
  List<Map<String, dynamic>> _vehicleUtilization = [];
  List<Vehicle> _vehicles = [];
  List<Shipment> _activeShipments = [];
  bool _loading = true;
  int _selectedPeriod = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final now = DateTime.now();
    int fromDate, toDate;

    switch (_selectedPeriod) {
      case 0:
        fromDate = DateTime(now.year, now.month, 1).millisecondsSinceEpoch;
        toDate = now.millisecondsSinceEpoch;
        break;
      case 1:
        fromDate = DateTime(now.year, now.month - 1, 1).millisecondsSinceEpoch;
        toDate = DateTime(now.year, now.month, 0).millisecondsSinceEpoch;
        break;
      case 2:
        int quarterStart = ((now.month - 1) ~/ 3) * 3 + 1;
        fromDate = DateTime(now.year, quarterStart, 1).millisecondsSinceEpoch;
        toDate = now.millisecondsSinceEpoch;
        break;
      case 3:
        fromDate = DateTime(now.year, 1, 1).millisecondsSinceEpoch;
        toDate = now.millisecondsSinceEpoch;
        break;
      default:
        fromDate = DateTime(now.year, now.month, 1).millisecondsSinceEpoch;
        toDate = now.millisecondsSinceEpoch;
    }

    final results = await Future.wait([
      widget.logisticsAnalyticsService.getShipmentSummary(fromDate, toDate),
      widget.logisticsAnalyticsService.getCarrierPerformance(fromDate, toDate),
      widget.logisticsAnalyticsService.getVehicleUtilization(fromDate, toDate),
      widget.vehicleService.getVehicles(),
      widget.shipmentService.getShipments(status: 'IN_TRANSIT', limit: 10),
    ]);

    setState(() {
      _shipmentSummary = results[0] as Map<String, dynamic>;
      _carrierPerformance = results[1] as List<Map<String, dynamic>>;
      _vehicleUtilization = results[2] as List<Map<String, dynamic>>;
      _vehicles = results[3] as List<Vehicle>;
      _activeShipments = results[4] as List<Shipment>;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        toolbarHeight: 66,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Logistics',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3),
            ),
            Text(
              'Shipments, carriers, vehicles and freight analytics',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.frost,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.line),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _selectedPeriod,
                  dropdownColor: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink),
                  icon: const Icon(Icons.expand_more_rounded, size: 20, color: AppColors.muted),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('This Month')),
                    DropdownMenuItem(value: 1, child: Text('Last Month')),
                    DropdownMenuItem(value: 2, child: Text('This Quarter')),
                    DropdownMenuItem(value: 3, child: Text('This Year')),
                  ],
                  onChanged: (value) {
                    setState(() => _selectedPeriod = value!);
                    _loadData();
                  },
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, size: 21),
            onPressed: _loadData,
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: AppBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                color: AppColors.teal,
                onRefresh: _loadData,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildShipmentSummary(),
                          const SizedBox(height: 18),
                          _buildActiveShipments(),
                          const SizedBox(height: 18),
                          _buildVehicleStatus(),
                          const SizedBox(height: 18),
                          _buildCarrierPerformance(),
                          const SizedBox(height: 18),
                          _buildVehicleUtilization(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildShipmentSummary() {
    final total = _shipmentSummary?['total_shipments'] as int? ?? 0;
    final delivered = _shipmentSummary?['delivered'] as int? ?? 0;
    final cancelled = _shipmentSummary?['cancelled'] as int? ?? 0;
    final inProgress = _shipmentSummary?['in_progress'] as int? ?? 0;
    final totalWeight = _shipmentSummary?['total_weight'] as double? ?? 0;
    final totalVolume = _shipmentSummary?['total_volume'] as double? ?? 0;
    final totalFreight = _shipmentSummary?['total_freight'] as double? ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Shipment summary', subtitle: 'Key movement metrics for the selected period'),
        const SizedBox(height: 12),
        _statGrid([
          _buildStatCard('Total', total.toString(), Icons.local_shipping_rounded, AppColors.cyan),
          _buildStatCard('Delivered', delivered.toString(), Icons.check_circle_rounded, AppColors.success),
          _buildStatCard('In Transit', inProgress.toString(), Icons.local_shipping_rounded, AppColors.sky),
          _buildStatCard('Cancelled', cancelled.toString(), Icons.cancel_rounded, AppColors.danger),
        ]),
        const SizedBox(height: 12),
        _statGrid([
          _buildStatCard('Total Weight', '${totalWeight.toStringAsFixed(1)} kg', Icons.fitness_center_rounded, AppColors.violet),
          _buildStatCard('Total Volume', '${totalVolume.toStringAsFixed(1)} m³', Icons.crop_free_rounded, AppColors.teal),
          _buildStatCard('Total Freight', NumberFormat.currency(symbol: '₹').format(totalFreight), Icons.attach_money_rounded, AppColors.success),
        ]),
      ],
    );
  }

  /// Lays [cards] out in a responsive grid: full count on wide screens,
  /// two per row on phones, one per row on very narrow widths.
  Widget _statGrid(List<Widget> cards) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final cols = w >= 860 ? cards.length : (w >= 520 ? 2 : 1);
        final effective = cols < 1 ? 1 : (cols > cards.length ? cards.length : cols);
        final rows = <Widget>[];
        for (var i = 0; i < cards.length; i += effective) {
          final end = (i + effective) > cards.length ? cards.length : (i + effective);
          final chunk = cards.sublist(i, end);
          final cw = (w - (chunk.length - 1) * 12) / chunk.length;
          rows.add(
            Row(
              children: [
                for (var j = 0; j < chunk.length; j++) ...[
                  if (j > 0) const SizedBox(width: 12),
                  SizedBox(width: cw, child: chunk[j]),
                ],
              ],
            ),
          );
          if (end < cards.length) rows.add(const SizedBox(height: 12));
        }
        return Column(children: rows);
      },
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconTile(icon, color, size: 38),
          const SizedBox(height: 12),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: AppColors.ink),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveShipments() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Active shipments',
          subtitle: 'Loads currently moving through the network',
          trailing: TextButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.list_rounded, size: 17),
            label: const Text('View All'),
          ),
        ),
        const SizedBox(height: 10),
        if (_activeShipments.isEmpty)
          const SurfaceCard(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: EmptyState(
              icon: Icons.local_shipping_outlined,
              title: 'No active shipments',
              message: 'Shipments currently in transit will appear here as soon as they are dispatched.',
            ),
          )
        else
          SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < _activeShipments.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _shipmentRow(_activeShipments[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _shipmentRow(Shipment s) {
    final color = _getStatusColor(s.status);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {},
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AppIconTile(Icons.local_shipping_rounded, color, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.shipmentNumber,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${s.originAddress} → ${s.destinationAddress}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.slate),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Vehicle: ${s.vehicleId ?? 'N/A'} | Driver: ${s.driverName ?? 'N/A'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(s.status.replaceAll('_', ' '), color, compact: true),
            ],
          ),
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'DELIVERED': return AppColors.success;
      case 'IN_TRANSIT': return AppColors.cyan;
      case 'LOADED': return AppColors.amber;
      case 'ARRIVED': return AppColors.indigo;
      case 'CANCELLED': return AppColors.danger;
      default: return AppColors.muted;
    }
  }

  Widget _buildVehicleStatus() {
    int available = _vehicles.where((v) => v.status == 'AVAILABLE').length;
    int inTransit = _vehicles.where((v) => v.status == 'IN_TRANSIT').length;
    int maintenance = _vehicles.where((v) => v.status == 'MAINTENANCE').length;

    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader('Vehicle status', subtitle: 'Fleet availability at a glance'),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _buildVehicleStatusItem('Available', available, AppColors.success, Icons.check_circle_rounded)),
              Expanded(child: _buildVehicleStatusItem('In Transit', inTransit, AppColors.cyan, Icons.local_shipping_rounded)),
              Expanded(child: _buildVehicleStatusItem('Maintenance', maintenance, AppColors.danger, Icons.build_rounded)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleStatusItem(String label, int count, Color color, IconData icon) {
    return Column(
      children: [
        AppIconTile(icon, color, size: 44),
        const SizedBox(height: 8),
        Text(
          count.toString(),
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: color),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _buildCarrierPerformance() {
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader('Carrier performance', subtitle: 'Deliveries, cancellations and transit time per carrier'),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingTextStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.slate),
              headingRowHeight: 42,
              dataRowMinHeight: 44,
              dataRowMaxHeight: 52,
              columns: const [
                DataColumn(label: Text('Carrier')),
                DataColumn(label: Text('Shipments'), numeric: true),
                DataColumn(label: Text('Delivered'), numeric: true),
                DataColumn(label: Text('Cancelled'), numeric: true),
                DataColumn(label: Text('Avg Transit (hrs)'), numeric: true),
                DataColumn(label: Text('Freight'), numeric: true),
              ],
              rows: _carrierPerformance.map((c) => DataRow(cells: [
                DataCell(Text(c['carrier_name'] as String? ?? '', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink))),
                DataCell(Text((c['total_shipments'] as int? ?? 0).toString(), style: const TextStyle(fontSize: 12.5, color: AppColors.slate))),
                DataCell(Text((c['delivered'] as int? ?? 0).toString(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.success))),
                DataCell(Text((c['cancelled'] as int? ?? 0).toString(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.danger))),
                DataCell(Text((c['avg_transit_hours'] as double? ?? 0).toStringAsFixed(1), style: const TextStyle(fontSize: 12.5, color: AppColors.slate))),
                DataCell(Text(NumberFormat.currency(symbol: '₹').format(c['total_freight'] as double? ?? 0), style: const TextStyle(fontSize: 12.5, color: AppColors.slate))),
              ])).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleUtilization() {
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader('Vehicle utilization', subtitle: 'Trip counts and load factors per vehicle'),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingTextStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.slate),
              headingRowHeight: 42,
              dataRowMinHeight: 44,
              dataRowMaxHeight: 52,
              columns: const [
                DataColumn(label: Text('Vehicle')),
                DataColumn(label: Text('Type')),
                DataColumn(label: Text('Trips'), numeric: true),
                DataColumn(label: Text('Weight'), numeric: true),
                DataColumn(label: Text('Weight %'), numeric: true),
                DataColumn(label: Text('Volume %'), numeric: true),
              ],
              rows: _vehicleUtilization.map((v) => DataRow(cells: [
                DataCell(Text(v['registration_number'] as String? ?? '', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink))),
                DataCell(Text(v['vehicle_type'] as String? ?? '', style: const TextStyle(fontSize: 12.5, color: AppColors.slate))),
                DataCell(Text((v['trips'] as int? ?? 0).toString(), style: const TextStyle(fontSize: 12.5, color: AppColors.slate))),
                DataCell(Text('${(v['total_weight'] as double? ?? 0).toStringAsFixed(1)} kg', style: const TextStyle(fontSize: 12.5, color: AppColors.slate))),
                DataCell(Text('${(v['avg_weight_utilization'] as double? ?? 0).toStringAsFixed(1)}%', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.teal))),
                DataCell(Text('${(v['avg_volume_utilization'] as double? ?? 0).toStringAsFixed(1)}%', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.teal))),
              ])).toList(),
            ),
          ),
        ],
      ),
    );
  }
}