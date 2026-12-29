import 'dart:io';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:bpmhelper/models/rates_config.dart';
import 'package:bpmhelper/screens/barcode_display_screen.dart';
import 'package:bpmhelper/screens/barcode_relay_screen.dart';
import 'package:bpmhelper/screens/home_dashboard_screen.dart';
import 'package:bpmhelper/screens/pli_rpli_screen.dart';
import 'package:bpmhelper/screens/rate_manager_screen.dart';
import 'package:bpmhelper/screens/scheme_comparison_screen.dart';
import 'package:bpmhelper/screens/small_savings_screen.dart';
import 'package:bpmhelper/screens/td_commission_bill_screen.dart';
import 'package:bpmhelper/services/barcode_relay_service.dart';
import 'package:bpmhelper/services/rate_sync_service.dart';
import 'package:bpmhelper/services/td_commission_service.dart';
import 'package:bpmhelper/theme/app_theme.dart';
import 'package:bpmhelper/widgets/customer_summary_card.dart';
import 'package:bpmhelper/widgets/motion_ui/motion_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String rawRates;
  late RatesConfig config;

  setUpAll(() {
    rawRates = File('assets/data/rates.json').readAsStringSync();
    config = RatesConfig.parseAndValidate(rawRates);
  });

  for (final brightness in [Brightness.dark, Brightness.light]) {
    final modeLabel = brightness == Brightness.dark ? 'AMOLED Dark' : 'Daylight Light';

    group('High-Contrast UI Polish Tests ($modeLabel)', () {
      testWidgets('HomeDashboardScreen uses solid cards (no muddy LiquidGlassSurface) and crisp header on 360dp', (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final sync = RateSyncService(prefs: prefs, clock: () => DateTime(2026, 12, 16));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(brightness),
            home: HomeDashboardScreen(
              rateSyncService: sync,
              ratesConfig: config,
              onRatesUpdated: (_) {},
              isDarkMode: brightness == Brightness.dark,
              onToggleTheme: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LiquidGlassSurface), findsNothing);
        expect(find.byType(SpotlightCard), findsNothing);
        expect(find.byType(BorderBeam), findsNothing);
        expect(find.text('Post Office Companion'), findsOneWidget);
        expect(find.text('Instant maturity & interest calculators'), findsOneWidget);
        final err = tester.takeException();
        expect(err, isNull, reason: err is FlutterError ? err.toStringDeep() : '$err');
      });

      testWidgets('All financial calculators and RateManager render with zero LiquidGlassSurface and zero overflow', (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final sync = RateSyncService(prefs: prefs, clock: () => DateTime(2026, 12, 16));
        final tdService = TdCommissionService(prefs: prefs);

        final screens = <Widget>[
          SmallSavingsScreen(ratesConfig: config),
          PliRpliScreen(ratesConfig: config),
          SchemeComparisonScreen(ratesConfig: config),
          TdCommissionBillScreen(service: tdService, tdIncentiveRules: config.tdIncentiveRules),
          RateManagerScreen(rateSyncService: sync, initialRates: config, onRatesUpdated: (_) {}),
        ];

        for (final screen in screens) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.build(brightness),
              home: screen,
            ),
          );
          await tester.pumpAndSettle();
          final err = tester.takeException();
          expect(err, isNull, reason: '${screen.runtimeType}: ${err is FlutterError ? err.toStringDeep() : err}');
          expect(find.byType(LiquidGlassSurface), findsNothing);
          expect(find.byType(SpotlightCard), findsNothing);
        }

        // Verify SmallSavings AppBar uses concise non-truncating title.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(brightness),
            home: SmallSavingsScreen(ratesConfig: config),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Small Savings'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(CustomerSummaryCard),
            matching: find.byType(BorderBeam),
          ),
          findsOneWidget,
        );
      });

      testWidgets('AppPageRoute is strictly opaque with zero translucent ghosting', (tester) async {
        final route = AppPageRoute<void>(builder: (_) => const SizedBox());
        expect(route.opaque, isTrue);
        expect(route.transitionDuration, const Duration(milliseconds: 240));
      });

      testWidgets('BarcodeDisplayScreen keeps BarcodeWidget free of glass, spotlight, and beam FX', (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final relay = BarcodeRelayService(prefs: prefs);
        await relay.addArticle('EE123456789IN');
        final items = relay.loadBatch();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(brightness),
            home: BarcodeDisplayScreen(
              relayService: relay,
              initialItems: items,
              enableWakelock: false,
              enableMaxBrightness: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final barcodeFinder = find.byType(BarcodeWidget);
        expect(barcodeFinder, findsOneWidget);
        final barcodeWidget = tester.widget<BarcodeWidget>(barcodeFinder);
        expect(barcodeWidget.color, const Color(0xFF000000));
        expect(barcodeWidget.backgroundColor, const Color(0xFFFFFFFF));

        // Guardrail: never wrap the rendered barcode in glass, spotlight, or beam effects.
        expect(find.ancestor(of: barcodeFinder, matching: find.byType(LiquidGlassSurface)), findsNothing);
        expect(find.ancestor(of: barcodeFinder, matching: find.byType(SpotlightCard)), findsNothing);
        expect(find.ancestor(of: barcodeFinder, matching: find.byType(BorderBeam)), findsNothing);
      });

      testWidgets('BarcodeRelayScreen renders cleanly with zero LiquidGlassSurface over scanner', (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final relay = BarcodeRelayService(prefs: prefs);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(brightness),
            home: BarcodeRelayScreen(
              relayService: relay,
              enableScanner: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(LiquidGlassSurface), findsNothing);
      });
    });
  }
}
