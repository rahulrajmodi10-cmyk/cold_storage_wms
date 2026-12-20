// Cold Storage WMS sync server.
//
// Offline-first clients (the Flutter app) push queued changes here and
// long-poll for other devices' changes. Storage is a single SQLite
// file. Auth: one admin username/password (env-configured) exchanges
// for a per-device token at POST /auth/login; every device can be
// logged in simultaneously and revoked individually.
//
// Run:  dart pub get && dart run bin/server.dart
// Env:  SYNC_PORT (8080), SYNC_DB (server.db),
//       SYNC_ADMIN_USER (admin), SYNC_ADMIN_PASSWORD (required — the old
//       default "admin123" only starts when SYNC_ALLOW_DEFAULT_PASSWORD=1)

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:sqlite3/sqlite3.dart';

final _port = int.tryParse(Platform.environment['SYNC_PORT'] ?? '') ?? 8080;
final _dbPath = Platform.environment['SYNC_DB'] ?? 'server.db';
final _adminUser = Platform.environment['SYNC_ADMIN_USER'] ?? 'admin';
final _adminPassword = Platform.environment['SYNC_ADMIN_PASSWORD'] ?? 'admin123';

late Database db;
final _waiters = <Completer<void>>[];

String _nowMs() => DateTime.now().millisecondsSinceEpoch.toString();

