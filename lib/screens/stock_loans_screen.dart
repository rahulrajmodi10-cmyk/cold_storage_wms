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
      return const Color(0xFF059669);
    case 'OVERDUE':
      return const Color(0xFFDC2626);
    case 'LOW COVERAGE':
      return const Color(0xFFD97706);
    default:
      return const Color(0xFF64748B);
  }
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
      appBar: AppBar(title: const Text('Loans Against Stock')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewLoan,
        icon: const Icon(Icons.add),
        label: const Text('New loan'),
      ),
      body: FutureBuilder<List<StockLoanSummary>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red, size: 48),
                    const SizedBox(height: 12),
                    Text('Could not load loans.\n${snapshot.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    ElevatedButton(onPressed: () => setState(_reload), child: const Text('Retry')),
                  ],
                ),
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Row(
                  children: [
                    _statCard('Outstanding', _rs(totalOut), Icons.account_balance_outlined),
                    const SizedBox(width: 8),
                    _statCard('Principal', _rs(principalOut), Icons.payments_outlined),
                    const SizedBox(width: 8),
                    _statCard('Interest due', _rs(interestOut), Icons.percent),
                    const SizedBox(width: 8),
                    _statCard('Open loans', '${open.length}${overdueCount > 0 ? ' • $overdueCount overdue' : ''}', Icons.handshake_outlined),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  decoration: InputDecoration(
                    hintText: 'Search loan number or party…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty ? null : IconButton(onPressed: () => setState(() => _query = ''), icon: const Icon(Icons.clear)),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 14),
                if (visible.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Column(
                      children: [
                        Icon(Icons.handshake_outlined, size: 56, color: Colors.grey),
                        SizedBox(height: 12),
                        Text('No loans yet.\nTap “New loan” to lend against a party’s stored stock.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  )
                else
                  for (final s in visible) _loanTile(s),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(
            children: [
              Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loanTile(StockLoanSummary s) {
    final loan = s.loan;
    final color = _statusColor(s.statusLabel);
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(Icons.handshake_outlined, color: color),
        ),
        title: Text('${_partyName(loan.partyId)} • ${loan.loanNumber}'),
        subtitle: Text(
          'Principal ${_rs(loan.principalAmount)} @ ${loan.interestRatePercent}% • '
          'due ${_fmtDate(loan.dueDate)}'
          '${s.isOverdue ? ' (${s.daysOverdue}d overdue)' : ''}\n'
          'Stock cover ${_rs(s.currentCollateralValue)} (${s.coverageRatio == double.infinity ? '—' : '${s.coverageRatio.toStringAsFixed(2)}×'})',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(_rs(s.outstandingTotal), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Chip(
              label: Text(s.statusLabel, style: const TextStyle(fontSize: 10, color: Colors.white)),
              backgroundColor: color,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              labelPadding: const EdgeInsets.symmetric(horizontal: 6),
            ),
          ],
        ),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => StockLoanDetailScreen(loanId: loan.id!)));
          if (mounted) setState(_reload);
        },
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
      appBar: AppBar(title: const Text('New loan against stock')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<int>(
              value: _partyId,
              decoration: const InputDecoration(labelText: 'Party (borrower) *', border: OutlineInputBorder()),
              items: [for (final p in _partyList) DropdownMenuItem(value: p.id, child: Text(p.name))],
              onChanged: (v) {
                setState(() => _partyId = v);
                if (v != null) _loadStockFor(v);
              },
              validator: (v) => v == null ? 'Select a party' : null,
            ),
            const SizedBox(height: 16),
            Text('Pledged stock', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            if (_partyId == null)
              const Text('Select a party to see stock owned by them.', style: TextStyle(color: Colors.grey))
            else if (_stockLoading)
              const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: CircularProgressIndicator()))
            else if (_stock.isEmpty)
              const Text('No stock owned by this party yet. In Inventory, edit a stock line and set its party first.', style: TextStyle(color: Colors.grey))
            else
              for (final line in _stock) _stockLineRow(line),
            const SizedBox(height: 8),
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Assessed stock value: ${_rs(assessed)}\n'
                  'Max lendable (${margin.toStringAsFixed(0)}% margin): ${_rs(lendable)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _principalC,
              decoration: const InputDecoration(labelText: 'Principal amount (₹) *', border: OutlineInputBorder()),
              keyboardType: TextInputType.number,
              validator: (v) {
                final n = double.tryParse((v ?? '').trim());
                if (n == null || n <= 0) return 'Enter a valid amount';
                if (assessed > 0 && n > lendable + 0.01) return 'Exceeds max lendable ${_rs(lendable)}';
                return null;
              },
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _ratePctC,
                  decoration: const InputDecoration(labelText: 'Interest % p.a. *', border: OutlineInputBorder()),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) => double.tryParse((v ?? '').trim()) == null ? 'Enter a rate' : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _tenureC,
                  decoration: const InputDecoration(labelText: 'Tenure (months) *', border: OutlineInputBorder()),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return (n == null || n < 1) ? 'At least 1 month' : null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _marginC,
                  decoration: const InputDecoration(labelText: 'Margin %', border: OutlineInputBorder()),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            InkWell(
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
                decoration: const InputDecoration(labelText: 'Disbursement date', border: OutlineInputBorder()),
                child: Row(children: [const Icon(Icons.calendar_today, size: 18), const SizedBox(width: 8), Text(_dateFmt.format(_disburseDate))]),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _mode,
              decoration: const InputDecoration(labelText: 'Disbursement mode', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'BANK', child: Text('Bank transfer')),
                DropdownMenuItem(value: 'CASH', child: Text('Cash')),
                DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                DropdownMenuItem(value: 'CHEQUE', child: Text('Cheque')),
              ],
              onChanged: (v) => setState(() => _mode = v ?? 'BANK'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _narrationC,
              decoration: const InputDecoration(labelText: 'Narration (optional)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Sanctioning…' : 'Sanction & disburse loan'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _stockLineRow(PartyStockLine line) {
    final id = line.item.id!;
    final checked = _selected[id] == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                  Text(line.item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    '${line.item.sku} • available ${_qtyText(line.availableQty)} ${line.item.unit}'
                    '${line.pledgedQty > 0 ? ' • pledged ${_qtyText(line.pledgedQty)}' : ''}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 86,
              child: TextField(
                controller: _qtyC[id],
                enabled: checked,
                decoration: const InputDecoration(labelText: 'Qty', border: OutlineInputBorder(), isDense: true),
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 104,
              child: TextField(
                controller: _rateC[id],
                enabled: checked,
                decoration: const InputDecoration(labelText: 'Rate ₹', border: OutlineInputBorder(), isDense: true),
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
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
      appBar: AppBar(title: const Text('Loan detail')),
      body: FutureBuilder<StockLoanSummary>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(child: Text('Could not load loan.\n${snapshot.error ?? ''}', textAlign: TextAlign.center));
          }
          final s = snapshot.data!;
          final loan = s.loan;
          final color = _statusColor(s.statusLabel);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(
                            _partyName.isEmpty ? 'Party #${loan.partyId}' : _partyName,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                        ),
                        Chip(label: Text(s.statusLabel, style: const TextStyle(color: Colors.white, fontSize: 11)), backgroundColor: color),
                      ]),
                      const SizedBox(height: 4),
                      Text('${loan.loanNumber} • ${_rs(loan.principalAmount)} @ ${loan.interestRatePercent}% p.a. • ${loan.tenureMonths} months'),
                      Text('Disbursed ${_fmtDate(loan.disbursementDate)} • Due ${_fmtDate(loan.dueDate)}'
                          '${s.isOverdue ? ' (${s.daysOverdue} days overdue)' : ''}'),
                      if (loan.narration != null && loan.narration!.isNotEmpty) Text(loan.narration!, style: const TextStyle(color: Colors.grey)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                _amountCard('Outstanding', _rs(s.outstandingTotal), Icons.account_balance_wallet_outlined),
                const SizedBox(width: 8),
                _amountCard('Principal due', _rs(s.outstandingPrincipal), Icons.payments_outlined),
                const SizedBox(width: 8),
                _amountCard('Interest due', _rs(s.interestPayable), Icons.percent),
              ]),
              const SizedBox(height: 6),
              Text(
                'Disbursed ${_rs(s.disbursedTotal)} • Principal repaid ${_rs(s.principalRepaid)} • '
                'Interest paid ${_rs(s.interestPaid)} • Charges ${s.chargesTotal < 0 ? '-' : ''}${_rs(s.chargesTotal.abs())}',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const SizedBox(height: 16),
              _coverageCard(s),
              const SizedBox(height: 16),
              Text('Pledged stock', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              for (final c in s.collateral) _collateralTile(c),
              const SizedBox(height: 16),
              Text('Transactions', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (s.transactions.isEmpty) const Text('No transactions yet.', style: TextStyle(color: Colors.grey)),
              for (final t in s.transactions) _txnTile(t),
              if (!loan.isClosed) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => _recordRepayment(s),
                  icon: const Icon(Icons.arrow_downward),
                  label: const Text('Record repayment'),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _recordDisbursement(s),
                      icon: const Icon(Icons.arrow_upward),
                      label: const Text('Top-up disburse'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _addCharge(s),
                      icon: const Icon(Icons.receipt_long_outlined),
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
    );
  }

  Widget _amountCard(String label, String value, IconData icon) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(
            children: [
              Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

  Widget _coverageCard(StockLoanSummary s) {
    final ratio = s.coverageRatio;
    final barValue = ratio == double.infinity ? 1.0 : (ratio / (s.requiredCoverage * 1.5)).clamp(0.0, 1.0);
    final barColor = s.needsMarginCall ? const Color(0xFFD97706) : const Color(0xFF059669);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.shield_outlined),
              const SizedBox(width: 8),
              const Text('Collateral coverage', style: TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              Text(
                ratio == double.infinity ? 'Fully repaid' : '${ratio.toStringAsFixed(2)}× (required ${s.requiredCoverage.toStringAsFixed(2)}×)',
                style: TextStyle(fontWeight: FontWeight.bold, color: barColor),
              ),
            ]),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: barValue, color: barColor, backgroundColor: barColor.withValues(alpha: 0.15), minHeight: 8, borderRadius: BorderRadius.circular(4)),
            const SizedBox(height: 8),
            Text('Current stock value ${_rs(s.currentCollateralValue)} vs outstanding ${_rs(s.outstandingTotal)} (margin ${s.loan.marginPercent.toStringAsFixed(0)}%)'),
            if (s.needsMarginCall) ...[
              const SizedBox(height: 8),
              const Row(children: [
                Icon(Icons.warning_amber, color: Color(0xFFD97706)),
                SizedBox(width: 8),
                Expanded(child: Text('Stock cover has fallen below the required margin. Ask the party to repay or deposit more stock.', style: TextStyle(color: Color(0xFF92400E)))),
              ]),
            ],
            if (s.isOverdue) ...[
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.error_outline, color: Color(0xFFDC2626)),
                const SizedBox(width: 8),
                Expanded(child: Text('This loan is ${s.daysOverdue} day(s) past its due date.', style: TextStyle(color: Colors.red.shade800))),
              ]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _collateralTile(LoanCollateral c) {
    final item = _items[c.inventoryItemId];
    final currentQty = item?.quantity.toDouble() ?? 0;
    final held = c.quantity < currentQty ? c.quantity : currentQty;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.inventory_2_outlined),
        title: Text(item?.name ?? 'Item #${c.inventoryItemId}'),
        subtitle: Text(
          'Pledged ${_qtyText(c.quantity)} ${item?.unit ?? ''} @ ${_rs(c.assessedRate)} = ${_rs(c.assessedValue)}\n'
          'Now in stock: ${_qtyText(currentQty)} ${item?.unit ?? ''} (worth ${_rs(held * c.assessedRate)})',
        ),
      ),
    );
  }

  Widget _txnTile(LoanTransaction t) {
    final (icon, color) = switch (t.type) {
      LoanTransaction.typeDisbursement => (Icons.arrow_upward, const Color(0xFFDC2626)),
      LoanTransaction.typeRepayment => (Icons.arrow_downward, const Color(0xFF059669)),
      LoanTransaction.typeCharge => (Icons.receipt_long_outlined, const Color(0xFFD97706)),
      _ => (Icons.volunteer_activism_outlined, const Color(0xFF64748B)),
    };
    final split = t.type == LoanTransaction.typeRepayment
        ? ' • interest ${_rs(t.interestComponent)} + principal ${_rs(t.principalComponent)}'
        : '';
    return Card(
      child: ListTile(
        leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.15), child: Icon(icon, color: color, size: 18)),
        title: Text('${t.type} • ${_rs(t.amount)}'),
        subtitle: Text('${_fmtDate(t.txnDate)}${t.paymentMode != null ? ' • ${t.paymentMode}' : ''}${t.reference != null ? ' • ${t.reference}' : ''}$split'
            '${t.narration != null && t.narration!.isNotEmpty ? '\n${t.narration}' : ''}'),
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
                child: Text('Outstanding: ${_rs(widget.hintOutstanding!)} (interest is settled first)', style: const TextStyle(color: Colors.grey)),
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
