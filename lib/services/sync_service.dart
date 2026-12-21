// lib/services/sync_service.dart
//
// Offline-first multi-device sync client.
//
// The local SQLite database is always the working copy (full offline
// operation). DB triggers (Migration 009) record every change into
// `sync_outbox`; this service pushes queued changes to the sync
// server (see server/) and long-polls for other devices' changes,
// applying them last-write-wins by each row's `updated_at`. Remote
// applies run under the sync_guard flag so they never re-enter the
// outbox. Multiple devices can be logged in at once — each device
// gets its own token from the server login endpoint.

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

class SyncStatus {
  final bool online;
  final bool syncing;
  final int pending;
  final int pulled;
  final DateTime? lastSyncAt;
  final String? message;

  const SyncStatus({
    this.online = false,
    this.syncing = false,
    this.pending = 0,
    this.pulled = 0,
    this.lastSyncAt,
    this.message,
  });
}

class SyncResult {
  final bool ok;
  final bool skipped;
  final String? reason;
  final int pushed;
  final int pulled;
  final int pending;

  const SyncResult({
    this.ok = false,
    this.skipped = false,
    this.reason,
    this.pushed = 0,
    this.pulled = 0,
    this.pending = 0,
  });
}

class SyncService {
  final Database db;
  final http.Client _http;
  final bool allowInMemory;

  SyncService(this.db, {http.Client? httpClient, this.allowInMemory = false})
      : _http = httpClient ?? http.Client();

  static const String keyServerUrl = 'sync_server_url';
  static const String keyToken = 'sync_token';
  static const String keyUsername = 'sync_username';

  /// Hosted sync backend (Neon Functions + Postgres). The URL is
  /// pre-filled on every device, so multi-device login only needs the
  /// server username/password in Settings → Multi-device sync.
  static const String defaultServerUrl =
      'https://br-shy-water-bn3ez0pw-sync.compute.c-10.us-east-2.aws.neon.tech';
  static const String keyDeviceId = 'sync_device_id';
  static const String keyDeviceName = 'sync_device_name';
  static const String keyCursor = 'sync_cursor';
  static const String keyLastSync = 'sync_last_at';
  static const String keyAutoSync = 'sync_auto';

  /// Tables never synced (mirrors Migration 009 exclusions; `users` was
  /// added by Migration 010 so password hashes and face embeddings never
  /// leave the device).
  static const Set<String> excludedTables = {
    'sync_outbox',
    'sync_guard',
    'sync_id_map',
    'otps',
    'settings',
    'users',
    'sqlite_sequence',
  };

  final StreamController<SyncStatus> _statusCtrl = StreamController<SyncStatus>.broadcast();
  Stream<SyncStatus> get statusStream => _statusCtrl.stream;

  bool _syncing = false;
  bool _autoRunning = false;
  int _autoGeneration = 0;
  final Map<String, Set<String>> _columnCache = {};

  void _emit(SyncStatus status) {
    if (!_statusCtrl.isClosed) _statusCtrl.add(status);
  }

  Future<SharedPreferences> get _prefs async => SharedPreferences.getInstance();

