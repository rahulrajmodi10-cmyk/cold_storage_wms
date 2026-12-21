Cold Storage WMS 1.3.1 (versionCode 4) — LedgerMate-style versioned APK release.

Release flow (same as LedgerMate):
- Every update bumps `version: X.Y.Z+B` in pubspec.yaml and the matching app version constant; build number becomes the Android versionCode.
- Single arm64 release APK: ColdStorageWMS-1.3.1.apk (no split-ABI versionCode offset), plus optional -DEBUG.apk.
- Versioned folder /sdcard/Download/ColdStorageWMS/1.3.1/ with ColdStorageWMS-1.3.1.apk, ColdStorageWMS-1.3.1-DEBUG.apk, README.txt and RELEASE_NOTES_1.3.1.md, plus /sdcard/Download/ColdStorageWMS/README.txt pointing to the latest version.
- GitHub release tag v1.3.1 carries the locally signed release APK; CI builds/tests only and no longer overwrites signed release assets.
- New tool/release_apk.sh automates the whole flow: bump version/build, sync app version, run tests, build single arm64 APK (+ optional debug), verify versionName/versionCode with aapt2, and package the versioned Download folder.

Included from 1.3.0:
- Settings → App version & updates: checks the latest GitHub release, shows release notes and downloads the APK.
- Premium UI refresh across dashboards, forms and settings.
- Database migration v10 (sync hardening) and service fixes across accounts, finance, inventory, gatepass, stock loans, dispatch, picking, receiving and sync.
- Android back button fix, Flutter 3.50/AGP 9 build fixes, 174 passing tests.

Files:
- ColdStorageWMS-1.3.1.apk — Android release APK (arm64, signed; install over existing app, keeps data)
- ColdStorageWMS-1.3.1-DEBUG.apk — debug build for testing
