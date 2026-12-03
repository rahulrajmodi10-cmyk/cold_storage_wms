// test/logistics_service_test.dart

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';
import 'helpers/test_db.dart';
import 'package:cold_storage_wms/services/logistics_service.dart';
import 'package:cold_storage_wms/models/logistics_models.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Database db;
  late LogisticsService service;

  setUp(() async {
    db = await createTestDatabase();
    service = LogisticsService(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('Transportation', () {
    group('Carriers', () {
      test('create carrier', () async {
        final carrier = Carrier(name: 'Test Carrier');
        final id = await service.createCarrier(carrier);

        expect(id, greaterThan(0));

        final retrieved = await service.getCarrier(id);
        expect(retrieved, isNotNull);
        expect(retrieved!.name, 'Test Carrier');
      });

      test('get carriers', () async {
        await service.createCarrier(Carrier(name: 'Carrier A'));
        await service.createCarrier(Carrier(name: 'Carrier B'));

        final carriers = await service.getCarriers();

        expect(carriers.length, 2);
      });

      test('update carrier', () async {
        final carrier = Carrier(name: 'Original Name');
        final id = await service.createCarrier(carrier);

        final updated = Carrier(id: id, name: 'Updated Name');
        await service.updateCarrier(updated);

        final retrieved = await service.getCarrier(id);
        expect(retrieved!.name, 'Updated Name');
      });
    });

    group('Vehicles', () {
      test('create vehicle', () async {
        final vehicle = Vehicle(registrationNumber: 'TRUCK-001');
        final id = await service.createVehicle(vehicle);

        expect(id, greaterThan(0));

        final retrieved = await service.getVehicle(id);
        expect(retrieved, isNotNull);
        expect(retrieved!.registrationNumber, 'TRUCK-001');
        expect(retrieved.status, 'AVAILABLE');
      });

      test('get vehicles by status', () async {
        await service.createVehicle(Vehicle(registrationNumber: 'TRUCK-001', status: 'AVAILABLE'));
        await service.createVehicle(Vehicle(registrationNumber: 'TRUCK-002', status: 'MAINTENANCE'));

        final available = await service.getVehicles(status: 'AVAILABLE');

        expect(available.length, 1);
        expect(available.first.registrationNumber, 'TRUCK-001');
      });

      test('update vehicle status', () async {
        final vehicle = Vehicle(registrationNumber: 'TRUCK-001');
        final id = await service.createVehicle(vehicle);

        await service.updateVehicleStatus(id, 'MAINTENANCE');

        final retrieved = await service.getVehicle(id);
        expect(retrieved!.status, 'MAINTENANCE');
      });
    });

    group('Routes', () {
      test('create route', () async {
        final route = Route(code: 'R001', name: 'Test Route', origin: 'Zone A', destination: 'Zone B');
        final id = await service.createRoute(route);

        expect(id, greaterThan(0));

        final retrieved = await service.getRoute(id);
        expect(retrieved, isNotNull);
        expect(retrieved!.code, 'R001');
      });

      test('get routes', () async {
        await service.createRoute(Route(code: 'R001', name: 'Route A', origin: 'A', destination: 'B'));
        await service.createRoute(Route(code: 'R002', name: 'Route B', origin: 'B', destination: 'C'));

        final routes = await service.getRoutes();

        expect(routes.length, 2);
      });
    });

    group('Shipment Creation', () {
      test('create shipment', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final shipment = Shipment(
          shipmentNumber: 'SHP001',
          shipmentDate: now,
          originAddress: ' Warehouse A',
          destinationAddress: ' Warehouse B',
        );
        final id = await service.createShipment(shipment);

        expect(id, greaterThan(0));

        final retrieved = await service.getShipment(id);
        expect(retrieved, isNotNull);
        expect(retrieved!.shipmentNumber, 'SHP001');
        expect(retrieved.status, 'PLANNED');
      });

      test('get shipment by number', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await service.createShipment(Shipment(
          shipmentNumber: 'SHP001',
          shipmentDate: now,
        ));

        final retrieved = await service.getShipmentByNumber('SHP001');

        expect(retrieved, isNotNull);
        expect(retrieved!.shipmentNumber, 'SHP001');
      });
    });

    group('Shipment Items', () {
      test('add shipment item', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final shipmentId = await service.createShipment(Shipment(
          shipmentNumber: 'SHP001',
          shipmentDate: now,
        ));

        final itemId = await service.addShipmentItem(ShipmentItem(
          shipmentId: shipmentId,
          description: 'Test Item',
          quantity: 100,
        ));

        expect(itemId, greaterThan(0));

        final items = await service.getShipmentItems(shipmentId);
        expect(items.length, 1);
        expect(items.first.description, 'Test Item');
      });
    });

    group('Tracking', () {
      test('add tracking point', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final shipmentId = await service.createShipment(Shipment(
          shipmentNumber: 'SHP001',
          shipmentDate: now,
        ));

        final trackingId = await service.addTrackingPoint(ShipmentTracking(
          shipmentId: shipmentId,
          latitude: 12.9716,
          longitude: 77.5946,
          status: 'IN_TRANSIT',
          timestamp: now,
        ));

        expect(trackingId, greaterThan(0));

        final tracking = await service.getLatestTracking(shipmentId);
        expect(tracking, isNotNull);
        expect(tracking!.latitude, 12.9716);
      });
    });

    group('Shipment Status Updates', () {
      test('update shipment status', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final shipment = Shipment(
          shipmentNumber: 'SHP001',
          shipmentDate: now,
        );
        final id = await service.createShipment(shipment);

        final updatedId = await service.updateShipmentStatus(id, 'IN_TRANSIT', timestamp: now);

        expect(updatedId, id);

        final retrieved = await service.getShipment(id);
        expect(retrieved!.status, 'IN_TRANSIT');
      });
    });

    group('Analytics', () {
      test('get shipment summary', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await service.createShipment(Shipment(
          shipmentNumber: 'SHP001',
          shipmentDate: now,
          status: 'DELIVERED',
        ));
        await service.createShipment(Shipment(
          shipmentNumber: 'SHP002',
          shipmentDate: now,
          status: 'IN_TRANSIT',
        ));

        final summary = await service.getShipmentSummary(now - 86400000, now + 86400000);

        expect(summary, isNotNull);
        expect(summary['total_shipments'], 2);
      });

      test('get carrier performance', () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await service.createShipment(Shipment(
          shipmentNumber: 'SHP001',
          shipmentDate: now,
          status: 'DELIVERED',
        ));

        final performance = await service.getCarrierPerformance(now - 86400000, now + 86400000);

        expect(performance, isA<List<Map<String, dynamic>>>());
      });
    });
  });
}