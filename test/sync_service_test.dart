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
}
