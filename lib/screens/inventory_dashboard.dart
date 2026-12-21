import 'package:flutter/material.dart';
import '../services/inventory_service.dart';
import '../services/location_service.dart';
import '../models/inventory_item.dart';
import 'item_form.dart';
import '../utils/export_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class InventoryDashboard extends StatefulWidget {
  final InventoryService inventoryService;
  final LocationService locationService;

  const InventoryDashboard({
    super.key,
    required this.inventoryService,
    required this.locationService,
  });

  @override
  State<InventoryDashboard> createState() => _InventoryDashboardState();
}

class _InventoryDashboardState extends State<InventoryDashboard> {
  late InventoryService _service;
  final _searchController = TextEditingController();
  List<InventoryItem> _items = [];
  String _searchQuery = '';
  String? _filterCategory;
  String? _filterStatus;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = widget.inventoryService;
    _loadItems();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final items = await _service.searchItems(
        query: _searchQuery,
        category: _filterCategory,
        status: _filterStatus,
      );
      if (!mounted) return;
      setState(() => _items = items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _hasFilters => _searchQuery.isNotEmpty || _filterCategory != null || _filterStatus != null;

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _filterCategory = null;
      _filterStatus = null;
    });
    _loadItems();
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
            const Text('Inventory', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3)),
            Text('Search, filter and manage every stock item', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted.withValues(alpha: 0.95))),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Export inventory',
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (v) {
              if (v == 'csv') _exportCsv();
              if (v == 'pdf') _exportPdf();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'csv',
                child: Row(children: [
                  Icon(Icons.table_chart_outlined, size: 19, color: AppColors.teal),
                  SizedBox(width: 10),
                  Text('Export as CSV', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink)),
                ]),
              ),
              PopupMenuItem(
                value: 'pdf',
                child: Row(children: [
                  Icon(Icons.picture_as_pdf_outlined, size: 19, color: AppColors.teal),
                  SizedBox(width: 10),
                  Text('Export as PDF', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink)),
                ]),
              ),
            ],
            icon: const Icon(Icons.ios_share_rounded, size: 21),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _loadItems,
            icon: const Icon(Icons.refresh_rounded, size: 21),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: IconButton.filled(
              tooltip: 'Add item',
              onPressed: () => _showItemForm(),
              icon: const Icon(Icons.add_rounded, color: Colors.white, size: 22),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: SurfaceCard(
                  padding: const EdgeInsets.all(14),
                  radius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onChanged: (v) {
                          _searchQuery = v.trim();
                          _loadItems();
                        },
                        decoration: InputDecoration(
                          labelText: 'Search inventory',
                          hintText: 'Search by SKU, name or category',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchController.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _searchController.clear();
                                    _searchQuery = '';
                                    _loadItems();
                                  },
                                  icon: const Icon(Icons.close_rounded, size: 19),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              value: _filterCategory,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Category',
                                prefixIcon: Icon(Icons.category_outlined, size: 19),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                              items: [
                                const DropdownMenuItem<String?>(value: null, child: Text('All categories')),
                                ...['Produce', 'Meat', 'Dairy', 'Frozen', 'Other']
                                    .map((c) => DropdownMenuItem<String?>(value: c, child: Text(c)))
                                    ,
                              ],
                              onChanged: (v) {
                                setState(() => _filterCategory = v);
                                _loadItems();
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              value: _filterStatus,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Status',
                                prefixIcon: Icon(Icons.filter_alt_outlined, size: 19),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                              items: [
                                const DropdownMenuItem<String?>(value: null, child: Text('All statuses')),
                                ...['IN_STOCK', 'IN_TRANSIT', 'QUARANTINED', 'EXPIRED', 'DISPATCHED']
                                    .map((s) => DropdownMenuItem<String?>(value: s, child: Text(s.replaceAll('_', ' ')))),
                              ],
                              onChanged: (v) {
                                setState(() => _filterStatus = v);
                                _loadItems();
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 16, 8),
                      child: Row(
                        children: [
                          Text(
                            '${_items.length} item${_items.length == 1 ? '' : 's'}',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.slate),
                          ),
                          if (_hasFilters) ...[
                            const SizedBox(width: 10),
                            Container(
                              width: 4,
                              height: 4,
                              decoration: const BoxDecoration(color: AppColors.muted, shape: BoxShape.circle),
                            ),
                            TextButton(
                              onPressed: _clearFilters,
                              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                              child: const Text('Clear filters', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                          const Spacer(),
                          if (_loading)
                            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ],
                      ),
                    ),
                    Expanded(child: _buildList()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load inventory',
        message: _error!,
        action: FilledButton.icon(
          onPressed: _loadItems,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Try again'),
        ),
      );
    }
    if (_items.isEmpty) {
      return EmptyState(
        icon: _hasFilters ? Icons.search_off_rounded : Icons.inventory_2_rounded,
        title: _hasFilters ? 'No matching items' : 'Your inventory is empty',
        message: _hasFilters
            ? 'Try a different search or clear the filters to see all stock.'
            : 'Add your first stock item to start tracking quantities, locations and expiry dates.',
        action: _hasFilters
            ? OutlinedButton.icon(
                onPressed: _clearFilters,
                icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                label: const Text('Clear filters'),
              )
            : FilledButton.icon(
                onPressed: () => _showItemForm(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add first item'),
              ),
      );
    }
    return RefreshIndicator(
      color: AppColors.teal,
      onRefresh: _loadItems,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) => _itemCard(_items[index]),
      ),
    );
  }

  Widget _itemCard(InventoryItem item) {
    final color = _statusColor(item.status);
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      onTap: () => _showItemDetail(item),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              gradient: AppGradients.soft(color),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color.withValues(alpha: 0.16)),
            ),
            child: Icon(_statusIcon(item.status), color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.1),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item.sku}  •  ${item.category}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill.forStatus(item.status, compact: true),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _metaChip(Icons.inventory_2_outlined, '${_formatQty(item.quantity)} ${item.unit}', AppColors.ink),
                    if (item.locationId != null) _metaChip(Icons.location_on_outlined, 'Location ${item.locationId}', AppColors.muted),
                    if (item.expiryDate != null) _metaChip(Icons.event_outlined, 'Expires ${_formatDate(item.expiryDate!)}', AppColors.muted),
                    if (item.currentTemp != null) _metaChip(Icons.thermostat_outlined, '${item.currentTemp}°C', AppColors.teal),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 2),
          IconButton(
            tooltip: 'Edit item',
            onPressed: () => _showItemForm(item: item),
            icon: const Icon(Icons.edit_outlined, size: 19, color: AppColors.muted),
            visualDensity: VisualDensity.compact,
          ),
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

  String _formatQty(num qty) {
    if (qty == qty.roundToDouble()) return qty.toInt().toString();
    return qty.toStringAsFixed(2);
  }

  String _formatDate(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  /// Format [ms] as time string. Uses 24‑hour if [is24h] is true, otherwise 12‑hour with AM/PM.
  String _formatTime(int ms, {bool is24h = false}) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    if (is24h) {
      return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }
    final hour = d.hour % 12;
    final amPm = d.hour < 12 ? 'AM' : 'PM';
    return '${hour == 0 ? 12 : hour}.${d.minute.toString().padLeft(2, '0')} $amPm';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'IN_STOCK':
        return AppColors.success;
      case 'QUARANTINED':
        return AppColors.danger;
      case 'EXPIRED':
        return AppColors.muted;
      case 'DISPATCHED':
        return AppColors.cyan;
      case 'IN_TRANSIT':
        return AppColors.indigo;
      default:
        return AppColors.warning;
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'IN_STOCK':
        return Icons.inventory_2_rounded;
      case 'QUARANTINED':
        return Icons.report_problem_rounded;
      case 'EXPIRED':
        return Icons.event_busy_rounded;
      case 'DISPATCHED':
      case 'IN_TRANSIT':
        return Icons.local_shipping_rounded;
      default:
        return Icons.inventory_2_outlined;
    }
  }

  void _showItemForm({InventoryItem? item}) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ItemForm(inventoryService: _service, item: item)),
    );
    if (result == true) _loadItems();
  }

  Future<void> _exportCsv() async {
    final file = await ExportHelper.saveCsv(
      'inventory',
      ['id', 'sku', 'name', 'category', 'quantity', 'unit', 'locationId', 'status', 'expiryDate'],
      _items.map((i) => [i.id, i.sku, i.name, i.category, i.quantity, i.unit, i.locationId ?? '', i.status, i.expiryDate ?? '']).toList(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('CSV saved: ${file.path}')));
    await ExportHelper.shareFile(file, subject: 'Inventory CSV export', text: 'Inventory export (${_items.length} items)');
  }

  Future<void> _exportPdf() async {
    final lines = _items.take(200).map((i) => '${i.sku} | ${i.name} | ${i.quantity} ${i.unit} | ${i.status} | loc:${i.locationId ?? '-'}').toList();
    final file = await ExportHelper.saveSimplePdf('inventory', 'Inventory Report', lines.isEmpty ? ['No items'] : lines);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF saved: ${file.path}')));
    await ExportHelper.shareFile(file, subject: 'Inventory PDF report', text: 'Inventory report (${_items.length} items)');
  }

  void _showItemDetail(InventoryItem item) {
    final color = _statusColor(item.status);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: AppGradients.soft(color),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: color.withValues(alpha: 0.16)),
                      ),
                      child: Icon(_statusIcon(item.status), color: color, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2)),
                          const SizedBox(height: 3),
                          Text('${item.sku}  •  ${item.category}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted)),
                        ],
                      ),
                    ),
                    StatusPill.forStatus(item.status),
                  ],
                ),
                const SizedBox(height: 18),
                SurfaceCard(
                  padding: const EdgeInsets.all(14),
                  radius: 18,
                  child: Column(
                    children: [
                      _detailRow(Icons.inventory_2_outlined, 'Quantity', '${_formatQty(item.quantity)} ${item.unit}'),
                      const Divider(height: 22),
                      _detailRow(Icons.location_on_outlined, 'Location', item.locationId?.toString() ?? 'Not assigned'),
                      if (item.expiryDate != null) ...[
                        const Divider(height: 22),
                        _detailRow(Icons.event_outlined, 'Expiry date', _formatDate(item.expiryDate!)),
                      ],
                      if (item.currentTemp != null) ...[
                        const Divider(height: 22),
                        _detailRow(Icons.thermostat_outlined, 'Current temperature', '${item.currentTemp}°C'),
                      ],
                      if (item.humidity != null) ...[
                        const Divider(height: 22),
                        _detailRow(Icons.water_drop_outlined, 'Humidity', '${item.humidity}%'),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        child: const Text('Close'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PrimaryButton(
                        label: 'Edit item',
                        icon: Icons.edit_outlined,
                        height: 46,
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _showItemForm(item: item);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 19, color: AppColors.teal),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.muted))),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
      ],
    );
  }
}
