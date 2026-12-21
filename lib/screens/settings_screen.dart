import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../constants/app_version.dart';
import '../utils/communication_helper.dart';
import '../models/gatepass_barcode_models.dart';
import '../models/camera_ai_models.dart';
import '../services/printer_config_service.dart';
import '../services/sync_service.dart';
import '../services/update_service.dart';
import '../services/auth_service.dart';
import '../service_locator.dart';
import '../services/camera_ai_service.dart';
import '../services/bluetooth_print_service.dart';
import '../utils/bluetooth_printer_dialog.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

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
  final _curPassC = TextEditingController();
  final _newPassC = TextEditingController();
  final _confPassC = TextEditingController();
  bool _passBusy = false;
  bool _syncAuto = true;
  bool _syncBusy = false;
  String _syncStatus = 'Not configured';
  int _syncPending = 0;
  StreamSubscription<SyncStatus>? _syncSub;
  String _printerConn = 'NETWORK';
  bool _notifyTemp = true;
  bool _notifyExpiry = true;
  bool _notifySla = true;
  bool _loading = true;
  bool _updateBusy = false;
  UpdateCheckResult? _updateResult;
  String? _msg;

  @override
  void initState() {
    super.initState();
    _load();
    try {
      _syncSub = _resolveSyncService().statusStream.listen((s) {
        if (!mounted) return;
        setState(() {
          _syncPending = s.pending;
          if (s.message != null && s.message!.isNotEmpty) {
            _syncStatus = s.message!;
          }
        });
      });
    } catch (_) {}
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
    _syncUrlC.text = p.getString('sync_server_url') ??
        SyncService.defaultServerUrl;
    _syncUserC.text = p.getString(SyncService.keyUsername) ?? 'admin';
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

  SyncService _resolveSyncService() => getIt.isRegistered<SyncService>()
      ? getIt<SyncService>()
      : SyncService(widget.db);

  String _fmtSyncTime(DateTime t) =>
      '${t.day}/${t.month}/${t.year} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _syncLogin() async {
    setState(() => _syncBusy = true);
    try {
      await _resolveSyncService().login(
        serverUrl: _syncUrlC.text.trim(),
        username: _syncUserC.text.trim(),
        password: _syncPassC.text,
        deviceName:
            _syncDeviceC.text.trim().isEmpty ? null : _syncDeviceC.text.trim(),
      );
      await _resolveSyncService().startAutoSync();
      final sync = _resolveSyncService();
      final pending = await sync.pendingCount();
      if (!mounted) return;
      _syncPassC.clear();
      setState(() {
        _syncPending = pending;
        _syncStatus = 'Logged in to sync server';
        _msg = 'Device logged in. Syncing live changes…';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Connected — realtime sync is active on this device'),
        ),
      );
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
        _syncStatus = result.skipped
            ? 'Not configured'
            : result.ok
                ? 'Synced — live sync active'
                : 'Offline — ${result.pending} change(s) queued';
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

      // Sanitize secrets from the backup copy before it can be shared:
      // credentials, biometrics and OTPs never leave the device. A
      // restored backup re-seeds a fresh default admin on first launch
      // (with a forced password change), so business data survives
      // without carrying account secrets around.
      final copy = await openDatabase(out.path);
      try {
        await copy.delete('otps');
        await copy.delete('face_embeddings');
        await copy.delete('users');
      } finally {
        await copy.close();
      }

      setState(() =>
          _msg = 'Sanitized backup saved: ${out.path} (credentials removed)');
      await CommunicationHelper.shareText('WMS DB backup: ${out.path}',
          subject: 'WMS DB Backup');
    } catch (e) {
      setState(() => _msg = 'Backup failed: $e');
    }
  }

  Future<void> _restoreInfo() async {
    setState(() => _msg =
        'To restore: replace the app DB file (wms.db) with a backup copy while the app is closed. Automated in-place restore is disabled to avoid data corruption.');
  }

  Future<void> _savePrinterConfig() async {
    try {
      final svc = PrinterConfigService(widget.db);
      final existing = await svc.getPrinterConfigs(activeOnly: false);
      final match =
          existing.where((p) => p.name == _printerName.text.trim()).toList();
      final cfg = PrinterConfig(
        id: match.isNotEmpty ? match.first.id : null,
        name: _printerName.text.trim().isEmpty
            ? 'WiFi Printer'
            : _printerName.text.trim(),
        printerType: _printerType.text.trim().isEmpty
            ? 'GENERIC'
            : _printerType.text.trim(),
        connectionType: _printerConn,
        ipAddress:
            _printerIp.text.trim().isEmpty ? null : _printerIp.text.trim(),
        port: int.tryParse(_printerPort.text.trim()),
        bluetoothMac:
            _printerBt.text.trim().isEmpty ? null : _printerBt.text.trim(),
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
    if (ip.isEmpty) {
      setState(() => _msg = 'Enter printer IP first.');
      return;
    }
    try {
      final socket =
          await Socket.connect(ip, port, timeout: const Duration(seconds: 4));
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
      setState(() => _msg =
          'Bluetooth test print sent to ${device.name} (${device.mac}).');
    } catch (e) {
      setState(() => _msg = 'Bluetooth print failed: $e');
    }
  }

  Future<void> _saveCameraConfig() async {
    try {
      final svc = CameraAIService(widget.db);
      final cams = await svc.getCameras();
      final name = _sensorName.text.trim().isEmpty
          ? 'WiFi Camera'
          : 'WiFi Camera (${_cameraIp.text.trim()})';
      final ip = _cameraIp.text.trim();
      final port = int.tryParse(_cameraPort.text.trim()) ?? 554;
      final rtsp = _cameraRtsp.text.trim().isNotEmpty
          ? _cameraRtsp.text.trim()
          : (ip.isNotEmpty ? 'rtsp://$ip:$port/stream1' : null);
      final code =
          'CAM-${ip.replaceAll('.', '-').isEmpty ? 'WIFI' : ip.replaceAll('.', '-')}';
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
    if (ip.isEmpty) {
      setState(() => _msg = 'Enter camera IP first.');
      return;
    }
    try {
      final socket =
          await Socket.connect(ip, port, timeout: const Duration(seconds: 4));
      await socket.close();
      setState(() => _msg =
          'Camera reachable at $ip:$port. Use RTSP URL in a compatible viewer/player.');
    } catch (e) {
      setState(() => _msg = 'Camera connection failed: $e');
    }
  }

  Future<void> _testSensorEndpoint() async {
    final endpoint = _sensorEndpoint.text.trim();
    if (endpoint.isEmpty) {
      setState(() => _msg = 'Enter sensor endpoint URL first.');
      return;
    }
    try {
      final uri = Uri.parse(endpoint);
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 4);
      final req = await client.getUrl(uri);
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      client.close(force: true);
      await _save();
      setState(() => _msg =
          'Sensor responded (${resp.statusCode}): ${body.length > 120 ? body.substring(0, 120) + '...' : body}');
    } catch (e) {
      setState(() => _msg = 'Sensor test failed: $e');
    }
  }

  Future<void> _checkForUpdate() async {
    if (_updateBusy) return;
    setState(() {
      _updateBusy = true;
      _updateResult = null;
    });
    final result = await UpdateService().checkForUpdate();
    if (!mounted) return;
    setState(() {
      _updateBusy = false;
      _updateResult = result;
    });
  }

  Future<void> _openExternalUrl(String? url) async {
    if (url == null || url.trim().isEmpty) return;
    try {
      await CommunicationHelper.openUrl(url.trim());
    } catch (e) {
      if (!mounted) return;
      setState(() => _msg = 'Could not open link: $e');
    }
  }

  Future<void> _changePassword() async {
    if (_passBusy) return;
    setState(() {
      _passBusy = true;
      _msg = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('logged_in_user_id');
      if (userId == null)
        throw StateError('No logged-in user found — please sign in again.');
      if (_newPassC.text != _confPassC.text)
        throw StateError('New password and confirmation do not match.');
      final auth = getIt.isRegistered<AuthService>()
          ? getIt<AuthService>()
          : AuthService(widget.db);
      await auth.changePassword(userId, _curPassC.text, _newPassC.text);
      _curPassC.clear();
      _newPassC.clear();
      _confPassC.clear();
      setState(() => _msg = 'Password changed successfully.');
    } catch (e) {
      setState(() => _msg =
          'Password change failed: ${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _passBusy = false);
    }
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    _syncUrlC.dispose();
    _syncDeviceC.dispose();
    _syncUserC.dispose();
    _syncPassC.dispose();
    _curPassC.dispose();
    _newPassC.dispose();
    _confPassC.dispose();
    for (final c in [
      _smtpHost,
      _smtpUser,
      _smtpPass,
      _smtpFrom,
      _waEndpoint,
      _waToken,
      _minTemp,
      _maxTemp,
      _printerName,
      _printerType,
      _printerIp,
      _printerPort,
      _printerBt,
      _cameraIp,
      _cameraPort,
      _cameraRtsp,
      _sensorEndpoint,
      _sensorName
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _msgIsError =>
      _msg != null && (_msg!.contains('fail') || _msg!.startsWith('Enter'));

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.frost,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final canAdmin = widget.role.toUpperCase() == 'ADMIN';
    return Scaffold(
      backgroundColor: AppColors.frost,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Settings & Integrations',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.2)),
            Text('Accounts, alerts, devices and connectivity',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted)),
          ],
        ),
      ),
      body: AppBackground(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                if (_msg != null) ...[
                  InfoBanner(_msg!, isError: _msgIsError),
                  const SizedBox(height: 14),
                ],
                SurfaceCard(
                  padding: const EdgeInsets.all(14),
                  radius: 18,
                  child: Row(
                    children: [
                      AppIconTile(
                          canAdmin
                              ? Icons.verified_user_rounded
                              : Icons.person_rounded,
                          AppColors.teal,
                          size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Role: ${widget.role}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              canAdmin
                                  ? 'Admin controls enabled'
                                  : 'Limited access',
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                      StatusPill(canAdmin ? 'ADMIN' : 'LIMITED',
                          canAdmin ? AppColors.success : AppColors.muted,
                          compact: true),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // Account security
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader('Account security',
                          subtitle:
                              'Change the password for the signed-in account'),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _curPassC,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Current password',
                          prefixIcon:
                              Icon(Icons.lock_outline_rounded, size: 19),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _newPassC,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'New password (min 8 characters)',
                          prefixIcon: Icon(Icons.lock_reset_rounded, size: 19),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _confPassC,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Confirm new password',
                          prefixIcon: Icon(Icons.lock_rounded, size: 19),
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: 280,
                        child: PrimaryButton(
                          label: _passBusy ? 'Changing…' : 'Change password',
                          icon: Icons.lock_reset_rounded,
                          height: 48,
                          loading: _passBusy,
                          onPressed: _passBusy ? null : _changePassword,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // Temperature thresholds & notifications
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader('Temperature thresholds (°C)',
                          subtitle: 'Cold-chain range and alert notifications'),
                      const SizedBox(height: 14),
                      _fieldGrid((w) => [
                            _fieldBox(w, _minTemp, 'Min temp',
                                number: true, icon: Icons.thermostat_rounded),
                            _fieldBox(w, _maxTemp, 'Max temp',
                                number: true, icon: Icons.thermostat_rounded),
                          ]),
                      const SizedBox(height: 6),
                      _switchRow(
                        Icons.thermostat_rounded,
                        AppColors.cyan,
                        'Notify on temperature excursion',
                        _notifyTemp,
                        (v) => setState(() => _notifyTemp = v),
                      ),
                      _switchRow(
                        Icons.event_busy_rounded,
                        AppColors.amber,
                        'Notify on expiry/SLA risk',
                        _notifyExpiry,
                        (v) => setState(() => _notifyExpiry = v),
                      ),
                      _switchRow(
                        Icons.timer_off_rounded,
                        AppColors.rose,
                        'Notify on SLA breaches',
                        _notifySla,
                        (v) => setState(() => _notifySla = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // WhatsApp Business API
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader(
                          'WhatsApp Business API (optional automation)',
                          subtitle:
                              'Send alerts and documents through the WhatsApp cloud API'),
                      const SizedBox(height: 14),
                      _fieldGrid((w) => [
                            _fieldBox(w, _waEndpoint,
                                'API endpoint (e.g. https://graph.facebook.com/...)',
                                icon: Icons.link_rounded),
                            _fieldBox(w, _waToken, 'API token / key',
                                obscure: true, icon: Icons.vpn_key_rounded),
                          ]),
                      const SizedBox(height: 10),
                      const _NoteLine(
                          'Note: without API config, WhatsApp uses the device deep-link (wa.me) which is already enabled.'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // Wireless printer
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader(
                          'Wireless printer (Bluetooth / Wi‑Fi)',
                          subtitle:
                              'Configure and test label / invoice printing'),
                      const SizedBox(height: 14),
                      _fieldGrid((w) => [
                            _fieldBox(w, _printerName, 'Printer name',
                                icon: Icons.print_rounded),
                            SizedBox(
                              width: w,
                              child: DropdownButtonFormField<String>(
                                value: _printerConn,
                                decoration: const InputDecoration(
                                  labelText: 'Connection type',
                                  prefixIcon: Icon(
                                      Icons.settings_ethernet_rounded,
                                      size: 19),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'NETWORK',
                                      child: Text('Wi‑Fi / Network (TCP/IP)')),
                                  DropdownMenuItem(
                                      value: 'BLUETOOTH',
                                      child: Text('Bluetooth')),
                                  DropdownMenuItem(
                                      value: 'USB', child: Text('USB')),
                                ],
                                onChanged: (v) => setState(
                                    () => _printerConn = v ?? 'NETWORK'),
                              ),
                            ),
                            _fieldBox(w, _printerIp,
                                'Printer IP (Wi‑Fi) e.g. 192.168.1.50',
                                icon: Icons.router_rounded),
                            _fieldBox(w, _printerPort, 'Port (default 9100)',
                                number: true, icon: Icons.numbers_rounded),
                            _fieldBox(w, _printerBt,
                                'Bluetooth MAC / address (optional)',
                                icon: Icons.bluetooth_rounded),
                            _fieldBox(w, _printerType,
                                'Printer type (GENERIC/ESC_POS/ZPL)',
                                icon: Icons.receipt_long_rounded),
                          ]),
                      const SizedBox(height: 14),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        OutlinedButton.icon(
                            onPressed: canAdmin ? _savePrinterConfig : null,
                            icon: const Icon(Icons.print_outlined, size: 18),
                            label: const Text('Save printer config')),
                        OutlinedButton.icon(
                            onPressed: _testWifiPrinter,
                            icon: const Icon(Icons.wifi_tethering, size: 18),
                            label: const Text('Test Wi‑Fi print')),
                        OutlinedButton.icon(
                            onPressed: _testBluetoothPrinter,
                            icon: const Icon(Icons.bluetooth, size: 18),
                            label: const Text('Test Bluetooth print')),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // Wi-Fi camera
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader('Wi‑Fi camera (RTSP / IP)',
                          subtitle:
                              'Stream cold-chain footage from IP cameras'),
                      const SizedBox(height: 14),
                      _fieldGrid((w) => [
                            _fieldBox(w, _cameraIp, 'Camera IP / host',
                                icon: Icons.videocam_rounded),
                            _fieldBox(w, _cameraPort, 'Port (RTSP default 554)',
                                number: true, icon: Icons.numbers_rounded),
                          ]),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _cameraRtsp,
                        decoration: const InputDecoration(
                          labelText: 'RTSP URL (optional, overrides IP/port)',
                          prefixIcon: Icon(Icons.movie_rounded, size: 19),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        OutlinedButton.icon(
                            onPressed: canAdmin ? _saveCameraConfig : null,
                            icon: const Icon(Icons.videocam_outlined, size: 18),
                            label: const Text('Save Wi‑Fi camera')),
                        OutlinedButton.icon(
                            onPressed: _testCameraConnection,
                            icon: const Icon(Icons.wifi, size: 18),
                            label: const Text('Test connection')),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // Wi-Fi sensors
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader('Wi‑Fi sensors (HTTP endpoint)',
                          subtitle:
                              'Poll temperature/humidity devices over HTTP'),
                      const SizedBox(height: 14),
                      _fieldGrid((w) => [
                            _fieldBox(w, _sensorName, 'Sensor name',
                                icon: Icons.sensors_rounded),
                            _fieldBox(w, _sensorEndpoint,
                                'Sensor endpoint (http://device/temp)',
                                icon: Icons.lan_rounded),
                          ]),
                      const SizedBox(height: 14),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        OutlinedButton.icon(
                            onPressed: _testSensorEndpoint,
                            icon: const Icon(Icons.sensors, size: 18),
                            label: const Text('Test sensor')),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // SMTP email (real delivery)
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader('SMTP email (optional real delivery)',
                          subtitle:
                              'Deliver system emails through a real mail account'),
                      const SizedBox(height: 14),
                      _fieldGrid((w) => [
                            _fieldBox(w, _smtpHost,
                                'SMTP host (e.g. smtp.gmail.com:587)',
                                icon: Icons.dns_rounded),
                            _fieldBox(w, _smtpUser, 'SMTP username',
                                icon: Icons.person_rounded),
                            _fieldBox(
                                w, _smtpPass, 'SMTP password / app password',
                                obscure: true, icon: Icons.vpn_key_rounded),
                            _fieldBox(w, _smtpFrom, 'From email (optional)',
                                icon: Icons.alternate_email_rounded),
                            _fieldBox(w, _waToken, 'Access token',
                                obscure: true, icon: Icons.key_rounded),
                          ]),
                      const SizedBox(height: 10),
                      const _NoteLine(
                          'Note: without API config, WhatsApp uses the device deep-link (wa.me) which is already enabled.'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // SMTP / Email (automation)
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader('SMTP / Email (optional automation)',
                          subtitle: 'Automated email notifications'),
                      const SizedBox(height: 14),
                      _fieldGrid((w) => [
                            _fieldBox(w, _smtpHost, 'SMTP host',
                                icon: Icons.dns_rounded),
                            _fieldBox(w, _smtpUser, 'SMTP username',
                                icon: Icons.person_rounded),
                            _fieldBox(w, _smtpPass, 'SMTP password',
                                obscure: true, icon: Icons.vpn_key_rounded),
                            _fieldBox(w, _smtpFrom, 'From email',
                                icon: Icons.alternate_email_rounded),
                          ]),
                      const SizedBox(height: 10),
                      const _NoteLine(
                          'Note: without SMTP config, Email uses the device mail app (mailto) which is already enabled.'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 260,
                  child: PrimaryButton(
                    label: 'Save settings',
                    icon: Icons.save_rounded,
                    onPressed: canAdmin ? _save : null,
                  ),
                ),
                const SizedBox(height: 16),

                // ----------------------------------------------------------
                // Multi-device sync
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader(
                          'Multi-device sync (online + offline)',
                          subtitle:
                              'Keep every device on the same shared data'),
                      const SizedBox(height: 8),
                      const Text(
                        'Works fully offline: entries queue on this device and sync automatically when online. Every device logs in with the same server username and password; changes appear on the other devices in realtime.',
                        style: TextStyle(
                            fontSize: 12, height: 1.45, color: AppColors.muted),
                      ),
                      const SizedBox(height: 12),
                      _fieldGrid((w) => [
                            _fieldBox(w, _syncUrlC,
                                'Sync server URL (pre-filled hosted server)',
                                icon: Icons.cloud_rounded),
                            _fieldBox(
                                w, _syncDeviceC, 'Device name (this device)',
                                icon: Icons.devices_rounded),
                            _fieldBox(w, _syncUserC, 'Server username',
                                icon: Icons.person_rounded),
                            _fieldBox(w, _syncPassC, 'Server password',
                                obscure: true, icon: Icons.vpn_key_rounded),
                          ]),
                      const SizedBox(height: 14),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        OutlinedButton.icon(
                            onPressed: _syncBusy ? null : _syncLogin,
                            icon: const Icon(Icons.login, size: 18),
                            label: const Text('Login to server')),
                        SizedBox(
                          width: 170,
                          child: PrimaryButton(
                            label: _syncBusy ? 'Syncing…' : 'Sync now',
                            icon: Icons.cloud_sync_rounded,
                            height: 44,
                            loading: _syncBusy,
                            onPressed: _syncBusy ? null : _syncNow,
                          ),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      _switchRow(
                        Icons.sync_rounded,
                        AppColors.teal,
                        'Auto-sync (every ~20 seconds when online)',
                        _syncAuto,
                        (v) async {
                          setState(() => _syncAuto = v);
                          await _resolveSyncService().setAutoSync(v);
                        },
                      ),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.frost,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: Text(
                          'Status: $_syncStatus • Pending changes: $_syncPending',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.slate),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // App version & updates
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader('App version & updates',
                          subtitle: 'Current build and latest GitHub release'),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const AppIconTile(
                              Icons.system_update_rounded, AppColors.teal,
                              size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Cold Storage WMS',
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Version ${AppVersion.version} (build ${AppVersion.buildNumber})',
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          StatusPill(
                            _updateResult?.hasUpdate == true
                                ? 'UPDATE'
                                : 'v${AppVersion.version}',
                            _updateResult?.hasUpdate == true
                                ? AppColors.amber
                                : AppColors.teal,
                            compact: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 190,
                            child: PrimaryButton(
                              label: _updateBusy
                                  ? 'Checking…'
                                  : 'Check for updates',
                              icon: Icons.refresh_rounded,
                              height: 44,
                              loading: _updateBusy,
                              onPressed: _updateBusy ? null : _checkForUpdate,
                            ),
                          ),
                          if (_updateResult?.hasUpdate == true &&
                              _updateResult?.release?.apkUrl != null)
                            ElevatedButton.icon(
                              onPressed: () => _openExternalUrl(
                                  _updateResult!.release!.apkUrl),
                              icon:
                                  const Icon(Icons.download_rounded, size: 18),
                              label: Text(
                                  'Download v${_updateResult!.release!.version} APK'),
                            ),
                          if (_updateResult?.release != null)
                            OutlinedButton.icon(
                              onPressed: () => _openExternalUrl(
                                  _updateResult!.release!.htmlUrl),
                              icon: const Icon(Icons.open_in_new_rounded,
                                  size: 18),
                              label: const Text('Release page'),
                            ),
                        ],
                      ),
                      if (_updateResult != null) ...[
                        const SizedBox(height: 12),
                        InfoBanner(
                          _updateResult!.message,
                          isError: _updateResult!.status == UpdateStatus.error,
                          icon: _updateResult!.hasUpdate
                              ? Icons.system_update_alt_rounded
                              : null,
                        ),
                        if (_updateResult!.release != null &&
                            _updateResult!.release!.notes.trim().isNotEmpty &&
                            _updateResult!.hasUpdate) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.frost,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.line),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'What\'s new in v${_updateResult!.release!.version}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _updateResult!.release!.notes,
                                  maxLines: 14,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      height: 1.45,
                                      color: AppColors.slate),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 10),
                      const _NoteLine(
                          'Update checks use GitHub releases. APKs install over the existing app and keep all local data.'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ----------------------------------------------------------
                // Backup / Restore
                // ----------------------------------------------------------
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader('Backup / Restore',
                          subtitle: 'Copy the database and share it securely'),
                      const SizedBox(height: 14),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        ElevatedButton.icon(
                            onPressed: _backup,
                            icon: const Icon(Icons.backup, size: 18),
                            label: const Text('Backup DB (share)')),
                        OutlinedButton.icon(
                            onPressed: _restoreInfo,
                            icon: const Icon(Icons.restore, size: 18),
                            label: const Text('Restore instructions')),
                      ]),
                      const SizedBox(height: 12),
                      const _NoteLine(
                          'Exports & reports use the share sheet and can be sent via WhatsApp/Email. GST screen supports GSTR-3B draft from invoices.'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Responsive two-column field grid inside a card.
  Widget _fieldGrid(List<Widget> Function(double fieldWidth) fields) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final cols = w >= 620 ? 2 : 1;
        final fw = (w - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: fields(fw),
        );
      },
    );
  }

  /// Switch row with a soft gradient icon tile, aligned with the field grids.
  Widget _switchRow(IconData icon, Color color, String label, bool value,
      ValueChanged<bool>? onChanged) {
    return Row(
      children: [
        AppIconTile(icon, color, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(label,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink)),
            value: value,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _NoteLine extends StatelessWidget {
  final String text;
  const _NoteLine(this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded,
            size: 15, color: AppColors.muted),
        const SizedBox(width: 7),
        Expanded(
          child: Text(text,
              style: const TextStyle(
                  fontSize: 12, height: 1.45, color: AppColors.muted)),
        ),
      ],
    );
  }
}

Widget _fieldBox(
  double width,
  TextEditingController c,
  String label, {
  bool number = false,
  bool obscure = false,
  IconData? icon,
}) {
  return SizedBox(
    width: width,
    child: TextField(
      controller: c,
      obscureText: obscure,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: icon == null ? null : Icon(icon, size: 19),
      ),
    ),
  );
}
