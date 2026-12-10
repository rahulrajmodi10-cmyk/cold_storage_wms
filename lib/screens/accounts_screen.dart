// lib/screens/accounts_screen.dart
//
// Complete accounting section built on the existing chart/journal/report
// services: Chart of Accounts (with per-account ledgers), Journal entries
// (create, post, reverse), Day Book, and Reports (trial balance, P&L,
// balance sheet, aged receivables/payables). All layouts use the compact
// mobile density from the app theme (small fonts, tight table rows).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../service_locator.dart';
import '../services/chart_of_accounts_service.dart';
import '../services/journal_entry_service.dart';
import '../services/financial_report_service.dart';
import '../models/finance_models.dart';

final _money = NumberFormat('#,##0');
final _dateFmt = DateFormat('dd MMM yyyy');
final _dateTimeFmt = DateFormat('dd MMM yy, hh:mm a');

String _rs(double v) => '₹${_money.format(v.round())}';
String _fmtDate(int ms) => _dateFmt.format(DateTime.fromMillisecondsSinceEpoch(ms));

ChartOfAccountsService _chartService() =>
    getIt.isRegistered<ChartOfAccountsService>() ? getIt<ChartOfAccountsService>() : ChartOfAccountsService(getIt<Database>());

JournalEntryService _journalService() =>
    getIt.isRegistered<JournalEntryService>() ? getIt<JournalEntryService>() : JournalEntryService(getIt<Database>());

JournalEntryLineService _lineService() =>
    getIt.isRegistered<JournalEntryLineService>() ? getIt<JournalEntryLineService>() : JournalEntryLineService(getIt<Database>());

FinancialReportService _reportService() => getIt.isRegistered<FinancialReportService>()
    ? getIt<FinancialReportService>()
    : FinancialReportService(getIt<Database>());

const _accountTypes = ['ASSET', 'LIABILITY', 'EQUITY', 'REVENUE', 'EXPENSE'];

Color _typeColor(String type) {
  switch (type) {
    case 'ASSET':
      return const Color(0xFF2563EB);
    case 'LIABILITY':
      return const Color(0xFFD97706);
    case 'EQUITY':
      return const Color(0xFF7C3AED);
    case 'REVENUE':
      return const Color(0xFF059669);
    case 'EXPENSE':
      return const Color(0xFFDC2626);
    default:
      return const Color(0xFF64748B);
  }
}

// =============================================================================
// Accounts hub (tabs)
// =============================================================================

class AccountsScreen extends StatefulWidget {
  final String? role;
  final int? userId;

  const AccountsScreen({super.key, this.role, this.userId});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> with SingleTickerProviderStateMixin {
  late final ChartOfAccountsService _chart;
  late final JournalEntryService _journal;
  late final JournalEntryLineService _lines;
  late final FinancialReportService _reports;
  late final TabController _tabs;
  int? _userId;

  bool get _canEdit => widget.role == null || widget.role == 'ADMIN' || widget.role == 'MANAGER';

  @override
  void initState() {
    super.initState();
    _chart = _chartService();
    _journal = _journalService();
    _lines = _lineService();
    _reports = _reportService();
    _tabs = TabController(length: 4, vsync: this);
    _userId = widget.userId;
    if (_userId == null) {
      SharedPreferences.getInstance().then((prefs) {
        if (mounted) setState(() => _userId = prefs.getInt('logged_in_user_id'));
      });
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Chart', icon: Icon(Icons.account_tree_outlined, size: 18)),
            Tab(text: 'Journal', icon: Icon(Icons.book_outlined, size: 18)),
            Tab(text: 'Day Book', icon: Icon(Icons.today_outlined, size: 18)),
            Tab(text: 'Reports', icon: Icon(Icons.assessment_outlined, size: 18)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _ChartTab(chart: _chart, reports: _reports, canEdit: _canEdit, userId: _userId),
          _JournalTab(journal: _journal, linesSvc: _lines, chart: _chart, canEdit: _canEdit, userId: _userId),
          _DayBookTab(journal: _journal, linesSvc: _lines, chart: _chart, reports: _reports, canEdit: _canEdit, userId: _userId),
          _ReportsTab(reports: _reports),
        ],
      ),
    );
  }
}

// =============================================================================
// Chart of Accounts tab
// =============================================================================

class _ChartTab extends StatefulWidget {
  final ChartOfAccountsService chart;
  final FinancialReportService reports;
  final bool canEdit;
  final int? userId;

  const _ChartTab({required this.chart, required this.reports, required this.canEdit, this.userId});

  @override
  State<_ChartTab> createState() => _ChartTabState();
}

