// lib/services/storage_map_service.dart

import 'package:sqflite/sqflite.dart';
import 'audit_service.dart';
import '../models/storage_block.dart';
import '../models/storage_location.dart';
import '../models/inventory_item.dart';

/// Aggregated detail for one block on the storage map.
class StorageBlockDetails {
  final StorageBlock block;
  final List<StorageLocation> locations;
  final List<InventoryItem> items;
  final double? latestTemperature;
  final double? latestHumidity;
  final int? latestTemperatureAt;

  StorageBlockDetails({
    required this.block,
    required this.locations,
    required this.items,
    this.latestTemperature,
    this.latestHumidity,
    this.latestTemperatureAt,
  });

  int get totalItemQuantity => items.fold(0, (sum, i) => sum + i.quantity);
  double get locationsCapacity => locations.fold(0.0, (sum, l) => sum + l.capacity);
  double get locationsUtilization => locations.fold(0.0, (sum, l) => sum + l.currentUtilization);
}

/// CRUD + aggregation for the floor-wise storage map.
///
/// A block is a chamber/hall on a floor. Rack/shelf/bin locations
/// (`storage_location`) optionally belong to a block via `block_id`;
/// inventory and temperature readings roll up through those locations.
class StorageMapService {
  final Database db;
  final AuditService auditService;

  StorageMapService(this.db, {AuditService? auditService})
      : auditService = auditService ?? AuditService(db);

  static const String groundFloor = 'Ground Floor';

  /// Sensible starter layout, used only when no blocks exist yet.
  /// Grid is [StorageMapLayout.cols] x [StorageMapLayout.rows] per floor.
  static final List<StorageBlock> defaultLayout = [
    // Ground Floor
    StorageBlock(code: 'A1', name: 'Freezer Chamber 1', floor: groundFloor, zone: 'Frozen', tempMin: -25, tempMax: -18, capacity: 400, currentUtilization: 260, gridX: 0, gridY: 0, gridW: 4, gridH: 3),
    StorageBlock(code: 'A2', name: 'Freezer Chamber 2', floor: groundFloor, zone: 'Frozen', tempMin: -25, tempMax: -18, capacity: 400, currentUtilization: 125, gridX: 4, gridY: 0, gridW: 4, gridH: 3),
    StorageBlock(code: 'B1', name: 'Chill Hall 1', floor: groundFloor, zone: 'Chill', tempMin: 0, tempMax: 4, capacity: 600, currentUtilization: 430, gridX: 8, gridY: 0, gridW: 4, gridH: 3),
    StorageBlock(code: 'B2', name: 'Chill Hall 2', floor: groundFloor, zone: 'Chill', tempMin: 0, tempMax: 4, capacity: 600, currentUtilization: 215, gridX: 0, gridY: 3, gridW: 4, gridH: 3),
    StorageBlock(code: 'C1', name: 'Controlled Atmosphere', floor: groundFloor, zone: 'Controlled', tempMin: 10, tempMax: 15, capacity: 300, currentUtilization: 90, gridX: 4, gridY: 3, gridW: 4, gridH: 3),
    StorageBlock(code: 'C2', name: 'Packing & Staging', floor: groundFloor, zone: 'Ambient', tempMin: 15, tempMax: 25, capacity: 250, currentUtilization: 155, gridX: 8, gridY: 3, gridW: 4, gridH: 3),
    StorageBlock(code: 'D0', name: 'Loading Dock & Dispatch', floor: groundFloor, zone: 'Ambient', tempMin: 10, tempMax: 30, capacity: 100, currentUtilization: 40, gridX: 0, gridY: 6, gridW: 12, gridH: 2),
    // Floor 1
    StorageBlock(code: 'D1', name: 'Freezer Chamber 3', floor: 'Floor 1', zone: 'Frozen', tempMin: -25, tempMax: -18, capacity: 350, currentUtilization: 298, gridX: 0, gridY: 0, gridW: 4, gridH: 3),
    StorageBlock(code: 'D2', name: 'Chill Hall 3', floor: 'Floor 1', zone: 'Chill', tempMin: 0, tempMax: 4, capacity: 500, currentUtilization: 184, gridX: 4, gridY: 0, gridW: 4, gridH: 3),
    StorageBlock(code: 'E1', name: 'Dry / Packaging Store', floor: 'Floor 1', zone: 'Ambient', tempMin: 15, tempMax: 30, capacity: 450, currentUtilization: 322, gridX: 8, gridY: 0, gridW: 4, gridH: 3),
    StorageBlock(code: 'E2', name: 'Controlled Store', floor: 'Floor 1', zone: 'Controlled', tempMin: 10, tempMax: 15, capacity: 250, currentUtilization: 64, gridX: 0, gridY: 3, gridW: 4, gridH: 3),
    StorageBlock(code: 'F1', name: 'Quarantine', floor: 'Floor 1', zone: 'Chill', tempMin: 0, tempMax: 4, capacity: 100, currentUtilization: 27, gridX: 4, gridY: 3, gridW: 4, gridH: 3),
    StorageBlock(code: 'F2', name: 'Returns & QC', floor: 'Floor 1', zone: 'Ambient', tempMin: 15, tempMax: 25, capacity: 150, currentUtilization: 112, gridX: 8, gridY: 3, gridW: 4, gridH: 3),
  ];

