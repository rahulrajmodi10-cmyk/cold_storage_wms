// lib/screens/stock_loans_screen.dart
//
// Loans against stored material: parties pledge stock held in the cold
// storage and borrow against its assessed value (less a margin).
// Lists loans with computed outstanding/coverage, sanctions new loans
// against a party's available stock, and records disbursements,
// repayments (interest-first) and charges per loan.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';

import '../service_locator.dart';
import '../services/stock_loan_service.dart';
import '../services/party_service.dart';
import '../models/finance_models.dart';
import '../models/inventory_item.dart';
import '../models/stock_loan.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

final _money = NumberFormat('#,##0');
final _dateFmt = DateFormat('dd MMM yyyy');

String _rs(double v) => '₹${_money.format(v.round())}';
String _fmtDate(int ms) => _dateFmt.format(DateTime.fromMillisecondsSinceEpoch(ms));

StockLoanService _loanService() =>
    getIt.isRegistered<StockLoanService>() ? getIt<StockLoanService>() : StockLoanService(getIt<Database>());

PartyService _partyService() =>
    getIt.isRegistered<PartyService>() ? getIt<PartyService>() : PartyService(getIt<Database>());

Color _statusColor(String label) {
  switch (label) {
    case 'ACTIVE':
      return AppColors.success;
    case 'OVERDUE':
      return AppColors.danger;
    case 'LOW COVERAGE':
      return AppColors.amber;
    default:
      return AppColors.muted;
  }
}

Widget _loanStatusPill(String label) {
  final color = _statusColor(label);
  switch (label) {
    case 'ACTIVE':
    case 'OVERDUE':
      return StatusPill.forStatus(label, compact: true);
    default:
      return StatusPill(label, color, icon: Icons.shield_outlined, compact: true);
  }
}

Widget _inlineMeta(IconData icon, String text) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: AppColors.muted),
      const SizedBox(width: 4),
      Flexible(
        child: Text(text, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.slate)),
      ),
    ],
  );
}

// =============================================================================
// Loan list
// =============================================================================

class StockLoansScreen extends StatefulWidget {
  const StockLoansScreen({super.key});

  @override
  State<StockLoansScreen> createState() => _StockLoansScreenState();
}

class _StockLoansScreenState extends State<StockLoansScreen> {
  late final StockLoanService _service;
  late final PartyService _parties;
  Future<List<StockLoanSummary>>? _future;
  Map<int, String> _partyNames = {};
  String _query = '';

  @override
  void initState() {
    super.initState();
    _service = _loanService();
    _parties = _partyService();
    _reload();
  }

  void _reload() {
    _future = _load();
  }

  Future<List<StockLoanSummary>> _load() async {
    final summaries = await _service.listSummaries();
    try {
      final parties = await _parties.getParties(activeOnly: false);
      _partyNames = {for (final p in parties) if (p.id != null) p.id!: p.name};
    } catch (_) {}
    return summaries;
  }

  String _partyName(int partyId) => _partyNames[partyId] ?? 'Party #$partyId';

  bool _matches(StockLoanSummary s) {
    if (_query.trim().isEmpty) return true;
    final q = _query.trim().toLowerCase();
    return s.loan.loanNumber.toLowerCase().contains(q) || _partyName(s.loan.partyId).toLowerCase().contains(q);
  }

