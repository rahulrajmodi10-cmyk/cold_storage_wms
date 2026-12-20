// lib/screens/parties_screen.dart

import 'package:flutter/material.dart';
import '../services/finance_service.dart';
import '../models/finance_models.dart';
import '../utils/communication_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';
import 'party_form.dart';

class PartiesScreen extends StatefulWidget {
  final FinanceService financeService;

  const PartiesScreen({super.key, required this.financeService});

  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> {
  late FinanceService _service;
  List<Party> _parties = [];
  bool _loading = false;
  String? _filterType; // null = all, CUSTOMER, VENDOR, BOTH

  @override
  void initState() {
    super.initState();
    _service = widget.financeService;
    _loadParties();
  }

  Future<void> _loadParties() async {
    setState(() => _loading = true);
    try {
      _parties = await _service.getParties(type: _filterType);
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _showPartyForm([Party? party]) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PartyForm(financeService: _service, party: party),
      ),
    );
    if (result == true) _loadParties();
  }

  Color _typeColor(String type) {
    switch (type) {
      case 'VENDOR':
        return AppColors.indigo;
      case 'BOTH':
        return AppColors.violet;
      default:
        return AppColors.teal;
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'VENDOR':
        return Icons.local_shipping_rounded;
      case 'BOTH':
        return Icons.swap_horiz_rounded;
      default:
        return Icons.storefront_rounded;
    }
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
              'Parties',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3),
            ),
            Text(
              'Customers, vendors and trading partners',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: IconButton.filled(
              tooltip: 'Add party',
              onPressed: () => _showPartyForm(),
              icon: const Icon(Icons.add_rounded, color: Colors.white, size: 22),
            ),
          ),
        ],
      ),
      body: AppBackground(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: SurfaceCard(
                    padding: const EdgeInsets.all(14),
                    radius: 20,
                    child: DropdownButtonFormField<String?>(
                      value: _filterType,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Filter by Type',
                        prefixIcon: Icon(Icons.filter_alt_outlined, size: 19),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                      items: const [
                        DropdownMenuItem<String?>(value: null, child: Text('All')),
                        DropdownMenuItem<String?>(value: 'CUSTOMER', child: Text('Customer')),
                        DropdownMenuItem<String?>(value: 'VENDOR', child: Text('Vendor')),
                        DropdownMenuItem<String?>(value: 'BOTH', child: Text('Both')),
                      ],
                      onChanged: (v) {
                        setState(() => _filterType = v);
                        _loadParties();
                      },
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _parties.isEmpty
                          ? EmptyState(
                              icon: Icons.storefront_rounded,
                              title: 'No parties found',
                              message: _filterType == null
                                  ? 'Add your first customer or vendor to start billing and tracking balances.'
                                  : 'No parties match this filter. Try a different type or add a new party.',
                              action: FilledButton.icon(
                                onPressed: () => _showPartyForm(),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Add party'),
                              ),
                            )
                          : RefreshIndicator(
                              color: AppColors.teal,
                              onRefresh: _loadParties,
                              child: ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                                itemCount: _parties.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (context, i) => _partyCard(_parties[i]),
                              ),
                            ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _partyCard(Party p) {
    final color = _typeColor(p.type);
    final meta = [
      if (p.phone != null && p.phone!.isNotEmpty) p.phone!,
      if (p.city != null && p.city!.isNotEmpty) p.city!,
    ].join(' • ');
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      onTap: () => _showPartyForm(p),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AppIconTile(_typeIcon(p.type), color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.1),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(p.type, color, compact: true),
                  ],
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 4),
          if (p.phone != null && p.phone!.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.chat_rounded, color: AppColors.success, size: 20),
              tooltip: 'WhatsApp',
              visualDensity: VisualDensity.compact,
              onPressed: () => CommunicationHelper.openWhatsApp(
                phone: p.phone!,
                message: 'Hello ${p.name},',
              ),
            ),
          if (p.email != null && p.email!.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.email_outlined, color: AppColors.cyan, size: 20),
              tooltip: 'Email',
              visualDensity: VisualDensity.compact,
              onPressed: () => CommunicationHelper.sendEmail(
                to: p.email!,
                subject: 'Message for ${p.name}',
              ),
            ),
          IconButton(
            icon: const Icon(Icons.edit_rounded, color: AppColors.muted, size: 19),
            tooltip: 'Edit party',
            visualDensity: VisualDensity.compact,
            onPressed: () => _showPartyForm(p),
          ),
        ],
      ),
    );
  }
}