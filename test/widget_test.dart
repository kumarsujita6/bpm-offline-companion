import 'dart:io';

import 'package:bpmhelper/main.dart';
import 'package:bpmhelper/models/rates_config.dart';
import 'package:bpmhelper/services/rate_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Home dashboard launches offline and toggles to Odia in RD pitch view', (tester) async {
    final raw = File('assets/data/rates.json').readAsStringSync();
    SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': raw});
    final prefs = await SharedPreferences.getInstance();
    final service = RateSyncService(prefs: prefs);
    final rates = RatesConfig.parseAndValidate(raw);

    await tester.pumpWidget(
      BpmOfflineCompanionApp(rateSyncService: service, initialRates: rates),
    );
    await tester.pumpAndSettle();

    expect(find.text('BPM Offline Companion'), findsOneWidget);
    expect(find.text('Small Savings Calculators'), findsOneWidget);
    expect(find.text('PLI & RPLI Insurance Calculator'), findsOneWidget);

    await tester.tap(find.text('5-Yr RD'));
    await tester.pumpAndSettle();

    expect(find.text('Customer Summary Card'), findsOneWidget);
    expect(find.text('₹71,366'), findsWidgets);

    await tester.tap(find.text('ଓଡ଼ିଆ'));
    await tester.pumpAndSettle();

    expect(find.text('ଗ୍ରାହକ ସାରାଂଶ (Customer View)'), findsOneWidget);
  });
}