  Future<void> _openNewLoan() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const NewStockLoanScreen()),
    );
    if (created == true && mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Loans Against Stock', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3)),
            Text('Pledges, disbursements, repayments & coverage', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewLoan,
        icon: const Icon(Icons.add),
        label: const Text('New loan'),
      ),
      body: AppBackground(
        child: FutureBuilder<List<StockLoanSummary>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load loans',
                message: '${snapshot.error}',
                action: FilledButton.icon(
                  onPressed: () => setState(_reload),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              );
            }
            final all = snapshot.data ?? [];
            final open = all.where((s) => !s.loan.isClosed).toList();
            final principalOut = open.fold(0.0, (s, x) => s + x.outstandingPrincipal);
            final totalOut = open.fold(0.0, (s, x) => s + x.outstandingTotal);
            final interestOut = open.fold(0.0, (s, x) => s + x.interestPayable);
            final overdueCount = open.where((s) => s.isOverdue).length;
            final visible = all.where(_matches).toList();

            return RefreshIndicator(
              onRefresh: () async => setState(_reload),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  LayoutBuilder(
                    builder: (context, c) {
                      final w = c.maxWidth;
                      final cols = w >= 720 ? 4 : 2;
                      final cardWidth = (w - (cols - 1) * 10) / cols;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _statCard(cardWidth, 'Outstanding', _rs(totalOut), Icons.account_balance_outlined, AppColors.teal),
                          _statCard(cardWidth, 'Principal', _rs(principalOut), Icons.payments_outlined, AppColors.indigo),
                          _statCard(cardWidth, 'Interest due', _rs(interestOut), Icons.percent_rounded, AppColors.amber),
                          _statCard(cardWidth, 'Open loans', '${open.length}${overdueCount > 0 ? ' • $overdueCount overdue' : ''}', Icons.handshake_outlined, AppColors.cyan),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    radius: 18,
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: 'Search loan number or party…',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.isEmpty ? null : IconButton(onPressed: () => setState(() => _query = ''), icon: const Icon(Icons.close_rounded, size: 19)),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (visible.isEmpty)
                    EmptyState(
                      icon: Icons.handshake_outlined,
                      title: 'No loans yet',
                      message: 'Tap “New loan” to lend against a party’s stored stock.',
                      action: FilledButton.icon(
                        onPressed: _openNewLoan,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('New loan'),
                      ),
                    )
                  else
                    for (final s in visible)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _loanTile(s),
                      ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _statCard(double width, String label, String value, IconData icon, Color color) {
    return SizedBox(
      width: width,
      child: SurfaceCard(
        padding: const EdgeInsets.all(12),
        radius: 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIconTile(icon, color, size: 34),
            const SizedBox(height: 9),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.ink, letterSpacing: -0.2), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 1),
            Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _loanTile(StockLoanSummary s) {
    final loan = s.loan;
    final color = _statusColor(s.statusLabel);
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => StockLoanDetailScreen(loanId: loan.id!)));
        if (mounted) setState(_reload);
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconTile(Icons.handshake_outlined, color, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_partyName(loan.partyId)} • ${loan.loanNumber}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.1),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _loanStatusPill(s.statusLabel),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  'Principal ${_rs(loan.principalAmount)} @ ${loan.interestRatePercent}% • '
                  'due ${_fmtDate(loan.dueDate)}'
                  '${s.isOverdue ? ' (${s.daysOverdue}d overdue)' : ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted, height: 1.4),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Stock cover ${_rs(s.currentCollateralValue)} (${s.coverageRatio == double.infinity ? '—' : '${s.coverageRatio.toStringAsFixed(2)}×'})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.slate),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(_rs(s.outstandingTotal), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.ink)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// New loan (sanction + disburse against pledged stock)
// =============================================================================

class NewStockLoanScreen extends StatefulWidget {
  const NewStockLoanScreen({super.key});

  @override
  State<NewStockLoanScreen> createState() => _NewStockLoanScreenState();
}

class _NewStockLoanScreenState extends State<NewStockLoanScreen> {
  late final StockLoanService _loans;
  late final PartyService _parties;
  final _formKey = GlobalKey<FormState>();

  List<Party> _partyList = [];
  int? _partyId;
  List<PartyStockLine> _stock = [];
  bool _stockLoading = false;
  final Map<int, bool> _selected = {};
  final Map<int, TextEditingController> _qtyC = {};
  final Map<int, TextEditingController> _rateC = {};

  final _principalC = TextEditingController();
  final _ratePctC = TextEditingController(text: '12');
  final _tenureC = TextEditingController(text: '6');
  final _marginC = TextEditingController(text: '25');
  final _narrationC = TextEditingController();
  String _mode = 'BANK';
  DateTime _disburseDate = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loans = _loanService();
    _parties = _partyService();
    _loadParties();
  }

  @override
  void dispose() {
    for (final c in [..._qtyC.values, ..._rateC.values]) {
      c.dispose();
    }
    _principalC.dispose();
    _ratePctC.dispose();
    _tenureC.dispose();
    _marginC.dispose();
    _narrationC.dispose();
    super.dispose();
  }

  Future<void> _loadParties() async {
    try {
      final parties = await _parties.getParties(activeOnly: false);
      if (!mounted) return;
      setState(() => _partyList = parties);
    } catch (_) {}
  }

  Future<void> _loadStockFor(int partyId) async {
    setState(() {
      _stockLoading = true;
      _stock = [];
    });
    for (final c in [..._qtyC.values, ..._rateC.values]) {
      c.dispose();
    }
    _qtyC.clear();
    _rateC.clear();
    _selected.clear();
    try {
      final lines = await _loans.getPartyStock(partyId);
      if (!mounted) return;
      setState(() {
        _stock = lines;
        _stockLoading = false;
        for (final line in lines) {
          final id = line.item.id!;
          _selected[id] = line.availableQty > 0;
          _qtyC[id] = TextEditingController(text: _qtyText(line.availableQty));
          _rateC[id] = TextEditingController();
        }
      });
    } catch (_) {
      if (mounted) setState(() => _stockLoading = false);
    }
  }

  String _qtyText(double v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

  double _assessedTotal() {
    var total = 0.0;
    for (final line in _stock) {
      final id = line.item.id!;
      if (_selected[id] != true) continue;
      final qty = double.tryParse(_qtyC[id]?.text.trim() ?? '') ?? 0;
      final rate = double.tryParse(_rateC[id]?.text.trim() ?? '') ?? 0;
      total += qty * rate;
    }
    return total;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_partyId == null) {
      _snack('Select a party first.');
      return;
    }
    final collateral = <LoanCollateral>[];
    for (final line in _stock) {
      final id = line.item.id!;
      if (_selected[id] != true) continue;
      final qty = double.tryParse(_qtyC[id]?.text.trim() ?? '');
      final rate = double.tryParse(_rateC[id]?.text.trim() ?? '');
      if (qty == null || qty <= 0 || rate == null || rate < 0) {
        _snack('Enter a valid pledged quantity and assessed rate for “${line.item.name}”.');
        return;
      }
      collateral.add(LoanCollateral(inventoryItemId: id, quantity: qty, assessedRate: rate));
    }
    if (collateral.isEmpty) {
      _snack('Select at least one stock line to pledge.');
      return;
    }
    setState(() => _saving = true);
    try {
      await _loans.createLoan(
        partyId: _partyId!,
        principalAmount: double.parse(_principalC.text.trim()),
        interestRatePercent: double.parse(_ratePctC.text.trim()),
        tenureMonths: int.parse(_tenureC.text.trim()),
        disbursementDate: _disburseDate,
        marginPercent: double.tryParse(_marginC.text.trim()) ?? 25,
        collateral: collateral,
        paymentMode: _mode,
        narration: _narrationC.text.trim().isEmpty ? null : _narrationC.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('$e'.replaceFirst('Invalid argument(s): ', ''));
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final margin = double.tryParse(_marginC.text.trim()) ?? 25;
    final assessed = _assessedTotal();
    final lendable = assessed * (1 - margin / 100);

    return Scaffold(
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('New loan against stock', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2)),
            Text('Sanction and disburse against pledged stock', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
          ],
        ),
      ),
      body: AppBackground(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: DropdownButtonFormField<int>(
                  value: _partyId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Party (borrower) *', prefixIcon: Icon(Icons.person_outline_rounded, size: 19)),
                  items: [for (final p in _partyList) DropdownMenuItem(value: p.id, child: Text(p.name, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) {
                    setState(() => _partyId = v);
                    if (v != null) _loadStockFor(v);
                  },
                  validator: (v) => v == null ? 'Select a party' : null,
                ),
              ),
              const SizedBox(height: 18),
              const SectionHeader('Pledged stock', subtitle: 'Pick the items this party pledges as collateral'),
              const SizedBox(height: 10),
              if (_partyId == null)
                const SurfaceCard(
                  padding: EdgeInsets.all(14),
                  radius: 16,
                  child: Text('Select a party to see stock owned by them.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                )
              else if (_stockLoading)
                const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Center(child: CircularProgressIndicator()))
              else if (_stock.isEmpty)
                const SurfaceCard(
                  padding: EdgeInsets.all(14),
                  radius: 16,
                  child: Text('No stock owned by this party yet. In Inventory, edit a stock line and set its party first.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                )
              else
                for (final line in _stock)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _stockLineRow(line),
                  ),
              const SizedBox(height: 6),
              SurfaceCard(
                padding: const EdgeInsets.all(14),
                radius: 16,
                color: AppColors.teal.withValues(alpha: 0.06),
                border: Border.all(color: AppColors.teal.withValues(alpha: 0.18)),
                child: Row(
                  children: [
                    const AppIconTile(Icons.inventory_2_outlined, AppColors.teal, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Assessed stock value: ${_rs(assessed)}\n'
                        'Max lendable (${margin.toStringAsFixed(0)}% margin): ${_rs(lendable)}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppColors.ink, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SectionHeader('Loan terms', subtitle: 'Amount, interest, tenure and disbursement'),
              const SizedBox(height: 10),
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final cols = w >= 640 ? 3 : (w >= 430 ? 2 : 1);
                    final fieldWidth = (w - (cols - 1) * 12) / cols;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: w,
                          child: TextFormField(
                            controller: _principalC,
                            decoration: const InputDecoration(labelText: 'Principal amount (₹) *', prefixIcon: Icon(Icons.payments_outlined, size: 19)),
                            keyboardType: TextInputType.number,
                            validator: (v) {
                              final n = double.tryParse((v ?? '').trim());
                              if (n == null || n <= 0) return 'Enter a valid amount';
                              if (assessed > 0 && n > lendable + 0.01) return 'Exceeds max lendable ${_rs(lendable)}';
                              return null;
                            },
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            controller: _ratePctC,
                            decoration: const InputDecoration(labelText: 'Interest % p.a. *', prefixIcon: Icon(Icons.percent_rounded, size: 19)),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            validator: (v) => double.tryParse((v ?? '').trim()) == null ? 'Enter a rate' : null,
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            controller: _tenureC,
                            decoration: const InputDecoration(labelText: 'Tenure (months) *', prefixIcon: Icon(Icons.schedule_rounded, size: 19)),
                            keyboardType: TextInputType.number,
                            validator: (v) {
                              final n = int.tryParse((v ?? '').trim());
                              return (n == null || n < 1) ? 'At least 1 month' : null;
                            },
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            controller: _marginC,
                            decoration: const InputDecoration(labelText: 'Margin %', prefixIcon: Icon(Icons.shield_outlined, size: 19)),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _disburseDate,
                                firstDate: DateTime(2000),
                                lastDate: DateTime(2100),
                              );
                              if (picked != null) setState(() => _disburseDate = picked);
                            },
                            child: InputDecorator(
                              decoration: const InputDecoration(labelText: 'Disbursement date'),
                              child: Row(children: [const Icon(Icons.calendar_today_rounded, size: 17, color: AppColors.muted), const SizedBox(width: 8), Text(_dateFmt.format(_disburseDate))]),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: DropdownButtonFormField<String>(
                            value: _mode,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Disbursement mode', prefixIcon: Icon(Icons.account_balance_outlined, size: 19)),
                            items: const [
                              DropdownMenuItem(value: 'BANK', child: Text('Bank transfer')),
                              DropdownMenuItem(value: 'CASH', child: Text('Cash')),
                              DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                              DropdownMenuItem(value: 'CHEQUE', child: Text('Cheque')),
                            ],
                            onChanged: (v) => setState(() => _mode = v ?? 'BANK'),
                          ),
                        ),
                        SizedBox(
                          width: w,
                          child: TextFormField(
                            controller: _narrationC,
                            decoration: const InputDecoration(labelText: 'Narration (optional)', prefixIcon: Icon(Icons.notes_rounded, size: 19)),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Sanction & disburse loan',
                icon: Icons.handshake_rounded,
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stockLineRow(PartyStockLine line) {
    final id = line.item.id!;
    final checked = _selected[id] == true;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
      radius: 16,
      child: Row(
        children: [
          Checkbox(
            value: checked && line.availableQty > 0,
            onChanged: line.availableQty <= 0
                ? null
                : (v) => setState(() => _selected[id] = v ?? false),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.ink)),
                const SizedBox(height: 2),
                Text(
                  '${line.item.sku} • available ${_qtyText(line.availableQty)} ${line.item.unit}'
                  '${line.pledgedQty > 0 ? ' • pledged ${_qtyText(line.pledgedQty)}' : ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 82,
            child: TextField(
              controller: _qtyC[id],
              enabled: checked,
              decoration: const InputDecoration(labelText: 'Qty', isDense: true),
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 100,
            child: TextField(
              controller: _rateC[id],
              enabled: checked,
              decoration: const InputDecoration(labelText: 'Rate ₹', isDense: true),
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Loan detail
// =============================================================================

class StockLoanDetailScreen extends StatefulWidget {
  final int loanId;

  const StockLoanDetailScreen({super.key, required this.loanId});

  @override
  State<StockLoanDetailScreen> createState() => _StockLoanDetailScreenState();
}

class _StockLoanDetailScreenState extends State<StockLoanDetailScreen> {
  late final StockLoanService _service;
  late final PartyService _parties;
  Future<StockLoanSummary>? _future;
  String _partyName = '';
  Map<int, InventoryItem> _items = {};

  @override
  void initState() {
    super.initState();
    _service = _loanService();
    _parties = _partyService();
    _reload();
  }

  void _reload() {
    _future = _load();
  }

  Future<StockLoanSummary> _load() async {
    final summary = await _service.getSummary(widget.loanId);
    try {
      final party = await _parties.getParty(summary.loan.partyId);
      _partyName = party?.name ?? '';
    } catch (_) {}
    try {
      final db = getIt<Database>();
      final ids = summary.collateral.map((c) => c.inventoryItemId).toSet();
      _items = {};
      for (final id in ids) {
        final rows = await db.query('inventory_item', where: 'id = ?', whereArgs: [id]);
        if (rows.isNotEmpty) {
          final item = InventoryItem.fromMap(rows.first);
          if (item.id != null) _items[item.id!] = item;
        }
      }
    } catch (_) {}
    return summary;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Loan detail', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2)),
            Text('Coverage, collateral and transactions', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
          ],
        ),
      ),
      body: AppBackground(
        child: FutureBuilder<StockLoanSummary>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load loan',
                message: '${snapshot.error ?? ''}',
                action: FilledButton.icon(
                  onPressed: () => setState(_reload),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              );
            }
            final s = snapshot.data!;
            final loan = s.loan;
            final color = _statusColor(s.statusLabel);
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                SurfaceCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppIconTile(Icons.handshake_outlined, color, size: 46),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _partyName.isEmpty ? 'Party #${loan.partyId}' : _partyName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${loan.loanNumber} • ${_rs(loan.principalAmount)} @ ${loan.interestRatePercent}% p.a. • ${loan.tenureMonths} months',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted, height: 1.4),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _loanStatusPill(s.statusLabel),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _inlineMeta(
                            Icons.event_outlined,
                            'Disbursed ${_fmtDate(loan.disbursementDate)} • Due ${_fmtDate(loan.dueDate)}'
                            '${s.isOverdue ? ' (${s.daysOverdue} days overdue)' : ''}',
                          ),
                          if (loan.narration != null && loan.narration!.isNotEmpty) _inlineMeta(Icons.notes_rounded, loan.narration!),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  _amountCard('Outstanding', _rs(s.outstandingTotal), Icons.account_balance_wallet_outlined, AppColors.teal),
                  const SizedBox(width: 8),
                  _amountCard('Principal due', _rs(s.outstandingPrincipal), Icons.payments_outlined, AppColors.indigo),
                  const SizedBox(width: 8),
                  _amountCard('Interest due', _rs(s.interestPayable), Icons.percent_rounded, AppColors.amber),
                ]),
                const SizedBox(height: 8),
                Text(
                  'Disbursed ${_rs(s.disbursedTotal)} • Principal repaid ${_rs(s.principalRepaid)} • '
                  'Interest paid ${_rs(s.interestPaid)} • Charges ${s.chargesTotal < 0 ? '-' : ''}${_rs(s.chargesTotal.abs())}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.4),
                ),
                const SizedBox(height: 16),
                _coverageCard(s),
                const SizedBox(height: 18),
                const SectionHeader('Pledged stock', subtitle: 'Items held as collateral for this loan'),
                const SizedBox(height: 10),
                for (final c in s.collateral) _collateralTile(c),
                const SizedBox(height: 18),
                const SectionHeader('Transactions', subtitle: 'Disbursements, repayments and charges'),
                const SizedBox(height: 10),
                if (s.transactions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No transactions yet.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  ),
                for (final t in s.transactions) _txnTile(t),
                if (!loan.isClosed) ...[
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => _recordRepayment(s),
                    icon: const Icon(Icons.arrow_downward_rounded),
                    label: const Text('Record repayment'),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _recordDisbursement(s),
                        icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                        label: const Text('Top-up disburse'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _addCharge(s),
                        icon: const Icon(Icons.receipt_long_outlined, size: 18),
                        label: const Text('Add charge'),
                      ),
                    ),
                  ]),
                ],
                const SizedBox(height: 24),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _amountCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: SurfaceCard(
        padding: const EdgeInsets.all(11),
        radius: 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIconTile(icon, color, size: 32),
            const SizedBox(height: 8),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.ink, letterSpacing: -0.2), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 1),
            Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.muted, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _coverageCard(StockLoanSummary s) {
    final ratio = s.coverageRatio;
    final barValue = ratio == double.infinity ? 1.0 : (ratio / (s.requiredCoverage * 1.5)).clamp(0.0, 1.0);
    final barColor = s.needsMarginCall ? AppColors.amber : AppColors.success;
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const AppIconTile(Icons.shield_outlined, AppColors.teal, size: 36),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Collateral coverage', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.ink)),
            ),
            const SizedBox(width: 6),
            Text(
              ratio == double.infinity ? 'Fully repaid' : '${ratio.toStringAsFixed(2)}× (required ${s.requiredCoverage.toStringAsFixed(2)}×)',
              style: TextStyle(fontWeight: FontWeight.w800, color: barColor, fontSize: 11.5),
            ),
          ]),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: barValue, color: barColor, backgroundColor: barColor.withValues(alpha: 0.15), minHeight: 8, borderRadius: BorderRadius.circular(4)),
          const SizedBox(height: 10),
          Text(
            'Current stock value ${_rs(s.currentCollateralValue)} vs outstanding ${_rs(s.outstandingTotal)} (margin ${s.loan.marginPercent.toStringAsFixed(0)}%)',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted, height: 1.4),
          ),
          if (s.needsMarginCall) ...[
            const SizedBox(height: 10),
            const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: AppColors.amber, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Stock cover has fallen below the required margin. Ask the party to repay or deposit more stock.',
                    style: TextStyle(color: AppColors.amber, fontSize: 12, fontWeight: FontWeight.w600, height: 1.4),
                  ),
                ),
              ],
            ),
          ],
          if (s.isOverdue) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'This loan is ${s.daysOverdue} day(s) past its due date.',
                    style: const TextStyle(color: AppColors.danger, fontSize: 12, fontWeight: FontWeight.w600, height: 1.4),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _collateralTile(LoanCollateral c) {
    final item = _items[c.inventoryItemId];
    final currentQty = item?.quantity.toDouble() ?? 0;
    final held = c.quantity < currentQty ? c.quantity : currentQty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        radius: 16,
        child: ListTile(
          leading: const AppIconTile(Icons.inventory_2_outlined, AppColors.teal, size: 40),
          title: Text(
            item?.name ?? 'Item #${c.inventoryItemId}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
          subtitle: Text(
            'Pledged ${_qtyText(c.quantity)} ${item?.unit ?? ''} @ ${_rs(c.assessedRate)} = ${_rs(c.assessedValue)}\n'
            'Now in stock: ${_qtyText(currentQty)} ${item?.unit ?? ''} (worth ${_rs(held * c.assessedRate)})',
            style: const TextStyle(fontSize: 11.5, height: 1.45, color: AppColors.muted),
          ),
        ),
      ),
    );
  }

  Widget _txnTile(LoanTransaction t) {
    final (icon, color) = switch (t.type) {
      LoanTransaction.typeDisbursement => (Icons.arrow_upward_rounded, AppColors.danger),
      LoanTransaction.typeRepayment => (Icons.arrow_downward_rounded, AppColors.success),
      LoanTransaction.typeCharge => (Icons.receipt_long_outlined, AppColors.amber),
      _ => (Icons.volunteer_activism_outlined, AppColors.muted),
    };
    final split = t.type == LoanTransaction.typeRepayment
        ? ' • interest ${_rs(t.interestComponent)} + principal ${_rs(t.principalComponent)}'
        : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        radius: 16,
        child: ListTile(
          leading: AppIconTile(icon, color, size: 40),
          title: Text(
            '${t.type} • ${_rs(t.amount)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
          subtitle: Text(
            '${_fmtDate(t.txnDate)}${t.paymentMode != null ? ' • ${t.paymentMode}' : ''}${t.reference != null ? ' • ${t.reference}' : ''}$split'
            '${t.narration != null && t.narration!.isNotEmpty ? '\n${t.narration}' : ''}',
            style: const TextStyle(fontSize: 11.5, height: 1.45, color: AppColors.muted),
          ),
        ),
      ),
    );
  }

  String _qtyText(double v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toString();

  Future<void> _recordRepayment(StockLoanSummary s) async {
    final result = await showDialog<LoanTransaction>(
      context: context,
      builder: (_) => _LoanActionDialog(
        title: 'Record repayment',
        hintOutstanding: s.outstandingTotal,
        onSubmit: ({required amount, required date, required mode, reference, narration}) =>
            _service.recordRepayment(s.loan.id!, amount: amount, date: date, paymentMode: mode, reference: reference, narration: narration),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Repayment recorded: ${_rs(result.interestComponent)} interest + ${_rs(result.principalComponent)} principal.')),
      );
      setState(_reload);
    }
  }

  Future<void> _recordDisbursement(StockLoanSummary s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _LoanActionDialog(
        title: 'Top-up disbursement',
        onSubmit: ({required amount, required date, required mode, reference, narration}) async {
          await _service.recordDisbursement(s.loan.id!, amount: amount, date: date, paymentMode: mode, reference: reference, narration: narration);
          return null;
        },
      ),
    );
    if (!mounted) return;
    if (ok == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Disbursement recorded.')));
      setState(_reload);
    }
  }

  Future<void> _addCharge(StockLoanSummary s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _LoanActionDialog(
        title: 'Add charge',
        amountLabel: 'Charge amount (₹)',
        onSubmit: ({required amount, required date, required mode, reference, narration}) async {
          await _service.addCharge(s.loan.id!, amount: amount, date: date, narration: narration);
          return null;
        },
      ),
    );
    if (!mounted) return;
    if (ok == true) setState(_reload);
  }
}

