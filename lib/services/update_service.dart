// Checks the project's GitHub releases for a newer app version.
//
// Works like the LedgerMate release flow: each release is tagged `vX.Y.Z`
// and ships an Android APK asset. The check is read-only: when an update is
// available the UI opens the APK download in the browser, leaving Android to
// install it over the existing app (same package id, higher versionCode).

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants/app_version.dart';

enum UpdateStatus { updateAvailable, upToDate, error }

class AppReleaseInfo {
  final String tagName;
  final String version;
  final String title;
  final String notes;
  final String htmlUrl;
  final String? apkUrl;
  final String? apkName;
  final DateTime? publishedAt;

  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.notes,
    required this.htmlUrl,
    this.apkUrl,
    this.apkName,
    this.publishedAt,
  });
}

class UpdateCheckResult {
  final UpdateStatus status;
  final String currentVersion;
  final AppReleaseInfo? release;
  final String message;

  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    required this.message,
    this.release,
  });

  bool get hasUpdate => status == UpdateStatus.updateAvailable;
}

class UpdateService {
  static const String owner = 'rahulrajmodi10-cmyk';
  static const String repo = 'cold_storage_wms';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$owner/$repo/releases/latest';
  static const String releasesPageUrl =
      'https://github.com/$owner/$repo/releases/latest';

  final http.Client _client;
  final String currentVersion;

  UpdateService({http.Client? client, this.currentVersion = AppVersion.full})
      : _client = client ?? http.Client();

  Future<UpdateCheckResult> checkForUpdate() async {
    try {
      final response = await _client.get(
        Uri.parse(latestReleaseApiUrl),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'ColdStorageWMS/${AppVersion.version}',
        },
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 404) {
        return UpdateCheckResult(
          status: UpdateStatus.upToDate,
          currentVersion: currentVersion,
          message: 'No published releases found yet.',
        );
      }
      if (response.statusCode != 200) {
        return UpdateCheckResult(
          status: UpdateStatus.error,
          currentVersion: currentVersion,
          message: 'Update check failed (HTTP ${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        return UpdateCheckResult(
          status: UpdateStatus.error,
          currentVersion: currentVersion,
          message: 'Unexpected response from the update server.',
        );
      }
      final release = parseRelease(decoded);
      if (release == null) {
        return UpdateCheckResult(
          status: UpdateStatus.error,
          currentVersion: currentVersion,
          message: 'Latest release has no readable version tag.',
        );
      }

      final newer = isNewerVersion(release.version, currentVersion);
      return UpdateCheckResult(
        status: newer ? UpdateStatus.updateAvailable : UpdateStatus.upToDate,
        currentVersion: currentVersion,
        release: release,
        message: newer
            ? 'Version ${release.version} is available (you have $currentVersion).'
            : 'You are on the latest version ($currentVersion).',
      );
    } catch (_) {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentVersion: currentVersion,
        message: 'Could not check for updates. Check your internet connection.',
      );
    }
  }

  /// Parses a GitHub `/releases/latest` JSON object. Returns null when the
  /// payload has no usable tag.
  static AppReleaseInfo? parseRelease(Map<String, dynamic> json) {
    final tag = (json['tag_name'] as String? ?? '').trim();
    final version = normalizeVersion(tag);
    if (version.isEmpty) return null;

    String? apkUrl;
    String? apkName;
    final assets = json['assets'];
    if (assets is List) {
      final apks = <Map<String, dynamic>>[];
      for (final raw in assets) {
        if (raw is! Map) continue;
        final asset = Map<String, dynamic>.from(raw);
        final name = (asset['name'] as String? ?? '').toLowerCase();
        if (name.endsWith('.apk')) apks.add(asset);
      }
      Map<String, dynamic>? chosen;

      // 1. Versioned universal APK (ColdStorageWMS-1.3.0.apk).
      final versionedName = 'coldstoragewms-${version.toLowerCase()}.apk';
      for (final asset in apks) {
        if ((asset['name'] as String? ?? '').toLowerCase() == versionedName) {
          chosen = asset;
          break;
        }
      }
      // 2. arm64 APK (modern phones).
      if (chosen == null) {
        for (final asset in apks) {
          if ((asset['name'] as String? ?? '')
              .toLowerCase()
              .contains('arm64')) {
            chosen = asset;
            break;
          }
        }
      }
      // 3. Any APK, preferring non-x86 builds.
      if (chosen == null) {
        for (final asset in apks) {
          final name = (asset['name'] as String? ?? '').toLowerCase();
          if (!name.contains('x86')) {
            chosen = asset;
            break;
          }
        }
      }
      chosen ??= apks.isNotEmpty ? apks.first : null;
      if (chosen != null) {
        apkUrl = chosen['browser_download_url'] as String?;
        apkName = chosen['name'] as String?;
      }
    }

    final publishedRaw = json['published_at'] as String?;
    final title = (json['name'] as String? ?? '').trim();
    return AppReleaseInfo(
      tagName: tag,
      version: version,
      title: title.isEmpty ? 'Cold Storage WMS $tag' : title,
      notes: (json['body'] as String? ?? '').trim(),
      htmlUrl: (json['html_url'] as String? ?? releasesPageUrl).trim(),
      apkUrl: apkUrl,
      apkName: apkName,
      publishedAt:
          publishedRaw == null ? null : DateTime.tryParse(publishedRaw),
    );
  }
}

/// Strips a leading `v`/`V` and surrounding whitespace.
String normalizeVersion(String raw) =>
    raw.trim().replaceFirst(RegExp(r'^[vV]'), '');

/// Compares two versions (`v1.2.3`, `1.2.3+41`, `1.2.3-beta`).
/// Returns <0 when [a] is older, 0 when equal, >0 when [a] is newer.
int compareVersions(String a, String b) {
  final pa = _ParsedVersion.parse(a);
  final pb = _ParsedVersion.parse(b);
  for (var i = 0; i < 3; i++) {
    final cmp = pa.numbers[i].compareTo(pb.numbers[i]);
    if (cmp != 0) return cmp;
  }
  // A pre-release (1.2.3-beta) sorts below the final release (1.2.3).
  if (pa.prerelease != pb.prerelease) {
    if (pa.prerelease == null) return 1;
    if (pb.prerelease == null) return -1;
    return pa.prerelease!.compareTo(pb.prerelease!);
  }
  if (pa.build != null && pb.build != null) {
    return pa.build!.compareTo(pb.build!);
  }
  return 0;
}

bool isNewerVersion(String candidate, String current) =>
    compareVersions(candidate, current) > 0;

class _ParsedVersion {
  final List<int> numbers;
  final int? build;
  final String? prerelease;

  const _ParsedVersion(this.numbers, this.build, this.prerelease);

  static _ParsedVersion parse(String raw) {
    var value = normalizeVersion(raw);
    int? build;
    final plus = value.indexOf('+');
    if (plus >= 0) {
      build = int.tryParse(value.substring(plus + 1).trim());
      value = value.substring(0, plus);
    }
    String? prerelease;
    final dash = value.indexOf('-');
    if (dash >= 0) {
      prerelease = value.substring(dash + 1).trim();
      value = value.substring(0, dash);
    }
    final parts = value.split('.');
    final numbers = List<int>.generate(3, (i) {
      if (i >= parts.length) return 0;
      return int.tryParse(parts[i].trim()) ?? 0;
    });
    return _ParsedVersion(numbers, build, prerelease);
  }
}
