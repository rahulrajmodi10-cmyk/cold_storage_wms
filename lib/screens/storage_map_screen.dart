// lib/screens/storage_map_screen.dart
//
// Interactive floor-wise map of the cold storage: each floor is drawn
// as a plan of chamber/hall "blocks" coloured by temperature zone and
// utilization. Tapping a block shows its capacity, rack locations,
// stored items and latest temperature reading.

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../service_locator.dart';
import '../services/storage_map_service.dart';
import '../models/storage_block.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

const Map<String, (int, int)> _zoneTempPresets = {
  // zone: (minC, maxC)
  'Deep Frozen': (-30, -22),
  'Frozen': (-25, -18),
  'Chill': (0, 4),
  'Controlled': (10, 15),
  'Ambient': (15, 25),
};

Color _zoneColor(String zone) {
  switch (zone.trim().toLowerCase()) {
    case 'deep frozen':
      return const Color(0xFF1E3A8A);
    case 'frozen':
      return const Color(0xFF2563EB);
    case 'chill':
      return AppColors.cyan;
    case 'controlled':
      return const Color(0xFF059669);
    case 'ambient':
      return AppColors.amber;
    default:
      return AppColors.muted;
  }
}

String _fmtQty(double v) {
  final rounded = v.roundToDouble();
  final s = rounded == v ? rounded.toInt().toString() : v.toStringAsFixed(1);
  final parts = s.split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(',');
    buf.write(intPart[i]);
  }
  return parts.length > 1 ? '$buf.${parts[1]}' : buf.toString();
}

class StorageMapScreen extends StatefulWidget {
  final String? role;
  final int? userId;

  const StorageMapScreen({super.key, this.role, this.userId});

  @override
  State<StorageMapScreen> createState() => _StorageMapScreenState();
}

class _StorageMapScreenState extends State<StorageMapScreen> {
  late final StorageMapService _service;
  bool _loading = true;
  String? _error;
  List<String> _floors = [];
  String? _selectedFloor;
  List<StorageBlock> _allBlocks = [];
  List<StorageBlock> _floorBlocks = [];
  String _query = '';
  int? _selectedBlockId;

  bool get _canEdit => widget.role == null || widget.role == 'ADMIN' || widget.role == 'MANAGER';

