// Cold Storage WMS sync server (Neon Function, Postgres-backed).
//
// Implements the same HTTP contract as server/bin/server.dart:
//   GET    /health
//   POST   /auth/login      {username, password, deviceId?, deviceName?}
//   POST   /sync/push       {deviceId, changes:[...]}   (Bearer token)
//   GET    /sync/pull?since=<seq>&timeout=<sec>         (Bearer token, long-poll)
//   GET    /devices                                     (Bearer token)
//   DELETE /devices/<deviceId>                          (Bearer token)
//
// Last-write-wins by updatedAt; every accepted change appends to sync_log
// with a monotonic sequence so clients pull incrementally.

import { createHash, randomBytes, timingSafeEqual } from "node:crypto";
import pg from "pg";
import { attachDatabasePool } from "@neon/functions";

const { Pool } = pg;

const pool = new Pool({ connectionString: process.env.DATABASE_URL, max: 5 });
attachDatabasePool(pool);

const ADMIN_USER = process.env.SYNC_ADMIN_USER || "admin";
const ADMIN_PASSWORD = process.env.SYNC_ADMIN_PASSWORD || "";

let schemaReady: Promise<void> | null = null;

function ensureSchema(): Promise<void> {
  if (!schemaReady) {
    schemaReady = (async () => {
      await pool.query(`
        CREATE TABLE IF NOT EXISTS sync_devices (
          device_id TEXT PRIMARY KEY,
          name TEXT,
          token_hash TEXT,
          created_at BIGINT,
          last_seen_at BIGINT,
          revoked INTEGER DEFAULT 0
        )`);
      await pool.query(`
        CREATE TABLE IF NOT EXISTS synced_rows (
          entity TEXT NOT NULL,
          remote_key TEXT NOT NULL,
          updated_at BIGINT NOT NULL,
          deleted INTEGER DEFAULT 0,
          data_json TEXT,
          PRIMARY KEY (entity, remote_key)
        )`);
      await pool.query(`
        CREATE TABLE IF NOT EXISTS sync_log (
          seq BIGINT PRIMARY KEY,
          uuid TEXT,
          entity TEXT,
          entity_id BIGINT,
          remote_key TEXT,
          operation TEXT,
          updated_at BIGINT,
          deleted INTEGER DEFAULT 0,
          data_json TEXT,
          origin_device TEXT,
          created_at BIGINT
        )`);
      await pool.query(`
        CREATE INDEX IF NOT EXISTS sync_log_seq_idx ON sync_log (seq)`);
      await pool.query(`
        CREATE TABLE IF NOT EXISTS sync_meta (
          key TEXT PRIMARY KEY,
          value BIGINT NOT NULL
        )`);
      await pool.query(
        `INSERT INTO sync_meta(key, value) VALUES('seq', 0) ON CONFLICT (key) DO NOTHING`,
      );
    })().catch((err) => {
      schemaReady = null;
      throw err;
    });
  }
  return schemaReady;
}

const CORS_HEADERS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "GET, POST, DELETE, OPTIONS",
  "access-control-allow-headers": "Content-Type, Authorization",
  "access-control-max-age": "86400",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", ...CORS_HEADERS },
  });
}

function hex(bytes: number): string {
  return randomBytes(bytes).toString("hex");
}

function hashToken(token: string): string {
  return createHash("sha256").update(token, "utf8").digest("hex");
}

function safeEqual(a: string, b: string): boolean {
  const ba = Buffer.from(a, "utf8");
  const bb = Buffer.from(b, "utf8");
  if (ba.length !== bb.length) return false;
  return timingSafeEqual(ba, bb);
}

type Device = { deviceId: string; name: string };

async function authenticate(request: Request): Promise<Device | null> {
  const header = request.headers.get("authorization") || "";
  if (!header.startsWith("Bearer ")) return null;
  const token = header.slice(7).trim();
  if (!token) return null;
  const { rows } = await pool.query(
    `SELECT device_id, name FROM sync_devices WHERE token_hash = $1 AND revoked = 0`,
    [hashToken(token)],
  );
  if (rows.length === 0) return null;
  const row = rows[0];
  await pool.query(
    `UPDATE sync_devices SET last_seen_at = $1 WHERE device_id = $2`,
    [Date.now(), row.device_id],
  );
  return { deviceId: row.device_id as string, name: (row.name as string) || "Device" };
}

