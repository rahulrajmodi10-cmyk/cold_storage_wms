# Cold Storage WMS — Sync Backend (Neon Function)

Hosted multi-device sync backend: a single Neon Function (`sync`) backed by
Postgres on project `gentle-cherry-73187403` (branch `production`,
`aws-us-east-2`).

Public URL:
`https://br-shy-water-bn3ez0pw-sync.compute.c-10.us-east-2.aws.neon.tech`

It implements the same HTTP contract as `server/bin/server.dart`:

| Method | Path | Description |
| --- | --- | --- |
| GET | `/health` | `{ok, devices, seq}` |
| POST | `/auth/login` | `{username, password, deviceId?, deviceName?}` → `{token, deviceId, name}` |
| POST | `/sync/push` | Bearer token; `{deviceId, changes:[...]}` → `{results, seq}` |
| GET | `/sync/pull?since=<seq>&timeout=<sec>` | Bearer token; long-poll up to 25 s → `{changes, nextCursor}` |
| GET | `/devices` | Bearer token; list connected devices |
| DELETE | `/devices/<deviceId>` | Bearer token; revoke a device token |

Storage tables are created lazily on first request: `sync_devices`,
`synced_rows`, `sync_log`, `sync_meta`. Pushes are serialized with a
Postgres advisory lock so `sync_log.seq` commit order matches pull order.
Conflicts resolve last-write-wins by `updatedAt`.

## Deploy

```bash
cd sync_backend
npm install
# .env holds SYNC_ADMIN_USER and SYNC_ADMIN_PASSWORD (not committed)
neon deploy --env .env
```

The function source is `src/sync.ts`; secrets are declared in `neon.ts`.
`SYNC_ADMIN_PASSWORD` is required and injected at deploy time. The app's
default server URL lives in `lib/services/sync_service.dart`
(`SyncService.defaultServerUrl`).