class _ChartTabState extends State<_ChartTab> {
  Future<({List<ChartOfAccount> accounts, Map<String, double> trial})>? _future;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = _load();
  }

  Future<({List<ChartOfAccount> accounts, Map<String, double> trial})> _load() async {
    final accounts = await widget.chart.getAccounts(activeOnly: false);
    Map<String, double> trial = {};
    try {
      trial = await widget.reports.getTrialBalance(DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
    return (accounts: accounts, trial: trial);
  }

  bool _matches(ChartOfAccount a) {
    if (_query.trim().isEmpty) return true;
    final q = _query.trim().toLowerCase();
    return a.code.toLowerCase().contains(q) || a.name.toLowerCase().contains(q) || a.type.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search code, name or type…',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _query.isEmpty ? null : IconButton(onPressed: () => setState(() => _query = ''), icon: const Icon(Icons.clear, size: 18)),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: FutureBuilder<({List<ChartOfAccount> accounts, Map<String, double> trial})>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Could not load accounts.\n${snapshot.error}', textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: () => setState(_reload), child: const Text('Retry')),
                    ],
                  ),
                );
              }
              final data = snapshot.data!;
              final visible = data.accounts.where(_matches).toList();
              if (visible.isEmpty) {
                return const Center(child: Text('No accounts found.\nTap + to add your first account head.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)));
              }
              return RefreshIndicator(
                onRefresh: () async => setState(_reload),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  children: [
                    for (final type in _accountTypes) ...[
                      if (visible.any((a) => a.type == type)) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                          child: Row(
                            children: [
                              Container(width: 10, height: 10, decoration: BoxDecoration(color: _typeColor(type), borderRadius: BorderRadius.circular(3))),
                              const SizedBox(width: 8),
                              Text(type, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 0.4)),
                              const Spacer(),
                              Text(
                                _rs(visible.where((a) => a.type == type).fold(0.0, (s, a) => s + (data.trial[a.code] ?? a.balance))),
                                style: const TextStyle(fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        for (final a in visible.where((x) => x.type == type)) _accountTile(a, data.trial[a.code] ?? a.balance),
                      ],
                    ],
                  ],
                ),
              );
            },
          ),
        ),
        if (widget.canEdit)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final accounts = (await _future)?.accounts ?? [];
                  if (!mounted || !context.mounted) return;
                  final saved = await _showAccountForm(context, accounts: accounts, userId: widget.userId);
                  if (saved == true && mounted) setState(_reload);
                },
                icon: const Icon(Icons.add),
                label: const Text('Add account head'),
              ),
            ),
          ),
      ],
    );
  }

  Widget _accountTile(ChartOfAccount a, double balance) {
    final color = _typeColor(a.type);
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        leading: Container(
          width: 54,
          padding: const EdgeInsets.symmetric(vertical: 5),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
          child: Text(a.code, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
        ),
        title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          'Opening ${_rs(a.openingBalance)}${a.isActive == 0 ? ' • inactive' : ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_rs(balance), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            if (widget.canEdit)
              IconButton(
                tooltip: 'Edit account',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: () async {
                  final accounts = (await _future)?.accounts ?? [];
                  if (!mounted) return;
                  final saved = await _showAccountForm(context, accounts: accounts, existing: a, userId: widget.userId);
                  if (saved == true && mounted) setState(_reload);
                },
              )
            else
              const Icon(Icons.chevron_right, size: 18),
          ],
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => AccountLedgerScreen(account: a, reports: widget.reports)),
        ),
      ),
    );
  }

  Future<bool?> _showAccountForm(
    BuildContext context, {
    required List<ChartOfAccount> accounts,
    ChartOfAccount? existing,
    int? userId,
  }) {
    final codeC = TextEditingController(text: existing?.code ?? '');
    final nameC = TextEditingController(text: existing?.name ?? '');
    final openingC = TextEditingController(text: existing == null ? '0' : '${existing.openingBalance}');
    final gstRateC = TextEditingController(text: existing == null ? '0' : '${existing.gstRate}');
    var type = existing?.type ?? 'ASSET';
    var parentId = existing?.parentId;
    var gstApplicable = existing?.gstApplicable == 1;

    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(existing == null ? 'Add account head' : 'Edit account'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Expanded(
                      child: TextFormField(controller: codeC, decoration: const InputDecoration(labelText: 'Code *'), textCapitalization: TextCapitalization.characters),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _accountTypes.contains(type) ? type : 'ASSET',
                        decoration: const InputDecoration(labelText: 'Type *'),
                        items: [for (final t in _accountTypes) DropdownMenuItem(value: t, child: Text(t))],
                        onChanged: (v) => setDialogState(() => type = v ?? 'ASSET'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  TextFormField(controller: nameC, decoration: const InputDecoration(labelText: 'Account name *')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    value: parentId,
                    decoration: const InputDecoration(labelText: 'Parent account'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('— None (top level) —')),
                      for (final a in accounts.where((x) => x.id != existing?.id))
                        DropdownMenuItem<int?>(value: a.id, child: Text('${a.code} • ${a.name}')),
                    ],
                    onChanged: (v) => setDialogState(() => parentId = v),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: TextFormField(controller: openingC, decoration: const InputDecoration(labelText: 'Opening balance ₹'), keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(controller: gstRateC, decoration: const InputDecoration(labelText: 'GST rate %'), keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                    ),
                  ]),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('GST applicable'),
                    value: gstApplicable,
                    onChanged: (v) => setDialogState(() => gstApplicable = v ?? false),
                  ),
                ],
              ),
            ),
            actions: [
              if (existing?.id != null && widget.canEdit)
                TextButton(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: ctx,
                      builder: (c2) => AlertDialog(
                        title: Text('Delete ${existing!.code}?'),
                        content: const Text('The account head will be removed. Existing journal lines referencing it may break reports — only delete unused heads.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(c2, true), child: const Text('Delete')),
                        ],
                      ),
                    );
                    if (ok == true && ctx.mounted) {
                      try {
                        await widget.chart.deleteAccount(existing!.id!, userId: userId);
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Could not delete: $e')));
                      }
                    }
                  },
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  child: const Text('Delete'),
                ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  if (codeC.text.trim().isEmpty || nameC.text.trim().isEmpty) {
                    ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Code and name are required.')));
                    return;
                  }
                  final account = ChartOfAccount(
                    id: existing?.id,
                    code: codeC.text.trim(),
                    name: nameC.text.trim(),
                    type: type,
                    parentId: parentId,
                    isActive: existing?.isActive ?? 1,
                    gstApplicable: gstApplicable ? 1 : 0,
                    gstRate: double.tryParse(gstRateC.text.trim()) ?? 0,
                    openingBalance: double.tryParse(openingC.text.trim()) ?? 0,
                  );
                  try {
                    if (existing == null) {
                      await widget.chart.createAccount(account, userId: userId);
                    } else {
                      await widget.chart.updateAccount(account, userId: userId);
                    }
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } catch (e) {
                    if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Could not save: $e')));
                  }
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }
}

