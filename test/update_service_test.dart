import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:cold_storage_wms/constants/app_version.dart';
import 'package:cold_storage_wms/services/update_service.dart';

void main() {
  group('Version comparison', () {
    test('normalizes leading v and whitespace', () {
      expect(normalizeVersion(' v1.3.0 '), '1.3.0');
      expect(normalizeVersion('V2.0.1'), '2.0.1');
      expect(normalizeVersion('1.3.0+3'), '1.3.0+3');
    });

    test('detects newer major, minor and patch versions', () {
      expect(isNewerVersion('1.3.0', '1.2.2'), isTrue);
      expect(isNewerVersion('1.2.3', '1.2.2'), isTrue);
      expect(isNewerVersion('2.0.0', '1.9.9'), isTrue);
      expect(isNewerVersion('1.2.2', '1.2.2'), isFalse);
      expect(isNewerVersion('1.2.1', '1.2.2'), isFalse);
    });

    test('handles v-prefixed tags, short versions and build numbers', () {
      expect(isNewerVersion('v1.3.0', '1.3.0+3'), isFalse);
      expect(isNewerVersion('v1.4', '1.3.0+3'), isTrue);
      expect(isNewerVersion('1.3.0+4', '1.3.0+3'), isTrue);
      expect(isNewerVersion('1.3.0+3', '1.3.0+3'), isFalse);
      expect(compareVersions('1.3.0', '1.3.0+3'), 0);
    });

    test('pre-release sorts below the final release', () {
      expect(isNewerVersion('1.3.0', '1.3.0-beta'), isTrue);
      expect(isNewerVersion('1.3.0-beta', '1.3.0'), isFalse);
    });
  });

  group('Release parsing', () {
    test('picks versioned universal APK first', () {
      final info = UpdateService.parseRelease({
        'tag_name': 'v1.3.0',
        'name': 'Cold Storage WMS v1.3.0',
        'body': '### Changes\n- Version update card',
        'html_url':
            'https://github.com/rahulrajmodi10-cmyk/cold_storage_wms/releases/tag/v1.3.0',
        'published_at': '2026-12-20T10:00:00Z',
        'assets': [
          {
            'name': 'ColdStorageWMS-1.3.0-armeabi-v7a.apk',
            'browser_download_url': 'https://example.com/arm32.apk',
          },
          {
            'name': 'ColdStorageWMS-1.3.0.apk',
            'browser_download_url': 'https://example.com/universal.apk',
          },
          {
            'name': 'ColdStorageWMS-1.3.0-arm64-v8a.apk',
            'browser_download_url': 'https://example.com/arm64.apk',
          },
        ],
      });

      expect(info, isNotNull);
      expect(info!.version, '1.3.0');
      expect(info.tagName, 'v1.3.0');
      expect(info.apkName, 'ColdStorageWMS-1.3.0.apk');
      expect(info.apkUrl, 'https://example.com/universal.apk');
      expect(info.publishedAt, DateTime.utc(2026, 12, 20, 10));
    });

    test('falls back to arm64 asset then any non-x86 APK', () {
      final arm64 = UpdateService.parseRelease({
        'tag_name': 'v1.3.0',
        'name': 'Release',
        'body': '',
        'html_url': 'https://example.com/release',
        'assets': [
          {
            'name': 'app-x86_64-release.apk',
            'browser_download_url': 'https://example.com/x64.apk',
          },
          {
            'name': 'app-arm64-v8a-release.apk',
            'browser_download_url': 'https://example.com/arm64.apk',
          },
          {
            'name': 'app-release.aab',
            'browser_download_url': 'https://example.com/app.aab',
          },
        ],
      });
      expect(arm64!.apkName, 'app-arm64-v8a-release.apk');

      final anyApk = UpdateService.parseRelease({
        'tag_name': 'v1.2.2',
        'name': '',
        'body': '',
        'html_url': 'https://example.com/release',
        'assets': [
          {
            'name': 'app-x86_64-release.apk',
            'browser_download_url': 'https://example.com/x64.apk',
          },
          {
            'name': 'app-armeabi-v7a-release.apk',
            'browser_download_url': 'https://example.com/arm32.apk',
          },
        ],
      });
      expect(anyApk!.apkName, 'app-armeabi-v7a-release.apk');
      expect(anyApk.title, 'Cold Storage WMS v1.2.2');
    });

    test('returns null when the tag is missing', () {
      expect(UpdateService.parseRelease({'name': 'no tag'}), isNull);
    });
  });

  group('UpdateService.checkForUpdate', () {
    test('reports an available update from GitHub latest release', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), UpdateService.latestReleaseApiUrl);
        expect(request.headers['Accept'], 'application/vnd.github+json');
        return http.Response(
          jsonEncode({
            'tag_name': 'v1.4.0',
            'name': 'Cold Storage WMS v1.4.0',
            'body': '- New dashboard\n- Bug fixes',
            'html_url':
                'https://github.com/rahulrajmodi10-cmyk/cold_storage_wms/releases/tag/v1.4.0',
            'assets': [
              {
                'name': 'ColdStorageWMS-1.4.0.apk',
                'browser_download_url':
                    'https://example.com/ColdStorageWMS-1.4.0.apk',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final result = await UpdateService(
        client: client,
        currentVersion: '1.3.0+3',
      ).checkForUpdate();

      expect(result.status, UpdateStatus.updateAvailable);
      expect(result.hasUpdate, isTrue);
      expect(result.release!.version, '1.4.0');
      expect(result.release!.apkUrl,
          'https://example.com/ColdStorageWMS-1.4.0.apk');
      expect(result.message, contains('1.4.0'));
    });

    test('reports up to date when release is not newer', () async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'tag_name': 'v1.3.0',
              'name': 'Cold Storage WMS v1.3.0',
              'body': '',
              'html_url': 'https://example.com/release',
              'assets': [],
            }),
            200,
          ));

      final result = await UpdateService(
        client: client,
        currentVersion: AppVersion.full,
      ).checkForUpdate();

      expect(result.status, UpdateStatus.upToDate);
      expect(result.hasUpdate, isFalse);
      expect(result.release!.version, '1.3.0');
      expect(result.message, contains('latest version'));
    });

    test('handles HTTP errors and network failures gracefully', () async {
      final failing = MockClient((_) async => http.Response('oops', 500));
      final serverError = await UpdateService(
        client: failing,
        currentVersion: '1.3.0+3',
      ).checkForUpdate();
      expect(serverError.status, UpdateStatus.error);
      expect(serverError.message, contains('HTTP 500'));

      final offline =
          MockClient((_) async => throw const SocketException('offline'));
      final networkError = await UpdateService(
        client: offline,
        currentVersion: '1.3.0+3',
      ).checkForUpdate();
      expect(networkError.status, UpdateStatus.error);
      expect(networkError.message, contains('Could not check'));
    });
  });

  test('AppVersion stays in sync with pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match =
        RegExp(r'^version:\s*(\S+)\s*$', multiLine: true).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml must have a version line');
    expect(match!.group(1), AppVersion.full);
    expect(AppVersion.version, matches(RegExp(r'^\d+\.\d+\.\d+$')));
    expect(AppVersion.buildNumber, greaterThan(0));
  });
}