String _randomHex(int bytes) {
  final rnd = Random.secure();
  return List.generate(bytes, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

String _hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

Response _json(Object body, [int status = 200]) {
  return Response(status, body: jsonEncode(body), headers: {'content-type': 'application/json'});
}

Future<Map<String, dynamic>> _readJson(Request request) async {
  final text = await request.readAsString();
  if (text.isEmpty) return {};
  final decoded = jsonDecode(text);
  return decoded is Map<String, dynamic> ? decoded : {};
}

class _Device {
  final String deviceId;
  final String name;
  _Device(this.deviceId, this.name);
}

_Device? _authenticate(Request request) {
  final header = request.headers['authorization'] ?? '';
  if (!header.startsWith('Bearer ')) return null;
  final token = header.substring(7).trim();
  if (token.isEmpty) return null;
  final rows = db.select(
    'SELECT device_id, name FROM devices WHERE token_hash = ? AND revoked = 0',
    [_hashToken(token)],
  );
  if (rows.isEmpty) return null;
  final row = rows.first;
  db.execute('UPDATE devices SET last_seen_at = ? WHERE device_id = ?', [_nowMs(), row['device_id']]);
  return _Device(row['device_id'] as String, (row['name'] as String?) ?? '');
}

void _notifyWaiters() {
  final pending = List<Completer<void>>.from(_waiters);
  _waiters.clear();
  for (final c in pending) {
    if (!c.isCompleted) c.complete();
  }
}

Future<Response> _handleLogin(Request request) async {
  final body = await _readJson(request);
  final username = body['username'] as String?;
  final password = body['password'] as String?;
  if (username != _adminUser || password != _adminPassword) {
    return _json({'error': 'Invalid username or password'}, 401);
  }
  final deviceId = (body['deviceId'] as String?)?.trim().isNotEmpty == true
      ? (body['deviceId'] as String).trim()
      : 'dev-${_randomHex(6)}';
  final deviceName = (body['deviceName'] as String?)?.trim().isNotEmpty == true
      ? (body['deviceName'] as String).trim()
      : 'Device';
  final token = _randomHex(24);
  final now = _nowMs();
  db.execute(
    'INSERT INTO devices(device_id, name, token_hash, created_at, last_seen_at, revoked) '
    'VALUES (?, ?, ?, ?, ?, 0) '
    'ON CONFLICT(device_id) DO UPDATE SET name = excluded.name, token_hash = excluded.token_hash, '
    'last_seen_at = excluded.last_seen_at, revoked = 0',
    [deviceId, deviceName, _hashToken(token), now, now],
  );
  return _json({'token': token, 'deviceId': deviceId, 'name': deviceName});
}

Future<Response> _handlePush(Request request, _Device device) async {
  final body = await _readJson(request);
  final changes = (body['changes'] as List?) ?? const [];
  final results = <Map<String, dynamic>>[];
  final now = DateTime.now().millisecondsSinceEpoch;

  db.execute('BEGIN');
  try {
    for (final raw in changes) {
      final change = raw as Map<String, dynamic>;
      final uuid = change['uuid'] as String? ?? '';
      final entity = change['entity'] as String;
      final entityId = (change['entityId'] as num).toInt();
      // Canonical remote key: "originDevice:rowId" of the device that
      // created the row. Clients that remapped a colliding id locally
      // keep pushing the original key, so every device agrees on row
      // identity even when auto-increment ids collide across devices.
      final remoteKey = (change['remoteKey'] as String?)?.trim().isNotEmpty == true
          ? change['remoteKey'] as String
          : '${device.deviceId}:$entityId';
      final updatedAt = (change['updatedAt'] as num?)?.toInt() ?? now;
      final deleted = change['deleted'] == true;
      final dataJson = change['data'] == null ? null : jsonEncode(change['data']);

      final existing = db.select(
        'SELECT updated_at FROM synced_rows WHERE entity = ? AND remote_key = ?',
        [entity, remoteKey],
      );
      if (existing.isNotEmpty && updatedAt < (existing.first['updated_at'] as num).toInt()) {
        results.add({'uuid': uuid, 'accepted': false});
        continue;
      }
      db.execute(
        'INSERT INTO synced_rows(entity, remote_key, updated_at, deleted, data_json) VALUES (?, ?, ?, ?, ?) '
        'ON CONFLICT(entity, remote_key) DO UPDATE SET updated_at = excluded.updated_at, '
        'deleted = excluded.deleted, data_json = excluded.data_json',
        [entity, remoteKey, updatedAt, deleted ? 1 : 0, dataJson],
      );
      final seqRows = db.select("SELECT value FROM meta WHERE key = 'seq'");
      final seq = ((seqRows.first['value'] as num).toInt()) + 1;
      db.execute("UPDATE meta SET value = ? WHERE key = 'seq'", [seq]);
      db.execute(
        'INSERT INTO sync_log(seq, uuid, entity, entity_id, remote_key, operation, updated_at, deleted, data_json, origin_device, created_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          seq,
          uuid,
          entity,
          entityId,
          remoteKey,
          (change['operation'] as String?) ?? (deleted ? 'D' : 'U'),
          updatedAt,
          deleted ? 1 : 0,
          dataJson,
          device.deviceId,
          now,
        ],
      );
      results.add({'uuid': uuid, 'accepted': true});
    }
    db.execute('COMMIT');
  } catch (_) {
    try {
      db.execute('ROLLBACK');
    } catch (_) {}
    rethrow;
  }
  _notifyWaiters();
  final seqRows = db.select("SELECT value FROM meta WHERE key = 'seq'");
  return _json({'results': results, 'seq': (seqRows.first['value'] as num).toInt()});
}

Future<Response> _handlePull(Request request, _Device device) async {
  final since = int.tryParse(request.url.queryParameters['since'] ?? '') ?? 0;
  final timeoutSec = (int.tryParse(request.url.queryParameters['timeout'] ?? '') ?? 0).clamp(0, 30);

  List<Row> fetch() => db.select(
        'SELECT seq, uuid, entity, entity_id, remote_key, operation, updated_at, deleted, data_json, origin_device '
        'FROM sync_log WHERE seq > ? ORDER BY seq ASC LIMIT 500',
        [since],
      );

  var rows = fetch();
  if (rows.isEmpty && timeoutSec > 0) {
    final deadline = DateTime.now().add(Duration(seconds: timeoutSec));
    while (rows.isEmpty && DateTime.now().isBefore(deadline)) {
      final remaining = deadline.difference(DateTime.now());
      final waiter = Completer<void>();
      _waiters.add(waiter);
      await Future.any([waiter.future, Future<void>.delayed(remaining)]);
      _waiters.remove(waiter);
      rows = fetch();
    }
  }

  final changes = [
    for (final r in rows)
      {
        'seq': (r['seq'] as num).toInt(),
        'uuid': r['uuid'],
        'entity': r['entity'],
        'entityId': (r['entity_id'] as num).toInt(),
        'remoteKey': r['remote_key'] ?? '${r['origin_device']}:${r['entity_id']}',
        'operation': r['operation'],
        'updatedAt': (r['updated_at'] as num).toInt(),
        'deleted': (r['deleted'] as num).toInt() == 1,
        'data': r['data_json'] == null ? null : jsonDecode(r['data_json'] as String),
        'originDevice': r['origin_device'],
      },
  ];
  final nextCursor = rows.isEmpty ? since : (rows.last['seq'] as num).toInt();
  return _json({'changes': changes, 'nextCursor': nextCursor});
}

Future<Response> _handle(Request request) async {
  // Shelf presents the path relative to the server root (no leading
  // slash); normalize so route comparisons below are consistent.
  final rawPath = request.url.path;
  final path = rawPath.startsWith('/') ? rawPath : '/$rawPath';
  final method = request.method;

  if (path == '/health' && method == 'GET') {
    final devices = db.select('SELECT COUNT(*) AS c FROM devices WHERE revoked = 0');
    final seq = db.select("SELECT value FROM meta WHERE key = 'seq'");
    return _json({
      'ok': true,
      'devices': (devices.first['c'] as num).toInt(),
      'seq': (seq.first['value'] as num).toInt(),
    });
  }

  if (path == '/auth/login' && method == 'POST') {
    return _handleLogin(request);
  }

  final device = _authenticate(request);
  if (device == null) {
    return _json({'error': 'Unauthorized — login required'}, 401);
  }

  if (path == '/sync/push' && method == 'POST') return _handlePush(request, device);
  if (path == '/sync/pull' && method == 'GET') return _handlePull(request, device);

  if (path == '/devices' && method == 'GET') {
    final rows = db.select('SELECT device_id, name, created_at, last_seen_at FROM devices WHERE revoked = 0 ORDER BY last_seen_at DESC');
    return _json({
      'devices': [
        for (final r in rows)
          {
            'deviceId': r['device_id'],
            'name': r['name'],
            'createdAt': (r['created_at'] as num?)?.toInt(),
            'lastSeenAt': (r['last_seen_at'] as num?)?.toInt(),
          },
      ],
    });
  }

  if (path.startsWith('/devices/') && method == 'DELETE') {
    final id = Uri.decodeComponent(path.substring('/devices/'.length));
    db.execute('UPDATE devices SET revoked = 1 WHERE device_id = ?', [id]);
    return _json({'ok': true, 'deviceId': id});
  }

  return _json({'error': 'Not found: $method $path'}, 404);
}

void main() async {
  // Security: refuse to run with the well-known default password unless
  // the operator explicitly opts in. Set SYNC_ADMIN_PASSWORD to a strong
  // secret (or SYNC_ALLOW_DEFAULT_PASSWORD=1 for local experiments).
  if (_adminPassword == 'admin123' && Platform.environment['SYNC_ALLOW_DEFAULT_PASSWORD'] != '1') {
    stderr.writeln('ERROR: SYNC_ADMIN_PASSWORD is not set (refusing to start with the default "admin123").');
    stderr.writeln('Set a strong SYNC_ADMIN_PASSWORD, or SYNC_ALLOW_DEFAULT_PASSWORD=1 to override for local testing.');
    exit(1);
  }

  db = sqlite3.open(_dbPath);
  db.execute('''
    CREATE TABLE IF NOT EXISTS devices (
      device_id TEXT PRIMARY KEY,
      name TEXT,
      token_hash TEXT,
      created_at INTEGER,
      last_seen_at INTEGER,
      revoked INTEGER DEFAULT 0
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS synced_rows (
      entity TEXT,
      remote_key TEXT,
      updated_at INTEGER,
      deleted INTEGER DEFAULT 0,
      data_json TEXT,
      PRIMARY KEY (entity, remote_key)
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS sync_log (
      seq INTEGER PRIMARY KEY,
      uuid TEXT,
      entity TEXT,
      entity_id INTEGER,
      remote_key TEXT,
      operation TEXT,
      updated_at INTEGER,
      deleted INTEGER DEFAULT 0,
      data_json TEXT,
      origin_device TEXT,
      created_at INTEGER
    )
  ''');
  db.execute("CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value INTEGER)");
  db.execute("INSERT OR IGNORE INTO meta(key, value) VALUES('seq', 0)");

  // In-place migration for servers created before remote_key existed:
  // rebuild synced_rows keyed by (entity, remote_key) and add the column
  // to sync_log. Legacy rows keep their entity_id as the key fallback.
  final syncedCols = db.select('PRAGMA table_info(synced_rows)');
  if (syncedCols.any((c) => c['name'] == 'entity_id')) {
    db.execute('''
      CREATE TABLE synced_rows_v2 (
        entity TEXT,
        remote_key TEXT,
        updated_at INTEGER,
        deleted INTEGER DEFAULT 0,
        data_json TEXT,
        PRIMARY KEY (entity, remote_key)
      )
    ''');
    db.execute('''
      INSERT INTO synced_rows_v2(entity, remote_key, updated_at, deleted, data_json)
      SELECT entity, 'legacy:' || CAST(entity_id AS TEXT), updated_at, deleted, data_json FROM synced_rows
    ''');
    db.execute('DROP TABLE synced_rows');
    db.execute('ALTER TABLE synced_rows_v2 RENAME TO synced_rows');
    stdout.writeln('Migrated synced_rows to remote_key schema.');
  }
  final logCols = db.select('PRAGMA table_info(sync_log)');
  if (!logCols.any((c) => c['name'] == 'remote_key')) {
    db.execute('ALTER TABLE sync_log ADD COLUMN remote_key TEXT');
    db.execute("UPDATE sync_log SET remote_key = origin_device || ':' || CAST(entity_id AS TEXT) WHERE remote_key IS NULL");
    stdout.writeln('Migrated sync_log to remote_key schema.');
  }

  final handler = const Pipeline().addMiddleware(logRequests()).addHandler(_handle);
  final server = await shelf_io.serve(handler, InternetAddress.anyIPv4, _port);
  stdout.writeln('Cold Storage WMS sync server listening on port ${server.port}');
  stdout.writeln('Database: $_dbPath');
  stdout.writeln('Health check: http://<this-pc-ip>:$_port/health');
  if (_adminPassword == 'admin123') {
    stdout.writeln('WARNING: running with the default password (explicit opt-in) — do not expose this server.');
  }
}