// =============================================================================
// Account ledger drill-down
// =============================================================================

class AccountLedgerScreen extends StatefulWidget {
  final ChartOfAccount account;
  final FinancialReportService reports;

  const AccountLedgerScreen({super.key, required this.account, required this.reports});

  @override
  State<AccountLedgerScreen> createState() => _AccountLedgerScreenState();
}

class _AccountLedgerScreenState extends State<AccountLedgerScreen> {
  DateTime? _from;
  DateTime? _to;
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() {
    return widget.reports.getAccountLedger(
      widget.account.id!,
      fromDate: _from?.millisecondsSinceEpoch,
      toDate: _to?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (isFrom ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _from = picked;
      } else {
        _to = DateTime(picked.year, picked.month, picked.day, 23, 59, 59, 999);
      }
    });
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.account;
    return Scaffold(
      appBar: AppBar(title: Text('${a.code} • ${a.name}', maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(true),
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(_from == null ? 'From: start' : 'From: ${_dateFmt.format(_from!)}', style: const TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(false),
                  icon: const Icon(Icons.event, size: 16),
                  label: Text(_to == null ? 'To: today' : 'To: ${_dateFmt.format(_to!)}', style: const TextStyle(fontSize: 12)),
                ),
              ),
              if (_from != null || _to != null)
                IconButton(tooltip: 'Clear range', onPressed: () { setState(() { _from = null; _to = null; }); _reload(); }, icon: const Icon(Icons.clear)),
            ]),
          ),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Could not load ledger.\n${snapshot.error}', textAlign: TextAlign.center));
                }
                final data = snapshot.data!;
                final lines = (data['lines'] as List).cast<Map<String, dynamic>>();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  children: [
                    Row(children: [
                      _miniStat('Opening', _rs((data['openingBalance'] as num).toDouble())),
                      const SizedBox(width: 8),
                      _miniStat('Closing', _rs((data['closingBalance'] as num).toDouble())),
                      const SizedBox(width: 8),
                      _miniStat('Entries', '${lines.length}'),
                    ]),
                    const SizedBox(height: 12),
                    if (lines.isEmpty)
                      const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: Text('No posted entries in this period.', style: TextStyle(color: Colors.grey))))
                    else
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columnSpacing: 16,
                          horizontalMargin: 8,
                          headingRowHeight: 32,
                          dataRowMinHeight: 30,
                          dataRowMaxHeight: 34,
                          columns: const [
                            DataColumn(label: Text('Date')),
                            DataColumn(label: Text('Entry')),
                            DataColumn(label: Text('Narration')),
                            DataColumn(label: Text('Debit'), numeric: true),
                            DataColumn(label: Text('Credit'), numeric: true),
                            DataColumn(label: Text('Balance'), numeric: true),
                          ],
                          rows: [
                            for (final l in lines)
                              DataRow(cells: [
                                DataCell(Text(_dateFmt.format(DateTime.fromMillisecondsSinceEpoch(l['entryDate'] as int)), style: const TextStyle(fontSize: 12))),
                                DataCell(Text('${l['entryNumber']}', style: const TextStyle(fontSize: 12))),
                                DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 180), child: Text('${l['narration'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)))),
                                DataCell(Text((l['debit'] as double) > 0 ? _rs(l['debit'] as double) : '', style: const TextStyle(fontSize: 12))),
                                DataCell(Text((l['credit'] as double) > 0 ? _rs(l['credit'] as double) : '', style: const TextStyle(fontSize: 12))),
                                DataCell(Text(_rs(l['balance'] as double), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                              ]),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            children: [
              Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Journal tab
// =============================================================================

class _JournalTab extends StatefulWidget {
  final JournalEntryService journal;
  final JournalEntryLineService linesSvc;
  final ChartOfAccountsService chart;
  final bool canEdit;
  final int? userId;

  const _JournalTab({required this.journal, required this.linesSvc, required this.chart, required this.canEdit, this.userId});

  @override
  State<_JournalTab> createState() => _JournalTabState();
}

class _JournalTabState extends State<_JournalTab> {
  late Future<List<JournalEntry>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _future = widget.journal.getJournalEntries(limit: 200);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: FutureBuilder<List<JournalEntry>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text('Could not load journal.\n${snapshot.error}', textAlign: TextAlign.center));
              }
              final entries = snapshot.data ?? [];
              if (entries.isEmpty) {
                return const Center(child: Text('No journal entries yet.\nTap “New journal entry” below to record one.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)));
              }
              return RefreshIndicator(
                onRefresh: () async => setState(_reload),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  itemCount: entries.length,
                  itemBuilder: (context, i) {
                    final e = entries[i];
                    final posted = e.status == 'POSTED';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        leading: Icon(posted ? Icons.check_circle_outline : Icons.edit_note, color: posted ? Colors.green : Colors.grey),
                        title: Text('${e.entryNumber} • ${_fmtDate(e.entryDate)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: Text(e.narration ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                        trailing: Chip(
                          label: Text(e.status, style: const TextStyle(fontSize: 10, color: Colors.white)),
                          backgroundColor: posted ? Colors.green : Colors.grey,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        onTap: () => showJournalEntryDetail(
                          context,
                          entryId: e.id!,
                          journal: widget.journal,
                          linesSvc: widget.linesSvc,
                          chart: widget.chart,
                          canEdit: widget.canEdit,
                          userId: widget.userId,
                          onChanged: () => setState(_reload),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
        if (widget.canEdit)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final saved = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => JournalEntryFormScreen(journal: widget.journal, linesSvc: widget.linesSvc, chart: widget.chart, userId: widget.userId),
                    ),
                  );
                  if (saved == true && mounted) setState(_reload);
                },
                icon: const Icon(Icons.add),
                label: const Text('New journal entry'),
              ),
            ),
          ),
      ],
    );
  }
}

