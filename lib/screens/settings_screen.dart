import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/communication_helper.dart';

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
    _notifyTemp = p.getBool('notify_temp') ?? true;
    _notifyExpiry = p.getBool('notify_expiry') ?? true;
    _notifySla = p.getBool('notify_sla') ?? true;
    if (mounted) setState(() => _loading = false);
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

  @override
  void dispose() {
    for (final c in [_smtpHost, _smtpUser, _smtpPass, _smtpFrom, _waEndpoint, _waToken, _minTemp, _maxTemp]) { c.dispose(); }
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
          const Text('Temperature thresholds (°C)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          Row(children: [
            Expanded(child: TextField(controller: _minTemp, decoration: const InputDecoration(labelText: 'Min temp'), keyboardType: TextInputType.number)),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: _maxTemp, decoration: const InputDecoration(labelText: 'Max temp'), keyboardType: TextInputType.number)),
          ]),
          SwitchListTile(title: const Text('Notify on temperature excursion'), value: _notifyTemp, onChanged: (v)=>setState(()=>_notifyTemp=v)),
          SwitchListTile(title: const Text('Notify on expiry/SLA risk'), value: _notifyExpiry, onChanged: (v)=>setState(()=>_notifyExpiry=v)),
          SwitchListTile(title: const Text('Notify on SLA breaches'), value: _notifySla, onChanged: (v)=>setState(()=>_notifySla=v)),
          const Divider(),
          const Text('WhatsApp Business API (optional automation)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          TextField(controller: _waEndpoint, decoration: const InputDecoration(labelText: 'API endpoint (e.g. https://graph.facebook.com/...)')),
          TextField(controller: _waToken, decoration: const InputDecoration(labelText: 'Access token'), obscureText: true),
          const SizedBox(height: 8),
          const Text('Note: without API config, WhatsApp uses the device deep-link (wa.me) which is already enabled.', style: TextStyle(fontSize: 12)),
          const Divider(),
          const Text('SMTP / Email (optional automation)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          TextField(controller: _smtpHost, decoration: const InputDecoration(labelText: 'SMTP host')),
          TextField(controller: _smtpUser, decoration: const InputDecoration(labelText: 'SMTP username')),
          TextField(controller: _smtpPass, decoration: const InputDecoration(labelText: 'SMTP password'), obscureText: true),
          TextField(controller: _smtpFrom, decoration: const InputDecoration(labelText: 'From email')),
          const SizedBox(height: 8),
          const Text('Note: without SMTP config, Email uses the device mail app (mailto) which is already enabled.', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 12),
          ElevatedButton.icon(onPressed: canAdmin ? _save : null, icon: const Icon(Icons.save), label: const Text('Save settings')),
          const Divider(),
          const Text('Backup / Restore', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
