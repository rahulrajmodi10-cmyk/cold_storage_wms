// lib/screens/alerts_screen.dart

import 'package:flutter/material.dart';
import '../services/audit_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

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
    if (!unread) return AppColors.muted;
    switch (severity.toLowerCase()) {
      case 'high':
      case 'critical':
        return AppColors.danger;
      case 'medium':
      case 'warning':
        return AppColors.warning;
      default:
        return AppColors.cyan;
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
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Alerts & notifications',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.2),
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  await widget.auditService.acknowledgeAllAlerts();
                  if (!mounted) return;
                  setState(_loadAlerts);
                },
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: const Text('Mark all read'),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: () => setState(_loadAlerts),
                icon: const Icon(Icons.refresh_rounded, size: 21),
              ),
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
                return const EmptyState(
                  icon: Icons.notifications_off_rounded,
                  title: 'No alerts found',
                  message: 'Alerts could not be loaded right now. Pull to refresh or try again later.',
                );
              }
              var alerts = snapshot.data!;
              if (_unreadOnly) alerts = alerts.where((a) => !a.acknowledged).toList();
              if (_typeFilter != 'ALL') {
                alerts = alerts.where((a) => a.action.toUpperCase().contains(_typeFilter)).toList();
              }
              if (alerts.isEmpty) {
                return const EmptyState(
                  icon: Icons.notifications_none_rounded,
                  title: 'No alerts found',
                  message: 'You are all caught up — new temperature, expiry and SLA alerts will appear here.',
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: alerts.length,
                separatorBuilder: (context, index) => const SizedBox(height: 10),
                itemBuilder: (context, index) => _alertCard(alerts[index]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _alertCard(AuditAlert alert) {
    final isUnread = !alert.acknowledged;
    final color = _severityColor(alert.severity, isUnread);
    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      onTap: isUnread
          ? () async {
              await widget.auditService.markAlertAcknowledged(alert.id);
              if (!mounted) return;
              setState(_loadAlerts);
            }
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AppIconTile(_iconFor(alert.action), color, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (isUnread) ...[
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      ),
                    ],
                    Expanded(
                      child: Text(
                        alert.action.replaceAll('_', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: isUnread ? FontWeight.w800 : FontWeight.w600,
                          color: isUnread ? AppColors.ink : AppColors.slate,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(alert.severity, color, compact: true),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  alert.detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, height: 1.35, color: AppColors.slate),
                ),
                const SizedBox(height: 4),
                Text(
                  _formatTimestamp(alert.timestamp),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          isUnread
              ? TextButton(
                  onPressed: () async {
                    await widget.auditService.markAlertAcknowledged(alert.id);
                    if (!mounted) return;
                    setState(_loadAlerts);
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                  child: const Text('Acknowledge'),
                )
              : const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.check_circle_rounded, color: Color(0xFF94A3B8), size: 22),
                ),
        ],
      ),
    );
  }
}