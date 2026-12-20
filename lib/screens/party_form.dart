// lib/screens/party_form.dart

import 'package:flutter/material.dart';
import '../services/finance_service.dart';
import '../models/finance_models.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class PartyForm extends StatefulWidget {
  final FinanceService financeService;
  final Party? party;

  const PartyForm({super.key, required this.financeService, this.party});

  @override
  State<PartyForm> createState() => _PartyFormState();
}

class _PartyFormState extends State<PartyForm> {
  late FinanceService _service;
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _gstinController;
  late TextEditingController _panController;
  late TextEditingController _addressController;
  late TextEditingController _cityController;
  late TextEditingController _stateController;
  late TextEditingController _pincodeController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;
  late TextEditingController _contactPersonController;
  late TextEditingController _creditLimitController;
  late TextEditingController _paymentTermsController;
  late TextEditingController _openingBalanceController;
  String _type = 'CUSTOMER';

  @override
  void initState() {
    super.initState();
    _service = widget.financeService;
    final p = widget.party;
    _nameController = TextEditingController(text: p?.name ?? '');
    _gstinController = TextEditingController(text: p?.gstin ?? '');
    _panController = TextEditingController(text: p?.pan ?? '');
    _addressController = TextEditingController(text: p?.address ?? '');
    _cityController = TextEditingController(text: p?.city ?? '');
    _stateController = TextEditingController(text: p?.state ?? '');
    _pincodeController = TextEditingController(text: p?.pincode ?? '');
    _phoneController = TextEditingController(text: p?.phone ?? '');
    _emailController = TextEditingController(text: p?.email ?? '');
    _contactPersonController = TextEditingController(text: p?.contactPerson ?? '');
    _creditLimitController =
        TextEditingController(text: p != null ? p.creditLimit.toString() : '');
    _paymentTermsController =
        TextEditingController(text: p != null ? p.paymentTerms.toString() : '30');
    _openingBalanceController =
        TextEditingController(text: p != null ? p.openingBalance.toString() : '');
    _type = p?.type ?? 'CUSTOMER';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _gstinController.dispose();
    _panController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _pincodeController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _contactPersonController.dispose();
    _creditLimitController.dispose();
    _paymentTermsController.dispose();
    _openingBalanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.party != null;

    return Scaffold(
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Party' : 'Add Party'),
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
                            const SectionHeader('Party details', subtitle: 'Identity and business type'),
                            const SizedBox(height: 14),
                            _fieldGrid((w) => [
                              _formField(w, _nameController, 'Name *',
                                  icon: Icons.person_rounded,
                                  validator: (v) => v?.trim().isEmpty ?? true ? 'Required' : null),
                              SizedBox(
                                width: w,
                                child: DropdownButtonFormField<String>(
                                  value: _type,
                                  decoration: const InputDecoration(
                                    labelText: 'Type *',
                                    prefixIcon: Icon(Icons.category_rounded, size: 19),
                                  ),
                                  items: const ['CUSTOMER', 'VENDOR', 'BOTH']
                                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                                      .toList(),
                                  onChanged: (v) => setState(() => _type = v!),
                                ),
                              ),
                            ]),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader('Tax & contact', subtitle: 'Registration details and how to reach them'),
                            const SizedBox(height: 14),
                            _fieldGrid((w) => [
                              _formField(w, _gstinController, 'GSTIN', icon: Icons.receipt_long_rounded),
                              _formField(w, _panController, 'PAN', icon: Icons.credit_card_rounded),
                              _formField(w, _contactPersonController, 'Contact Person', icon: Icons.badge_rounded),
                              _formField(w, _phoneController, 'Phone',
                                  icon: Icons.phone_rounded, keyboardType: TextInputType.phone),
                              _formField(w, _emailController, 'Email',
                                  icon: Icons.mail_rounded, keyboardType: TextInputType.emailAddress),
                            ]),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader('Address', subtitle: 'Where this party is located'),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _addressController,
                              decoration: const InputDecoration(
                                labelText: 'Address',
                                prefixIcon: Icon(Icons.home_rounded, size: 19),
                              ),
                              maxLines: 2,
                            ),
                            const SizedBox(height: 12),
                            _fieldGrid((w) => [
                              _formField(w, _cityController, 'City', icon: Icons.location_city_rounded),
                              _formField(w, _stateController, 'State', icon: Icons.map_rounded),
                              _formField(w, _pincodeController, 'Pincode',
                                  icon: Icons.markunread_mailbox_rounded, keyboardType: TextInputType.number),
                            ]),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader('Financials', subtitle: 'Credit and opening balance settings'),
                            const SizedBox(height: 14),
                            _fieldGrid((w) => [
                              _formField(w, _creditLimitController, 'Credit Limit',
                                  icon: Icons.account_balance_wallet_rounded,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                              _formField(w, _paymentTermsController, 'Payment Terms (days)',
                                  icon: Icons.schedule_rounded,
                                  keyboardType: TextInputType.number,
                                  validator: (v) =>
                                      (int.tryParse(v ?? '') ?? -1) < 0 ? 'Must be >= 0' : null),
                              _formField(w, _openingBalanceController, 'Opening Balance',
                                  icon: Icons.payments_rounded,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                            ]),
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

    String? emptyToNull(TextEditingController c) {
      final v = c.text.trim();
      return v.isEmpty ? null : v;
    }

    final party = Party(
      id: widget.party?.id,
      name: _nameController.text.trim(),
      type: _type,
      gstin: emptyToNull(_gstinController),
      pan: emptyToNull(_panController),
      address: emptyToNull(_addressController),
      city: emptyToNull(_cityController),
      state: emptyToNull(_stateController),
      pincode: emptyToNull(_pincodeController),
      phone: emptyToNull(_phoneController),
      email: emptyToNull(_emailController),
      contactPerson: emptyToNull(_contactPersonController),
      creditLimit: double.tryParse(_creditLimitController.text) ?? 0,
      paymentTerms: int.tryParse(_paymentTermsController.text) ?? 30,
      openingBalance: double.tryParse(_openingBalanceController.text) ?? 0,
      isActive: widget.party?.isActive ?? 1,
      createdAt: widget.party?.createdAt,
    );

    try {
      if (widget.party == null) {
        await _service.createParty(party);
      } else {
        await _service.updateParty(party);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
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