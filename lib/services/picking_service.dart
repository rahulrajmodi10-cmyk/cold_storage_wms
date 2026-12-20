// lib/services/picking_service.dart

import 'package:sqflite/sqflite.dart';
import 'audit_service.dart';
import 'inventory_service.dart';
import 'location_service.dart';
import '../models/inventory_item.dart';
import '../models/transfer_record.dart';

class PickingService {
  final Database db;
  final InventoryService inventoryService;
  final LocationService locationService;
  final AuditService auditService;

  PickingService(this.db)
      : inventoryService = InventoryService(db),
        locationService = LocationService(db),
        auditService = AuditService(db);

  /// Create a pick request (SLA tracked)
  Future<int> createPickRequest({
    required int itemId,
    required int quantity,
    required int operatorId,
    String? notes,
    int? userId,
  }) async {
    final item = await inventoryService.getItemById(itemId);
    if (item == null) throw StateError('Item not found');
    if (item.quantity < quantity) throw StateError('Insufficient stock');
    if (item.status == 'QUARANTINED') throw StateError('Item is quarantined');

    // Create transfer record as pick request
    final id = await db.insert('transfer_record', {
      'item_id': itemId,
      'from_location': item.locationId,
      'to_location': null,
      'quantity': quantity,
      'operator_id': operatorId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'reason': 'pick_request',
    });

    await auditService.log(
      action: 'pick_request',
      detail: 'Created pick request for $quantity of ${item.sku}',
      entityType: 'inventory_item',
      entityId: itemId,
      userId: userId ?? operatorId,
    );

    return id;
  }

  /// Complete a pick request
  Future<void> completePick(int pickRequestId, {required int operatorId, int? userId}) async {
    final maps = await db.query('transfer_record', where: 'id = ?', whereArgs: [pickRequestId]);
    if (maps.isEmpty) throw StateError('Pick request not found');
    final record = TransferRecord.fromMap(maps.first);
    if (record.reason != 'pick_request') throw StateError('Not a pick request');

    await db.transaction((txn) async {
      // Re-read the item *inside* the transaction: the stock check must
      // reflect changes made since the request was created, and querying
      // the main database handle while a write transaction is open
      // deadlocks sqflite's single connection (old bug: this used
      // inventoryService/locationService on the main `db`).
      final itemMaps = await txn.query('inventory_item', where: 'id = ?', whereArgs: [record.itemId]);
      if (itemMaps.isEmpty) throw StateError('Item not found');
      final item = InventoryItem.fromMap(itemMaps.first);
      if (item.status == 'QUARANTINED') throw StateError('Item is quarantined');
      if (item.quantity < record.quantity) throw StateError('Insufficient stock');

      // Update inventory quantity
      await txn.update('inventory_item', {
        'quantity': item.quantity - record.quantity,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      }, where: 'id = ?', whereArgs: [item.id]);

      // Update location utilization (clamped to [0, capacity])
      if (item.locationId != null) {
        await _adjustUtilization(txn, item.locationId!, -record.quantity);
      }

      // Create completion transfer record
      await txn.insert('transfer_record', {
        'item_id': item.id,
        'from_location': item.locationId,
        'to_location': null,
        'quantity': -record.quantity,
        'operator_id': operatorId,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'reason': 'pick_complete',
      });

      // Mark original request as completed
      await txn.update('transfer_record', {
        'reason': 'pick_completed',
      }, where: 'id = ?', whereArgs: [pickRequestId]);

      await auditService.logInTransaction(
        txn,
        action: 'pick_complete',
        detail: 'Picked ${record.quantity} of ${item.sku}',
        entityType: 'inventory_item',
        entityId: item.id,
        userId: userId ?? operatorId,
      );
    });
  }

  Future<List<TransferRecord>> getPendingPicks() async {
    final maps = await db.query('transfer_record', where: 'reason = ?', whereArgs: ['pick_request']);
    return maps.map((m) => TransferRecord.fromMap(m)).toList();
  }

  /// Adjust a location's utilization inside an open transaction, clamped
  /// to [0, capacity] so data drift cannot wedge operations.
  Future<void> _adjustUtilization(Transaction txn, int locationId, int delta) async {
    final locMaps = await txn.query('storage_location', where: 'id = ?', whereArgs: [locationId]);
    if (locMaps.isEmpty) return;
    final current = (locMaps.first['current_utilization'] as num).toDouble();
    final capacity = (locMaps.first['capacity'] as num).toDouble();
    final next = (current + delta).clamp(0.0, capacity);
    await txn.update('storage_location', {'current_utilization': next}, where: 'id = ?', whereArgs: [locationId]);
  }
}