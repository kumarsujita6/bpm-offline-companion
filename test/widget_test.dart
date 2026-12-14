import 'dart:convert';
import 'dart:io';

import 'package:bpmhelper/main.dart';
import 'package:bpmhelper/models/rates_config.dart';
import 'package:bpmhelper/services/rate_sync_service.dart';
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

void main() {
  testWidgets('Home dashboard launches offline and toggles to Odia in RD pitch view', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': raw});
    final prefs = await SharedPreferences.getInstance();
    final service = RateSyncService(prefs: prefs);
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      BpmOfflineCompanionApp(
        rateSyncService: service,
        initialRates: rates,
        enableAutoSyncOnStartup: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BPM Offline Companion'), findsOneWidget);
    expect(find.text('Small Savings Calculators'), findsOneWidget);
    expect(find.text('PLI & RPLI Insurance Calculator'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Developed & Hosted by Sujit Kumar Mishra'),
      200,
    );
    expect(find.text('Developed & Hosted by Sujit Kumar Mishra'), findsOneWidget);
    expect(find.text('BPM, Ghodapalan BO, KabiSuryanagar SO'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('100% OFFLINE • INDIA POST GDS BPM'),
      -300,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('5-Yr RD'));
    await tester.pumpAndSettle();

    expect(find.text('Customer Summary Card'), findsOneWidget);
    expect(find.text('₹71,366'), findsWidgets);

    await tester.tap(find.text('ଓଡ଼ିଆ'));
    await tester.pumpAndSettle();

    expect(find.text('ଗ୍ରାହକ ସାରାଂଶ (Customer View)'), findsOneWidget);
  });

  testWidgets('Startup auto-sync shows snackbar when newer rates arrive and Rate Manager hides URL under Advanced', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    final newerMap = jsonDecode(raw) as Map<String, dynamic>;
    newerMap['quarter_label'] = 'Q4 FY 2026-27 (Test Sync)';
    newerMap['last_verified_date'] = '2027-01-01';

    SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': raw});
    final prefs = await SharedPreferences.getInstance();
    final client = _FakeHttpClient((_) async => http.Response(jsonEncode(newerMap), 200));
    final service = RateSyncService(prefs: prefs, httpClient: client);
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      BpmOfflineCompanionApp(
        rateSyncService: service,
        initialRates: rates,
        enableAutoSyncOnStartup: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Updated rates synced (Q4 FY 2026-27 (Test Sync))'), findsOneWidget);

    // Navigate to Rate Manager via AppBar icon
    await tester.tap(find.byTooltip('Rate Manager & Sync'));
    await tester.pumpAndSettle();

    expect(find.text('Check for Latest Rates'), findsOneWidget);
    expect(find.text('Custom GitHub Raw rates.json URL'), findsNothing);

    await tester.tap(find.text('Advanced'));
    await tester.pumpAndSettle();

    expect(find.text('Custom GitHub Raw rates.json URL'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('About This App'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('About This App'), findsOneWidget);
    expect(find.text('v1.1.2'), findsOneWidget);
    expect(find.text('Developed & Hosted by Sujit Kumar Mishra'), findsOneWidget);
    expect(find.text('BPM, Ghodapalan BO, KabiSuryanagar SO'), findsOneWidget);
  });

  testWidgets('TD Commission Bill opens from dashboard, adds entry, and updates live total', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': raw});
    final prefs = await SharedPreferences.getInstance();
    final service = RateSyncService(prefs: prefs);
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      BpmOfflineCompanionApp(
        rateSyncService: service,
        initialRates: rates,
        enableAutoSyncOnStartup: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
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

    // Default term is 1 Year (0.5%) -> Rs 250.00
    expect(find.text('₹250.00'), findsOneWidget);

    await tester.tap(find.text('Save Entry'));
    await tester.pumpAndSettle();

    expect(find.text('Sita Devi'), findsOneWidget);
    expect(find.text('₹250.00'), findsWidgets);
    expect(find.text('Rupees (in words): Two Hundred Fifty Only'), findsOneWidget);
  });
}
