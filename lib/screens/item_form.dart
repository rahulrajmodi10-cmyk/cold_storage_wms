// lib/screens/item_form.dart

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart' show Database;
import '../service_locator.dart';
import '../services/inventory_service.dart';
import '../services/party_service.dart';
import '../models/finance_models.dart';
import '../models/inventory_item.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class ItemForm extends StatefulWidget {
  final InventoryService inventoryService;
  final InventoryItem? item;

  const ItemForm({super.key, required this.inventoryService, this.item});

  @override
  State<ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<ItemForm> {
  late InventoryService _service;
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _skuController;
  late TextEditingController _nameController;
  late TextEditingController _categoryController;
  late TextEditingController _quantityController;
  late TextEditingController _unitController;
  late TextEditingController _locationIdController;
  late TextEditingController _expiryDateController;
  late TextEditingController _minTempController;
  late TextEditingController _maxTempController;
  late TextEditingController _currentTempController;
  late TextEditingController _humidityController;
  String _status = 'IN_STOCK';
  List<Party> _parties = [];
  int? _partyId;

  @override
  void initState() {
    super.initState();
    _service = widget.inventoryService;
    _skuController = TextEditingController(text: widget.item?.sku ?? '');
    _nameController = TextEditingController(text: widget.item?.name ?? '');
    _categoryController = TextEditingController(text: widget.item?.category ?? '');
    _quantityController = TextEditingController(text: widget.item?.quantity.toString() ?? '');
    _unitController = TextEditingController(text: widget.item?.unit ?? '');
    _locationIdController = TextEditingController(text: widget.item?.locationId?.toString() ?? '');
    _expiryDateController = TextEditingController(text: widget.item?.expiryDate?.toString() ?? '');
    _minTempController = TextEditingController(text: widget.item?.minTemp?.toString() ?? '');
    _maxTempController = TextEditingController(text: widget.item?.maxTemp?.toString() ?? '');
    _currentTempController = TextEditingController(text: widget.item?.currentTemp?.toString() ?? '');
    _humidityController = TextEditingController(text: widget.item?.humidity?.toString() ?? '');
    _status = widget.item?.status ?? 'IN_STOCK';
    _partyId = widget.item?.partyId;
    _loadParties();
  }

  Future<void> _loadParties() async {
    try {
      final service = getIt.isRegistered<PartyService>()
          ? getIt<PartyService>()
          : PartyService(getIt<Database>());
      final parties = await service.getParties(activeOnly: false);
      if (!mounted) return;
      setState(() => _parties = parties);
    } catch (_) {}
  }

  @override
  void dispose() {
    _skuController.dispose();
    _nameController.dispose();
    _categoryController.dispose();
    _quantityController.dispose();
    _unitController.dispose();
    _locationIdController.dispose();
    _expiryDateController.dispose();
    _minTempController.dispose();
    _maxTempController.dispose();
    _currentTempController.dispose();
    _humidityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.item != null;

    return Scaffold(
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Item' : 'Add Item'),
      ),
      body: AppBackground(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader('Item details', subtitle: 'What is being stored'),
                            const SizedBox(height: 14),
                            _fieldGrid((w) => [
                              _formField(w, _skuController, 'SKU *',
                                  icon: Icons.qr_code_2_rounded,
                                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null),
                              _formField(w, _nameController, 'Name *',
                                  icon: Icons.label_rounded,
                                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null),
                              _formField(w, _categoryController, 'Category *',
                                  icon: Icons.category_rounded,
                                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null),
                              _formField(w, _unitController, 'Unit *',
                                  icon: Icons.straighten_rounded,
                                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null),
                            ]),
                            const SizedBox(height: 12),
                            _formField(
                              double.infinity,
                              _quantityController,
                              'Quantity *',
                              icon: Icons.numbers_rounded,
                              keyboardType: TextInputType.number,
                              validator: (v) => (int.tryParse(v ?? '') ?? -1) < 0 ? 'Must be >= 0' : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader('Storage & climate', subtitle: 'Where it lives and the conditions it needs'),
                            const SizedBox(height: 14),
                            _fieldGrid((w) => [
                              _formField(w, _locationIdController, 'Location ID',
                                  icon: Icons.location_on_rounded, keyboardType: TextInputType.number),
                              _formField(w, _expiryDateController, 'Expiry Date (ms since epoch)',
                                  icon: Icons.event_rounded, keyboardType: TextInputType.number),
                            ]),
                            const SizedBox(height: 12),
                            _fieldGrid((w) => [
                              _formField(w, _minTempController, 'Min Temp (°C)',
                                  icon: Icons.thermostat_rounded, keyboardType: TextInputType.number),
                              _formField(w, _maxTempController, 'Max Temp (°C)',
                                  icon: Icons.thermostat_rounded, keyboardType: TextInputType.number),
                            ]),
                            const SizedBox(height: 12),
                            _fieldGrid((w) => [
                              _formField(w, _currentTempController, 'Current Temp (°C)',
                                  icon: Icons.device_thermostat_rounded, keyboardType: TextInputType.number),
                              _formField(w, _humidityController, 'Humidity (%)',
                                  icon: Icons.water_drop_rounded, keyboardType: TextInputType.number),
                            ]),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SectionHeader(
                              'Ownership & status',
                              subtitle: 'Who owns the stock and how it is moving',
                              trailing: StatusPill.forStatus(_status, compact: true),
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<int?>(
                              value: _partyId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Owning party (for loans against stock)',
                                prefixIcon: Icon(Icons.groups_rounded, size: 19),
                              ),
                              items: [
                                const DropdownMenuItem<int?>(value: null, child: Text('No party (house stock)')),
                                for (final p in _parties)
                                  DropdownMenuItem<int?>(value: p.id, child: Text(p.name)),
                              ],
                              onChanged: (v) => setState(() => _partyId = v),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              value: _status,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Status',
                                prefixIcon: Icon(Icons.flag_rounded, size: 19),
                              ),
                              items: ['IN_STOCK', 'IN_TRANSIT', 'QUARANTINED', 'EXPIRED', 'DISPATCHED']
                                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                                  .toList(),
                              onChanged: (v) => setState(() => _status = v!),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      PrimaryButton(
                        label: isEdit ? 'Update' : 'Create',
                        icon: isEdit ? Icons.save_rounded : Icons.add_rounded,
                        onPressed: _save,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Responsive two-column field grid inside a card.
  Widget _fieldGrid(List<Widget> Function(double fieldWidth) fields) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final cols = w >= 620 ? 2 : 1;
        final fw = (w - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: fields(fw),
        );
      },
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final item = InventoryItem(
      id: widget.item?.id,
      sku: _skuController.text.trim(),
      name: _nameController.text.trim(),
      category: _categoryController.text.trim(),
      quantity: int.parse(_quantityController.text),
      unit: _unitController.text.trim(),
      locationId: _locationIdController.text.isNotEmpty ? int.parse(_locationIdController.text) : null,
      partyId: _partyId,
      expiryDate: _expiryDateController.text.isNotEmpty ? int.parse(_expiryDateController.text) : null,
      minTemp: _minTempController.text.isNotEmpty ? double.parse(_minTempController.text) : null,
      maxTemp: _maxTempController.text.isNotEmpty ? double.parse(_maxTempController.text) : null,
      currentTemp: _currentTempController.text.isNotEmpty ? double.parse(_currentTempController.text) : null,
      humidity: _humidityController.text.isNotEmpty ? double.parse(_humidityController.text) : null,
      status: _status,
    );

    try {
      if (widget.item == null) {
        await _service.createItem(item);
      } else {
        await _service.updateItem(item);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }
}

Widget _formField(
  double width,
  TextEditingController c,
  String label, {
  IconData? icon,
  TextInputType? keyboardType,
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
      keyboardType: keyboardType,
      validator: validator,
    ),
  );
}