// Tests for the offline-first sync client: outbox capture via DB
// triggers, push payload, pull apply under the sync guard (no
// re-queue loop), and last-write-wins conflict handling.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'package:cold_storage_wms/services/sync_service.dart';
import 'helpers/test_db.dart';

void main() {
  group('SyncService', () {
    late Database db;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'sync_server_url': 'http://server.test',
        'sync_token': 'token-abc',
        'sync_device_id': 'dev-A',
        'sync_cursor': 0,
      });
      db = await createTestDatabase();
    });

    tearDown(() async {
      await db.close();
    });

    Future<int> addItem(String name, {int updatedAt = 1000}) {
      return db.insert('inventory_item', {
        'sku': 'SKU-$name',
        'name': name,
        'category': 'Fruit',
        'quantity': 10,
        'unit': 'carton',
        'status': 'IN_STOCK',
        'created_at': updatedAt,
        'updated_at': updatedAt,
      });
    }

    test('local inserts land in the outbox via triggers', () async {
      final itemId = await addItem('Apples');
      final service = SyncService(db, allowInMemory: true);
      expect(await service.pendingCount(), greaterThanOrEqualTo(1));
      final rows = await db.query('sync_outbox', where: 'entity = ?', whereArgs: ['inventory_item']);
      expect(rows.any((r) => r['entity_id'] == itemId && r['operation'] == 'I'), isTrue);
    });

    test('syncNow pushes queued changes and marks them synced', () async {
      final itemId = await addItem('Apples');
      dynamic capturedBody;
      final mock = MockClient((request) async {
        if (request.url.path == '/sync/push') {
          capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
          final changes = (capturedBody['changes'] as List).cast<Map<String, dynamic>>();
          return http.Response(
            jsonEncode({
              'results': [for (final c in changes) {'uuid': c['uuid'], 'accepted': true}],
              'seq': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(jsonEncode({'changes': [], 'nextCursor': 0}), 200, headers: {'content-type': 'application/json'});
      });
      final service = SyncService(db, httpClient: mock, allowInMemory: true);
      final result = await service.syncNow();
      expect(result.ok, isTrue);
      expect(result.pushed, greaterThanOrEqualTo(1));

      final changes = (capturedBody['changes'] as List).cast<Map<String, dynamic>>();
      final itemChange = changes.firstWhere((c) => c['entity'] == 'inventory_item' && c['entityId'] == itemId);
      expect(itemChange['deleted'], isFalse);
      expect((itemChange['data'] as Map)['name'], 'Apples');

      expect(await service.pendingCount(), 0, reason: 'pushed changes must be marked synced');
    });

    test('pull applies remote rows without re-queueing them (guard)', () async {
      final remoteRow = {
        'id': 777,
        'sku': 'SKU-REMOTE',
        'name': 'Remote Mangoes',
        'category': 'Fruit',
        'quantity': 42,
        'unit': 'carton',
        'status': 'IN_STOCK',
        'created_at': 5000,
        'updated_at': 5000,
      };
      final mock = MockClient((request) async {
        if (request.url.path == '/sync/pull') {
          return http.Response(
            jsonEncode({
              'changes': [
                {
                  'seq': 11,
                  'uuid': 'dev-B:3',
                  'entity': 'inventory_item',
                  'entityId': 777,
                  'operation': 'I',
                  'updatedAt': 5000,
                  'deleted': false,
                  'data': remoteRow,
                  'originDevice': 'dev-B',
                },
              ],
              'nextCursor': 11,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(jsonEncode({'results': [], 'seq': 0}), 200, headers: {'content-type': 'application/json'});
      });
      final service = SyncService(db, httpClient: mock, allowInMemory: true);
      final result = await service.syncNow();
      expect(result.ok, isTrue);
      expect(result.pulled, 1);

      final rows = await db.query('inventory_item', where: 'id = ?', whereArgs: [777]);
      expect(rows.single['name'], 'Remote Mangoes');
      expect(rows.single['quantity'], 42);

      // The whole point of the guard: applying the remote row must NOT
      // create a new outbox entry for it.
      final outbox = await db.query('sync_outbox', where: 'entity = ? AND entity_id = ?', whereArgs: ['inventory_item', 777]);
      expect(outbox, isEmpty);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('sync_cursor'), 11);
    });

    test('last-write-wins: older remote row does not overwrite newer local row', () async {
      final itemId = await addItem('Local Newer', updatedAt: 9000);
      final mock = MockClient((request) async {
        if (request.url.path == '/sync/pull') {
          return http.Response(
            jsonEncode({
              'changes': [
                {
                  'seq': 12,
                  'uuid': 'dev-B:9',
                  'entity': 'inventory_item',
                  'entityId': itemId,
                  'operation': 'U',
                  'updatedAt': 1000, // older than local 9000
                  'deleted': false,
                  'data': {
                    'id': itemId,
                    'sku': 'SKU-Old',
                    'name': 'Stale Remote Name',
                    'category': 'Fruit',
                    'quantity': 1,
                    'unit': 'carton',
                    'status': 'IN_STOCK',
                    'created_at': 1000,
                    'updated_at': 1000,
                  },
                  'originDevice': 'dev-B',
                },
              ],
              'nextCursor': 12,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(jsonEncode({'results': [], 'seq': 0}), 200, headers: {'content-type': 'application/json'});
      });
      final service = SyncService(db, httpClient: mock, allowInMemory: true);
      await service.syncNow();
      final rows = await db.query('inventory_item', where: 'id = ?', whereArgs: [itemId]);
      expect(rows.single['name'], 'Local Newer');
    });

    test('unconfigured sync is skipped, not an error', () async {
      SharedPreferences.setMockInitialValues({});
      final service = SyncService(db, allowInMemory: true);
      final result = await service.syncNow();
      expect(result.skipped, isTrue);
      expect(result.reason, contains('not configured'));
    });
  });

  group('SyncService id-collision handling', () {
    late Database db;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'sync_server_url': 'http://server.test',
        'sync_token': 'token-abc',
        'sync_device_id': 'dev-A',
        'sync_cursor': 0,
      });
      db = await createTestDatabase();
    });

    tearDown(() async {
      await db.close();
    });

    Future<int> addItem(String name, {int createdAt = 1000, int updatedAt = 1000}) {
      return db.insert('inventory_item', {
        'sku': 'SKU-$name',
        'name': name,
        'category': 'Fruit',
        'quantity': 10,
        'unit': 'carton',
        'status': 'IN_STOCK',
        'created_at': createdAt,
        'updated_at': updatedAt,
      });
    }

    MockClient mockPull(List<Map<String, dynamic>> changes, int nextCursor) {
      return MockClient((request) async {
        if (request.url.path == '/sync/pull') {
          return http.Response(
            jsonEncode({'changes': changes, 'nextCursor': nextCursor}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(jsonEncode({'results': [], 'seq': 0}), 200, headers: {'content-type': 'application/json'});
      });
    }

    test('colliding remote row is remapped to a new local id, local row survives', () async {
      // Local row created on dev-A with id N and created_at 1000.
      final localId = await addItem('Local Mangoes', createdAt: 1000, updatedAt: 1000);

      // dev-B independently created a *different* row that also got id N
      // on their device (created_at differs → collision, not the same row).
      final mock = mockPull([
        {
          'seq': 21,
          'uuid': 'dev-B:1',
          'entity': 'inventory_item',
          'entityId': localId,
          'remoteKey': 'dev-B:$localId',
          'operation': 'I',
          'updatedAt': 5000,
          'deleted': false,
          'data': {
            'id': localId,
            'sku': 'SKU-REMOTE',
            'name': 'Remote Bananas',
            'category': 'Fruit',
            'quantity': 99,
            'unit': 'carton',
            'status': 'IN_STOCK',
            'created_at': 2000,
            'updated_at': 5000,
          },
          'originDevice': 'dev-B',
        },
      ], 21);

      final service = SyncService(db, httpClient: mock, allowInMemory: true);
      final result = await service.syncNow();
      expect(result.ok, isTrue);
      expect(result.pulled, 1);

      // The local row must be untouched...
      final local = await db.query('inventory_item', where: 'id = ?', whereArgs: [localId]);
      expect(local.single['name'], 'Local Mangoes');

      // ...and the remote row must exist under a fresh local id.
      final all = await db.query('inventory_item', orderBy: 'id ASC');
      expect(all.length, 2);
      final remote = all.firstWhere((r) => r['name'] == 'Remote Bananas');
      expect(remote['id'], isNot(localId));

      // The mapping records the canonical key -> local id.
      final maps = await db.query('sync_id_map', where: 'entity = ? AND remote_key = ?', whereArgs: ['inventory_item', 'dev-B:$localId']);
      expect(maps.single['local_id'], remote['id']);

      // Applying the pulled row must not re-queue it in the outbox.
      final outbox = await db.query('sync_outbox', where: 'entity = ? AND synced = 0', whereArgs: ['inventory_item']);
      expect(outbox.any((r) => r['entity_id'] == remote['id']), isFalse);
    });

    test('mapped remote update applies to the remapped local row (LWW)', () async {
      final localId = await addItem('Local Kiwis', createdAt: 1000, updatedAt: 1000);
      // Pre-seed a mapping as if a previous pull had remapped it.
      await db.insert('sync_id_map', {'entity': 'inventory_item', 'remote_key': 'dev-B:$localId', 'local_id': localId});

      final mock = mockPull([
        {
          'seq': 22,
          'uuid': 'dev-B:2',
          'entity': 'inventory_item',
          'entityId': localId,
          'remoteKey': 'dev-B:$localId',
          'operation': 'U',
          'updatedAt': 6000,
          'deleted': false,
          'data': {
            'id': localId,
            'sku': 'SKU-Local-Kiwis',
            'name': 'Kiwis Updated Remotely',
            'category': 'Fruit',
            'quantity': 10,
            'unit': 'carton',
            'status': 'IN_STOCK',
            'created_at': 1000,
            'updated_at': 6000,
          },
          'originDevice': 'dev-B',
        },
      ], 22);

      final service = SyncService(db, httpClient: mock, allowInMemory: true);
      await service.syncNow();
      final rows = await db.query('inventory_item', where: 'id = ?', whereArgs: [localId]);
      expect(rows.single['name'], 'Kiwis Updated Remotely');
      expect(await db.query('inventory_item'), hasLength(1), reason: 'mapped update must not create a second row');
    });

    test('push sends the canonical remote key for remapped rows', () async {
      final localId = await addItem('Mapped Item', createdAt: 1000, updatedAt: 1000);
      await db.insert('sync_id_map', {'entity': 'inventory_item', 'remote_key': 'dev-B:$localId', 'local_id': localId});
      // Local edit queues an update for the remapped row.
      await db.update('inventory_item', {'name': 'Edited Locally', 'updated_at': 7000}, where: 'id = ?', whereArgs: [localId]);

      dynamic capturedBody;
      final mock = MockClient((request) async {
        if (request.url.path == '/sync/push') {
          capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
          final changes = (capturedBody['changes'] as List).cast<Map<String, dynamic>>();
          return http.Response(
            jsonEncode({'results': [for (final c in changes) {'uuid': c['uuid'], 'accepted': true}], 'seq': 1}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(jsonEncode({'changes': [], 'nextCursor': 0}), 200, headers: {'content-type': 'application/json'});
      });

      final service = SyncService(db, httpClient: mock, allowInMemory: true);
      await service.syncNow();
      final changes = (capturedBody['changes'] as List).cast<Map<String, dynamic>>();
      final itemChange = changes.firstWhere((c) => c['entity'] == 'inventory_item' && c['entityId'] == localId);
      expect(itemChange['remoteKey'], 'dev-B:$localId', reason: 'must push the canonical key, not a fresh dev-A key');
    });

    test('unmapped tombstone spares a colliding local row', () async {
      final localId = await addItem('Local Survives', createdAt: 1000, updatedAt: 1000);

      final mock = mockPull([
        {
          'seq': 23,
          'uuid': 'dev-B:3',
          'entity': 'inventory_item',
          'entityId': localId,
          'remoteKey': 'dev-B:$localId',
          'operation': 'D',
          'updatedAt': 5000,
          'deleted': true,
          'data': null,
          'originDevice': 'dev-B',
        },
      ], 23);

      final service = SyncService(db, httpClient: mock, allowInMemory: true);
      await service.syncNow();
      final rows = await db.query('inventory_item', where: 'id = ?', whereArgs: [localId]);
      expect(rows, hasLength(1), reason: 'a tombstone for a colliding (unmapped) id must not delete the local row');
    });

    test('users table is excluded from sync', () async {
      await db.insert('users', {'username': 'op1', 'password_hash': 'x', 'role': 'OPERATOR'});
      final rows = await db.query('sync_outbox', where: 'entity = ?', whereArgs: ['users']);
      expect(rows, isEmpty, reason: 'user rows (password hashes) must never be queued for sync');
    });
  });
}
