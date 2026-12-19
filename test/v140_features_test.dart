import 'dart:convert';
import 'dart:io';

import 'package:bpmhelper/calculators/plan_finder_calculator.dart';
import 'package:bpmhelper/models/rates_config.dart';
import 'package:bpmhelper/services/app_updater_service.dart';
import 'package:bpmhelper/services/rate_sync_service.dart';
import 'package:bpmhelper/utils/age_dob_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);
  final Future<http.Response> Function(http.BaseRequest request) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final resp = await _handler(request);
    return http.StreamedResponse(
      Stream.value(utf8.encode(resp.body)),
      resp.statusCode,
      headers: resp.headers,
    );
  }
}

class _FakeDioAdapter implements HttpClientAdapter {
  _FakeDioAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String bundledRawJson;
  late RatesConfig config;

  setUpAll(() {
    bundledRawJson = File('assets/data/rates.json').readAsStringSync();
    config = RatesConfig.parseAndValidate(bundledRawJson);
  });

  group('Age Next Birthday (ANB) & DD-MM-YYYY Formatter', () {
    test('calculates ANB accurately before, on, and after birthday including leap years', () {
      // Exact birthday: ANB = completedYears
      expect(
        calculateAgeNextBirthday(
          DateTime(1996, 12, 16),
          referenceDate: DateTime(2026, 12, 16),
        ),
        30,
      );

      // 1 day before birthday: completedYears = 29, ANB = 30
      expect(
        calculateAgeNextBirthday(
          DateTime(1996, 12, 17),
          referenceDate: DateTime(2026, 12, 16),
        ),
        30,
      );

      // 1 day after birthday: completedYears = 30, ANB = 31
      expect(
        calculateAgeNextBirthday(
          DateTime(1996, 12, 15),
          referenceDate: DateTime(2026, 12, 16),
        ),
        31,
      );

      // Leap year DOB: 29-02-2000
      // Day before leap birthday in leap year -> 23 completed, ANB 24
      expect(
        calculateAgeNextBirthday(
          DateTime(2000, 2, 29),
          referenceDate: DateTime(2024, 2, 28),
        ),
        24,
      );
      // Exact leap birthday in leap year -> 24 completed, ANB 24
      expect(
        calculateAgeNextBirthday(
          DateTime(2000, 2, 29),
          referenceDate: DateTime(2024, 2, 29),
        ),
        24,
      );
      // 1 day after leap birthday in leap year -> 24 completed, ANB 25
      expect(
        calculateAgeNextBirthday(
          DateTime(2000, 2, 29),
          referenceDate: DateTime(2024, 3, 1),
        ),
        25,
      );
      // Non-leap year: Feb 28 (before anniversary) -> ANB 25; Mar 1 (after) -> ANB 26
      expect(
        calculateAgeNextBirthday(
          DateTime(2000, 2, 29),
          referenceDate: DateTime(2025, 2, 28),
        ),
        25,
      );
      expect(
        calculateAgeNextBirthday(
          DateTime(2000, 2, 29),
          referenceDate: DateTime(2025, 3, 1),
        ),
        26,
      );
    });

    test('validates DD-MM-YYYY strictly and formats auto-dash input smoothly', () {
      final valid = parseDobDdmmyyyy(
        '15-12-1996',
        referenceDate: DateTime(2026, 12, 16),
      );
      expect(valid.isValid, isTrue);
      expect(valid.ageNextBirthday, 31);

      final invalidFeb = parseDobDdmmyyyy(
        '30-02-2000',
        referenceDate: DateTime(2026, 12, 16),
      );
      expect(invalidFeb.isValid, isFalse);
      expect(invalidFeb.error, isNotNull);

      final futureDob = parseDobDdmmyyyy(
        '20-12-2026',
        referenceDate: DateTime(2026, 12, 16),
      );
      expect(futureDob.isValid, isFalse);
      expect(futureDob.error, 'Date of birth cannot be in the future.');

      final formatter = DdmmyyyyInputFormatter();
      final typed = formatter.formatEditUpdate(
        const TextEditingValue(text: ''),
        const TextEditingValue(
          text: '15081996',
          selection: TextSelection.collapsed(offset: 8),
        ),
      );
      expect(typed.text, '15-08-1996');
      expect(typed.selection.baseOffset, 10);

      // Backspace over '15-0' -> '15-' -> strips cleanly to '15'
      final backspaced = formatter.formatEditUpdate(
        const TextEditingValue(text: '15-0'),
        const TextEditingValue(
          text: '15-',
          selection: TextSelection.collapsed(offset: 3),
        ),
      );
      expect(backspaced.text, '15');
    });
  });

