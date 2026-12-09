// lib/screens/alerts_screen.dart

import 'package:flutter/material.dart';
import '../services/audit_service.dart';

class AlertsScreen extends StatefulWidget {
  final AuditService auditService;
  final void Function(int unread)? onUnreadChanged;

  const AlertsScreen({
    super.key,
    required this.auditService,
    this.onUnreadChanged,
  });

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  late Future<List<AuditAlert>> _alertsFuture;
  bool _unreadOnly = false;
  String _typeFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadAlerts();
  }

  void _loadAlerts() {
    _alertsFuture = widget.auditService.getRecentAlerts(limit: 200);
    _alertsFuture.then((alerts) {
      final unread = alerts.where((a) => !a.acknowledged).length;
      widget.onUnreadChanged?.call(unread);
    }).catchError((_) {});
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final diff = now.difference(timestamp);
    if (diff.inDays > 0) return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    return 'just now';
  }

  Color _severityColor(String severity, bool unread) {
    if (!unread) return Colors.grey;
    switch (severity.toLowerCase()) {
      case 'high':
      case 'critical':
        return Colors.red;
      case 'medium':
      case 'warning':
        return Colors.orange;
      default:
        return Colors.blue;
    }
  }

  IconData _iconFor(String type) {
    final t = type.toUpperCase();
    if (t.contains('TEMP')) return Icons.thermostat;
    if (t.contains('EXPIRY')) return Icons.event_busy;
    if (t.contains('SLA')) return Icons.timer_off;
    return Icons.warning_amber_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alerts'),
        actions: [
          IconButton(
            tooltip: 'Mark all read',
            icon: const Icon(Icons.done_all),
            onPressed: () async {
              await widget.auditService.acknowledgeAllAlerts();
              if (!mounted) return;
              setState(_loadAlerts);
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(_loadAlerts),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Unread only'),
                  selected: _unreadOnly,
                  onSelected: (v) => setState(() => _unreadOnly = v),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _typeFilter,
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All types')),
                    DropdownMenuItem(value: 'TEMP', child: Text('Temperature')),
                    DropdownMenuItem(value: 'EXPIRY', child: Text('Expiry')),
                    DropdownMenuItem(value: 'SLA', child: Text('SLA')),
                  ],
                  onChanged: (v) => setState(() => _typeFilter = v ?? 'ALL'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder<List<AuditAlert>>(
              future: _alertsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData) {
                  return const Center(child: Text('No alerts found'));
                }
                var alerts = snapshot.data!;
                if (_unreadOnly) alerts = alerts.where((a) => !a.acknowledged).toList();
                if (_typeFilter != 'ALL') {
                  alerts = alerts.where((a) => a.action.toUpperCase().contains(_typeFilter)).toList();
                }
                if (alerts.isEmpty) {
                  return const Center(child: Text('No alerts found'));
                }

                return ListView.separated(
                  itemCount: alerts.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final alert = alerts[index];
                    final isUnread = !alert.acknowledged;
                    final color = _severityColor(alert.severity, isUnread);
                    return ListTile(
                      leading: Icon(_iconFor(alert.action), color: color),
                      title: Text(
                        alert.action.replaceAll('_', ' ').toUpperCase(),
                        style: TextStyle(
                          fontWeight: isUnread ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                      subtitle: Text('${alert.detail}\nSeverity: ${alert.severity}'),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(_formatTimestamp(alert.timestamp), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                          if (isUnread) const SizedBox(height: 4),
                          if (isUnread) const Text('Tap to ack', style: TextStyle(fontSize: 11, color: Colors.grey)),
                        ],
                      ),
                      onTap: isUnread
                          ? () async {
                              await widget.auditService.markAlertAcknowledged(alert.id);
                              if (!mounted) return;
                              setState(_loadAlerts);
                            }
                          : null,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
