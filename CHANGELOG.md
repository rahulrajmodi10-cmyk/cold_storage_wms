# Changelog

## 1.3.0+3 — 2026-12-20

### Added
- App version & updates card in Settings with current version/build, GitHub latest-release check, release notes preview, APK download and release page links.
- `UpdateService` (GitHub releases API, semver comparison, APK asset selection) with unit tests.
- Version shown on the login footer (replaces hard-coded `v1.0.0`).
- Versioned release artifacts and CI release notes (`ColdStorageWMS-1.3.0*.apk`, `ColdStorageWMS-1.3.0.aab`, `RELEASE_NOTES_1.3.0.md`).

### Changed
- Premium UI refresh across dashboards, forms and settings (shared theme and widgets).
- Android toolchain updates: camera 0.12.2 for AGP 9, sqlite3 pinned to 2.9.4 for sqflite_common_ffi compatibility.
- Release workflow publishes version-named artifacts and uses `RELEASE_NOTES_<version>.md` when present.

### Fixed
- Database migration v10 sync hardening and service fixes across accounts, finance reports, inventory, gatepass, stock loans, dispatch, picking, receiving and sync.
- Android back button no longer closes the app from any tab.

## 1.2.2 — 2026-10-31

- Previous GitHub release baseline.
