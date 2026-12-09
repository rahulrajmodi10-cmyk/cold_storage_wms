import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/bluetooth_print_service.dart';

class BluetoothPrinterDialog {
  static Future<BluetoothPrinterDevice?> pickAndConnect(BuildContext context, BluetoothPrintService service) async {
    await service.ensurePermissions();
    final prefs = await SharedPreferences.getInstance();
    final savedMac = prefs.getString('bt_printer_mac');
    final devices = await service.getPairedDevices();
    if (!context.mounted) return null;
    return showDialog<BluetoothPrinterDevice>(
      context: context,
      builder: (context) => _Dialog(devices: devices, service: service, savedMac: savedMac),
    );
  }
}

class _Dialog extends StatefulWidget {
  final List<BluetoothPrinterDevice> devices;
  final BluetoothPrintService service;
  final String? savedMac;
  const _Dialog({required this.devices, required this.service, this.savedMac});
  @override
  State<_Dialog> createState() => _DialogState();
}

class _DialogState extends State<_Dialog> {
  String? _selected;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selected = widget.savedMac ?? (widget.devices.isNotEmpty ? widget.devices.first.mac : null);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select Bluetooth printer'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.devices.isEmpty)
              const Text('No paired Bluetooth printers found. Pair the POS/barcode printer in Android Bluetooth settings first.'),
            if (widget.devices.isNotEmpty)
              DropdownButtonFormField<String>(
                value: _selected,
                items: [for (final d in widget.devices) DropdownMenuItem(value: d.mac, child: Text('${d.name} (${d.mac})'))],
                onChanged: (v) => setState(() => _selected = v),
                decoration: const InputDecoration(labelText: 'Paired device'),
              ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
            const SizedBox(height: 8),
            const Text('Tip: For POS 58mm/80mm thermal printers, make sure paper is loaded and Bluetooth is ON.', style: TextStyle(fontSize: 12)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _busy || _selected == null ? null : () async {
            setState(() { _busy = true; _error = null; });
            try {
              final ok = await widget.service.connect(_selected!);
              if (!ok) throw Exception('Could not connect');
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('bt_printer_mac', _selected!);
              if (!mounted) return;
              final dev = widget.devices.firstWhere((d) => d.mac == _selected, orElse: () => BluetoothPrinterDevice(name: 'Printer', mac: _selected!));
              Navigator.pop(context, dev);
            } catch (e) {
              setState(() { _error = '$e'; _busy = false; });
            }
          },
          child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Connect'),
        ),
      ],
    );
  }
}