/// Shared journal-entry detail sheet (used by Journal tab and Day Book).
Future<void> showJournalEntryDetail(
  BuildContext context, {
  required int entryId,
  required JournalEntryService journal,
  required JournalEntryLineService linesSvc,
  required ChartOfAccountsService chart,
  required bool canEdit,
  int? userId,
  required VoidCallback onChanged,
}) async {
  final entry = await journal.getJournalEntry(entryId);
  if (entry == null || !context.mounted) return;
  final lines = await linesSvc.getJournalEntryLines(entryId);
  final accounts = await chart.getAccounts(activeOnly: false);
  final accountName = {for (final a in accounts) if (a.id != null) a.id!: '${a.code} • ${a.name}'};
  if (!context.mounted) return;

  final totalDebit = lines.fold(0.0, (s, l) => s + l.debit);
  final totalCredit = lines.fold(0.0, (s, l) => s + l.credit);
  final balanced = (totalDebit - totalCredit).abs() < 0.01;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(entry.entryNumber, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              Chip(
                label: Text(entry.status, style: const TextStyle(fontSize: 11, color: Colors.white)),
                backgroundColor: entry.status == 'POSTED' ? Colors.green : Colors.grey,
                visualDensity: VisualDensity.compact,
              ),
            ]),
            Text('${_dateTimeFmt.format(DateTime.fromMillisecondsSinceEpoch(entry.entryDate))}'
                '${entry.referenceType != null ? ' • ${entry.referenceType}' : ''}'),
            if (entry.narration != null && entry.narration!.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(entry.narration!, style: const TextStyle(color: Colors.grey, fontSize: 13))),
            const SizedBox(height: 12),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Expanded(child: Text(accountName[l.accountId] ?? 'Account #${l.accountId}', style: const TextStyle(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  SizedBox(width: 92, child: Text(l.debit > 0 ? _rs(l.debit) : '', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
                  SizedBox(width: 92, child: Text(l.credit > 0 ? _rs(l.credit) : '', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
                ]),
              ),
            const Divider(),
            Row(children: [
              const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              SizedBox(width: 92, child: Text(_rs(totalDebit), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              SizedBox(width: 92, child: Text(_rs(totalCredit), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Icon(balanced ? Icons.check_circle : Icons.error_outline, size: 16, color: balanced ? Colors.green : Colors.red),
              const SizedBox(width: 6),
              Text(balanced ? 'Balanced (Dr = Cr)' : 'NOT BALANCED — cannot post', style: TextStyle(fontSize: 12, color: balanced ? Colors.green : Colors.red)),
            ]),
            if (canEdit) ...[
              const SizedBox(height: 16),
              Row(children: [
                if (entry.status != 'POSTED')
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: balanced
                          ? () async {
                              try {
                                await journal.postJournalEntry(entry.id!, userId ?? 1, userId: userId);
                                if (ctx.mounted) Navigator.pop(ctx);
                                onChanged();
                              } catch (e) {
                                if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Could not post: $e')));
                              }
                            }
                          : null,
                      icon: const Icon(Icons.check),
                      label: const Text('Post entry'),
                    ),
                  ),
                if (entry.status == 'POSTED') ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: ctx,
                          builder: (c2) => AlertDialog(
                            title: const Text('Reverse this entry?'),
                            content: const Text('A mirror entry will be posted today cancelling this one. The original entry stays untouched.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('Cancel')),
                              FilledButton(onPressed: () => Navigator.pop(c2, true), child: const Text('Reverse')),
                            ],
                          ),
                        );
                        if (confirm != true || !ctx.mounted) return;
                        try {
                          await journal.reverseJournalEntry(entry.id!, userId: userId);
                          if (ctx.mounted) Navigator.pop(ctx);
                          onChanged();
                        } catch (e) {
                          if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Could not reverse: $e')));
                        }
                      },
                      icon: const Icon(Icons.replay),
                      label: const Text('Reverse entry'),
                    ),
                  ),
                ],
              ]),
            ],
          ],
        ),
      ),
    ),
  );
}