  /// Seed the default floor plan if the block table is empty.
  /// Safe to call on every map open: a no-op when blocks already exist.
  Future<void> ensureDefaultLayout({int? userId}) async {
    final count = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM storage_block')) ?? 0;
    if (count > 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      for (final block in defaultLayout) {
        final id = await txn.insert('storage_block', {
          ...block.toMap(),
          'created_at': now,
          'updated_at': now,
        });
        await auditService.logInTransaction(
          txn,
          action: 'seed_storage_block',
          detail: 'Seeded block ${block.code} (${block.name}) on ${block.floor}',
          entityType: 'storage_block',
          entityId: id,
          userId: userId,
        );
      }
    });
  }

  Future<List<StorageBlock>> listBlocks({String? floor}) async {
    final maps = await db.query(
      'storage_block',
      where: floor != null ? 'floor = ?' : null,
      whereArgs: floor != null ? [floor] : null,
      orderBy: 'floor ASC, grid_y ASC, grid_x ASC, code ASC',
    );
    final blocks = maps.map(StorageBlock.fromMap).toList();
    blocks.sort((a, b) {
      final byFloor = _floorSortKey(a.floor).compareTo(_floorSortKey(b.floor));
      if (byFloor != 0) return byFloor;
      final byY = a.gridY.compareTo(b.gridY);
      if (byY != 0) return byY;
      final byX = a.gridX.compareTo(b.gridX);
      if (byX != 0) return byX;
      return a.code.compareTo(b.code);
    });
    return blocks;
  }

  /// Distinct floors present, in display order (Ground, Floor 1, Floor 2...).
  Future<List<String>> listFloors() async {
    final rows = await db.rawQuery('SELECT DISTINCT floor FROM storage_block');
    final floors = rows.map((r) => (r['floor'] as String?) ?? '').where((f) => f.isNotEmpty).toSet().toList();
    floors.sort((a, b) => _floorSortKey(a).compareTo(_floorSortKey(b)));
    return floors;
  }

  static int _floorSortKey(String floor) {
    final f = floor.trim().toLowerCase();
    if (f == 'ground floor' || f == 'ground' || f == 'floor 0') return 0;
    final match = RegExp(r'(\d+)').firstMatch(f);
    if (f.startsWith('floor') && match != null) {
      return int.parse(match.group(1)!);
    }
    return 1000 + f.hashCode.abs() % 1000;
  }

  Future<StorageBlock?> getBlock(int id) async {
    final maps = await db.query('storage_block', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return StorageBlock.fromMap(maps.first);
  }

  Future<int> createBlock(StorageBlock block, {int? userId}) async {
    await _validate(block);
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final id = await txn.insert('storage_block', {
        ...block.toMap(),
        'created_at': now,
        'updated_at': now,
      });
      await auditService.logInTransaction(
        txn,
        action: 'create_storage_block',
        detail: 'Created block ${block.code} (${block.name}) on ${block.floor}',
        entityType: 'storage_block',
        entityId: id,
        userId: userId,
      );
      return id;
    });
  }

  Future<void> updateBlock(StorageBlock block, {int? userId}) async {
    if (block.id == null) throw ArgumentError('block id is required');
    await _validate(block, excludeId: block.id);
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final count = await txn.update(
        'storage_block',
        {...block.toMap(), 'updated_at': now},
        where: 'id = ?',
        whereArgs: [block.id],
      );
      if (count == 0) throw StateError('Storage block not found');
      await auditService.logInTransaction(
        txn,
        action: 'update_storage_block',
        detail: 'Updated block ${block.code} (${block.name}) on ${block.floor}',
        entityType: 'storage_block',
        entityId: block.id,
        userId: userId,
      );
    });
  }

  /// Deletes the block; its rack locations are kept but unassigned.
  Future<void> deleteBlock(int id, {int? userId}) async {
    await db.transaction((txn) async {
      final existing = await txn.query('storage_block', where: 'id = ?', whereArgs: [id]);
      if (existing.isEmpty) throw StateError('Storage block not found');
      final code = (existing.first['code'] as String?) ?? '';
      await txn.update('storage_location', {'block_id': null}, where: 'block_id = ?', whereArgs: [id]);
      await txn.delete('storage_block', where: 'id = ?', whereArgs: [id]);
      await auditService.logInTransaction(
        txn,
        action: 'delete_storage_block',
        detail: 'Deleted storage block $code (id=$id)',
        entityType: 'storage_block',
        entityId: id,
        userId: userId,
      );
    });
  }

  Future<void> _validate(StorageBlock block, {int? excludeId}) async {
    if (block.code.trim().isEmpty) throw ArgumentError('block code is required');
    if (block.name.trim().isEmpty) throw ArgumentError('block name is required');
    if (block.floor.trim().isEmpty) throw ArgumentError('floor is required');
    if (block.capacity < 0) throw ArgumentError('capacity must not be negative');
    if (block.currentUtilization < 0 || block.currentUtilization > block.capacity) {
      throw ArgumentError('current utilization must be between 0 and capacity');
    }
    if (block.gridW < 1 || block.gridH < 1) throw ArgumentError('block size must be at least 1x1');
    if (block.tempMin != null && block.tempMax != null && block.tempMin! > block.tempMax!) {
      throw ArgumentError('minimum temperature must not exceed maximum');
    }
    final dup = await db.query(
      'storage_block',
      where: 'floor = ? AND code = ?',
      whereArgs: [block.floor.trim(), block.code.trim()],
    );
    if (dup.any((r) => r['id'] != excludeId)) {
      throw ArgumentError('a block with code ${block.code} already exists on ${block.floor}');
    }
  }

  /// First free top-left cell for a w x h block on [floor], or null
  /// when the floor plan has no room left at that size.
  Future<({int x, int y})?> findFreeGridPosition(String floor, int w, int h, {int? excludeId}) async {
    final blocks = await listBlocks(floor: floor);
    bool overlaps(int x, int y) => blocks.any((b) =>
        b.id != excludeId &&
        x < b.gridX + b.gridW &&
        x + w > b.gridX &&
        y < b.gridY + b.gridH &&
        y + h > b.gridY);
    for (var y = 0; y + h <= StorageMapLayout.rows; y++) {
      for (var x = 0; x + w <= StorageMapLayout.cols; x++) {
        if (!overlaps(x, y)) return (x: x, y: y);
      }
    }
    return null;
  }

  /// Assign a rack location to a block (or unassign with null).
  Future<void> assignLocationToBlock(int locationId, int? blockId, {int? userId}) async {
    await db.transaction((txn) async {
      final locs = await txn.query('storage_location', where: 'id = ?', whereArgs: [locationId]);
      if (locs.isEmpty) throw StateError('Storage location not found');
      if (blockId != null) {
        final blocks = await txn.query('storage_block', where: 'id = ?', whereArgs: [blockId]);
        if (blocks.isEmpty) throw StateError('Storage block not found');
      }
      await txn.update('storage_location', {'block_id': blockId}, where: 'id = ?', whereArgs: [locationId]);
      await auditService.logInTransaction(
        txn,
        action: blockId == null ? 'unassign_block_location' : 'assign_block_location',
        detail: blockId == null
            ? 'Unassigned location id=$locationId from block'
            : 'Assigned location id=$locationId to block id=$blockId',
        entityType: 'storage_block',
        entityId: blockId,
        userId: userId,
      );
    });
  }

  /// Locations not yet placed in any block (for the assign picker).
  Future<List<StorageLocation>> listUnassignedLocations() async {
    final maps = await db.query('storage_location', where: 'block_id IS NULL', orderBy: 'rack_id, shelf_id, bin_id');
    return maps.map(StorageLocation.fromMap).toList();
  }

  /// Full detail for the block detail sheet: block, its rack locations,
  /// items stored at those locations and the latest temperature reading.
  Future<StorageBlockDetails> getBlockDetails(int blockId) async {
    final block = await getBlock(blockId);
    if (block == null) throw StateError('Storage block not found');

    final locMaps = await db.query(
      'storage_location',
      where: 'block_id = ?',
      whereArgs: [blockId],
      orderBy: 'rack_id, shelf_id, bin_id',
    );
    final locations = locMaps.map(StorageLocation.fromMap).toList();

    List<InventoryItem> items = [];
    double? latestTemp;
    double? latestHumidity;
    int? latestAt;
    if (locations.isNotEmpty) {
      final ids = locations.map((l) => l.id).whereType<int>().toList();
      final placeholders = List.filled(ids.length, '?').join(',');
      final itemMaps = await db.rawQuery(
        'SELECT * FROM inventory_item WHERE location_id IN ($placeholders) AND quantity > 0 ORDER BY name',
        ids,
      );
      items = itemMaps.map(InventoryItem.fromMap).toList();

      final tempMaps = await db.rawQuery(
        'SELECT temperature, humidity, timestamp FROM temperature_log '
        'WHERE location_id IN ($placeholders) ORDER BY timestamp DESC LIMIT 1',
        ids,
      );
      if (tempMaps.isNotEmpty) {
        final row = tempMaps.first;
        latestTemp = (row['temperature'] as num?)?.toDouble();
        latestHumidity = (row['humidity'] as num?)?.toDouble();
        latestAt = (row['timestamp'] as num?)?.toInt();
      }
    }

    return StorageBlockDetails(
      block: block,
      locations: locations,
      items: items,
      latestTemperature: latestTemp,
      latestHumidity: latestHumidity,
      latestTemperatureAt: latestAt,
    );
  }
}
