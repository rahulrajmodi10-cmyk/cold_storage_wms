// Single source of truth for the in-app version display and update checks.
// Keep in sync with the `version:` line in pubspec.yaml
// (test/update_service_test.dart verifies they match).
class AppVersion {
  AppVersion._();

  static const String version = '1.3.2';
  static const int buildNumber = 5;

  /// pubspec-style version, e.g. `1.3.0+3`.
  static const String full = '$version+$buildNumber';

  /// Human-friendly label, e.g. `v1.3.0 (build 3)`.
  static const String display = 'v$version (build $buildNumber)';
}
