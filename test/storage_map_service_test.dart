// Tests for the floor-wise storage map: default layout seeding,
// block CRUD, location assignment and detail aggregation.

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:cold_storage_wms/models/storage_block.dart';
import 'package:cold_storage_wms/services/storage_map_service.dart';
import 'helpers/test_db.dart';

void main() {
  group('StorageMapService', () {
    late Database db;
    late StorageMapService service;

    setUp(() async {
      db = await createTestDatabase();
      service = StorageMapService(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('ensureDefaultLayout seeds multiple floors and is idempotent', () async {
      await service.ensureDefaultLayout();
      final floors = await service.listFloors();
      expect(floors, contains(StorageMapService.groundFloor));
      expect(floors.length, greaterThanOrEqualTo(2));

      final first = await service.listBlocks();
      expect(first, isNotEmpty);
      expect(first.every((b) => b.gridW >= 1 && b.gridH >= 1), isTrue);

      await service.ensureDefaultLayout();
      final second = await service.listBlocks();
      expect(second.length, first.length, reason: 'second call must not duplicate blocks');
    });

    test('createBlock rejects duplicate code on the same floor', () async {
      await service.createBlock(StorageBlock(
        code: 'X1',
        name: 'Test Chamber',
        floor: 'Ground Floor',
        zone: 'Frozen',
        capacity: 100,
        currentUtilization: 10,
      ));
      await expectLater(
        service.createBlock(StorageBlock(
          code: 'X1',
          name: 'Duplicate',
          floor: 'Ground Floor',
          zone: 'Chill',
          capacity: 50,
        )),
        throwsArgumentError,
      );
      // Same code on a different floor is fine.
      final id = await service.createBlock(StorageBlock(
        code: 'X1',
        name: 'Upstairs twin',
        floor: 'Floor 1',
        zone: 'Chill',
        capacity: 50,
      ));
      expect(id, greaterThan(0));
    });

    test('findFreeGridPosition finds a cell that does not overlap', () async {
      await service.ensureDefaultLayout();
      final pos = await service.findFreeGridPosition(StorageMapService.groundFloor, 4, 2);
      // Ground floor default layout occupies rows 0-5 fully + dock row 6-7,
      // so a 4x2 block may legitimately have nowhere free.
      if (pos != null) {
        final blocks = await service.listBlocks(floor: StorageMapService.groundFloor);
        final overlaps = blocks.any((b) =>
            pos.x < b.gridX + b.gridW && pos.x + 4 > b.gridX && pos.y < b.gridY + b.gridH && pos.y + 2 > b.gridY);
        expect(overlaps, isFalse);
      }
      // A brand-new floor is completely free at the origin.
      final fresh = await service.findFreeGridPosition('Floor 9', 4, 3);
      expect(fresh, (x: 0, y: 0));
    });

    test('getBlockDetails aggregates locations, items and latest temperature', () async {
      final blockId = await service.createBlock(StorageBlock(
        code: 'T1',
        name: 'Detail Chamber',
        floor: 'Ground Floor',
        zone: 'Chill',
        tempMin: 0,
        tempMax: 4,
        capacity: 200,
        currentUtilization: 80,
        gridX: 0,
        gridY: 0,
        gridW: 4,
        gridH: 3,
      ));

      final locationId = await db.insert('storage_location', {
        'rack_id': 'R1',
        'shelf_id': 'S1',
        'bin_id': 'B1',
        'zone': 'Chill',
        'capacity': 50,
        'current_utilization': 20,
        'block_id': blockId,
      });
      await db.insert('inventory_item', {
        'sku': 'SKU-T1',
        'name': 'Test Apples',
        'category': 'Fruit',
        'quantity': 12,
        'unit': 'carton',
        'location_id': locationId,
        'status': 'IN_STOCK',
      });
      await db.insert('temperature_log', {
        'item_id': 1,
        'location_id': locationId,
        'temperature': 2.5,
        'humidity': 88,
        'timestamp': 1000,
        'sensor_id': 'SENSOR-1',
      });
      await db.insert('temperature_log', {
        'item_id': 1,
        'location_id': locationId,
        'temperature': 3.1,
        'humidity': 90,
        'timestamp': 2000,
        'sensor_id': 'SENSOR-1',
      });

      final details = await service.getBlockDetails(blockId);
      expect(details.block.code, 'T1');
      expect(details.locations.length, 1);
      expect(details.locations.first.displayName, 'R1-S1-B1');
      expect(details.items.length, 1);
      expect(details.totalItemQuantity, 12);
      expect(details.latestTemperature, 3.1);
      expect(details.latestHumidity, 90);
      expect(details.latestTemperatureAt, 2000);
    });

    test('assignLocationToBlock and deleteBlock unassigns its locations', () async {
      final blockId = await service.createBlock(StorageBlock(
        code: 'T2',
        name: 'Temp Chamber',
        floor: 'Ground Floor',
        zone: 'Ambient',
        capacity: 10,
      ));
      final locationId = await db.insert('storage_location', {
        'rack_id': 'R9',
        'shelf_id': 'S9',
        'bin_id': 'B9',
        'zone': 'Ambient',
        'capacity': 10,
        'current_utilization': 0,
      });

      await service.assignLocationToBlock(locationId, blockId);
      var details = await service.getBlockDetails(blockId);
      expect(details.locations.map((l) => l.id), contains(locationId));

      await service.deleteBlock(blockId);
      final rows = await db.query('storage_location', where: 'id = ?', whereArgs: [locationId]);
      expect(rows.first['block_id'], isNull, reason: 'location must survive block deletion unassigned');
      expect(await service.getBlock(blockId), isNull);
    });

    test('updateBlock persists changes', () async {
      final id = await service.createBlock(StorageBlock(
        code: 'T3',
        name: 'Before',
        floor: 'Floor 2',
        zone: 'Frozen',
        capacity: 100,
        currentUtilization: 10,
      ));
      final block = await service.getBlock(id);
      final updated = StorageBlock(
        id: block!.id,
        code: block.code,
        name: 'After',
        floor: block.floor,
        zone: block.zone,
        capacity: 120,
        currentUtilization: 40,
        gridX: block.gridX,
        gridY: block.gridY,
        gridW: block.gridW,
        gridH: block.gridH,
      );
      await service.updateBlock(updated);
      final saved = await service.getBlock(id);
      expect(saved!.name, 'After');
      expect(saved.capacity, 120);
      expect(saved.utilizationRatio, closeTo(40 / 120, 0.001));
    });
  });
}
