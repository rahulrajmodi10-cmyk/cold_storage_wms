// lib/services/receiving_service.dart

import 'package:sqflite/sqflite.dart';
import 'audit_service.dart';
import 'inventory_service.dart';
import 'location_service.dart';
import 'temperature_service.dart';
import '../models/inventory_item.dart';
import '../models/temperature_log.dart';

class ReceivingService {
  final Database db;
  final InventoryService inventoryService;
  final LocationService locationService;
  final TemperatureService temperatureService;
  final AuditService auditService;

  ReceivingService(this.db)
      : inventoryService = InventoryService(db),
        locationService = LocationService(db),
        temperatureService = TemperatureService(db),
        auditService = AuditService(db);

  /// Process receiving: validate location capacity inside the write
  /// transaction, top up an existing SKU (the unique sku index used to
  /// make re-receiving the same product fail), assign location, and log
  /// temperature.
  Future<int> processReceiving({
    required String sku,
    required String name,
    required String category,
    required int quantity,
    required String unit,
    required int locationId,
    required double temperature,
    required double humidity,
    required int operatorId,
    int? expiryDate,
    double? minTemp,
    double? maxTemp,
    String? gatepassId,
    int? userId,
  }) async {
    if (quantity <= 0) throw ArgumentError('quantity must be positive');
    if (sku.trim().isEmpty) throw ArgumentError('sku is required');

    final now = DateTime.now().millisecondsSinceEpoch;

    return await db.transaction((txn) async {
      // Read the location *inside* the transaction — querying the main
      // database handle while a write transaction is open deadlocks
      // sqflite's single connection, and the check must be atomic with
      // the utilization update anyway.
      final locMaps = await txn.query('storage_location', where: 'id = ?', whereArgs: [locationId]);
      if (locMaps.isEmpty) throw StateError('Location not found');

      late final int itemId;
      final existing = await txn.query('inventory_item', where: 'sku = ?', whereArgs: [sku.trim()], limit: 1);

      if (existing.isEmpty) {
        // New product: create the inventory item.
        final item = InventoryItem(
          sku: sku.trim(),
          name: name,
          category: category,
          quantity: quantity,
          unit: unit,
          locationId: locationId,
          expiryDate: expiryDate,
          minTemp: minTemp,
          maxTemp: maxTemp,
          currentTemp: temperature,
          humidity: humidity,
          status: 'IN_STOCK',
        );
        itemId = await txn.insert('inventory_item', {
          'sku': item.sku,
          'name': item.name,
          'category': item.category,
          'quantity': item.quantity,
          'unit': item.unit,
          'location_id': item.locationId,
          'expiry_date': item.expiryDate,
          'min_temp': item.minTemp,
          'max_temp': item.maxTemp,
          'current_temp': item.currentTemp,
          'humidity': item.humidity,
          'status': item.status,
          'created_at': now,
          'updated_at': now,
        });
      } else {
        // Existing product with this SKU: top up instead of failing on
        // the UNIQUE sku constraint.
        final item = InventoryItem.fromMap(existing.first);
        if (item.id == null) throw StateError('Invalid existing inventory row');
        if (item.unit != unit) {
          throw StateError('Cannot receive SKU ${item.sku} in unit "$unit"; existing stock is tracked in "${item.unit}"');
        }
        itemId = item.id!;

        // Free the old location if the goods move.
        if (item.locationId != null && item.locationId != locationId) {
          await _adjustUtilization(txn, item.locationId!, -item.quantity);
        }
        await txn.update(
          'inventory_item',
          {
            'quantity': item.quantity + quantity,
            'location_id': locationId,
            'current_temp': temperature,
            'humidity': humidity,
            'status': 'IN_STOCK',
            'expiry_date': expiryDate ?? item.expiryDate,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [itemId],
        );
      }

      // Capacity-checked utilization update (throws when the location
      // is full — same error the pre-transaction check used to raise).
      await _adjustUtilization(txn, locationId, quantity);

      // Log temperature
      final tempLog = TemperatureLog(
        itemId: itemId,
        locationId: locationId,
        temperature: temperature,
        humidity: humidity,
        timestamp: now,
        sensorId: 'manual_receiving',
      );
      await txn.insert('temperature_log', tempLog.toMap());

      // Create transfer record for receiving
      await txn.insert('transfer_record', {
        'item_id': itemId,
        'from_location': null,
        'to_location': locationId,
        'quantity': quantity,
        'operator_id': operatorId,
        'timestamp': now,
        'reason': 'receiving',
      });

      // Link to gatepass if provided
      if (gatepassId != null) {
        await txn.insert('audit_log', {
          'user_id': operatorId,
          'action': 'receiving_complete',
          'detail': 'Received $quantity $unit of $sku via gatepass $gatepassId',
          'timestamp': now,
          'entity_type': 'gatepass',
          'entity_id': int.tryParse(gatepassId),
        });
      }

      await auditService.logInTransaction(
        txn,
        action: 'receiving_complete',
        detail: 'Received $quantity $unit of $sku at location $locationId',
        entityType: 'inventory_item',
        entityId: itemId,
        userId: userId ?? operatorId,
      );

      return itemId;
    });
  }

  /// Apply a utilization delta inside an open transaction; throws when
  /// the location would exceed capacity, clamps at zero on the way down.
  Future<void> _adjustUtilization(Transaction txn, int locationId, int delta) async {
    final maps = await txn.query('storage_location', where: 'id = ?', whereArgs: [locationId]);
    if (maps.isEmpty) return;
    final current = (maps.first['current_utilization'] as num).toDouble();
    final capacity = (maps.first['capacity'] as num).toDouble();
    final next = current + delta;
    if (next > capacity + 1e-9) {
      throw StateError('Location capacity exceeded');
    }
    await txn.update(
      'storage_location',
      {'current_utilization': next < 0 ? 0.0 : next},
      where: 'id = ?',
      whereArgs: [locationId],
    );
  }
}