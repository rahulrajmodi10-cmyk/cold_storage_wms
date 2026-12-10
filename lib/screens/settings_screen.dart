import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/communication_helper.dart';
import '../models/gatepass_barcode_models.dart';
import '../models/camera_ai_models.dart';
import '../services/printer_config_service.dart';
import '../services/sync_service.dart';
import '../service_locator.dart';
import '../services/camera_ai_service.dart';
import '../services/bluetooth_print_service.dart';
import '../utils/bluetooth_printer_dialog.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';

class SettingsScreen extends StatefulWidget {
  final Database db;
  final String role;
  const SettingsScreen({super.key, required this.db, required this.role});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _smtpHost = TextEditingController();
  final _smtpUser = TextEditingController();
  final _smtpPass = TextEditingController();
  final _smtpFrom = TextEditingController();
  final _waEndpoint = TextEditingController();
  final _waToken = TextEditingController();
  final _minTemp = TextEditingController(text: '-25');
  final _maxTemp = TextEditingController(text: '-5');
  final _printerName = TextEditingController(text: 'WiFi Printer');
  final _printerType = TextEditingController(text: 'GENERIC');
  final _printerIp = TextEditingController();
  final _printerPort = TextEditingController(text: '9100');
  final _printerBt = TextEditingController();
  final _cameraIp = TextEditingController();
  final _cameraPort = TextEditingController(text: '554');
  final _cameraRtsp = TextEditingController();
  final _sensorEndpoint = TextEditingController();
  final _sensorName = TextEditingController(text: 'WiFi Sensor 1');
  final _syncUrlC = TextEditingController();
  final _syncDeviceC = TextEditingController();
  final _syncUserC = TextEditingController();
  final _syncPassC = TextEditingController();
  bool _syncAuto = true;
  bool _syncBusy = false;
  String _syncStatus = 'Not configured';
  int _syncPending = 0;
  String _printerConn = 'NETWORK';
  bool _notifyTemp = true;
  bool _notifyExpiry = true;
  bool _notifySla = true;
  bool _loading = true;
  String? _msg;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _smtpHost.text = p.getString('smtp_host') ?? '';
    _smtpUser.text = p.getString('smtp_user') ?? '';
    _smtpPass.text = p.getString('smtp_pass') ?? '';
    _smtpFrom.text = p.getString('smtp_from') ?? '';
    _waEndpoint.text = p.getString('wa_endpoint') ?? '';
    _waToken.text = p.getString('wa_token') ?? '';
    _minTemp.text = (p.getDouble('temp_min') ?? -25).toString();
    _maxTemp.text = (p.getDouble('temp_max') ?? -5).toString();
    _printerName.text = p.getString('printer_name') ?? 'WiFi Printer';
    _printerType.text = p.getString('printer_type') ?? 'GENERIC';
    _printerIp.text = p.getString('printer_ip') ?? '';
    _printerPort.text = p.getString('printer_port') ?? '9100';
    _printerBt.text = p.getString('printer_bt') ?? '';
    _printerConn = p.getString('printer_conn') ?? 'NETWORK';
    _cameraIp.text = p.getString('camera_ip') ?? '';
    _cameraPort.text = p.getString('camera_port') ?? '554';
    _cameraRtsp.text = p.getString('camera_rtsp') ?? '';
    _sensorEndpoint.text = p.getString('sensor_endpoint') ?? '';
    _sensorName.text = p.getString('sensor_name') ?? 'WiFi Sensor 1';
    _syncUrlC.text = p.getString('sync_server_url') ?? '';
    _syncDeviceC.text = p.getString('sync_device_name') ?? '';
    _syncAuto = p.getBool('sync_auto') ?? true;
    _notifyTemp = p.getBool('notify_temp') ?? true;
    _notifyExpiry = p.getBool('notify_expiry') ?? true;
    _notifySla = p.getBool('notify_sla') ?? true;
    try {
      final sync = _resolveSyncService();
      _syncPending = await sync.pendingCount();
      final last = await sync.lastSyncAt();
      _syncStatus = await sync.isConfigured
          ? 'Configured${last != null ? ' • last sync ${_fmtSyncTime(last)}' : ' • never synced'}'
          : 'Not configured';
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  SyncService _resolveSyncService() =>
      getIt.isRegistered<SyncService>() ? getIt<SyncService>() : SyncService(widget.db);

  String _fmtSyncTime(DateTime t) =>
      '${t.day}/${t.month}/${t.year} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _syncLogin() async {
    setState(() => _syncBusy = true);
    try {
      await _resolveSyncService().login(
        serverUrl: _syncUrlC.text.trim(),
        username: _syncUserC.text.trim(),
        password: _syncPassC.text,
        deviceName: _syncDeviceC.text.trim().isEmpty ? null : _syncDeviceC.text.trim(),
      );
      await _resolveSyncService().startAutoSync();
      if (!mounted) return;
      setState(() { _syncStatus = 'Logged in to sync server'; _msg = 'Device logged in. Tap Sync now.'; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _msg = 'Sync login failed: $e');
    } finally {
      if (mounted) setState(() => _syncBusy = false);
    }
  }

  Future<void> _syncNow() async {
    setState(() => _syncBusy = true);
    try {
      final result = await _resolveSyncService().syncNow(longPoll: true);
      if (!mounted) return;
      setState(() {
        _syncPending = result.pending;
        _msg = result.skipped
            ? 'Sync skipped: ${result.reason}'
            : result.ok
                ? 'Synced: pushed ${result.pushed}, pulled ${result.pulled}, pending ${result.pending}'
                : 'Offline: ${result.pending} change(s) queued (${result.reason})';
      });
    } finally {
      if (mounted) setState(() => _syncBusy = false);
    }
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('smtp_host', _smtpHost.text.trim());
    await p.setString('smtp_user', _smtpUser.text.trim());
    await p.setString('smtp_pass', _smtpPass.text);
    await p.setString('smtp_from', _smtpFrom.text.trim());
    await p.setString('wa_endpoint', _waEndpoint.text.trim());
    await p.setString('wa_token', _waToken.text.trim());
    await p.setDouble('temp_min', double.tryParse(_minTemp.text.trim()) ?? -25);
    await p.setDouble('temp_max', double.tryParse(_maxTemp.text.trim()) ?? -5);
    await p.setBool('notify_temp', _notifyTemp);
    await p.setBool('notify_expiry', _notifyExpiry);
    await p.setBool('notify_sla', _notifySla);
    await p.setString('printer_name', _printerName.text.trim());
    await p.setString('printer_type', _printerType.text.trim());
    await p.setString('printer_ip', _printerIp.text.trim());
    await p.setString('printer_port', _printerPort.text.trim());
    await p.setString('printer_bt', _printerBt.text.trim());
    await p.setString('printer_conn', _printerConn);
    await p.setString('camera_ip', _cameraIp.text.trim());
    await p.setString('camera_port', _cameraPort.text.trim());
    await p.setString('camera_rtsp', _cameraRtsp.text.trim());
    await p.setString('sensor_endpoint', _sensorEndpoint.text.trim());
    await p.setString('sensor_name', _sensorName.text.trim());
    setState(() => _msg = 'Settings saved.');
  }

  Future<void> _backup() async {
    try {
      final dbPath = widget.db.path;
      final dir = await getApplicationDocumentsDirectory();
      final out = File(p.join(dir.path, 'wms_backup.db'));
      final bytes = await File(dbPath).readAsBytes();
      await out.writeAsBytes(bytes, flush: true);
      setState(() => _msg = 'Backup saved: ${out.path}');
      await CommunicationHelper.shareText('WMS DB backup: ${out.path}', subject: 'WMS DB Backup');
    } catch (e) {
      setState(() => _msg = 'Backup failed: $e');
    }
  }

  Future<void> _restoreInfo() async {
    setState(() => _msg = 'To restore: replace the app DB file (wms.db) with a backup copy while the app is closed. Automated in-place restore is disabled to avoid data corruption.');
  }

  Future<void> _savePrinterConfig() async {
    try {
      final svc = PrinterConfigService(widget.db);
      final existing = await svc.getPrinterConfigs(activeOnly: false);
      final match = existing.where((p) => p.name == _printerName.text.trim()).toList();
      final cfg = PrinterConfig(
        id: match.isNotEmpty ? match.first.id : null,
        name: _printerName.text.trim().isEmpty ? 'WiFi Printer' : _printerName.text.trim(),
        printerType: _printerType.text.trim().isEmpty ? 'GENERIC' : _printerType.text.trim(),
        connectionType: _printerConn,
        ipAddress: _printerIp.text.trim().isEmpty ? null : _printerIp.text.trim(),
        port: int.tryParse(_printerPort.text.trim()),
        bluetoothMac: _printerBt.text.trim().isEmpty ? null : _printerBt.text.trim(),
        isDefault: 1,
        isActive: 1,
      );
      if (cfg.id == null) {
        await svc.createPrinterConfig(cfg);
      } else {
        await svc.updatePrinterConfig(cfg);
      }
      await _save();
      setState(() => _msg = 'Printer config saved (${cfg.connectionType}).');
    } catch (e) {
      setState(() => _msg = 'Printer save failed: $e');
    }
  }

  Future<void> _testWifiPrinter() async {
    final ip = _printerIp.text.trim();
    final port = int.tryParse(_printerPort.text.trim()) ?? 9100;
    if (ip.isEmpty) { setState(() => _msg = 'Enter printer IP first.'); return; }
    try {
      final socket = await Socket.connect(ip, port, timeout: const Duration(seconds: 4));
      // Simple ESC/POS text + line feed; harmless for most raw TCP printers.
      socket.add([0x1B, 0x40]); // init
      socket.add('WMS test print\n\n'.codeUnits);
      socket.add([0x0A, 0x0A]);
      await socket.flush();
      await socket.close();
      setState(() => _msg = 'Wi‑Fi printer test sent to $ip:$port.');
    } catch (e) {
      setState(() => _msg = 'Wi‑Fi printer test failed: $e');
    }
  }

  Future<void> _testBluetoothPrinter() async {
    try {
      final bt = BluetoothPrintService();
      final device = await BluetoothPrinterDialog.pickAndConnect(context, bt);
      if (device == null) return;
      final bytes = await bt.buildPosInvoice(
        title: 'COLD STORAGE WMS',
        invoiceNo: 'TEST-${DateTime.now().millisecondsSinceEpoch % 100000}',
        date: DateTime.now().toString().split('.').first,
        party: 'Walk-in Customer',
        items: const [
          ['Test Item', '1', '10.00', '10.00'],
        ],
        subtotal: '10.00',
        tax: '0.00',
        total: '10.00',
        footer: 'Bluetooth POS test',
        paper: PaperSize.mm58,
      );
      await bt.printBytes(bytes);
      setState(() => _msg = 'Bluetooth test print sent to ${device.name} (${device.mac}).');
    } catch (e) {
      setState(() => _msg = 'Bluetooth print failed: $e');
    }
  }

  Future<void> _saveCameraConfig() async {
    try {
      final svc = CameraAIService(widget.db);
      final cams = await svc.getCameras();
      final name = _sensorName.text.trim().isEmpty ? 'WiFi Camera' : 'WiFi Camera (${_cameraIp.text.trim()})';
      final ip = _cameraIp.text.trim();
      final port = int.tryParse(_cameraPort.text.trim()) ?? 554;
      final rtsp = _cameraRtsp.text.trim().isNotEmpty ? _cameraRtsp.text.trim() : (ip.isNotEmpty ? 'rtsp://$ip:$port/stream1' : null);
      final code = 'CAM-${ip.replaceAll('.', '-').isEmpty ? 'WIFI' : ip.replaceAll('.', '-')}';
      final existing = cams.where((c) => c.code == code).toList();
      final cam = CameraDevice(
        id: existing.isNotEmpty ? existing.first.id : null,
        name: existing.isNotEmpty ? existing.first.name : name,
        code: code,
        deviceType: 'FIXED',
        ipAddress: ip.isEmpty ? null : ip,
        port: port,
        rtspUrl: rtsp,
        isActive: 1,
      );
      if (cam.id == null) {
        await svc.createCamera(cam);
      } else {
        await svc.updateCamera(cam);
      }
      await _save();
      setState(() => _msg = 'Wi‑Fi camera saved. RTSP: ${rtsp ?? "(none)"}');
    } catch (e) {
      setState(() => _msg = 'Camera save failed: $e');
    }
  }

  Future<void> _testCameraConnection() async {
    final ip = _cameraIp.text.trim();
    final port = int.tryParse(_cameraPort.text.trim()) ?? 554;
    if (ip.isEmpty) { setState(() => _msg = 'Enter camera IP first.'); return; }
    try {
      final socket = await Socket.connect(ip, port, timeout: const Duration(seconds: 4));
      await socket.close();
      setState(() => _msg = 'Camera reachable at $ip:$port. Use RTSP URL in a compatible viewer/player.');
    } catch (e) {
      setState(() => _msg = 'Camera connection failed: $e');
    }
  }

  Future<void> _testSensorEndpoint() async {
    final endpoint = _sensorEndpoint.text.trim();
    if (endpoint.isEmpty) { setState(() => _msg = 'Enter sensor endpoint URL first.'); return; }
    try {
      final uri = Uri.parse(endpoint);
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 4);
      final req = await client.getUrl(uri);
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      client.close(force: true);
      await _save();
      setState(() => _msg = 'Sensor responded (${resp.statusCode}): ${body.length > 120 ? body.substring(0, 120) + '...' : body}');
    } catch (e) {
      setState(() => _msg = 'Sensor test failed: $e');
    }
  }