  String _randomHex(int bytes) {
    final rnd = Random.secure();
    return List.generate(bytes, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  Future<String> deviceId() async {
    final prefs = await _prefs;
    var id = prefs.getString(keyDeviceId);
    if (id == null || id.isEmpty) {
      id = 'dev-${_randomHex(6)}';
      await prefs.setString(keyDeviceId, id);
    }
    return id;
  }

  Future<bool> get isConfigured async {
    final prefs = await _prefs;
    final base = (prefs.getString(keyServerUrl) ?? '').trim();
    return (base.isNotEmpty || defaultServerUrl.isNotEmpty) &&
        (prefs.getString(keyToken) ?? '').isNotEmpty;
  }

  /// Server URL to use: the user-configured value, else the hosted backend.
  Future<String> _baseUrl() async {
    final prefs = await _prefs;
    final stored = (prefs.getString(keyServerUrl) ?? '').trim();
    return stored.isNotEmpty ? stored : defaultServerUrl;
  }

  Future<int> pendingCount() async {
    try {
      final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM sync_outbox WHERE synced = 0');
      return (rows.first['c'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<DateTime?> lastSyncAt() async {
    final prefs = await _prefs;
    final ms = prefs.getInt(keyLastSync);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<SyncStatus> currentStatus({String? message, int pulled = 0, bool syncing = false}) async {
    return SyncStatus(
      online: await isConfigured,
      syncing: syncing,
      pending: await pendingCount(),
      pulled: pulled,
      lastSyncAt: await lastSyncAt(),
      message: message,
    );
  }

  void _normalizeUrl(SharedPreferences prefs, String url) {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    prefs.setString(keyServerUrl, u);
  }

  /// Logs this device in to the sync server and stores the device
  /// token. Throws with the server/transport error message on failure.
  Future<void> login({
    required String serverUrl,
    required String username,
    required String password,
    String? deviceName,
  }) async {
    final prefs = await _prefs;
    var base = serverUrl.trim();
    if (base.isEmpty) {
      base = (prefs.getString(keyServerUrl) ?? '').trim();
    }
    if (base.isEmpty) base = defaultServerUrl;
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final id = await deviceId();
    final name = (deviceName != null && deviceName.trim().isNotEmpty) ? deviceName.trim() : 'Device';
    final response = await _http
        .post(
          Uri.parse('$base/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'username': username, 'password': password, 'deviceName': name, 'deviceId': id}),
        )
        .timeout(const Duration(seconds: 45));
    if (response.statusCode != 200) {
      String msg = 'Server login failed (${response.statusCode})';
      try {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        msg = (body['error'] as String?) ?? msg;
      } catch (_) {}
      throw Exception(msg);
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final token = body['token'] as String?;
    if (token == null || token.isEmpty) throw Exception('Server did not return a token');
    _normalizeUrl(prefs, base);
    await prefs.setString(keyToken, token);
    await prefs.setString(keyUsername, username.trim());
    await prefs.setString(keyDeviceName, name);
    await prefs.setString(keyDeviceId, (body['deviceId'] as String?) ?? id);
    _emit(await currentStatus(message: 'Logged in to sync server'));
    // Kick off the live long-poll loop immediately after login.
    unawaited(startAutoSync());
  }

  // -------------------------------------------------------------------------
  // Row (de)serialization helpers (BLOB columns as base64 markers)
  // -------------------------------------------------------------------------

  static Object? _encodeValue(Object? v) {
    if (v is Uint8List) return {'__blob_b64': base64Encode(v)};
    return v;
  }

  static Map<String, Object?> _encodeRow(Map<String, Object?> row) =>
      row.map((k, v) => MapEntry(k, _encodeValue(v)));

  static Object? _decodeValue(Object? v) {
    if (v is Map && v.length == 1 && v.containsKey('__blob_b64')) {
      return Uint8List.fromList(base64Decode(v['__blob_b64'] as String));
    }
    return v;
  }

  static Map<String, Object?> _decodeRow(Map<String, dynamic> row) =>
      row.map((k, v) => MapEntry(k, _decodeValue(v)));

  Future<Set<String>> _columnsOf(DatabaseExecutor exec, String table) async {
    if (_columnCache.containsKey(table)) return _columnCache[table]!;
    // NOTE: must use the transaction executor while applying a pull
    // batch — querying `db` inside an open transaction deadlocks
    // sqflite's single connection.
    final rows = await exec.rawQuery('PRAGMA table_info($table)');
    final cols = rows.map((r) => r['name'] as String).toSet();
    _columnCache[table] = cols;
    return cols;
  }

  Future<Map<String, Object?>?> _readRow(String table, int id) async {
    final rows = await db.query(table, where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  // -------------------------------------------------------------------------
  // Canonical remote keys (multi-device id collision handling)
  //
  // Integer auto-increment ids collide across devices: two phones can
  // each create "inventory_item id=7" with different content. Every
  // change therefore carries a canonical `remoteKey` ("originDevice:rowId")
  // and a local `sync_id_map` remembers which local row belongs to which
  // remote key. When a pulled row's id is already taken by a *different*
  // local record (different created_at), the remote row is inserted under
  // a fresh local id instead of overwriting anything.
  // -------------------------------------------------------------------------

  /// Canonical remote key for a local row: the mapped key if this row
  /// originated remotely (and was remapped locally), else "me:localId".
  Future<String> _remoteKeyFor(String entity, int localId, String myDeviceId) async {
    try {
      final rows = await db.query(
        'sync_id_map',
        columns: ['remote_key'],
        where: 'entity = ? AND local_id = ?',
        whereArgs: [entity, localId],
        limit: 1,
      );
      if (rows.isNotEmpty) return rows.first['remote_key'] as String;
    } catch (_) {
      // Table missing (legacy db without Migration 010): fall through.
    }
    return '$myDeviceId:$localId';
  }

  Future<int?> _mappedLocalId(DatabaseExecutor exec, String entity, String remoteKey) async {
    try {
      final rows = await exec.query(
        'sync_id_map',
        columns: ['local_id'],
        where: 'entity = ? AND remote_key = ?',
        whereArgs: [entity, remoteKey],
        limit: 1,
      );
      if (rows.isNotEmpty) return (rows.first['local_id'] as num).toInt();
    } catch (_) {}
    return null;
  }

  Future<void> _saveMapping(Transaction txn, String entity, String remoteKey, int localId) async {
    await txn.insert(
      'sync_id_map',
      {'entity': entity, 'remote_key': remoteKey, 'local_id': localId},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // -------------------------------------------------------------------------
  // Push / pull
  // -------------------------------------------------------------------------

  Future<int> _push(String base, String token, String myDeviceId) async {
    final pending = await db.query(
      'sync_outbox',
      where: 'synced = 0',
      orderBy: 'id ASC',
      limit: 500,
    );
    if (pending.isEmpty) return 0;

    final changes = <Map<String, dynamic>>[];
    final outboxIdByUuid = <String, int>{};
    for (final row in pending) {
      final entity = row['entity'] as String;
      final entityId = (row['entity_id'] as num).toInt();
      final operation = row['operation'] as String;
      final outboxId = (row['id'] as num).toInt();
      final changedAt = (row['changed_at'] as num?)?.toInt() ?? 0;
      if (excludedTables.contains(entity)) continue;

      final uuid = '$myDeviceId:$outboxId';
      outboxIdByUuid[uuid] = outboxId;
      // Canonical remote key: keeps the identity of rows that were
      // created on another device and remapped to a local id here.
      final remoteKey = await _remoteKeyFor(entity, entityId, myDeviceId);
      if (operation == 'D') {
        changes.add({
          'uuid': uuid,
          'entity': entity,
          'entityId': entityId,
          'remoteKey': remoteKey,
          'operation': operation,
          'updatedAt': changedAt,
          'deleted': true,
          'data': null,
        });
      } else {
        final current = await _readRow(entity, entityId);
        if (current == null) {
          // Row deleted after the change was queued: send a tombstone.
          changes.add({
            'uuid': uuid,
            'entity': entity,
            'entityId': entityId,
            'remoteKey': remoteKey,
            'operation': 'D',
            'updatedAt': changedAt,
            'deleted': true,
            'data': null,
          });
        } else {
          final updatedAt = (current['updated_at'] as num?)?.toInt() ?? changedAt;
          changes.add({
            'uuid': uuid,
            'entity': entity,
            'entityId': entityId,
            'remoteKey': remoteKey,
            'operation': operation,
            'updatedAt': updatedAt,
            'deleted': false,
            'data': _encodeRow(current),
          });
        }
      }
    }
    if (changes.isEmpty) return 0;

    final response = await _http
        .post(
          Uri.parse('$base/sync/push'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
          body: jsonEncode({'deviceId': myDeviceId, 'changes': changes}),
        )
        .timeout(const Duration(seconds: 45));
    if (response.statusCode != 200) {
      throw Exception('Push failed (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final results = (body['results'] as List?) ?? const [];
    final acceptedIds = <int>[];
    for (final r in results) {
      final uuid = (r as Map<String, dynamic>)['uuid'] as String?;
      final outboxId = uuid == null ? null : outboxIdByUuid[uuid];
      if (outboxId != null) acceptedIds.add(outboxId);
    }
    if (acceptedIds.isNotEmpty) {
      final placeholders = List.filled(acceptedIds.length, '?').join(',');
      await db.rawUpdate('UPDATE sync_outbox SET synced = 1 WHERE id IN ($placeholders)', acceptedIds);
    }
    // Prune acknowledged queue entries older than 7 days.
    final cutoff = DateTime.now().millisecondsSinceEpoch - const Duration(days: 7).inMilliseconds;
    await db.rawDelete('DELETE FROM sync_outbox WHERE synced = 1 AND changed_at < ?', [cutoff]);
    return changes.length;
  }

  Future<int> _pull(String base, String token, String myDeviceId, {required bool longPoll}) async {
    final prefs = await _prefs;
    var cursor = prefs.getInt(keyCursor) ?? 0;
    var applied = 0;

    for (var round = 0; round < 5; round++) {
      final timeoutSec = longPoll && round == 0 ? 15 : 0;
      final uri = Uri.parse('$base/sync/pull').replace(queryParameters: {
        'since': '$cursor',
        'timeout': '$timeoutSec',
      });
      final response = await _http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(Duration(seconds: timeoutSec + 45));
      if (response.statusCode != 200) {
        throw Exception('Pull failed (${response.statusCode})');
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final changes = (body['changes'] as List?) ?? const [];
      final nextCursor = (body['nextCursor'] as num?)?.toInt() ?? cursor;
      if (changes.isEmpty) {
        cursor = nextCursor;
        break;
      }

      await db.transaction((txn) async {
        await txn.rawUpdate('UPDATE sync_guard SET suppressed = 1 WHERE id = 1');
        try {
          for (final raw in changes) {
            cursor = ((raw as Map<String, dynamic>)['seq'] as num).toInt();
            final origin = raw['originDevice'] as String?;
            if (origin == myDeviceId) continue; // our own change echoed back
            final entity = raw['entity'] as String;
            if (excludedTables.contains(entity)) continue;
            final entityId = (raw['entityId'] as num).toInt();
            final updatedAt = (raw['updatedAt'] as num?)?.toInt() ?? 0;
            final deleted = raw['deleted'] == true;
            final remoteKey = (raw['remoteKey'] as String?)?.trim().isNotEmpty == true
                ? raw['remoteKey'] as String
                : '$origin:$entityId';

            // Resolve the canonical remote key to a local row id.
            final mappedId = await _mappedLocalId(txn, entity, remoteKey);

            if (deleted) {
              if (mappedId != null) {
                await txn.delete(entity, where: 'id = ?', whereArgs: [mappedId]);
                await txn.delete('sync_id_map', where: 'entity = ? AND remote_key = ?', whereArgs: [entity, remoteKey]);
                applied++;
              }
              // Unmapped tombstones are ignored on purpose: a tombstone
              // carries no created_at, so there is no way to prove the
              // local row with this id is the deleted record — it may be
              // an independently created row whose id merely collides.
              // (Rows this device actually received always have a
              // mapping, so genuine deletions still apply above.)
              continue;
            }

            final data = raw['data'] as Map<String, dynamic>;
            final decoded = _decodeRow(data);
            final cols = await _columnsOf(txn, entity);
            final filtered = <String, Object?>{
              for (final e in decoded.entries)
                if (cols.contains(e.key)) e.key: e.value,
            };

            if (mappedId != null) {
              // Known remote row: last-write-wins onto the mapped local id.
              final local = await txn.query(entity, where: 'id = ?', whereArgs: [mappedId], limit: 1);
              if (local.isEmpty) {
                // Mapped row was deleted locally: re-create it.
                filtered['id'] = mappedId;
                try {
                  await txn.insert(entity, filtered, conflictAlgorithm: ConflictAlgorithm.replace);
                  applied++;
                } catch (_) {
                  // Business-key clash with another local row: skip rather
                  // than wedge the whole pull batch.
                }
                continue;
              }
              final localUpdated = (local.first['updated_at'] as num?)?.toInt();
              if (localUpdated != null && updatedAt < localUpdated) continue;
              filtered['id'] = mappedId;
              try {
                await txn.insert(entity, filtered, conflictAlgorithm: ConflictAlgorithm.replace);
                applied++;
              } catch (_) {}
              continue;
            }

            final local = await txn.query(entity, where: 'id = ?', whereArgs: [entityId], limit: 1);
            if (local.isEmpty) {
              // Unknown row: take it under its remote id. REPLACE resolves
              // any business-key clash (e.g. same SKU on two devices) in
              // favour of the newer remote row instead of wedging the pull.
              filtered['id'] = entityId;
              try {
                await txn.insert(entity, filtered, conflictAlgorithm: ConflictAlgorithm.replace);
                await _saveMapping(txn, entity, remoteKey, entityId);
                applied++;
              } catch (_) {}
              continue;
            }

            // A local row already uses this id: same record or collision?
            final localUpdated = (local.first['updated_at'] as num?)?.toInt();
            if (localUpdated != null && updatedAt < localUpdated) continue; // LWW
            final localCreated = (local.first['created_at'] as num?)?.toInt();
            final remoteCreated = (data['created_at'] as num?)?.toInt();
            final sameRecord = localCreated == null || remoteCreated == null || localCreated == remoteCreated;
            if (sameRecord) {
              filtered['id'] = entityId;
              try {
                await txn.insert(entity, filtered, conflictAlgorithm: ConflictAlgorithm.replace);
                await _saveMapping(txn, entity, remoteKey, entityId);
                applied++;
              } catch (_) {}
            } else {
              // ID collision: two devices created different rows with the
              // same integer id. Keep both — insert the remote row under a
              // fresh local id and remember the mapping so future updates
              // still resolve to this row.
              filtered.remove('id');
              try {
                final newId = await txn.insert(entity, filtered);
                await _saveMapping(txn, entity, remoteKey, newId);
                applied++;
              } catch (_) {
                // Business-key clash (same SKU/name on both devices): the
                // rows are logically the same record — apply last-write-wins
                // onto the existing id instead of dropping the change.
                try {
                  filtered['id'] = entityId;
                  await txn.insert(entity, filtered, conflictAlgorithm: ConflictAlgorithm.replace);
                  await _saveMapping(txn, entity, remoteKey, entityId);
                  applied++;
                } catch (_) {}
              }
            }
          }
        } finally {
          await txn.rawUpdate('UPDATE sync_guard SET suppressed = 0 WHERE id = 1');
        }
      });
      await prefs.setInt(keyCursor, nextCursor);
      cursor = nextCursor;
      if (changes.length < 500) break;
    }
    await prefs.setInt(keyCursor, cursor);
    return applied;
  }

  /// One push+pull cycle. Returns quickly with `skipped` when sync is
  /// not configured or this is a limited-mode in-memory database;
  /// throws nothing — offline/transport failures come back as
  /// `ok: false` with the pending count so callers can show queued state.
  Future<SyncResult> syncNow({bool longPoll = false}) async {
    if (_syncing) {
      return SyncResult(skipped: true, reason: 'Sync already in progress', pending: await pendingCount());
    }
    _syncing = true;
    _emit(await currentStatus(syncing: true, message: 'Syncing…'));
    try {
      if (!allowInMemory) {
        final dbList = await db.rawQuery('PRAGMA database_list');
        final file = dbList.isEmpty ? null : dbList.first['file'] as String?;
        if (file == null || file.isEmpty) {
          _emit(await currentStatus(message: 'Limited mode — sync disabled'));
          return SyncResult(skipped: true, reason: 'Limited mode (in-memory database)', pending: await pendingCount());
        }
      }
      final prefs = await _prefs;
      final base = await _baseUrl();
      final token = prefs.getString(keyToken) ?? '';
      if (base.isEmpty || token.isEmpty) {
        _emit(await currentStatus(message: 'Sync not configured'));
        return SyncResult(skipped: true, reason: 'Sync not configured', pending: await pendingCount());
      }
      final myDeviceId = await deviceId();
      final pushed = await _push(base, token, myDeviceId);
      final pulled = await _pull(base, token, myDeviceId, longPoll: longPoll);
      final now = DateTime.now();
      await prefs.setInt(keyLastSync, now.millisecondsSinceEpoch);
      final pending = await pendingCount();
      _emit(SyncStatus(online: true, pending: pending, pulled: pulled, lastSyncAt: now, message: 'Synced'));
      return SyncResult(ok: true, pushed: pushed, pulled: pulled, pending: pending);
    } catch (e) {
      final pending = await pendingCount();
      _emit(SyncStatus(online: false, pending: pending, message: 'Offline — $pending change(s) queued'));
      return SyncResult(ok: false, reason: '$e', pending: pending);
    } finally {
      _syncing = false;
    }
  }

  /// Starts the live background sync loop when configured. Keeps a
  /// long-poll `/sync/pull` open continuously: another device's change
  /// arrives within about a second (realtime shared data). Offline
  /// failures back off to 5-second retries.
  /// Safe to call repeatedly; reads the `sync_auto` preference.
  Future<void> startAutoSync() async {
    if (_autoRunning) return;
    final prefs = await _prefs;
    if (!(prefs.getBool(keyAutoSync) ?? true)) return;
    if (!await isConfigured) return;
    _autoRunning = true;
    final generation = ++_autoGeneration;
    unawaited(_autoLoop(generation));
  }

  Future<void> _autoLoop(int generation) async {
    while (_autoRunning && generation == _autoGeneration) {
      final result = await syncNow(longPoll: true);
      if (!_autoRunning || generation != _autoGeneration) break;
      await Future<void>.delayed(
        result.ok
            ? const Duration(milliseconds: 300)
            : const Duration(seconds: 5),
      );
    }
  }

  void stopAutoSync() {
    _autoRunning = false;
    _autoGeneration++;
  }

  Future<void> setAutoSync(bool enabled) async {
    final prefs = await _prefs;
    await prefs.setBool(keyAutoSync, enabled);
    if (enabled) {
      await startAutoSync();
    } else {
      stopAutoSync();
    }
  }

  void dispose() {
    stopAutoSync();
    _statusCtrl.close();
  }
}