  group('PlanFinderCalculator (RD vs Auto-Matched RPLI & Lump Sum)', () {
    test('reverse-matches RPLI Sum Assured in Rs 10,000 multiples and evaluates Beats RD', () {
      final finder = PlanFinderCalculator(config);
      final res = finder.findMonthlyOptions(entryAge: 30, monthlyBudget: 1000);

      // Pinned 5-Yr RD baseline for Rs 1,000/mo
      expect(res.rdBaseline.totalDeposited, 60000);
      expect(res.rdBaseline.maturityValue.round(), 71366);

      // Should include Gram Santosh (7 maturity options for age 30) + Gram Sumangal (15 & 20 yr)
      expect(res.options.length, 9);

      // Check Gram Santosh Mat 35 (5-Yr): rounds down strictly within ₹1,000 budget
      final gs5 = res.options.firstWhere(
        (o) => o.policyType == PolicyType.gramSantosh && o.termYears == 5,
      );
      expect(gs5.matchedSumAssured, 50000);
      expect(gs5.exactMonthlyPremium, lessThanOrEqualTo(1000));
      expect(gs5.exceedsBudget, isFalse);
      expect(gs5.estimatedMaturityValue.round(), 62000); // 50k + 50*48*5

      // Check Gram Santosh Mat 40 (10-Yr): rounds down strictly within ₹1,000 budget
      final gs10 = res.options.firstWhere(
        (o) => o.policyType == PolicyType.gramSantosh && o.termYears == 10,
      );
      expect(gs10.matchedSumAssured, 110000);
      expect(gs10.exactMonthlyPremium, lessThanOrEqualTo(1000));
      expect(gs10.exceedsBudget, isFalse);
      expect(gs10.estimatedMaturityValue.round(), 162800); // 110k + 110*48*10

      // Check Gram Santosh Mat 50 (20-Yr)
      final gs20 = res.options.firstWhere(
        (o) => o.policyType == PolicyType.gramSantosh && o.termYears == 20,
      );
      expect(gs20.matchedSumAssured, 250000);
      expect(gs20.exactMonthlyPremium, 988);
      expect(gs20.estimatedMaturityValue.round(), 490500);
      expect(gs20.beatsRd, isFalse);

      // Check Gram Sumangal 15-Yr money-back
      final sumangal15 = res.options.firstWhere(
        (o) => o.policyType == PolicyType.gramSumangal && o.termYears == 15,
      );
      expect(sumangal15.matchedSumAssured, 150000);
      expect(sumangal15.exactMonthlyPremium, 983);
      expect(sumangal15.survivalSchedule.length, 4);
    });

    test('clamps matched Sum Assured between Rs 10,000 and Rs 10,00,000 and respects age eligibility', () {
      final finder = PlanFinderCalculator(config);

      final tinyBudget = finder.findMonthlyOptions(entryAge: 30, monthlyBudget: 10);
      for (final opt in tinyBudget.options) {
        expect(opt.matchedSumAssured, 10000);
      }

      final hugeBudget = finder.findMonthlyOptions(entryAge: 30, monthlyBudget: 50000);
      for (final opt in hugeBudget.options) {
        expect(opt.matchedSumAssured, 1000000);
      }

      // Age 45 exceeds Gram Sumangal max entry age (40), keeps Gram Santosh (Mat 50/55/58/60)
      final age45 = finder.findMonthlyOptions(entryAge: 45, monthlyBudget: 1500);
      expect(
        age45.options.any((o) => o.policyType == PolicyType.gramSumangal),
        isFalse,
      );
      expect(age45.options.map((o) => o.selectedOption).toList(), [50, 55, 58, 60]);

      // Lump Sum Comparison covers TD 1/2/3/5, MIS, NSC, KVP
      final lump = finder.compareLumpSum(100000);
      expect(
        lump.items.map((e) => e.id).toList(),
        ['td1', 'td2', 'td3', 'td5', 'mis', 'nsc', 'kvp'],
      );
      final kvp = lump.items.last;
      expect(kvp.totalReturn, 200000);

      final shareMonthly = finder.buildMonthlyFinderShareText(
        finder.findMonthlyOptions(entryAge: 30, monthlyBudget: 1000),
      );
      expect(shareMonthly, contains('5-Yr Post Office RD'));
      expect(shareMonthly, contains('Gram Santosh'));

      final shareLump = finder.buildLumpSumShareText(lump);
      expect(shareLump, contains('Kisan Vikas Patra'));
    });
  });