  @override
  void initState() {
    super.initState();
    _service = getIt.isRegistered<StorageMapService>()
        ? getIt<StorageMapService>()
        : StorageMapService(getIt<Database>());
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _service.ensureDefaultLayout(userId: widget.userId);
      final all = await _service.listBlocks();
      final floors = await _service.listFloors();
      if (!mounted) return;
      setState(() {
        _allBlocks = all;
        _floors = floors;
        if (_selectedFloor == null || !floors.contains(_selectedFloor)) {
          _selectedFloor = floors.contains(StorageMapService.groundFloor)
              ? StorageMapService.groundFloor
              : (floors.isNotEmpty ? floors.first : null);
        }
        _floorBlocks = all.where((b) => b.floor == _selectedFloor).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  bool _matches(StorageBlock b) {
    if (_query.trim().isEmpty) return true;
    final q = _query.trim().toLowerCase();
    return b.code.toLowerCase().contains(q) ||
        b.name.toLowerCase().contains(q) ||
        b.zone.toLowerCase().contains(q) ||
        b.floor.toLowerCase().contains(q);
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
              'Storage Map',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3),
            ),
            Text(
              'Floor-wise chambers, racks and utilization',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
            ),
          ],
        ),
        actions: [
          IconButton(tooltip: 'Refresh', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded, size: 21)),
          if (_canEdit)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: IconButton.filled(
                tooltip: 'Add block',
                onPressed: () => _showBlockForm(),
                icon: const Icon(Icons.add_rounded, color: Colors.white, size: 22),
              ),
            ),
        ],
      ),
      body: AppBackground(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load the storage map',
          message: _error!,
          action: FilledButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ),
      );
    }
    if (_floors.isEmpty) {
      return Center(
        child: EmptyState(
          icon: Icons.map_outlined,
          title: 'No storage blocks yet.',
          message: 'Add your first storage block to start mapping chambers, rack locations and utilization on the floor plan.',
          action: _canEdit
              ? FilledButton.icon(
                  onPressed: () => _showBlockForm(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add your first block'),
                )
              : null,
        ),
      );
    }

    final totalCap = _allBlocks.fold(0.0, (s, b) => s + b.capacity);
    final totalUtil = _allBlocks.fold(0.0, (s, b) => s + b.currentUtilization);
    final utilPct = totalCap > 0 ? totalUtil / totalCap : 0.0;

    return RefreshIndicator(
      color: AppColors.teal,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _statsRow(totalCap, totalUtil, utilPct),
          const SizedBox(height: 14),
          TextField(
            decoration: InputDecoration(
              hintText: 'Search block code, name or zone…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(onPressed: () => setState(() => _query = ''), icon: const Icon(Icons.close_rounded, size: 19)),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final floor in _floors)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(floor),
                      selected: floor == _selectedFloor,
                      onSelected: (_) => setState(() {
                        _selectedFloor = floor;
                        _floorBlocks = _allBlocks.where((b) => b.floor == floor).toList();
                      }),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _mapCard(),
          const SizedBox(height: 10),
          _legend(),
          const SizedBox(height: 18),
          SectionHeader(
            'Blocks on ${_selectedFloor ?? ''}',
            subtitle: '${_floorBlocks.length} block${_floorBlocks.length == 1 ? '' : 's'} on this floor',
          ),
          const SizedBox(height: 10),
          if (_floorBlocks.isEmpty)
            const SurfaceCard(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: EmptyState(
                icon: Icons.filter_alt_off_rounded,
                title: 'No blocks match',
                message: 'No blocks on this floor match the current search.',
              ),
            )
          else
            for (final b in _floorBlocks)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _blockTile(b),
              ),
          const SizedBox(height: 6),
          const Text(
            'Tap any block for capacity, rack locations, stored items and its latest temperature reading.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _statsRow(double totalCap, double totalUtil, double utilPct) {
    Widget stat(String label, String value, IconData icon, Color color) => Expanded(
          child: SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            radius: 16,
            child: Column(
              children: [
                AppIconTile(icon, color, size: 32),
                const SizedBox(height: 7),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.ink, letterSpacing: -0.2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );
    return Row(
      children: [
        stat('Capacity', _fmtQty(totalCap), Icons.inventory_2_outlined, AppColors.teal),
        const SizedBox(width: 8),
        stat('Utilized', '${_fmtQty(totalUtil)} (${(utilPct * 100).toStringAsFixed(0)}%)', Icons.pie_chart_outline, AppColors.cyan),
        const SizedBox(width: 8),
        stat('Free', _fmtQty(totalCap - totalUtil), Icons.event_available_outlined, AppColors.success),
        const SizedBox(width: 8),
        stat('Blocks', '${_allBlocks.length} · ${_floors.length} floors', Icons.map_outlined, AppColors.indigo),
      ],
    );
  }

  Widget _mapCard() {
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppIconTile(Icons.maps_home_work_rounded, AppColors.teal, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedFloor ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.ink, letterSpacing: -0.2),
                    ),
                    Text(
                      '${_floorBlocks.length} blocks',
                      style: const TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AspectRatio(
            aspectRatio: StorageMapLayout.cols / StorageMapLayout.rows,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cellW = constraints.maxWidth / StorageMapLayout.cols;
                final cellH = constraints.maxHeight / StorageMapLayout.rows;
                return Stack(
                  children: [
                    // Floor plate with a subtle grid
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.frost,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.line),
                        ),
                      ),
                    ),
                    for (var x = 1; x < StorageMapLayout.cols; x++)
                      Positioned(left: x * cellW, top: 0, bottom: 0, child: Container(width: 1, color: AppColors.line)),
                    for (var y = 1; y < StorageMapLayout.rows; y++)
                      Positioned(top: y * cellH, left: 0, right: 0, child: Container(height: 1, color: AppColors.line)),
                    for (final b in _floorBlocks)
                      Positioned(
                        left: b.gridX * cellW + 2,
                        top: b.gridY * cellH + 2,
                        width: b.gridW * cellW - 4,
                        height: b.gridH * cellH - 4,
                        child: _blockRect(b),
                      ),
                    // Entrance marker (bottom centre = dock side)
                    Positioned(
                      bottom: 4,
                      left: constraints.maxWidth / 2 - 30,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.door_front_door_outlined, size: 13, color: AppColors.muted),
                          SizedBox(width: 3),
                          Text('Entrance / Dock', style: TextStyle(fontSize: 10, color: AppColors.muted)),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _blockRect(StorageBlock b) {
    final color = _zoneColor(b.zone);
    final dimmed = _query.trim().isNotEmpty && !_matches(b);
    final selected = b.id != null && b.id == _selectedBlockId;
    final alpha = dimmed ? 0.18 : 0.45 + 0.5 * b.utilizationRatio;
    final textColor = color.computeLuminance() > 0.45 ? AppColors.ink : Colors.white;
    return Material(
      color: color.withValues(alpha: alpha),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showBlockDetails(b),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? Colors.white : color.withValues(alpha: 0.9), width: selected ? 3 : 1.5),
          ),
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      b.code,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                  const Spacer(),
                  Icon(Icons.ac_unit, size: 13, color: textColor.withValues(alpha: 0.85)),
                ],
              ),
              Text(
                b.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: textColor.withValues(alpha: 0.95), fontSize: 11, fontWeight: FontWeight.w600),
              ),
              Text(
                '${b.zone} • ${b.tempRangeLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: textColor.withValues(alpha: 0.85), fontSize: 10),
              ),
              Text(
                '${(b.utilizationRatio * 100).toStringAsFixed(0)}% used',
                maxLines: 1,
                style: TextStyle(color: textColor.withValues(alpha: 0.9), fontSize: 10, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legend() {
    final zonesPresent = _floorBlocks.map((b) => b.zone).toSet().toList()..sort();
    final zones = zonesPresent.isEmpty ? StorageBlock.zones : zonesPresent;
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      radius: 16,
      child: Wrap(
        spacing: 14,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final z in zones)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: _zoneColor(z),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: _zoneColor(z).withValues(alpha: 0.4)),
                  ),
                ),
                const SizedBox(width: 6),
                Text(z, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.slate)),
              ],
            ),
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.info_outline, size: 14, color: AppColors.muted),
              SizedBox(width: 5),
              Text('Darker = fuller', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _blockTile(StorageBlock b) {
    final color = _zoneColor(b.zone);
    final dimmed = _query.trim().isNotEmpty && !_matches(b);
    return Opacity(
      opacity: dimmed ? 0.35 : 1,
      child: SurfaceCard(
        padding: const EdgeInsets.all(12),
        radius: 18,
        onTap: () => _showBlockDetails(b),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: AppGradients.soft(color),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: 0.35)),
              ),
              child: Text(
                b.code,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color.computeLuminance() > 0.45 ? AppColors.ink : color, fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    b.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.1),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${b.zone} • ${b.tempRangeLabel} • ${_fmtQty(b.currentUtilization)}/${_fmtQty(b.capacity)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 64,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${(b.utilizationRatio * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.ink),
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: b.utilizationRatio,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.18),
                    minHeight: 5,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Block detail sheet
  // ---------------------------------------------------------------------------

  void _showBlockDetails(StorageBlock block) {
    if (block.id == null) return;
    setState(() => _selectedBlockId = block.id);
    var future = _service.getBlockDetails(block.id!);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            void refresh() {
              setSheetState(() => future = _service.getBlockDetails(block.id!));
              _load();
            }

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.82,
                child: FutureBuilder<StorageBlockDetails>(
                  future: future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError || !snapshot.hasData) {
                      return Center(
                        child: Text(
                          'Could not load block details.\n${snapshot.error ?? ''}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      );
                    }
                    final d = snapshot.data!;
                    final b = d.block;
                    final color = _zoneColor(b.zone);
                    final locById = {for (final l in d.locations) l.id!: l};
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                gradient: AppGradients.soft(color),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: color.withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                b.code,
                                style: TextStyle(color: color.computeLuminance() > 0.45 ? AppColors.ink : color, fontWeight: FontWeight.w800, fontSize: 16),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${b.floor} • ${b.zone}',
                                    style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            if (_canEdit) IconButton(tooltip: 'Edit block', onPressed: () async {
                              Navigator.pop(ctx);
                              await _showBlockForm(existing: b);
                            }, icon: const Icon(Icons.edit_outlined, size: 21)),
                            if (_canEdit) IconButton(tooltip: 'Delete block', onPressed: () async {
                              final ok = await _confirmDelete(b);
                              if (ok && ctx.mounted) Navigator.pop(ctx);
                            }, icon: const Icon(Icons.delete_outline, color: AppColors.danger, size: 21)),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Chip(
                              avatar: const Icon(Icons.thermostat, size: 16, color: AppColors.teal),
                              label: Text(b.tempRangeLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            ),
                            if (d.latestTemperature != null)
                              Chip(
                                avatar: const Icon(Icons.device_thermostat, size: 16, color: AppColors.cyan),
                                label: Text(
                                  'Now ${d.latestTemperature!.toStringAsFixed(1)}°C'
                                      '${d.latestHumidity != null ? ' • ${d.latestHumidity!.toStringAsFixed(0)}% RH' : ''}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ),
                            Chip(
                              avatar: const Icon(Icons.location_on_outlined, size: 16, color: AppColors.indigo),
                              label: Text('${d.locations.length} locations', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            ),
                            Chip(
                              avatar: const Icon(Icons.inventory_2_outlined, size: 16, color: AppColors.violet),
                              label: Text('${d.items.length} items • ${_fmtQty(d.totalItemQuantity.toDouble())} units', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Capacity used', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
                            Flexible(
                              child: Text(
                                '${_fmtQty(b.currentUtilization)} / ${_fmtQty(b.capacity)}  •  ${_fmtQty(b.freeCapacity)} free',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.slate),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: b.utilizationRatio,
                          color: color,
                          backgroundColor: color.withValues(alpha: 0.15),
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(height: 20),
                        SectionHeader(
                          'Rack locations in this block',
                          trailing: _canEdit
                              ? TextButton.icon(
                                  onPressed: () => _showAssignDialog(b, refresh),
                                  icon: const Icon(Icons.link, size: 17),
                                  label: const Text('Assign location'),
                                )
                              : null,
                        ),
                        const SizedBox(height: 4),
                        if (d.locations.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'No rack locations assigned yet. Use “Assign location” to place rack-shelf-bin locations on this map.',
                              style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.45),
                            ),
                          )
                        else
                          SurfaceCard(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                            radius: 16,
                            child: Column(
                              children: [
                                for (final loc in d.locations)
                                  ListTile(
                                    dense: true,
                                    leading: const Icon(Icons.view_module_outlined, size: 20),
                                    title: Text(loc.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    subtitle: Text('${loc.zone} • ${_fmtQty(loc.currentUtilization)}/${_fmtQty(loc.capacity)} used'),
                                    trailing: _canEdit
                                        ? IconButton(
                                            tooltip: 'Remove from block',
                                            onPressed: () async {
                                              await _service.assignLocationToBlock(loc.id!, null, userId: widget.userId);
                                              refresh();
                                            },
                                            icon: const Icon(Icons.link_off, size: 18),
                                          )
                                        : null,
                                  ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 18),
                        const SectionHeader('Items stored here'),
                        const SizedBox(height: 4),
                        if (d.items.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'No items are currently stored at locations in this block.',
                              style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                            ),
                          )
                        else
                          SurfaceCard(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                            radius: 16,
                            child: Column(
                              children: [
                                for (final item in d.items)
                                  ListTile(
                                    dense: true,
                                    leading: const Icon(Icons.inventory_outlined, size: 20),
                                    title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    subtitle: Text('${item.sku}${locById[item.locationId] != null ? ' • ${locById[item.locationId]!.displayName}' : ''}'),
                                    trailing: Text(
                                      '${_fmtQty(item.quantity.toDouble())} ${item.unit}',
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showAssignDialog(StorageBlock block, VoidCallback onAssigned) async {
    final unassigned = await _service.listUnassignedLocations();
    if (!mounted) return;
    if (unassigned.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No unassigned rack locations. Create locations first (Inventory → Locations).')));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Assign to ${block.code}'),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final loc in unassigned)
                ListTile(
                  leading: const Icon(Icons.view_module_outlined),
                  title: Text(loc.displayName),
                  subtitle: Text('${loc.zone} • ${_fmtQty(loc.currentUtilization)}/${_fmtQty(loc.capacity)} used'),
                  onTap: () async {
                    await _service.assignLocationToBlock(loc.id!, block.id, userId: widget.userId);
                    if (ctx.mounted) Navigator.pop(ctx);
                    onAssigned();
                  },
                ),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel'))],
      ),
    );
  }

  Future<bool> _confirmDelete(StorageBlock block) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete block ${block.code}?'),
        content: Text('${block.name} on ${block.floor} will be removed from the map. Its rack locations are kept and become unassigned.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && block.id != null) {
      await _service.deleteBlock(block.id!, userId: widget.userId);
      if (mounted) {
        setState(() => _selectedBlockId = null);
        await _load();
      }
    }
    return ok ?? false;
  }

  // ---------------------------------------------------------------------------
  // Add / edit block form
  // ---------------------------------------------------------------------------

  Future<void> _showBlockForm({StorageBlock? existing}) async {
    final isNew = existing == null;
    var gridX = existing?.gridX ?? 0;
    var gridY = existing?.gridY ?? 0;
    if (isNew) {
      final pos = await _service.findFreeGridPosition(_selectedFloor ?? StorageMapService.groundFloor, 4, 3);
      if (pos != null) {
        gridX = pos.x;
        gridY = pos.y;
      }
    }

    final codeC = TextEditingController(text: existing?.code ?? '');
    final nameC = TextEditingController(text: existing?.name ?? '');
    final floorC = TextEditingController(text: existing?.floor ?? _selectedFloor ?? StorageMapService.groundFloor);
    var zone = existing?.zone ?? 'Frozen';
    final tempMinC = TextEditingController(text: (existing?.tempMin ?? _zoneTempPresets[zone]?.$1)?.toString() ?? '');
    final tempMaxC = TextEditingController(text: (existing?.tempMax ?? _zoneTempPresets[zone]?.$2)?.toString() ?? '');
    final capC = TextEditingController(text: existing == null ? '' : _fmtQty(existing.capacity).replaceAll(',', ''));
    final utilC = TextEditingController(text: existing == null ? '0' : _fmtQty(existing.currentUtilization).replaceAll(',', ''));
    final xC = TextEditingController(text: '$gridX');
    final yC = TextEditingController(text: '$gridY');
    final wC = TextEditingController(text: '${existing?.gridW ?? 4}');
    final hC = TextEditingController(text: '${existing?.gridH ?? 3}');
    final formKey = GlobalKey<FormState>();

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          double? parseDouble(TextEditingController c) => double.tryParse(c.text.trim());
          int? parseInt(TextEditingController c) => int.tryParse(c.text.trim());

          Future<void> save() async {
            if (!formKey.currentState!.validate()) return;
            final block = StorageBlock(
              id: existing?.id,
              code: codeC.text.trim(),
              name: nameC.text.trim(),
              floor: floorC.text.trim(),
              zone: zone,
              tempMin: parseDouble(tempMinC),
              tempMax: parseDouble(tempMaxC),
              capacity: parseDouble(capC) ?? 0,
              currentUtilization: parseDouble(utilC) ?? 0,
              gridX: parseInt(xC) ?? 0,
              gridY: parseInt(yC) ?? 0,
              gridW: parseInt(wC) ?? 4,
              gridH: parseInt(hC) ?? 3,
            );
            try {
              if (isNew) {
                await _service.createBlock(block, userId: widget.userId);
              } else {
                await _service.updateBlock(block, userId: widget.userId);
              }
              if (ctx.mounted) Navigator.pop(ctx);
              await _load();
            } catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e'.replaceFirst('Invalid argument(s): ', '').replaceFirst('Bad state: ', ''))));
              }
            }
          }

          Widget numField(String label, TextEditingController c, {bool integer = false}) {
            return TextFormField(
              controller: c,
              decoration: InputDecoration(labelText: label),
              keyboardType: TextInputType.numberWithOptions(decimal: !integer, signed: true),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final ok = integer ? int.tryParse(v.trim()) != null : double.tryParse(v.trim()) != null;
                return ok ? null : 'Enter a number';
              },
            );
          }

          return AlertDialog(
            title: Text(isNew ? 'Add storage block' : 'Edit block ${existing.code}'),
            content: SizedBox(
              width: 440,
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        Expanded(
                          child: TextFormField(
                            controller: codeC,
                            decoration: const InputDecoration(labelText: 'Code (e.g. A1)'),
                            textCapitalization: TextCapitalization.characters,
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: floorC,
                            decoration: const InputDecoration(labelText: 'Floor'),
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          ),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: nameC,
                        decoration: const InputDecoration(labelText: 'Name (e.g. Freezer Chamber 1)'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: StorageBlock.zones.contains(zone) ? zone : 'Ambient',
                        decoration: const InputDecoration(labelText: 'Temperature zone'),
                        items: [for (final z in StorageBlock.zones) DropdownMenuItem(value: z, child: Text(z))],
                        onChanged: (v) {
                          if (v == null) return;
                          setDialogState(() {
                            zone = v;
                            final p = _zoneTempPresets[v];
                            if (p != null) {
                              tempMinC.text = '${p.$1}';
                              tempMaxC.text = '${p.$2}';
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: numField('Min °C', tempMinC)),
                        const SizedBox(width: 12),
                        Expanded(child: numField('Max °C', tempMaxC)),
                      ]),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: numField('Capacity', capC)),
                        const SizedBox(width: 12),
                        Expanded(child: numField('Utilized', utilC)),
                      ]),
                      const SizedBox(height: 12),
                      const Align(alignment: Alignment.centerLeft, child: Text('Position on floor plan (grid cells)', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.ink))),
                      const SizedBox(height: 4),
                      Row(children: [
                        Expanded(child: numField('X', xC, integer: true)),
                        const SizedBox(width: 8),
                        Expanded(child: numField('Y', yC, integer: true)),
                        const SizedBox(width: 8),
                        Expanded(child: numField('Width', wC, integer: true)),
                        const SizedBox(width: 8),
                        Expanded(child: numField('Height', hC, integer: true)),
                      ]),
                      const SizedBox(height: 4),
                      const Text('Grid is 12 wide × 8 tall. Leave X/Y at the suggested free spot unless you want a specific place.', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(onPressed: save, child: Text(isNew ? 'Add block' : 'Save changes')),
            ],
          );
        },
      ),
    );
  }
}