import 'dart:convert';
import 'dart:io';

import 'package:bpmhelper/calculators/plan_finder_calculator.dart';
import 'package:bpmhelper/calculators/pli_rpli_calculator.dart';
import 'package:bpmhelper/constants/app_info.dart';
import 'package:bpmhelper/models/rates_config.dart';
import 'package:bpmhelper/screens/pli_rpli_screen.dart';
import 'package:bpmhelper/screens/scheme_comparison_screen.dart';
import 'package:bpmhelper/services/app_updater_service.dart';
import 'package:bpmhelper/services/rate_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String bundledRawJson;
  late RatesConfig config;

  setUpAll(() {
    bundledRawJson = File('assets/data/rates.json').readAsStringSync();
    config = RatesConfig.parseAndValidate(bundledRawJson);
  });

  group('v1.4.1 App Branding & In-Place Update Compatibility', () {
    test('uses Post Office Companion display name while keeping package/GitHub URLs unchanged', () {
      expect(AppInfo.appName, 'Post Office Companion');
      expect(AppInfo.appVersion, '1.4.1');
      expect(
        AppInfo.slipFooter,
        'Prepared via Post Office Companion | Ghodapalan BO, KabiSuryanagar SO',
      );
      expect(
        RateSyncService.defaultGithubUrl,
        'https://raw.githubusercontent.com/kumarsujita6/bpm-offline-companion/main/assets/data/rates.json',
      );
      expect(
        AppUpdaterService.latestReleaseApiUrl,
        'https://api.github.com/repos/kumarsujita6/bpm-offline-companion/releases/latest',
      );
    });
  });

  group('v1.4.1 PLI & RPLI Tables and Modal Rebate Safeguard', () {
    test('RPLI Gram Santosh Age 44, Maturity Age 50, SA 1,20,000 calculates cleanly across all 4 modes', () {
      final calc = PliRpliCalculator(config);

      final monthly = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.gramSantosh,
          entryAge: 44,
          selectedOption: 50,
          sumAssured: 120000,
          paymentMode: PaymentMode.monthly,
        ),
      );
      expect(monthly.isAvailable, isTrue);
      expect(monthly.isCalculatedViaModalRebate, isFalse);
      expect(monthly.ratePer1000, 14.45);
      expect(monthly.netPayableYear1, 1728.0); // 1734 - 6

      final quarterly = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.gramSantosh,
          entryAge: 44,
          selectedOption: 50,
          sumAssured: 120000,
          paymentMode: PaymentMode.quarterly,
        ),
      );
      expect(quarterly.isAvailable, isTrue);
      expect(quarterly.isCalculatedViaModalRebate, isFalse);
      expect(quarterly.ratePer1000, 43.2);
      expect(quarterly.netPayableYear1, 5166.0); // 5184 - 18

      final halfYearly = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.gramSantosh,
          entryAge: 44,
          selectedOption: 50,
          sumAssured: 120000,
          paymentMode: PaymentMode.halfYearly,
        ),
      );
      expect(halfYearly.isAvailable, isTrue);
      expect(halfYearly.isCalculatedViaModalRebate, isFalse);
      expect(halfYearly.ratePer1000, 86.15);
      expect(halfYearly.basePremium, 10338.0);
      expect(halfYearly.highSaRebate, 36.0);
      expect(halfYearly.netPayableYear1, 10302.0);

      final yearly = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.gramSantosh,
          entryAge: 44,
          selectedOption: 50,
          sumAssured: 120000,
          paymentMode: PaymentMode.yearly,
        ),
      );
      expect(yearly.isAvailable, isTrue);
      expect(yearly.isCalculatedViaModalRebate, isFalse);
      expect(yearly.ratePer1000, 171.35);
      expect(yearly.netPayableYear1, 20490.0); // 20562 - 72
    });

    test('all 8 PLI and RPLI plans calculate cleanly across Monthly, Quarterly, Half-Yearly, and Yearly', () {
      final calc = PliRpliCalculator(config);
      final sampleInputs = [
        (PolicyType.santosh, 30, 50),
        (PolicyType.suraksha, 30, 60),
        (PolicyType.sumangal, 30, 15),
        (PolicyType.yugalSuraksha, 30, 15),
        (PolicyType.gramSantosh, 30, 50),
        (PolicyType.gramSuraksha, 30, 60),
        (PolicyType.gramSumangal, 30, 15),
        (PolicyType.gramPriya, 30, 10),
      ];

      for (final (policy, age, opt) in sampleInputs) {
        for (final mode in PaymentMode.values) {
          final res = calc.calculate(
            PliRpliInput(
              policyType: policy,
              entryAge: age,
              spouseAge: policy == PolicyType.yugalSuraksha ? 28 : null,
              selectedOption: opt,
              sumAssured: 100000,
              paymentMode: mode,
            ),
          );
          expect(
            res.isAvailable,
            isTrue,
            reason: '$policy ($mode) should never fail with missing table',
          );
          expect(res.netPayableYear1, greaterThan(0));
        }
      }
    });

    test('modal rebate fallback applies exact Q=M*3, HY=M*6*0.99, Y=M*12*0.98 formula and note when table is absent', () {
      // Simulate a missing Half-Yearly & Yearly cell in Gram Santosh (edge case)
      final raw = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      final gsTables =
          (raw['pli_rpli_premium_tables'] as Map<String, dynamic>)['gram_santosh']['tables']
              as Map<String, dynamic>;
      (gsTables['quarterly']['rates'] as Map<String, dynamic>)['44'].remove('50');
      (gsTables['half_yearly']['rates'] as Map<String, dynamic>)['44'].remove('50');
      (gsTables['yearly']['rates'] as Map<String, dynamic>)['44'].remove('50');

      final edgeConfig = RatesConfig.fromJson(raw);
      final calc = PliRpliCalculator(edgeConfig);

      // Monthly rate for Age 44 Mat 50 is 14.45 -> Base monthly for 1,20,000 SA = 1734.0
      final q = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.gramSantosh,
          entryAge: 44,
          selectedOption: 50,
          sumAssured: 120000,
          paymentMode: PaymentMode.quarterly,
        ),
      );
      expect(q.isAvailable, isTrue);
      expect(q.isCalculatedViaModalRebate, isTrue);
      expect(q.basePremium, (1734.0 * 3).roundToDouble()); // 5202
      expect(q.netPayableYear1, 5202.0 - 18.0); // 5184
      expect(q.toSummary().notesEn.join(' '), contains('Calculated via standard modal rebate'));

      final hy = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.gramSantosh,
          entryAge: 44,
          selectedOption: 50,
          sumAssured: 120000,
          paymentMode: PaymentMode.halfYearly,
        ),
      );
      expect(hy.isAvailable, isTrue);
      expect(hy.isCalculatedViaModalRebate, isTrue);
      expect(hy.basePremium, (1734.0 * 6 * 0.99).roundToDouble()); // 10300
      expect(hy.netPayableYear1, 10300.0 - 36.0); // 10264
      expect(hy.toSummary().notesEn.join(' '), contains('Calculated via standard modal rebate'));

      final y = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.gramSantosh,
          entryAge: 44,
          selectedOption: 50,
          sumAssured: 120000,
          paymentMode: PaymentMode.yearly,
        ),
      );
      expect(y.isAvailable, isTrue);
      expect(y.isCalculatedViaModalRebate, isTrue);
      expect(y.basePremium, (1734.0 * 12 * 0.98).roundToDouble()); // 20392
      expect(y.netPayableYear1, 20392.0 - 72.0); // 20320
      expect(y.toSummary().notesEn.join(' '), contains('Calculated via standard modal rebate'));
    });
  });

  group('v1.4.1 Smart Plan Finder (Quarterly, Half-Yearly, Yearly & PLI)', () {
    test('computes Monthly Equivalent RD rounded to nearest Rs 10 multiple', () {
      expect(
        PlanFinderCalculator.computeRdMonthlyDeposit(
          budget: 1000,
          paymentMode: PaymentMode.monthly,
        ),
        1000,
      );
      expect(
        PlanFinderCalculator.computeRdMonthlyDeposit(
          budget: 5000,
          paymentMode: PaymentMode.quarterly,
        ),
        1670,
      );
      expect(
        PlanFinderCalculator.computeRdMonthlyDeposit(
          budget: 10000,
          paymentMode: PaymentMode.halfYearly,
        ),
        1670,
      );
      expect(
        PlanFinderCalculator.computeRdMonthlyDeposit(
          budget: 20000,
          paymentMode: PaymentMode.yearly,
        ),
        1670,
      );
    });

    test('reverse-matches RPLI options accurately for Rs 10,000 Half-Yearly, Rs 5,000 Quarterly, and Rs 20,000 Yearly', () {
      final finder = PlanFinderCalculator(config);
      final pliCalc = PliRpliCalculator(config);

      // 1. ₹10,000 Half-Yearly at Age 30
      final hyRes = finder.findPlanOptions(
        entryAge: 30,
        budget: 10000,
        paymentMode: PaymentMode.halfYearly,
        category: 'RPLI',
      );
      expect(hyRes.paymentMode, PaymentMode.halfYearly);
      expect(hyRes.isRdMonthlyEquivalent, isTrue);
      expect(hyRes.rdBaseline.monthlyDeposit, 1670);
      expect(hyRes.options.length, 9);

      for (final opt in hyRes.options) {
        final direct = pliCalc.calculate(
          PliRpliInput(
            policyType: opt.policyType,
            entryAge: 30,
            selectedOption: opt.selectedOption,
            sumAssured: opt.matchedSumAssured,
            paymentMode: PaymentMode.halfYearly,
          ),
        );
        expect(opt.exactPeriodicPremium, direct.netPayableYear1);
        expect(opt.matchedSumAssured % 10000, 0);
      }

      // Check Gram Santosh Mat 50 (20-Yr) at ₹10,000 Half-Yearly
      final gs20Hy = hyRes.options.firstWhere(
        (o) => o.policyType == PolicyType.gramSantosh && o.termYears == 20,
      );
      // Age 30 Mat 50 HY rate = 23.45 -> 4,30,000 SA => 430*23.45 - 21*6 = 10083.5 - 126 = 9958
      // vs 4,40,000 SA => 440*23.45 - 22*6 = 10318 - 132 = 10186 -> 9958 is closer to 10,000!
      expect(gs20Hy.matchedSumAssured, 430000);
      expect(gs20Hy.exactPeriodicPremium, 9958);
      expect(gs20Hy.budgetDifference, -42);

      final shareHy = finder.buildPlanFinderShareText(hyRes);
      expect(shareHy, contains('Half-Yearly Deposit: ₹10,000'));
      expect(shareHy, contains('5-Yr RD Equivalent (~₹1,670/mo — RD requires monthly deposits)'));
      expect(shareHy, contains('Half-Yearly Premium: ₹9,958'));
      expect(shareHy, contains('Prepared via Post Office Companion'));

      // 2. ₹5,000 Quarterly at Age 30
      final qRes = finder.findPlanOptions(
        entryAge: 30,
        budget: 5000,
        paymentMode: PaymentMode.quarterly,
        category: 'RPLI',
      );
      expect(qRes.rdBaseline.monthlyDeposit, 1670);
      expect(qRes.options.length, 9);
      for (final opt in qRes.options) {
        final direct = pliCalc.calculate(
          PliRpliInput(
            policyType: opt.policyType,
            entryAge: 30,
            selectedOption: opt.selectedOption,
            sumAssured: opt.matchedSumAssured,
            paymentMode: PaymentMode.quarterly,
          ),
        );
        expect(opt.exactPeriodicPremium, direct.netPayableYear1);
      }

      // 3. ₹20,000 Yearly at Age 30
      final yRes = finder.findPlanOptions(
        entryAge: 30,
        budget: 20000,
        paymentMode: PaymentMode.yearly,
        category: 'RPLI',
      );
      expect(yRes.rdBaseline.monthlyDeposit, 1670);
      expect(yRes.options.length, 9);
      for (final opt in yRes.options) {
        final direct = pliCalc.calculate(
          PliRpliInput(
            policyType: opt.policyType,
            entryAge: 30,
            selectedOption: opt.selectedOption,
            sumAssured: opt.matchedSumAssured,
            paymentMode: PaymentMode.yearly,
          ),
        );
        expect(opt.exactPeriodicPremium, direct.netPayableYear1);
      }
    });

    test('supports PLI (Govt) plans in Smart Plan Finder including modal rebate fallback for Sumangal', () {
      final finder = PlanFinderCalculator(config);
      final res = finder.findPlanOptions(
        entryAge: 30,
        budget: 10000,
        paymentMode: PaymentMode.halfYearly,
        category: 'PLI',
      );
      expect(res.category, 'PLI');
      expect(res.options.length, 9); // 7 Santosh + 2 Sumangal
      expect(res.options.any((o) => o.policyType == PolicyType.santosh), isTrue);
      expect(res.options.any((o) => o.policyType == PolicyType.sumangal), isTrue);

      final sumangal15 = res.options.firstWhere(
        (o) => o.policyType == PolicyType.sumangal && o.termYears == 15,
      );
      expect(sumangal15.isCalculatedViaModalRebate, isTrue);
      expect(sumangal15.matchedSumAssured, greaterThanOrEqualTo(20000));
    });
  });

  group('v1.4.1 Widget Verification', () {
    testWidgets('Smart Plan Finder toggles PLI/RPLI, frequency chips, dynamic quick chips & RD equivalent', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SchemeComparisonScreen(ratesConfig: config),
        ),
      );
      await tester.pumpAndSettle();

      // Defaults: RPLI, Monthly, ₹1,000, chips [500, 1000, 2000, 5000]
      expect(find.text('Monthly Budget (₹)'), findsOneWidget);
      expect(find.text('₹2,000'), findsOneWidget);
      expect(find.text('₹5,000'), findsOneWidget);

      // Switch to Half-Yearly
      await tester.tap(find.text('Half-Yearly'));
      await tester.pumpAndSettle();

      expect(find.text('Half-Yearly Budget (₹)'), findsOneWidget);
      expect(find.text('₹15,000'), findsOneWidget);
      expect(find.text('₹25,000'), findsOneWidget);

      final scrollable = find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first;

      await tester.scrollUntilVisible(
        find.text('5-Yr RD Equivalent (~₹1,670/mo — RD requires monthly deposits)'),
        200,
        scrollable: scrollable,
      );
      expect(
        find.text('5-Yr RD Equivalent (~₹1,670/mo — RD requires monthly deposits)'),
        findsOneWidget,
      );

      // Switch back up to top and select PLI (Govt)
      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('PLI (Govt)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PLI (Govt)'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Auto-Matched PLI Options (9)'),
        200,
        scrollable: scrollable,
      );
      expect(find.text('Auto-Matched PLI Options (9)'), findsOneWidget);
    });

    testWidgets('PliRpliScreen shows modal rebate note for PLI Suraksha Half-Yearly without error', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PliRpliScreen(ratesConfig: config),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('PLI (Govt/Emp)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('PLI • Santosh (Endowment Assurance)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PLI • Suraksha (Whole Life Assurance)').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Half-Yearly'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Half-Yearly'));
      await tester.pumpAndSettle();

      expect(find.text('Official Rate Table Missing for Half-Yearly'), findsNothing);
      expect(find.text('Calculated via standard modal rebate'), findsWidgets);
    });
  });
}
