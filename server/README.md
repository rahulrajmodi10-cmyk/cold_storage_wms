# Cold Storage WMS — Sync Server

Multi-device sync for the Flutter app. Every device works **fully offline**
against its local SQLite database; changes queue in an outbox on the device
and sync to this server whenever it is reachable (LAN or internet). Other
devices pull those changes within seconds (long-poll), so entries made on
one phone appear on the others in near-realtime. Conflicts resolve
last-write-wins by each record's `updated_at`.

## Run it

Prerequisite: Dart SDK 3.2+ (`dart --version`) and the system SQLite library (`libsqlite3-0` on Debian/Ubuntu: `sudo apt install libsqlite3-0`; preinstalled on macOS/Windows Dart setups).

```bash
cd server
dart pub get
SYNC_ADMIN_PASSWORD='choose-a-strong-password' dart run bin/server.dart
```

The server listens on port `8080` (all interfaces) and stores everything in
`server.db` (SQLite) in the current folder. Keep that file backed up — it
*is* your shared database.

Environment variables:

| Variable | Default | Meaning |
|---|---|---|
| `SYNC_PORT` | `8080` | Listen port |
| `SYNC_DB` | `server.db` | SQLite file path |
| `SYNC_ADMIN_USER` | `admin` | Login username for devices |
| `SYNC_ADMIN_PASSWORD` | `admin123` | **Change this!** |

## Connect the app (every device)

1. Start the server on a machine reachable from the phones (office PC on
   the same Wi-Fi/LAN is enough; allow port 8080 through the firewall).
2. On each phone: **Settings → Multi-device sync**:
   - Server URL: `http://<server-pc-ip>:8080` (find the IP with `ipconfig`/`ifconfig`)
   - Device name: e.g. `Rahul Phone`, `Godown Tablet`
   - Username/password: the server admin credentials above
   - Tap **Login to server**, then **Sync now**.
3. From then on, auto-sync runs every ~20 seconds when online. The cloud
   icon in the home app bar shows queued (pending) changes as a badge.

Notes:
- The first device to sync uploads its existing data; other devices pull
  it down. Log in with the app's own user (`admin`/`admin123` app login)
  as before — app logins are local accounts synced like any other data.
- Never sync two *different* companies/facilities into one server.

## Security

- The login exchanges the admin password for a random per-device token
  (stored hashed on the server). Each device can be logged in
  simultaneously and revoked individually:
  `curl -X DELETE -H "Authorization: Bearer <any-device-token>" http://server:8080/devices/<device_id>`
- `GET /devices` (with any valid token) lists devices and last-seen times.
- Transport is plain HTTP — fine on a trusted LAN. For internet access,
  put it behind a VPN (e.g. Tailscale) or an HTTPS reverse proxy
  (Caddy/nginx) and use the `https://` URL in the app.
- Change `SYNC_ADMIN_PASSWORD` before first use.

## API

| Endpoint | Auth | Purpose |
|---|---|---|
| `GET /health` | – | `{ok, devices, seq}` |
| `POST /auth/login` | admin creds in body | Issue device token |
| `POST /sync/push` | Bearer token | Push queued changes `{deviceId, changes[]}` |
| `GET /sync/pull?since=<seq>&timeout=<s>` | Bearer token | Long-poll changes after seq |
| `GET /devices` | Bearer token | List devices |
| `DELETE /devices/:id` | Bearer token | Revoke a device |

Health check from anywhere: `curl http://<server-ip>:8080/health`
