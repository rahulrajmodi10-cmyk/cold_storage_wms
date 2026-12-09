// lib/screens/gst_returns_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/finance_models.dart';
import '../services/gst_return_service.dart';
import '../services/finance_service.dart';
import '../utils/communication_helper.dart';
import '../utils/export_helper.dart';

class GstReturnsScreen extends StatefulWidget {
  final GSTReturnService gstReturnService;
  final FinanceService financeService;

  const GstReturnsScreen({
    super.key,
    required this.gstReturnService,
    required this.financeService,
  });

  @override
  State<GstReturnsScreen> createState() => _GstReturnsScreenState();
}

class _GstReturnsScreenState extends State<GstReturnsScreen> {
  late Future<List<GSTReturn>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.gstReturnService.getGSTRReturns();
  }

  void _reload() => setState(() => _future = widget.gstReturnService.getGSTRReturns());

  Future<void> _generate() async {
    final now = DateTime.now();
    final period = DateFormat('yyyy-MM').format(DateTime(now.year, now.month - 1, 1));
    final start = DateTime(now.year, now.month - 1, 1).millisecondsSinceEpoch;
    final end = DateTime(now.year, now.month, 0, 23, 59, 59).millisecondsSinceEpoch;
    final invoices = await widget.financeService.getInvoices(type: 'SALES', fromDate: start, toDate: end, limit: 1000);

    double taxable = 0, cgst = 0, sgst = 0, igst = 0, cess = 0;
    final rows = <List<dynamic>>[];
    for (final inv in invoices) {
      taxable += inv.subtotal;
      // Derive tax split from invoice totals (best-effort; detailed line tax requires item join).
      final tax = inv.taxAmount;
      // Default to intra-state split when no IGST metadata exists.
      cgst += tax / 2;
      sgst += tax / 2;
      rows.add([inv.invoiceNumber, inv.invoiceDate, inv.partyId, inv.subtotal, inv.taxAmount, inv.totalAmount]);
    }
    // Simple HSN summary placeholder (invoice-level). Real HSN requires invoice_items join.
    final hsnSummary = 'HSN_SUMMARY: invoice-level (no line items joined); invoices=${invoices.length}';
    final ret = GSTReturn(
      returnType: 'GSTR3B',
      period: period,
      status: 'DRAFT',
      totalTaxableValue: taxable,
      totalCgst: cgst,
      totalSgst: sgst,
      totalIgst: igst,
      totalCess: cess,
      jsonData: hsnSummary,
    );
    await widget.gstReturnService.createGSTReturn(ret);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Draft GSTR-3B created for $period (${invoices.length} invoices)')));
    _reload();
  }

  Future<void> _markFiled(GSTReturn r) async {
    if (r.id == null) return;
    final filed = GSTReturn(
      id: r.id,
      returnType: r.returnType,
      period: r.period,
      status: 'FILED',
      totalTaxableValue: r.totalTaxableValue,
      totalCgst: r.totalCgst,
      totalSgst: r.totalSgst,
      totalIgst: r.totalIgst,
      totalCess: r.totalCess,
      filedDate: DateTime.now().millisecondsSinceEpoch,
      acknowledgementNo: r.acknowledgementNo,
      jsonData: r.jsonData,
      createdAt: r.createdAt,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await widget.gstReturnService.updateGSTReturn(filed);
    _reload();
  }


  Future<void> _exportReturn(GSTReturn r) async {
    final lines = [
      'Return: ${r.returnType}',
      'Period: ${r.period}',
      'Status: ${r.status}',
      'Taxable: ${r.totalTaxableValue.toStringAsFixed(2)}',
      'CGST: ${r.totalCgst.toStringAsFixed(2)}',
      'SGST: ${r.totalSgst.toStringAsFixed(2)}',
      'IGST: ${r.totalIgst.toStringAsFixed(2)}',
      'Cess: ${r.totalCess.toStringAsFixed(2)}',
      'Notes: ${r.jsonData ?? '-'}',
      'Compliance note: This is a local draft/record. Live GSTN/e-invoice/e-way-bill filing requires API credentials and is not performed by this app.',
    ];
    final pdf = await ExportHelper.saveSimplePdf('gst_${r.returnType}_${r.period}', 'GST Return ${r.returnType} ${r.period}', lines);
    final csv = await ExportHelper.saveCsv('gst_${r.returnType}_${r.period}', ['field','value'], [
      ['returnType', r.returnType], ['period', r.period], ['status', r.status],
      ['taxable', r.totalTaxableValue], ['cgst', r.totalCgst], ['sgst', r.totalSgst], ['igst', r.totalIgst], ['cess', r.totalCess], ['notes', r.jsonData ?? ''],
    ]);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exported: ${pdf.path}')));
    await ExportHelper.shareFile(pdf, subject: 'GST ${r.returnType} ${r.period}', text: 'GST return export (CSV also saved: ${csv.path})');
  }
  Future<void> _share(GSTReturn r) async {
    final text = 'GST Return ${r.returnType} (${r.period})\nStatus: ${r.status}\nTaxable: ₹${r.totalTaxableValue.toStringAsFixed(2)}\nCGST: ₹${r.totalCgst.toStringAsFixed(2)}\nSGST: ₹${r.totalSgst.toStringAsFixed(2)}\nIGST: ₹${r.totalIgst.toStringAsFixed(2)}\nCess: ₹${r.totalCess.toStringAsFixed(2)}';
    await CommunicationHelper.shareText(text, subject: 'GST Return ${r.period}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('GST Returns'),
        actions: [
          IconButton(icon: const Icon(Icons.add_chart), tooltip: 'Generate draft (last month)', onPressed: _generate),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _reload),
        ],
      ),
      body: FutureBuilder<List<GSTReturn>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final items = snap.data!;
          if (items.isEmpty) {
            return const Center(child: Text('No GST returns. Tap + to generate a draft from sales invoices.'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final r = items[i];
              return ListTile(
                leading: Icon(r.status == 'FILED' ? Icons.verified : Icons.description, color: r.status == 'FILED' ? Colors.green : Colors.orange),
                title: Text('${r.returnType} • ${r.period}'),
                subtitle: Text('Taxable ₹${r.totalTaxableValue.toStringAsFixed(0)}  Tax ₹${(r.totalCgst + r.totalSgst + r.totalIgst + r.totalCess).toStringAsFixed(0)}  • ${r.status}'),
                trailing: Wrap(spacing: 4, children: [
                  IconButton(icon: const Icon(Icons.picture_as_pdf), tooltip: 'Export PDF/CSV', onPressed: () => _exportReturn(r)),
                  IconButton(icon: const Icon(Icons.share), tooltip: 'Share/WhatsApp/Email', onPressed: () => _share(r)),
                  if (r.status != 'FILED')
                    IconButton(icon: const Icon(Icons.check_circle_outline), tooltip: 'Mark filed', onPressed: () => _markFiled(r)),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}