/// Shared amount/date/mode dialog for loan actions. [onSubmit] returns
/// the created transaction (repayments) or null (other actions); the
/// dialog pops with that value (null = plain success for actions that
/// return nothing — distinguish via [title] handling in callers that
/// only act when a transaction is returned).
class _LoanActionDialog extends StatefulWidget {
  final String title;
  final String amountLabel;
  final double? hintOutstanding;
  final Future<LoanTransaction?> Function({
    required double amount,
    required DateTime date,
    required String mode,
    String? reference,
    String? narration,
  }) onSubmit;

  const _LoanActionDialog({
    required this.title,
    required this.onSubmit,
    this.amountLabel = 'Amount (₹)',
    this.hintOutstanding,
  });

  @override
  State<_LoanActionDialog> createState() => _LoanActionDialogState();
}

class _LoanActionDialogState extends State<_LoanActionDialog> {
  final _amountC = TextEditingController();
  final _refC = TextEditingController();
  final _narrationC = TextEditingController();
  String _mode = 'BANK';
  DateTime _date = DateTime.now();
  bool _busy = false;

  @override
  void dispose() {
    _amountC.dispose();
    _refC.dispose();
    _narrationC.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amountC.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid amount.')));
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await widget.onSubmit(
        amount: amount,
        date: _date,
        mode: _mode,
        reference: _refC.text.trim().isEmpty ? null : _refC.text.trim(),
        narration: _narrationC.text.trim().isEmpty ? null : _narrationC.text.trim(),
      );
      if (!mounted) return;
      // Repayments pop with the created transaction; other actions
      // pop with `true` so callers can simply refresh.
      Navigator.pop(context, result ?? true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'.replaceFirst('Invalid argument(s): ', ''))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.hintOutstanding != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('Outstanding: ${_rs(widget.hintOutstanding!)} (interest is settled first)', style: const TextStyle(color: AppColors.muted)),
              ),
            TextField(
              controller: _amountC,
              decoration: InputDecoration(labelText: widget.amountLabel, border: const OutlineInputBorder()),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (picked != null) setState(() => _date = picked);
              },
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Date', border: OutlineInputBorder()),
                child: Row(children: [const Icon(Icons.calendar_today, size: 18), const SizedBox(width: 8), Text(_dateFmt.format(_date))]),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _mode,
              decoration: const InputDecoration(labelText: 'Mode', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'BANK', child: Text('Bank transfer')),
                DropdownMenuItem(value: 'CASH', child: Text('Cash')),
                DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                DropdownMenuItem(value: 'CHEQUE', child: Text('Cheque')),
              ],
              onChanged: (v) => setState(() => _mode = v ?? 'BANK'),
            ),
            const SizedBox(height: 12),
            TextField(controller: _refC, decoration: const InputDecoration(labelText: 'Reference (UTR / cheque no)', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _narrationC, decoration: const InputDecoration(labelText: 'Narration', border: OutlineInputBorder())),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Saving…' : 'Save')),
      ],
    );
  }
}
