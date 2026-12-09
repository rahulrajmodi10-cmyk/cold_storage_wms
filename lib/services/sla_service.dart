// lib/services/sla_service.dart

import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'audit_service.dart';

class SLAService {
  final Database db;
  final AuditService auditService;
  Timer? _timer;
  final Duration interval;

  SLAService(this.db, {AuditService? auditService, this.interval = const Duration(minutes: 1)})
      : auditService = auditService ?? AuditService(db);

  void start() {
    _timer ??= Timer.periodic(interval, (_) => runChecks());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> runChecks() async {
    await _checkSlas();
  }

  Future<bool> _alertExists(String type, int targetId) async {
    final rows = await db.query(
      'alert',
      columns: ['id'],
      where: 'type = ? AND target_id = ? AND acknowledged = 0',
      whereArgs: [type, targetId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> _checkSlas() async {
    final now = DateTime.now().millisecondsSinceEpoch;

    // Picking SLA: pick requests older than 2 hours and not completed
    final twoHoursAgo = now - const Duration(hours: 2).inMilliseconds;
    final picks = await db.query('transfer_record', where: "reason = ? AND timestamp < ?", whereArgs: ['pick_request', twoHoursAgo]);
    for (final p in picks) {
      final targetId = p['id'] as int;
      if (await _alertExists('SLA_BREACH', targetId)) continue;
      await db.insert('alert', {
        'type': 'SLA_BREACH',
        'severity': 'high',
        'message': 'Pick request $targetId breached SLA',
        'target_id': targetId,
        'acknowledged': 0,
        'created_at': now
      });
      await auditService.log(
        action: 'sla_breach',
        detail: 'Pick request $targetId exceeded 2 hours',
        entityType: 'transfer_record',
        entityId: targetId,
      );
    }

    // Expiry alerts: notify 48 hours before expiry
    final soon = now + const Duration(hours: 48).inMilliseconds;
    final expiring = await db.query('inventory_item', where: 'expiry_date IS NOT NULL AND expiry_date < ? AND status != ?', whereArgs: [soon, 'DISPATCHED']);
    for (final e in expiring) {
      final targetId = e['id'] as int;
      if (await _alertExists('EXPIRY_WARNING', targetId)) continue;
      await db.insert('alert', {
        'type': 'EXPIRY_WARNING',
        'severity': 'medium',
        'message': 'Item ${e['sku']} expiring soon',
        'target_id': targetId,
        'acknowledged': 0,
        'created_at': now
      });
      await auditService.log(
        action: 'expiry_warning',
        detail: 'Item ${e['sku']} expires within 48 hours',
        entityType: 'inventory_item',
        entityId: targetId,
      );
    }
  }
}
