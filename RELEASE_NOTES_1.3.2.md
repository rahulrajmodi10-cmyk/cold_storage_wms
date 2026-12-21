Cold Storage WMS 1.3.2 (versionCode 5) — multi-device sync, login and realtime fixed.

What's new
----------
- Multi-device sync login is now available out of the box.
  Opened: Settings -> Multi-device sync. The hosted server URL is
  already filled in; enter the server username/password and a device
  name, then tap "Login to server".
- Hosted sync backend (Neon Functions + Postgres, sync_backend/):
  same server username/password on every device (Android, Web,
  Windows). Each device gets its own token and appears in the server
  device list.
- Realtime sync: the app keeps a long-poll connection open and applies
  other devices' changes within about a second (previously a 20-second
  timer, and login did not start sync).
- Offline-first is unchanged: every device keeps its local SQLite
  database; changes queue in the outbox and push automatically when
  online. Conflicts resolve last-write-wins by updated_at.
- Windows/Web builds updated with the same sync fixes.
- CI Android build fixed (Gradle wrapper now downloads from
  services.gradle.org instead of a local machine path).

How to use multi-device sync
----------------------------
1. Install 1.3.2 on each device and log in to the local app account.
2. Settings -> Multi-device sync: keep the pre-filled server URL,
   enter username "admin", the server password, a distinct device name,
   tap "Login to server".
3. Repeat on the other device(s). Status becomes "Synced — live sync
   active"; data entered on one device appears on the others within a
   second.

Files
-----
- ColdStorageWMS-1.3.2.apk                  Android arm64 release APK
- web/ + ColdStorageWMS-1.3.2-web.zip       Web build
- windows/x64/runner/Release/ + ColdStorageWMS-1.3.2-windows-x64.zip
- sync_backend/                             Sync backend source (Neon Function)