  @override
  void dispose() {
    _syncUrlC.dispose();
    _syncDeviceC.dispose();
    _syncUserC.dispose();
    _syncPassC.dispose();
    for (final c in [_smtpHost,_smtpUser,_smtpPass,_smtpFrom,_waEndpoint,_waToken,_minTemp,_maxTemp,_printerName,_printerType,_printerIp,_printerPort,_printerBt,_cameraIp,_cameraPort,_cameraRtsp,_sensorEndpoint,_sensorName]) { c.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final canAdmin = widget.role.toUpperCase() == 'ADMIN';
    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Integrations')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_msg != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_msg!)),
          Text('Role: ${widget.role} ${canAdmin ? "(admin controls enabled)" : "(limited)"}', style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text('Temperature thresholds (°C)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          Row(children: [
            Expanded(child: TextField(controller: _minTemp, decoration: const InputDecoration(labelText: 'Min temp'), keyboardType: TextInputType.number)),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: _maxTemp, decoration: const InputDecoration(labelText: 'Max temp'), keyboardType: TextInputType.number)),
          ]),
          SwitchListTile(title: const Text('Notify on temperature excursion'), value: _notifyTemp, onChanged: (v)=>setState(()=>_notifyTemp=v)),
          SwitchListTile(title: const Text('Notify on expiry/SLA risk'), value: _notifyExpiry, onChanged: (v)=>setState(()=>_notifyExpiry=v)),
          SwitchListTile(title: const Text('Notify on SLA breaches'), value: _notifySla, onChanged: (v)=>setState(()=>_notifySla=v)),
          const Divider(),
          const Text('WhatsApp Business API (optional automation)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          TextField(controller: _waEndpoint, decoration: const InputDecoration(labelText: 'API endpoint (e.g. https://graph.facebook.com/...)')),
          const SizedBox(height: 8),
          TextField(controller: _waToken, decoration: const InputDecoration(labelText: 'API token / key'), obscureText: true),
          const Divider(),
          const Text('Wireless printer (Bluetooth / Wi‑Fi)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(controller: _printerName, decoration: const InputDecoration(labelText: 'Printer name')),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _printerConn,
            decoration: const InputDecoration(labelText: 'Connection type'),
            items: const [
              DropdownMenuItem(value: 'NETWORK', child: Text('Wi‑Fi / Network (TCP/IP)')),
              DropdownMenuItem(value: 'BLUETOOTH', child: Text('Bluetooth')),
              DropdownMenuItem(value: 'USB', child: Text('USB')),
            ],
            onChanged: (v) => setState(() => _printerConn = v ?? 'NETWORK'),
          ),
          const SizedBox(height: 8),
          TextField(controller: _printerIp, decoration: const InputDecoration(labelText: 'Printer IP (Wi‑Fi) e.g. 192.168.1.50')),
          const SizedBox(height: 8),
          TextField(controller: _printerPort, decoration: const InputDecoration(labelText: 'Port (default 9100)'), keyboardType: TextInputType.number),
          const SizedBox(height: 8),
          TextField(controller: _printerBt, decoration: const InputDecoration(labelText: 'Bluetooth MAC / address (optional)')),
          const SizedBox(height: 8),
          TextField(controller: _printerType, decoration: const InputDecoration(labelText: 'Printer type (GENERIC/ESC_POS/ZPL)')),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: canAdmin ? _savePrinterConfig : null, icon: const Icon(Icons.print_outlined), label: const Text('Save printer config')),
            OutlinedButton.icon(onPressed: _testWifiPrinter, icon: const Icon(Icons.wifi_tethering), label: const Text('Test Wi‑Fi print')),
            OutlinedButton.icon(onPressed: _testBluetoothPrinter, icon: const Icon(Icons.bluetooth), label: const Text('Test Bluetooth print')),
          ]),
          const Divider(),
          const Text('Wi‑Fi camera (RTSP / IP)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(controller: _cameraIp, decoration: const InputDecoration(labelText: 'Camera IP / host')),
          const SizedBox(height: 8),
          TextField(controller: _cameraPort, decoration: const InputDecoration(labelText: 'Port (RTSP default 554)'), keyboardType: TextInputType.number),
          const SizedBox(height: 8),
          TextField(controller: _cameraRtsp, decoration: const InputDecoration(labelText: 'RTSP URL (optional, overrides IP/port)')),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: canAdmin ? _saveCameraConfig : null, icon: const Icon(Icons.videocam_outlined), label: const Text('Save Wi‑Fi camera')),
            OutlinedButton.icon(onPressed: _testCameraConnection, icon: const Icon(Icons.wifi), label: const Text('Test connection')),
          ]),
          const Divider(),
          const Text('Wi‑Fi sensors (HTTP endpoint)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(controller: _sensorName, decoration: const InputDecoration(labelText: 'Sensor name')),
          const SizedBox(height: 8),
          TextField(controller: _sensorEndpoint, decoration: const InputDecoration(labelText: 'Sensor endpoint (http://device/temp)')),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: _testSensorEndpoint, icon: const Icon(Icons.sensors), label: const Text('Test sensor')),
          ]),
          const Divider(),
          const Text('SMTP email (optional real delivery)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          TextField(controller: _smtpHost, decoration: const InputDecoration(labelText: 'SMTP host (e.g. smtp.gmail.com:587)')),
          TextField(controller: _smtpUser, decoration: const InputDecoration(labelText: 'SMTP username')),
          TextField(controller: _smtpPass, decoration: const InputDecoration(labelText: 'SMTP password / app password'), obscureText: true),
          TextField(controller: _smtpFrom, decoration: const InputDecoration(labelText: 'From email (optional)')),
          TextField(controller: _waToken, decoration: const InputDecoration(labelText: 'Access token'), obscureText: true),
          const SizedBox(height: 8),
          const Text('Note: without API config, WhatsApp uses the device deep-link (wa.me) which is already enabled.', style: TextStyle(fontSize: 12)),
          const Divider(),
          const Text('SMTP / Email (optional automation)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          TextField(controller: _smtpHost, decoration: const InputDecoration(labelText: 'SMTP host')),
          TextField(controller: _smtpUser, decoration: const InputDecoration(labelText: 'SMTP username')),
          TextField(controller: _smtpPass, decoration: const InputDecoration(labelText: 'SMTP password'), obscureText: true),
          TextField(controller: _smtpFrom, decoration: const InputDecoration(labelText: 'From email')),
          const SizedBox(height: 8),
          const Text('Note: without SMTP config, Email uses the device mail app (mailto) which is already enabled.', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 12),
          ElevatedButton.icon(onPressed: canAdmin ? _save : null, icon: const Icon(Icons.save), label: const Text('Save settings')),
                    const Divider(),
          const Text('Multi-device sync (online + offline)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const Text('Works fully offline: entries queue on this device and sync automatically when internet/LAN is reachable. Log in the same server URL on every device for realtime shared data.', style: TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 8),
          TextField(controller: _syncUrlC, decoration: const InputDecoration(labelText: 'Sync server URL (e.g. http://192.168.1.10:8080)')),
          const SizedBox(height: 8),
          TextField(controller: _syncDeviceC, decoration: const InputDecoration(labelText: 'Device name (this device)')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _syncUserC, decoration: const InputDecoration(labelText: 'Server username'))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: _syncPassC, decoration: const InputDecoration(labelText: 'Server password'), obscureText: true)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: _syncBusy ? null : _syncLogin, icon: const Icon(Icons.login), label: const Text('Login to server')),
            ElevatedButton.icon(onPressed: _syncBusy ? null : _syncNow, icon: const Icon(Icons.cloud_sync_outlined), label: Text(_syncBusy ? 'Syncing…' : 'Sync now')),
          ]),
          SwitchListTile(title: const Text('Auto-sync (every ~20 seconds when online)'), value: _syncAuto, onChanged: (v) async { setState(() => _syncAuto = v); await _resolveSyncService().setAutoSync(v); }),
          Text('Status: $_syncStatus • Pending changes: $_syncPending', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const Divider(),
          const Text('Backup / Restore', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ElevatedButton.icon(onPressed: _backup, icon: const Icon(Icons.backup), label: const Text('Backup DB (share)')),
            OutlinedButton.icon(onPressed: _restoreInfo, icon: const Icon(Icons.restore), label: const Text('Restore instructions')),
          ]),
          const SizedBox(height: 12),
          const Text('Exports & reports use the share sheet and can be sent via WhatsApp/Email. GST screen supports GSTR-3B draft from invoices.', style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
