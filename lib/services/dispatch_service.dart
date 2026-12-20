// lib/services/dispatch_service.dart

import 'package:sqflite/sqflite.dart';
import 'audit_service.dart';
import 'inventory_service.dart';
import 'location_service.dart';
import '../models/inventory_item.dart';

class DispatchService {
  final Database db;
  final InventoryService inventoryService;
  final LocationService locationService;
  final AuditService auditService;

  DispatchService(this.db)
      : inventoryService = InventoryService(db),
        locationService = LocationService(db),
        auditService = AuditService(db);

  /// Generate gatepass for dispatch
  Future<int> createDispatchGatepass({
    required int itemId,
    required int quantity,
    required int operatorId,
    required String recipient,
    String? vehicleNumber,
    String? destination,
    int? userId,
  }) async {
    final item = await inventoryService.getItemById(itemId);
    if (item == null) throw StateError('Item not found');
    if (item.quantity < quantity) throw StateError('Insufficient stock');
    if (item.status != 'IN_STOCK') throw StateError('Item not available for dispatch');

    final id = await db.insert('gatepass', {
      'item_id': itemId,
      'quantity': quantity,
      'operator_id': operatorId,
      'recipient': recipient,
      'vehicle_number': vehicleNumber,
      'destination': destination,
      'status': 'PENDING',
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });

    await auditService.log(
      action: 'dispatch_gatepass_created',
      detail: 'Created dispatch gatepass for $quantity of ${item.sku} to $recipient',
      entityType: 'gatepass',
      entityId: id,
      userId: userId ?? operatorId,
    );

    return id;
  }

  /// Gatepass statuses from which dispatch can never complete.
  static const Set<String> _blockedStatuses = {'COMPLETED', 'REJECTED', 'CANCELLED', 'EXPIRED'};

  /// Complete dispatch: scan gatepass, reduce inventory, update location
  Future<void> completeDispatch(int gatepassId, {required int operatorId, int? userId}) async {
    final maps = await db.query('gatepass', where: 'id = ?', whereArgs: [gatepassId]);
    if (maps.isEmpty) throw StateError('Gatepass not found');
    final gp = maps.first;

    final status = (gp['status'] as String?) ?? '';
    if (_blockedStatuses.contains(status)) {
      throw StateError('Gatepass is $status and cannot be completed');
    }

    await db.transaction((txn) async {
      // Re-read the item inside the transaction so stock is revalidated
      // at completion time, and so we never query the main database
      // handle while a write transaction is open (sqflite deadlock).
      final itemMaps = await txn.query('inventory_item', where: 'id = ?', whereArgs: [gp['item_id'] as int]);
      if (itemMaps.isEmpty) throw StateError('Item not found');
      final item = InventoryItem.fromMap(itemMaps.first);
      final quantity = (gp['quantity'] as num).toInt();
      if (item.quantity < quantity) throw StateError('Insufficient stock for dispatch');

      // Update inventory
      final newQuantity = item.quantity - quantity;
      await txn.update('inventory_item', {
        'quantity': newQuantity,
        'status': newQuantity <= 0 ? 'DISPATCHED' : 'IN_STOCK',
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      }, where: 'id = ?', whereArgs: [item.id]);

      // Update location utilization (clamped to [0, capacity])
      if (item.locationId != null) {
        await _adjustUtilization(txn, item.locationId!, -quantity);
      }

      // Create dispatch transfer record
      await txn.insert('transfer_record', {
        'item_id': item.id,
        'from_location': item.locationId,
        'to_location': null,
        'quantity': -quantity,
        'operator_id': operatorId,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'reason': 'dispatch',
      });

      // Update gatepass
      await txn.update('gatepass', {
        'status': 'COMPLETED',
        'completed_at': DateTime.now().millisecondsSinceEpoch,
        'completed_by': operatorId,
      }, where: 'id = ?', whereArgs: [gatepassId]);

      await auditService.logInTransaction(
        txn,
        action: 'dispatch_complete',
        detail: 'Dispatched $quantity of ${item.sku} to ${gp['recipient']}',
        entityType: 'inventory_item',
        entityId: item.id,
        userId: userId ?? operatorId,
      );
    });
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