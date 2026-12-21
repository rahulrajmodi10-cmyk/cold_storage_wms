# Changelog

## 1.3.1+4 — 2026-12-20

### Added
- `tool/release_apk.sh`: LedgerMate-style release builder that bumps `version: X.Y.Z+B` (+ matching app version), runs tests, builds a single arm64 release APK with `versionCode == build number`, verifies badging, and packages `/sdcard/Download/ColdStorageWMS/<version>/` with README, notes and optional DEBUG APK.
- Root `/sdcard/Download/ColdStorageWMS/README.txt` pointing at the latest version folder.

### Changed
- Android release artifacts now follow LedgerMate's single-APK layout (`ColdStorageWMS-<version>.apk`) instead of split-ABI APKs/AAB.
- CI Android build produces the single arm64 APK; the automatic tag release job was removed so CI cannot overwrite locally signed release assets.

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