// =============================================================================
// Journal entry form
// =============================================================================

class _LineDraft {
  int? accountId;
  final drC = TextEditingController();
  final crC = TextEditingController();
}

class JournalEntryFormScreen extends StatefulWidget {
  final JournalEntryService journal;
  final JournalEntryLineService linesSvc;
  final ChartOfAccountsService chart;
  final int? userId;

  const JournalEntryFormScreen({super.key, required this.journal, required this.linesSvc, required this.chart, this.userId});

  @override
  State<JournalEntryFormScreen> createState() => _JournalEntryFormScreenState();
}

class _JournalEntryFormScreenState extends State<JournalEntryFormScreen> {
  List<ChartOfAccount> _accounts = [];
  DateTime _date = DateTime.now();
  final _narrationC = TextEditingController();
  final List<_LineDraft> _lines = [_LineDraft(), _LineDraft()];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  @override
  void dispose() {
    _narrationC.dispose();
    for (final l in _lines) {
      l.drC.dispose();
      l.crC.dispose();
    }
    super.dispose();
  }

  Future<void> _loadAccounts() async {
    try {
      final accounts = await widget.chart.getAccounts(activeOnly: false);
      if (mounted) setState(() => _accounts = accounts);
    } catch (_) {}
  }

  double get _totalDebit => _lines.fold(0.0, (s, l) => s + (double.tryParse(l.drC.text.trim()) ?? 0));
  double get _totalCredit => _lines.fold(0.0, (s, l) => s + (double.tryParse(l.crC.text.trim()) ?? 0));

