Cold Storage WMS 1.3.0 — Version update center + premium UI + sync hardening.

New:
- Settings now has an App version & updates card showing the current build (v1.3.0, build 3) and a Check for updates button that checks the latest GitHub release.
- When a newer release is published, the card shows its release notes with one-tap Download APK and Release page buttons.
- Login footer shows the live app version instead of a hard-coded 1.0.0.
- Release pipeline now names Android artifacts with the version (ColdStorageWMS-1.3.0.apk, -arm64-v8a, -armeabi-v7a, -x86_64 and ColdStorageWMS-1.3.0.aab) and publishes RELEASE_NOTES_<version>.md.

Improved:
- Refreshed premium UI across dashboards and management screens: unified frosted theme, cards, pills, action buttons and responsive layouts.
- Database migration v10 (sync hardening) plus fixes across accounts, finance reports, inventory, gatepass, stock loans, dispatch, picking, receiving and sync services.
- Android build compatibility with AGP 9 / Flutter 3.50: camera upgraded to 0.12.2 and sqlite3 pinned to 2.9.4 for sqflite_common_ffi.
- Full unit/widget test suite passing: 174 tests.

Files:
- ColdStorageWMS-1.3.0.apk — recommended Android arm64 release APK (com.example.cold_storage_wms)
- ColdStorageWMS-1.3.0-arm64-v8a.apk / -armeabi-v7a.apk / -x86_64.apk — split ABI APKs
- ColdStorageWMS-1.3.0.aab — Google Play App Bundle
- Versioned folder: /sdcard/Download/ColdStorageWMS/1.3.0/

Installation:
- Install over the existing app; versionCode is higher, the package id is unchanged and all local data is kept.
- Backup the database from Settings → Backup / Restore before major updates.