// In-process wake-ups for long-polling pullers on the same isolate.
const waiters = new Set<() => void>();
function notifyWaiters() {
  for (const wake of [...waiters]) wake();
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function handleLogin(request: Request): Promise<Response> {
  const body = (await request.json().catch(() => ({}))) as Record<string, unknown>;
  const username = typeof body.username === "string" ? body.username : "";
  const password = typeof body.password === "string" ? body.password : "";
  if (!ADMIN_PASSWORD || !safeEqual(username, ADMIN_USER) || !safeEqual(password, ADMIN_PASSWORD)) {
    return json({ error: "Invalid username or password" }, 401);
  }
  const deviceId =
    typeof body.deviceId === "string" && body.deviceId.trim()
      ? body.deviceId.trim()
      : `dev-${hex(6)}`;
  const deviceName =
    typeof body.deviceName === "string" && body.deviceName.trim()
      ? body.deviceName.trim()
      : "Device";
  const token = hex(24);
  const now = Date.now();
  await pool.query(
    `INSERT INTO sync_devices(device_id, name, token_hash, created_at, last_seen_at, revoked)
     VALUES ($1, $2, $3, $4, $4, 0)
     ON CONFLICT (device_id) DO UPDATE SET
       name = EXCLUDED.name,
       token_hash = EXCLUDED.token_hash,
       last_seen_at = EXCLUDED.last_seen_at,
       revoked = 0`,
    [deviceId, deviceName, hashToken(token), now],
  );
  return json({ token, deviceId, name: deviceName });
}

type Change = {
  uuid?: string;
  entity: string;
  entityId: number;
  remoteKey?: string;
  operation?: string;
  updatedAt?: number;
  deleted?: boolean;
  data?: unknown;
};

async function handlePush(request: Request, device: Device): Promise<Response> {
  const body = (await request.json().catch(() => ({}))) as { changes?: Change[] };
  const changes = Array.isArray(body.changes) ? body.changes : [];
  const now = Date.now();
  const client = await pool.connect();
  const results: Array<{ uuid: string; accepted: boolean }> = [];
  let seq = 0;
  try {
    await client.query("BEGIN");
    // Serialize pushes so sync_log sequence order matches commit order
    // (a puller must never advance its cursor past an uncommitted row).
    await client.query("SELECT pg_advisory_xact_lock(918273645)");
    for (const change of changes) {
      const uuid = change.uuid || "";
      if (typeof change.entity !== "string" || !change.entity) {
        results.push({ uuid, accepted: false });
        continue;
      }
      const entity = change.entity;
      const entityId = Number(change.entityId) || 0;
      const remoteKey =
        change.remoteKey && String(change.remoteKey).trim()
          ? String(change.remoteKey)
          : `${device.deviceId}:${entityId}`;
      const updatedAt = Number(change.updatedAt) || now;
      const deleted = change.deleted === true;
      const dataJson = change.data == null ? null : JSON.stringify(change.data);

      const existing = await client.query(
        `SELECT updated_at FROM synced_rows WHERE entity = $1 AND remote_key = $2`,
        [entity, remoteKey],
      );
      if (existing.rows.length > 0 && updatedAt < Number(existing.rows[0].updated_at)) {
        results.push({ uuid, accepted: false });
        continue;
      }
      await client.query(
        `INSERT INTO synced_rows(entity, remote_key, updated_at, deleted, data_json)
         VALUES ($1, $2, $3, $4, $5)
         ON CONFLICT (entity, remote_key) DO UPDATE SET
           updated_at = EXCLUDED.updated_at,
           deleted = EXCLUDED.deleted,
           data_json = EXCLUDED.data_json`,
        [entity, remoteKey, updatedAt, deleted ? 1 : 0, dataJson],
      );
      const seqRes = await client.query(
        `UPDATE sync_meta SET value = value + 1 WHERE key = 'seq' RETURNING value`,
      );
      seq = Number(seqRes.rows[0].value);
      await client.query(
        `INSERT INTO sync_log(seq, uuid, entity, entity_id, remote_key, operation, updated_at,
                              deleted, data_json, origin_device, created_at)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)`,
        [
          seq,
          uuid,
          entity,
          entityId,
          remoteKey,
          change.operation || (deleted ? "D" : "U"),
          updatedAt,
          deleted ? 1 : 0,
          dataJson,
          device.deviceId,
          now,
        ],
      );
      results.push({ uuid, accepted: true });
    }
    await client.query("COMMIT");
  } catch (err) {
    try {
      await client.query("ROLLBACK");
    } catch (_) {}
    throw err;
  } finally {
    client.release();
  }
  notifyWaiters();
  return json({ results, seq });
}

async function fetchChanges(since: number) {
  const { rows } = await pool.query(
    `SELECT seq, uuid, entity, entity_id, remote_key, operation, updated_at, deleted,
            data_json, origin_device
     FROM sync_log WHERE seq > $1 ORDER BY seq ASC LIMIT 500`,
    [since],
  );
  return rows;
}

function mapChange(r: Record<string, unknown>) {
  return {
    seq: Number(r.seq),
    uuid: r.uuid,
    entity: r.entity,
    entityId: Number(r.entity_id),
    remoteKey: r.remote_key ?? `${r.origin_device}:${r.entity_id}`,
    operation: r.operation,
    updatedAt: Number(r.updated_at),
    deleted: Number(r.deleted) === 1,
    data: r.data_json == null ? null : JSON.parse(r.data_json as string),
    originDevice: r.origin_device,
  };
}

async function handlePull(request: Request, url: URL): Promise<Response> {
  const since = parseInt(url.searchParams.get("since") || "0", 10) || 0;
  const timeoutSec = Math.max(
    0,
    Math.min(25, parseInt(url.searchParams.get("timeout") || "0", 10) || 0),
  );
  let rows = await fetchChanges(since);
  if (rows.length === 0 && timeoutSec > 0) {
    const deadline = Date.now() + timeoutSec * 1000;
    while (rows.length === 0 && Date.now() < deadline) {
      // Wake immediately on a local push, otherwise poll for updates
      // committed by other isolates (typically <300ms latency).
      await new Promise<void>((resolve) => {
        const remaining = deadline - Date.now();
        const timer = setTimeout(() => {
          waiters.delete(wake);
          resolve();
        }, Math.min(300, Math.max(10, remaining)));
        const wake = () => {
          clearTimeout(timer);
          waiters.delete(wake);
          resolve();
        };
        waiters.add(wake);
      });
      rows = await fetchChanges(since);
    }
  }
  const changes = rows.map((r) => mapChange(r as Record<string, unknown>));
  const nextCursor = rows.length === 0 ? since : Number(rows[rows.length - 1].seq);
  return json({ changes, nextCursor });
}

async function handle(request: Request): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }
  try {
    await ensureSchema();
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";
    const method = request.method;

    if (path === "/" || path === "/health") {
      if (method !== "GET") return json({ error: "Method not allowed" }, 405);
      const devices = await pool.query(
        `SELECT COUNT(*)::int AS c FROM sync_devices WHERE revoked = 0`,
      );
      const seq = await pool.query(`SELECT value FROM sync_meta WHERE key = 'seq'`);
      return json({
        ok: true,
        service: "cold-storage-wms-sync",
        devices: devices.rows[0]?.c ?? 0,
        seq: Number(seq.rows[0]?.value ?? 0),
      });
    }

    if (path === "/auth/login" && method === "POST") {
      return await handleLogin(request);
    }

    const device = await authenticate(request);
    if (!device) return json({ error: "Unauthorized — login required" }, 401);

    if (path === "/sync/push" && method === "POST") {
      return await handlePush(request, device);
    }
    if (path === "/sync/pull" && method === "GET") {
      return await handlePull(request, url);
    }
    if (path === "/devices" && method === "GET") {
      const { rows } = await pool.query(
        `SELECT device_id, name, created_at, last_seen_at
         FROM sync_devices WHERE revoked = 0 ORDER BY last_seen_at DESC`,
      );
      return json({
        devices: rows.map((r) => ({
          deviceId: r.device_id,
          name: r.name,
          createdAt: r.created_at == null ? null : Number(r.created_at),
          lastSeenAt: r.last_seen_at == null ? null : Number(r.last_seen_at),
        })),
      });
    }
    if (path.startsWith("/devices/") && method === "DELETE") {
      const id = decodeURIComponent(path.slice("/devices/".length));
      await pool.query(`UPDATE sync_devices SET revoked = 1 WHERE device_id = $1`, [id]);
      return json({ ok: true, deviceId: id });
    }
    return json({ error: `Not found: ${method} ${path}` }, 404);
  } catch (err) {
    console.error("sync function error", err);
    return json({ error: "Internal server error" }, 500);
  }
}

export default handle;