  group('Quarterly Interest Rate Refresh Reminder', () {
    test('maps calendar quarters and detects same-quarter vs new-quarter triggers', () async {
      expect(RateSyncService.calendarQuarterFor(DateTime(2026, 1, 15)), '2026-Q1');
      expect(RateSyncService.calendarQuarterFor(DateTime(2026, 4, 1)), '2026-Q2');
      expect(RateSyncService.calendarQuarterFor(DateTime(2026, 8, 31)), '2026-Q3');
      expect(RateSyncService.calendarQuarterFor(DateTime(2026, 12, 16)), '2026-Q4');

      // Bundled rates.json has last_verified_date = 2026-12-14 (2026-Q4)
      SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': bundledRawJson});
      final prefs = await SharedPreferences.getInstance();
      final client = _FakeHttpClient(
        (_) async => http.Response(
          bundledRawJson,
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final service = RateSyncService(prefs: prefs, httpClient: client);

      // Same quarter (2026-Q4) -> no reminder
      expect(service.needsQuarterlyRefresh(now: DateTime(2026, 12, 20)), isFalse);

      // New quarter (2027-Q1) -> triggers reminder
      expect(service.needsQuarterlyRefresh(now: DateTime(2027, 1, 1)), isTrue);

      // Explicit fetch in 2027-Q1 records 2027-Q1 & timestamp, clearing reminder
      await service.syncFromGithub(now: DateTime(2027, 1, 2, 10, 30));
      expect(service.getLastSyncedQuarter(), '2027-Q1');
      expect(service.getLastSyncedAt(), DateTime(2027, 1, 2, 10, 30));
      expect(service.needsQuarterlyRefresh(now: DateTime(2027, 2, 15)), isFalse);

      // Next quarter (2027-Q2) triggers reminder again
      expect(service.needsQuarterlyRefresh(now: DateTime(2027, 4, 1)), isTrue);
    });
  });

  group('AppUpdaterService (Semantic Version, Asset Picker & Throttle)', () {
    test('compares semantic versions accurately including 1.4.0 vs 1.5.0', () {
      expect(AppUpdaterService.isVersionNewer('1.5.0', '1.4.0'), isTrue);
      expect(AppUpdaterService.isVersionNewer('v1.5.0', '1.4.0'), isTrue);
      expect(AppUpdaterService.isVersionNewer('1.10.0', '1.4.0'), isTrue);
      expect(AppUpdaterService.isVersionNewer('v1.4.1', '1.4.0'), isTrue);
      expect(AppUpdaterService.isVersionNewer('1.4.0', '1.4.0'), isFalse);
      expect(AppUpdaterService.isVersionNewer('1.4.0', '1.5.0'), isFalse);
      expect(AppUpdaterService.isVersionNewer('v1.4.0-rc.1', '1.4.0'), isFalse);
    });

    test('selects matching arm64/32bit APK asset and respects 12-hour startup throttle', () async {
      const assets = [
        ReleaseApkAsset(
          name: 'BPM-Offline-Companion-v1.5.0-32bit.apk',
          downloadUrl: 'https://example.com/32bit.apk',
          sizeBytes: 24000000,
        ),
        ReleaseApkAsset(
          name: 'BPM-Offline-Companion-v1.5.0-arm64.apk',
          downloadUrl: 'https://example.com/arm64.apk',
          sizeBytes: 27000000,
        ),
      ];

      expect(
        AppUpdaterService.selectBestApkAsset(assets, is64Bit: true)?.name,
        'BPM-Offline-Companion-v1.5.0-arm64.apk',
      );
      expect(
        AppUpdaterService.selectBestApkAsset(assets, is64Bit: false)?.name,
        'BPM-Offline-Companion-v1.5.0-32bit.apk',
      );
      expect(
        AppUpdaterService.selectBestApkAsset(
          const [
            ReleaseApkAsset(
              name: 'universal.apk',
              downloadUrl: 'https://example.com/universal.apk',
              sizeBytes: 1000,
            ),
          ],
          is64Bit: true,
        )?.name,
        'universal.apk',
      );

      var currentTime = DateTime(2026, 12, 16, 10, 0);
      var apiCallCount = 0;

      final fakeDio = Dio()
        ..httpClientAdapter = _FakeDioAdapter((_) async {
          apiCallCount++;
          final payload = jsonEncode({
            'tag_name': 'v1.5.0',
            'html_url': 'https://github.com/kumarsujita6/bpm-offline-companion/releases/tag/v1.5.0',
            'body': 'Release notes',
            'assets': [
              {
                'name': 'BPM-Offline-Companion-v1.5.0-arm64.apk',
                'browser_download_url': 'https://example.com/arm64.apk',
                'size': 27500000,
              },
              {
                'name': 'BPM-Offline-Companion-v1.5.0-32bit.apk',
                'browser_download_url': 'https://example.com/32bit.apk',
                'size': 24500000,
              },
            ],
          });
          return ResponseBody.fromString(
            payload,
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final updater = AppUpdaterService(
        prefs: prefs,
        dio: fakeDio,
        currentVersionProvider: () async => '1.4.0',
        clock: () => currentTime,
        is64BitOverride: true,
      );

      // First startup check queries API
      final first = await updater.tryCheckForUpdateOnStartup();
      expect(first, isNotNull);
      expect(first!.version, '1.5.0');
      expect(first.apkAsset.name, 'BPM-Offline-Companion-v1.5.0-arm64.apk');
      expect(apiCallCount, 1);

      // Within 12 hours -> throttled (no network call)
      currentTime = currentTime.add(const Duration(hours: 6));
      expect(await updater.tryCheckForUpdateOnStartup(), isNull);
      expect(apiCallCount, 1);

      // Manual check bypasses throttle
      final manual = await updater.checkForUpdates();
      expect(manual.status, UpdateCheckStatus.updateAvailable);
      expect(apiCallCount, 2);

      // After >= 12 hours -> startup check runs again
      currentTime = currentTime.add(const Duration(hours: 12));
      expect(await updater.tryCheckForUpdateOnStartup(), isNotNull);
      expect(apiCallCount, 3);
    });

    test('verifies SHA-256 sidecar checksum and rejects corrupted or unverified APKs', () async {
      final tmpDir = await Directory.systemTemp.createTemp('poc_upd_sha_');
      addTearDown(() => tmpDir.delete(recursive: true));

      final payloadBytes = utf8.encode('fake-apk-bytes');
      const expectedBadHash = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

      final fakeDio = Dio()
        ..httpClientAdapter = _FakeDioAdapter((options) async {
          if (options.uri.path.endsWith('.sha256')) {
            return ResponseBody.fromString('$expectedBadHash  test.apk\n', 200);
          }
          return ResponseBody.fromBytes(payloadBytes, 200);
        });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final updater = AppUpdaterService(
        prefs: prefs,
        dio: fakeDio,
        tempDirProvider: () async => tmpDir,
      );

      const badRelease = AppReleaseInfo(
        tagName: 'v1.5.0',
        version: '1.5.0',
        releaseNotes: 'Test',
        htmlUrl: 'https://example.com',
        apkAsset: ReleaseApkAsset(
          name: 'test.apk',
          downloadUrl: 'https://example.com/test.apk',
          sizeBytes: 14,
        ),
        sha256Asset: ReleaseApkAsset(
          name: 'test.apk.sha256',
          downloadUrl: 'https://example.com/test.apk.sha256',
          sizeBytes: 75,
        ),
      );

      await expectLater(
        () => updater.downloadApk(badRelease, onProgress: (_, _) {}),
        throwsA(isA<SecurityException>()),
      );

      // Missing sidecar must also abort
      const noShaRelease = AppReleaseInfo(
        tagName: 'v1.5.0',
        version: '1.5.0',
        releaseNotes: 'Test',
        htmlUrl: 'https://example.com',
        apkAsset: ReleaseApkAsset(
          name: 'test.apk',
          downloadUrl: 'https://example.com/test.apk',
          sizeBytes: 14,
        ),
      );
      await expectLater(
        () => updater.downloadApk(noShaRelease, onProgress: (_, _) {}),
        throwsFormatException,
      );
    });
  });
}
