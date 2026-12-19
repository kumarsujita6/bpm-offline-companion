import 'dart:convert';
import 'dart:io';

import 'package:bpmhelper/main.dart';
import 'package:bpmhelper/models/rates_config.dart';
import 'package:bpmhelper/screens/pli_rpli_screen.dart';
import 'package:bpmhelper/screens/scheme_comparison_screen.dart';
import 'package:bpmhelper/services/app_updater_service.dart';
import 'package:bpmhelper/services/rate_sync_service.dart';
import 'package:dio/dio.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoDatePicker;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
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
  ) =>
      _handler(options);
}

void main() {
  testWidgets('Home dashboard launches offline with minimal UI and opens RD pitch view', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': raw});
    final prefs = await SharedPreferences.getInstance();
    final service = RateSyncService(
      prefs: prefs,
      clock: () => DateTime(2026, 12, 16),
    );
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      BpmOfflineCompanionApp(
        rateSyncService: service,
        initialRates: rates,
        enableAutoSyncOnStartup: false,
        enableAutoUpdateCheckOnStartup: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Post Office Companion'), findsOneWidget);
    expect(find.text('Q3 FY 2026-27 • Offline'), findsOneWidget);
    expect(find.text('Small Savings Calculators'), findsOneWidget);
    expect(find.text('Plan Finder & Compare'), findsOneWidget);
    expect(find.text('PLI & RPLI Insurance Calculator'), findsOneWidget);
    expect(find.text('Article Tracker'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Barcode Relay'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Barcode Relay'), findsOneWidget);

    final homeScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Developed & Hosted by Sujit Kumar Mishra'),
      200,
      scrollable: homeScroll,
    );
    expect(find.text('Developed & Hosted by Sujit Kumar Mishra'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('5-Yr RD').first,
      -300,
      scrollable: homeScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('5-Yr RD').first);
    await tester.pumpAndSettle();

    expect(find.text('Customer Summary Card'), findsOneWidget);
    expect(find.text('₹71,366'), findsWidgets);

    await tester.tap(find.text('ଓଡ଼ିଆ'));
    await tester.pumpAndSettle();

    expect(find.text('ଗ୍ରାହକ ସାରାଂଶ (Customer View)'), findsOneWidget);
  });

  testWidgets('Quarterly reminder banner shows on new quarter and clears on Refresh Now', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    final refreshedMap = jsonDecode(raw) as Map<String, dynamic>;
    refreshedMap['quarter_label'] = 'Q4 FY 2026-27 (01 Jan 2027 - 31 Mar 2027)';
    refreshedMap['last_verified_date'] = '2027-01-02';

    SharedPreferences.setMockInitialValues({
      'bpm_rates_json_v1': raw,
      'bpm_rates_last_synced_quarter_v1': '2026-Q3',
    });
    final prefs = await SharedPreferences.getInstance();
    final client = _FakeHttpClient(
      (_) async => http.Response(
        jsonEncode(refreshedMap),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    final service = RateSyncService(
      prefs: prefs,
      httpClient: client,
      clock: () => DateTime(2026, 12, 16),
    );
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      BpmOfflineCompanionApp(
        rateSyncService: service,
        initialRates: rates,
        enableAutoSyncOnStartup: false,
        enableAutoUpdateCheckOnStartup: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('New Quarter Started! Please refresh interest rates to avoid calculation mistakes.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Refresh Now'));
    await tester.pumpAndSettle();

    expect(
      find.text('New Quarter Started! Please refresh interest rates to avoid calculation mistakes.'),
      findsNothing,
    );
    expect(find.text('Q4 FY 2026-27 • Offline'), findsOneWidget);
  });

  testWidgets('Startup auto-sync, app update banner, and Rate Manager settings work cleanly', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    final newerMap = jsonDecode(raw) as Map<String, dynamic>;
    newerMap['quarter_label'] = 'Q4 FY 2026-27 (Test Sync)';
    newerMap['last_verified_date'] = '2027-01-01';

    SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': raw});
    final prefs = await SharedPreferences.getInstance();
    final client = _FakeHttpClient(
      (_) async => http.Response(
        jsonEncode(newerMap),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    final service = RateSyncService(
      prefs: prefs,
      httpClient: client,
      clock: () => DateTime(2026, 12, 16),
    );
    final fakeDio = Dio()
      ..httpClientAdapter = _FakeDioAdapter((options) async {
        if (options.uri.path.endsWith('.sha256')) {
          return ResponseBody.fromString(
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  Post-Office-Companion-v1.5.0-arm64.apk\n',
            200,
          );
        }
        if (options.uri.path.endsWith('.apk')) {
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'Simulated offline download',
          );
        }
        final payload = jsonEncode({
          'tag_name': 'v1.6.0',
          'html_url': 'https://example.com',
          'body': 'New version changelog',
          'assets': [
            {
              'name': 'Post-Office-Companion-v1.6.0-arm64.apk',
              'browser_download_url': 'https://example.com/arm64.apk',
              'size': 27500000,
            },
            {
              'name': 'Post-Office-Companion-v1.6.0-arm64.apk.sha256',
              'browser_download_url': 'https://example.com/arm64.apk.sha256',
              'size': 110,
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
    final updater = AppUpdaterService(
      prefs: prefs,
      dio: fakeDio,
      currentVersionProvider: () async => '1.4.0',
      tempDirProvider: () async => Directory.systemTemp,
      is64BitOverride: true,
    );
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      BpmOfflineCompanionApp(
        rateSyncService: service,
        appUpdaterService: updater,
        initialRates: rates,
        enableAutoSyncOnStartup: true,
        enableAutoUpdateCheckOnStartup: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Updated rates synced (Q4 FY 2026-27 (Test Sync))'), findsOneWidget);
    expect(find.text('Update Available (v1.6.0)'), findsOneWidget);
    expect(find.text('Update Now'), findsOneWidget);

    // Tapping Update Now shows size/changelog consent dialog first; tapping Download & Install handles offline error
    await tester.tap(find.text('Update Now'));
    await tester.pumpAndSettle();
    expect(find.text('Update Ready (v1.6.0)'), findsOneWidget);
    expect(find.text('Download & Install'), findsOneWidget);
    await tester.tap(find.text('Download & Install'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('Update Interrupted'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Rate Manager & Sync'));
    await tester.pumpAndSettle();

    expect(find.text('Check for Latest Rates'), findsOneWidget);
    expect(find.text('Custom GitHub Raw rates.json URL'), findsNothing);

    await tester.tap(find.text('Advanced'));
    await tester.pumpAndSettle();

    expect(find.text('Custom GitHub Raw rates.json URL'), findsOneWidget);

    await tester.tap(find.text('Settings & About'));
    await tester.pumpAndSettle();

    final scrollable = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('About & App Updates'),
      300,
      scrollable: scrollable,
    );
    expect(find.text('About & App Updates'), findsOneWidget);
    expect(find.text('v1.5.0'), findsOneWidget);
    expect(find.text('Check for Updates'), findsOneWidget);
  });

  testWidgets('PLI/RPLI supports Date of Birth manual DD-MM-YYYY and Cupertino wheel picker', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      MaterialApp(
        home: PliRpliScreen(ratesConfig: rates),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Date of Birth'));
    await tester.pumpAndSettle();

    final dobField = find.widgetWithText(TextField, 'Date of Birth (DD-MM-YYYY)');
    expect(dobField, findsOneWidget);

    await tester.enterText(dobField, '01011995');
    await tester.pumpAndSettle();
    expect(find.text('01-01-1995'), findsOneWidget);
    expect(find.textContaining('Age Next Birthday:'), findsOneWidget);

    // Open CupertinoDatePicker modal sheet and tap Done
    await tester.tap(find.byTooltip('Open Date Wheel Picker'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), findsNothing);
  });

  testWidgets('SchemeComparisonScreen displays RD baseline, auto-matched RPLI, filters, and Lump Sum tab', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      MaterialApp(
        home: SchemeComparisonScreen(ratesConfig: rates),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Plan Finder & Compare'), findsOneWidget);
    final verticalListScrollable = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('5-Year Post Office RD (Baseline)'),
      200,
      scrollable: verticalListScrollable,
    );
    expect(find.text('5-Year Post Office RD (Baseline)'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Auto-Matched RPLI Options (9)'),
      200,
      scrollable: verticalListScrollable,
    );
    expect(find.text('Auto-Matched RPLI Options (9)'), findsOneWidget);
    expect(find.text('Beats RD'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('5–10 Yr'),
      -200,
      scrollable: verticalListScrollable,
    );
    await tester.tap(find.text('5–10 Yr'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Auto-Matched RPLI Options (2)'),
      200,
      scrollable: verticalListScrollable,
    );
    expect(find.text('Auto-Matched RPLI Options (2)'), findsOneWidget);

    await tester.tap(find.text('Lump Sum Comparison'));
    await tester.pumpAndSettle();

    expect(find.text('1-Year Time Deposit (TD)'), findsOneWidget);
    final lumpScrollable = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Monthly Income Scheme (MIS)'),
      200,
      scrollable: lumpScrollable,
    );
    expect(find.text('Monthly Income Scheme (MIS)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Kisan Vikas Patra (KVP)'),
      200,
      scrollable: lumpScrollable,
    );
    expect(find.text('National Savings Certificate (NSC)'), findsOneWidget);
    expect(find.text('Kisan Vikas Patra (KVP)'), findsOneWidget);
  });

  testWidgets('TD Commission Bill opens from dashboard, adds entry, and updates live total', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': raw});
    final prefs = await SharedPreferences.getInstance();
    final service = RateSyncService(
      prefs: prefs,
      clock: () => DateTime(2026, 12, 16),
    );
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      BpmOfflineCompanionApp(
        rateSyncService: service,
        initialRates: rates,
        enableAutoSyncOnStartup: false,
        enableAutoUpdateCheckOnStartup: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('TD Commission Bill'), 250);
    await tester.pumpAndSettle();
    await tester.tap(find.text('TD Commission Bill'));
    await tester.pumpAndSettle();

    expect(find.text('Add TD Account'), findsOneWidget);

    await tester.tap(find.text('Add TD Account'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Account No.'), '1234567890');
    await tester.enterText(find.widgetWithText(TextFormField, 'PR No.'), 'PR-42');
    await tester.enterText(find.widgetWithText(TextFormField, 'Name of Depositor'), 'Sita Devi');
    await tester.enterText(find.widgetWithText(TextFormField, 'Deposit Amount (₹)'), '50000');
    await tester.pumpAndSettle();

    expect(find.text('₹250.00'), findsOneWidget);

    await tester.tap(find.text('Save Entry'));
    await tester.pumpAndSettle();

    expect(find.text('Sita Devi'), findsOneWidget);
    expect(find.text('₹250.00'), findsWidgets);
    expect(find.text('Rupees (in words): Two Hundred Fifty Only'), findsOneWidget);
  });
}