  void _snack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _save({required bool post}) async {
    final usable = _lines.where((l) => l.accountId != null).toList();
    if (usable.length < 2) {
      _snack('Add at least two lines with accounts.');
      return;
    }
    for (final l in usable) {
      final dr = double.tryParse(l.drC.text.trim()) ?? 0;
      final cr = double.tryParse(l.crC.text.trim()) ?? 0;
      if ((dr > 0) == (cr > 0)) {
        _snack('Each line must have exactly one of Debit/Credit.');
        return;
      }
    }
    if ((_totalDebit - _totalCredit).abs() > 0.01) {
      _snack('Entry is unbalanced: Dr ${_rs(_totalDebit)} vs Cr ${_rs(_totalCredit)}.');
      return;
    }
    setState(() => _saving = true);
    try {
      final number = await widget.journal.generateEntryNumber(_date);
      final entryId = await widget.journal.createJournalEntry(
        JournalEntry(
          entryNumber: number,
          entryDate: _date.millisecondsSinceEpoch,
          narration: _narrationC.text.trim().isEmpty ? null : _narrationC.text.trim(),
          referenceType: 'MANUAL',
          status: 'DRAFT',
        ),
        userId: widget.userId,
      );
      await widget.linesSvc.addJournalEntryLines(entryId, [
        for (final l in usable)
          JournalEntryLine(
            entryId: entryId,
            accountId: l.accountId!,
            debit: double.tryParse(l.drC.text.trim()) ?? 0,
            credit: double.tryParse(l.crC.text.trim()) ?? 0,
          ),
      ], userId: widget.userId);
      if (post) {
        await widget.journal.postJournalEntry(entryId, widget.userId ?? 1, userId: widget.userId);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('Could not save entry: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final diff = _totalDebit - _totalCredit;
    final balanced = usableCount() >= 2 && diff.abs() < 0.01;
    return Scaffold(
      appBar: AppBar(title: const Text('New journal entry')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          InkWell(
            onTap: () async {
              final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (picked != null) setState(() => _date = picked);
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Entry date'),
              child: Row(children: [const Icon(Icons.calendar_today, size: 18), const SizedBox(width: 8), Text(_dateFmt.format(_date))]),
            ),
          ),
          const SizedBox(height: 12),
          TextField(controller: _narrationC, decoration: const InputDecoration(labelText: 'Narration')),
          const SizedBox(height: 16),
          const Text('Lines', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 8),
          for (var i = 0; i < _lines.length; i++) _lineRow(i),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _lines.add(_LineDraft())),
              icon: const Icon(Icons.add),
              label: const Text('Add line'),
            ),
          ),
          const Divider(),
          Row(children: [
            const Expanded(child: Text('Totals', style: TextStyle(fontWeight: FontWeight.bold))),
            Text('Dr ${_rs(_totalDebit)}', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(width: 16),
            Text('Cr ${_rs(_totalCredit)}', style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 4),
          Text(
            balanced ? '✓ Balanced' : 'Difference: ${_rs(diff.abs())} — entry must balance to post',
            style: TextStyle(fontSize: 12, color: balanced ? Colors.green : Colors.red),
          ),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _saving ? null : () => _save(post: false), child: const Text('Save draft'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: _saving ? null : () => _save(post: true), child: Text(_saving ? 'Saving…' : 'Save & post'))),
          ]),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  int usableCount() => _lines.where((l) => l.accountId != null).length;

  Widget _lineRow(int index) {
    final line = _lines[index];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: line.accountId,
                  decoration: const InputDecoration(labelText: 'Account', isDense: true),
                  items: [for (final a in _accounts) DropdownMenuItem(value: a.id, child: Text('${a.code} • ${a.name}', overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => line.accountId = v),
                ),
              ),
              IconButton(
                tooltip: 'Remove line',
                onPressed: _lines.length > 2
                    ? () => setState(() {
                        line.drC.dispose();
                        line.crC.dispose();
                        _lines.removeAt(index);
                      })
                    : null,
                icon: const Icon(Icons.delete_outline, size: 18),
              ),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: line.drC,
                  decoration: const InputDecoration(labelText: 'Debit ₹', isDense: true),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) {
                    if ((double.tryParse(line.drC.text.trim()) ?? 0) > 0) line.crC.clear();
                    setState(() {});
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: line.crC,
                  decoration: const InputDecoration(labelText: 'Credit ₹', isDense: true),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) {
                    if ((double.tryParse(line.crC.text.trim()) ?? 0) > 0) line.drC.clear();
                    setState(() {});
                  },
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Day Book tab
// =============================================================================

class _DayBookTab extends StatefulWidget {
  final JournalEntryService journal;
  final JournalEntryLineService linesSvc;
  final ChartOfAccountsService chart;
  final FinancialReportService reports;
  final bool canEdit;
  final int? userId;

  const _DayBookTab({required this.journal, required this.linesSvc, required this.chart, required this.reports, required this.canEdit, this.userId});

  @override
  State<_DayBookTab> createState() => _DayBookTabState();
}

class _DayBookTabState extends State<_DayBookTab> {
  int _preset = 1; // 0 today, 1 this month, 2 this year, 3 custom
  DateTime _customFrom = DateTime.now();
  DateTime _customTo = DateTime.now();
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  ({int from, int to}) _range() {
    final now = DateTime.now();
    switch (_preset) {
      case 0:
        return (from: DateTime(now.year, now.month, now.day).millisecondsSinceEpoch, to: now.millisecondsSinceEpoch);
      case 2:
        return (from: DateTime(now.year, 1, 1).millisecondsSinceEpoch, to: now.millisecondsSinceEpoch);
      case 3:
        final end = DateTime(_customTo.year, _customTo.month, _customTo.day, 23, 59, 59, 999);
        return (from: DateTime(_customFrom.year, _customFrom.month, _customFrom.day).millisecondsSinceEpoch, to: end.millisecondsSinceEpoch);
      default:
        return (from: DateTime(now.year, now.month, 1).millisecondsSinceEpoch, to: now.millisecondsSinceEpoch);
    }
  }

  void _reload() {
    final r = _range();
    _future = widget.reports.getDayBook(fromDate: r.from, toDate: r.to);
  }

  Future<void> _pickCustom(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _customFrom : _customTo,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _preset = 3;
      if (isFrom) {
        _customFrom = picked;
      } else {
        _customTo = picked;
      }
    });
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final (i, label) in [(0, 'Today'), (1, 'This month'), (2, 'This year')])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _preset == i,
                    onSelected: (_) => setState(() {
                      _preset = i;
                      _reload();
                    }),
                  ),
                ),
              ChoiceChip(
                label: const Text('Custom'),
                selected: _preset == 3,
                onSelected: (_) => setState(() => _preset = 3),
              ),
              const SizedBox(width: 4),
              TextButton.icon(
                onPressed: () => _pickCustom(true),
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text(_dateFmt.format(_customFrom), style: const TextStyle(fontSize: 12)),
              ),
              TextButton.icon(
                onPressed: () => _pickCustom(false),
                icon: const Icon(Icons.event, size: 16),
                label: Text(_dateFmt.format(_customTo), style: const TextStyle(fontSize: 12)),
              ),
            ]),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text('Could not load day book.\n${snapshot.error}', textAlign: TextAlign.center));
              }
              final entries = snapshot.data ?? [];
              if (entries.isEmpty) {
                return const Center(child: Text('No posted entries in this period.', style: TextStyle(color: Colors.grey)));
              }
              final total = entries.fold(0.0, (s, e) => s + (e['totalDebit'] as double));
              return RefreshIndicator(
                onRefresh: () async => setState(_reload),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  children: [
                    for (final e in entries)
                      Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          leading: const Icon(Icons.book_outlined, size: 20),
                          title: Text('${e['entryNumber']} • ${_fmtDate(e['entryDate'] as int)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          subtitle: Text('${e['narration'] ?? ''} • ${e['lineCount']} lines', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                          trailing: Text(_rs(e['totalDebit'] as double), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          onTap: () => showJournalEntryDetail(
                            context,
                            entryId: e['id'] as int,
                            journal: widget.journal,
                            linesSvc: widget.linesSvc,
                            chart: widget.chart,
                            canEdit: widget.canEdit,
                            userId: widget.userId,
                            onChanged: () => setState(_reload),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Text('Total debits in period: ${_rs(total)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// Reports tab
// =============================================================================

class _ReportsTab extends StatefulWidget {
  final FinancialReportService reports;

  const _ReportsTab({required this.reports});

  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab> {
  int _preset = 0; // 0 month, 1 quarter, 2 year
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  ({int from, int to}) _range() {
    final now = DateTime.now();
    final to = now.millisecondsSinceEpoch;
    switch (_preset) {
      case 1:
        final qStart = ((now.month - 1) ~/ 3) * 3 + 1;
        return (from: DateTime(now.year, qStart, 1).millisecondsSinceEpoch, to: to);
      case 2:
        return (from: DateTime(now.year, 1, 1).millisecondsSinceEpoch, to: to);
      default:
        return (from: DateTime(now.year, now.month, 1).millisecondsSinceEpoch, to: to);
    }
  }

  void _reload() {
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final r = _range();
    final now = DateTime.now().millisecondsSinceEpoch;
    final results = await Future.wait([
      widget.reports.getTrialBalance(now),
      widget.reports.getProfitLoss(r.from, r.to),
      widget.reports.getBalanceSheet(now),
      widget.reports.getAgedReceivables(now),
      widget.reports.getAgedPayables(now),
    ]);
    return {
      'trial': results[0] as Map<String, double>,
      'pl': results[1] as Map<String, dynamic>,
      'bs': results[2] as Map<String, dynamic>,
      'agedRec': results[3] as List<Map<String, dynamic>>,
      'agedPay': results[4] as List<Map<String, dynamic>>,
    };
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Could not load reports.\n${snapshot.error}', textAlign: TextAlign.center));
        }
        final data = snapshot.data!;
        final trial = data['trial'] as Map<String, double>;
        final pl = data['pl'] as Map<String, dynamic>;
        final bs = data['bs'] as Map<String, dynamic>;
        final totalDebit = trial.values.where((v) => v > 0).fold(0.0, (s, v) => s + v);
        final totalCredit = trial.values.where((v) => v < 0).fold(0.0, (s, v) => s + (-v));

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
          children: [
            Row(children: [
              for (final (i, label) in [(0, 'This month'), (1, 'This quarter'), (2, 'This year')])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _preset == i,
                    onSelected: (_) => setState(() {
                      _preset = i;
                      _reload();
                    }),
                  ),
                ),
              const Spacer(),
              IconButton(tooltip: 'Refresh', onPressed: () => setState(_reload), icon: const Icon(Icons.refresh)),
            ]),
            const SizedBox(height: 8),
            _sectionTitle('Profit & Loss'),
            Row(children: [
              _plCard('Revenue', (pl['revenue'] as num?)?.toDouble() ?? 0, Colors.green),
              const SizedBox(width: 8),
              _plCard('Expenses', (pl['expense'] as num?)?.toDouble() ?? 0, Colors.red),
              const SizedBox(width: 8),
              _plCard('Net profit', (pl['net_profit'] as num?)?.toDouble() ?? 0, Colors.teal),
            ]),
            const SizedBox(height: 16),
            _sectionTitle('Balance Sheet'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  _kvRow('Total assets', _rs((bs['total_assets'] as num?)?.toDouble() ?? 0)),
                  _kvRow('Total liabilities', _rs((bs['total_liabilities'] as num?)?.toDouble() ?? 0)),
                  _kvRow('Total equity (incl. P&L)', _rs((bs['total_equity'] as num?)?.toDouble() ?? 0)),
                  const Divider(height: 16),
                  Row(children: [
                    Icon((bs['balanced'] as bool? ?? false) ? Icons.check_circle : Icons.error_outline,
                        size: 16, color: (bs['balanced'] as bool? ?? false) ? Colors.green : Colors.red),
                    const SizedBox(width: 6),
                    Text((bs['balanced'] as bool? ?? false) ? 'Balance sheet balances' : 'Balance sheet does not balance',
                        style: const TextStyle(fontSize: 12)),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            _sectionTitle('Trial Balance'),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: trial.isEmpty
                    ? const Padding(padding: EdgeInsets.all(16), child: Text('No posted balances yet.', style: TextStyle(color: Colors.grey)))
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columnSpacing: 18,
                          horizontalMargin: 12,
                          headingRowHeight: 34,
                          dataRowMinHeight: 30,
                          dataRowMaxHeight: 34,
                          columns: const [
                            DataColumn(label: Text('Account')),
                            DataColumn(label: Text('Debit'), numeric: true),
                            DataColumn(label: Text('Credit'), numeric: true),
                            DataColumn(label: Text('Balance'), numeric: true),
                          ],
                          rows: [
                            for (final e in trial.entries)
                              DataRow(cells: [
                                DataCell(Text(e.key.split(' - ').last, style: const TextStyle(fontSize: 12))),
                                DataCell(Text(e.value > 0 ? _rs(e.value) : '', style: const TextStyle(fontSize: 12))),
                                DataCell(Text(e.value < 0 ? _rs(-e.value) : '', style: const TextStyle(fontSize: 12))),
                                DataCell(Text(_rs(e.value), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                              ]),
                          ],
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Totals — Debit ${_rs(totalDebit)} • Credit ${_rs(totalCredit)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _agedCard('Aged receivables', data['agedRec'] as List<Map<String, dynamic>>)),
                const SizedBox(width: 8),
                Expanded(child: _agedCard('Aged payables', data['agedPay'] as List<Map<String, dynamic>>)),
              ],
            ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      );

  Widget _plCard(String label, double value, Color color) {
    return Expanded(
      child: Card(
        color: color.withValues(alpha: 0.1),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Column(children: [
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            Text(_rs(value), style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ),
    );
  }

  Widget _kvRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: const TextStyle(fontSize: 13)),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _agedCard(String title, List<Map<String, dynamic>> items) {
    final aging = <String, double>{'NOT_DUE': 0, '0-30': 0, '31-60': 0, '61-90': 0, '90+': 0};
    for (final item in items) {
      final bucket = item['aging_bucket'] as String? ?? 'NOT_DUE';
      aging[bucket] = (aging[bucket] ?? 0) + ((item['outstanding_amount'] as num?)?.toDouble() ?? 0);
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            for (final e in aging.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(e.key, style: const TextStyle(fontSize: 12)),
                  Text(_rs(e.value), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                ]),
              ),
            const Divider(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Total', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              Text(_rs(aging.values.fold(0.0, (a, b) => a + b)), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            ]),
          ],
        ),
      ),
    );
  }
}
