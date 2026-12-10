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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              const Expanded(child: Text('Alerts & notifications', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
              TextButton.icon(onPressed: () async { await widget.auditService.acknowledgeAllAlerts(); if (!mounted) return; setState(_loadAlerts); }, icon: const Icon(Icons.done_all, size: 18), label: const Text('Mark all read')),
              IconButton(tooltip: 'Refresh', onPressed: () => setState(_loadAlerts), icon: const Icon(Icons.refresh)),
            ],
          ),
        ),
          Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                label: const Text('Unread only'),
                selected: _unreadOnly,
                onSelected: (v) => setState(() => _unreadOnly = v),
              ),
              ChoiceChip(label: const Text('All'), selected: _typeFilter == 'ALL', onSelected: (_) => setState(() => _typeFilter = 'ALL')),
              ChoiceChip(label: const Text('Temperature'), selected: _typeFilter == 'TEMP', onSelected: (_) => setState(() => _typeFilter = 'TEMP')),
              ChoiceChip(label: const Text('Expiry'), selected: _typeFilter == 'EXPIRY', onSelected: (_) => setState(() => _typeFilter = 'EXPIRY')),
              ChoiceChip(label: const Text('SLA'), selected: _typeFilter == 'SLA', onSelected: (_) => setState(() => _typeFilter = 'SLA')),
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
                  padding: const EdgeInsets.all(16),
                  itemCount: alerts.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final alert = alerts[index];
                    final isUnread = !alert.acknowledged;
                    final color = _severityColor(alert.severity, isUnread);
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        leading: Container(
                          width: 40, height: 40,
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                          child: Icon(_iconFor(alert.action), color: color),
                        ),
                        title: Text(
                          alert.action.replaceAll('_', ' '),
                          style: TextStyle(fontWeight: isUnread ? FontWeight.w700 : FontWeight.w500),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('${alert.detail}\nSeverity: ${alert.severity} • ${_formatTimestamp(alert.timestamp)}'),
                        ),
                        isThreeLine: true,
                        trailing: isUnread
                            ? TextButton(
                                onPressed: () async {
                                  await widget.auditService.markAlertAcknowledged(alert.id);
                                  if (!mounted) return;
                                  setState(_loadAlerts);
                                },
                                child: const Text('Acknowledge'),
                              )
                            : const Icon(Icons.check_circle, color: Color(0xFF94A3B8)),
                        onTap: isUnread
                            ? () async {
                                await widget.auditService.markAlertAcknowledged(alert.id);
                                if (!mounted) return;
                                setState(_loadAlerts);
                              }
                            : null,
                      ),
                    );
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}
