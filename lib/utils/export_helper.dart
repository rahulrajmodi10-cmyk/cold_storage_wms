import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

class ExportHelper {
  static Future<Directory> _dir() async {
    final d = await getApplicationDocumentsDirectory();
    final out = Directory(p.join(d.path, 'exports'));
    if (!await out.exists()) await out.create(recursive: true);
    return out;
  }

  static String _ts() => DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());

  static Future<File> saveCsv(String baseName, List<String> headers, List<List<dynamic>> rows) async {
    final dir = await _dir();
    final file = File(p.join(dir.path, '${baseName}_${_ts()}.csv'));
    final sb = StringBuffer();
    sb.writeln(headers.map(_csv).join(','));
    for (final row in rows) {
      sb.writeln(row.map(_csv).join(','));
    }
    await file.writeAsString(sb.toString());
    return file;
  }

  static Future<File> saveSimplePdf(String baseName, String title, List<String> lines) async {
    final dir = await _dir();
    final file = File(p.join(dir.path, '${baseName}_${_ts()}.pdf'));
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        build: (context) => [
          pw.Text(title, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
          ...lines.map((l) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: pw.Text(l))),
        ],
      ),
    );
    await file.writeAsBytes(await doc.save());
    return file;
  }

  static Future<void> shareFile(File file, {String? subject, String? text}) async {
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: subject, text: text ?? subject));
  }

  static String _csv(dynamic v) {
    final s = (v ?? '').toString().replaceAll('"', '""');
    if (s.contains(',') || s.contains('\n') || s.contains('"')) return '"$s"';
    return s;
  }
}
