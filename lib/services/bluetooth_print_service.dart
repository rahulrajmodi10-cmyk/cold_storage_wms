import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

class BluetoothPrinterDevice {
  final String name;
  final String mac;
  const BluetoothPrinterDevice({required this.name, required this.mac});
}

class BluetoothPrintService {
  Future<void> ensurePermissions() async {
    // Android 12+ needs bluetooth scan/connect; older needs location for discovery on some devices.
    await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
  }

  Future<bool> get isOn async => await PrintBluetoothThermal.bluetoothEnabled;

  Future<bool> get isConnected async => await PrintBluetoothThermal.connectionStatus;

  Future<List<BluetoothPrinterDevice>> getPairedDevices() async {
    await ensurePermissions();
    final items = await PrintBluetoothThermal.pairedBluetooths;
    return items
        .map((e) => BluetoothPrinterDevice(name: e.name, mac: e.macAdress))
        .where((e) => e.mac.isNotEmpty)
        .toList();
  }

  Future<bool> connect(String mac) async {
    await ensurePermissions();
    final ok = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
    return ok;
  }

  Future<void> disconnect() async {
    await PrintBluetoothThermal.disconnect;
  }

  Future<void> printBytes(List<int> bytes) async {
    final ok = await PrintBluetoothThermal.writeBytes(bytes);
    if (!ok) throw Exception('Bluetooth print failed');
  }

  Future<List<int>> buildPosInvoice({
    required String title,
    required String invoiceNo,
    required String date,
    required String party,
    List<List<String>> items = const [], // [name, qty, rate, amount]
    String subtotal = '',
    String tax = '',
    String total = '',
    String footer = 'Thank you!',
    PaperSize paper = PaperSize.mm58,
  }) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(paper, profile);
    List<int> bytes = <int>[];
    bytes += generator.reset();
    bytes += generator.text(title, styles: const PosStyles(align: PosAlign.center, bold: true, height: PosTextSize.size2, width: PosTextSize.size1));
    bytes += generator.text('POS Invoice', styles: const PosStyles(align: PosAlign.center));
    bytes += generator.hr();
    bytes += generator.text('Invoice: $invoiceNo');
    bytes += generator.text('Date: $date');
    bytes += generator.text('Party: $party');
    bytes += generator.hr();
    bytes += generator.row([
      PosColumn(text: 'Item', width: 6, styles: const PosStyles(bold: true)),
      PosColumn(text: 'Qty', width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
      PosColumn(text: 'Amt', width: 4, styles: const PosStyles(bold: true, align: PosAlign.right)),
    ]);
    for (final it in items) {
      final name = it.isNotEmpty ? it[0] : '';
      final qty = it.length > 1 ? it[1] : '';
      final amt = it.length > 3 ? it[3] : (it.length > 2 ? it[2] : '');
      bytes += generator.row([
        PosColumn(text: name, width: 6),
        PosColumn(text: qty, width: 2, styles: const PosStyles(align: PosAlign.right)),
        PosColumn(text: amt, width: 4, styles: const PosStyles(align: PosAlign.right)),
      ]);
    }
    bytes += generator.hr();
    if (subtotal.isNotEmpty) bytes += generator.row([PosColumn(text: 'Subtotal', width: 8), PosColumn(text: subtotal, width: 4, styles: const PosStyles(align: PosAlign.right))]);
    if (tax.isNotEmpty) bytes += generator.row([PosColumn(text: 'Tax', width: 8), PosColumn(text: tax, width: 4, styles: const PosStyles(align: PosAlign.right))]);
    if (total.isNotEmpty) bytes += generator.row([PosColumn(text: 'TOTAL', width: 8, styles: const PosStyles(bold: true)), PosColumn(text: total, width: 4, styles: const PosStyles(align: PosAlign.right, bold: true))]);
    bytes += generator.hr();
    bytes += generator.text(footer, styles: const PosStyles(align: PosAlign.center));
    bytes += generator.feed(2);
    bytes += generator.cut();
    return bytes;
  }

  Future<List<int>> buildBarcodeLabel({
    required String sku,
    required String name,
    String? batch,
    String? location,
    String? qty,
    String? barcodeData,
    PaperSize paper = PaperSize.mm58,
  }) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(paper, profile);
    List<int> bytes = <int>[];
    final data = (barcodeData ?? sku).replaceAll(RegExp(r'[^A-Z0-9\-]'), '').toUpperCase();
    final safeData = data.isEmpty ? 'ITEM' : (data.length > 20 ? data.substring(0, 20) : data);
    bytes += generator.reset();
    bytes += generator.text('Cold Storage WMS', styles: const PosStyles(align: PosAlign.center, bold: true));
    bytes += generator.text(name, styles: const PosStyles(align: PosAlign.center), linesAfter: 0);
    bytes += generator.text('SKU: $sku', styles: const PosStyles(align: PosAlign.center));
    if (batch != null && batch.isNotEmpty) bytes += generator.text('Batch: $batch', styles: const PosStyles(align: PosAlign.center));
    if (location != null && location.isNotEmpty) bytes += generator.text('Loc: $location', styles: const PosStyles(align: PosAlign.center));
    if (qty != null && qty.isNotEmpty) bytes += generator.text('Qty: $qty', styles: const PosStyles(align: PosAlign.center));
    // CODE39 is widely supported by ESC/POS printers.
    bytes += generator.barcode(Barcode.code39(safeData.split('')));
    bytes += generator.feed(1);
    bytes += generator.cut();
    return bytes;
  }
}
