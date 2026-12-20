// lib/screens/gst_returns_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/finance_models.dart';
import '../services/gst_return_service.dart';
import '../services/finance_service.dart';
import '../utils/communication_helper.dart';
import '../utils/export_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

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
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        toolbarHeight: 66,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('GST Returns', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3)),
            Text('Draft, file and export GSTR returns', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted)),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.add_chart), tooltip: 'Generate draft (last month)', onPressed: _generate),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _reload),
        ],
      ),
      body: AppBackground(
        child: FutureBuilder<List<GSTReturn>>(
          future: _future,
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final items = snap.data!;
            if (items.isEmpty) {
              return EmptyState(
                icon: Icons.receipt_long_rounded,
                title: 'No GST returns yet',
                message: 'Tap + to generate a draft GSTR-3B from last month\'s sales invoices.',
                action: FilledButton.icon(
                  onPressed: _generate,
                  icon: const Icon(Icons.add_chart_rounded, size: 18),
                  label: const Text('Generate draft'),
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final r = items[i];
                final filed = r.status == 'FILED';
                final color = filed ? AppColors.success : AppColors.amber;
                return SurfaceCard(
                  padding: const EdgeInsets.all(13),
                  radius: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppIconTile(filed ? Icons.verified_rounded : Icons.description_rounded, color, size: 42),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${r.returnType} • ${r.period}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.1),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Taxable ₹${r.totalTaxableValue.toStringAsFixed(0)}  •  Tax ₹${(r.totalCgst + r.totalSgst + r.totalIgst + r.totalCess).toStringAsFixed(0)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          filed
                              ? const StatusPill('FILED', AppColors.success, icon: Icons.verified_rounded, compact: true)
                              : StatusPill.forStatus(r.status, compact: true),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Spacer(),
                          IconButton(
                            icon: const Icon(Icons.picture_as_pdf_outlined, size: 20, color: AppColors.slate),
                            tooltip: 'Export PDF/CSV',
                            onPressed: () => _exportReturn(r),
                            visualDensity: VisualDensity.compact,
                          ),
                          IconButton(
                            icon: const Icon(Icons.share_outlined, size: 20, color: AppColors.slate),
                            tooltip: 'Share/WhatsApp/Email',
                            onPressed: () => _share(r),
                            visualDensity: VisualDensity.compact,
                          ),
                          if (r.status != 'FILED')
                            IconButton(
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 20, color: AppColors.slate),
                              tooltip: 'Mark filed',
                              onPressed: () => _markFiled(r),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}