import 'dart:convert';
import 'dart:io';

import 'package:bpmhelper/calculators/plan_finder_calculator.dart';
import 'package:bpmhelper/calculators/pli_rpli_calculator.dart';
import 'package:bpmhelper/calculators/small_savings_calculator.dart';
import 'package:bpmhelper/models/rates_config.dart';
import 'package:bpmhelper/models/td_commission_bill.dart';
import 'package:bpmhelper/screens/onboarding_screen.dart';
import 'package:bpmhelper/screens/rate_manager_screen.dart';
import 'package:bpmhelper/screens/slip_preview_screen.dart';
import 'package:bpmhelper/services/app_preferences.dart';
import 'package:bpmhelper/services/rate_sync_service.dart';
import 'package:bpmhelper/services/td_bill_pdf_service.dart';
import 'package:bpmhelper/services/td_commission_service.dart';
import 'package:bpmhelper/utils/age_dob_utils.dart';
import 'package:bpmhelper/utils/indian_currency_formatter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String bundledRawJson;
  late RatesConfig config;

  setUpAll(() {
    bundledRawJson = File('assets/data/rates.json').readAsStringSync();
    config = RatesConfig.parseAndValidate(bundledRawJson);
  });

  group('Golden Small Savings Engine', () {
    test('5-Yr RD rebates for 6, 12, 24, 36, 60 months & default fees / revival limits', () {
      final calc = SmallSavingsCalculator(config.smallSavings);
      final base = 1000.0;

      expect(calc.calculateRd(monthlyDeposit: base, advanceMonths: 6).advanceRebate, 100.0);
      expect(calc.calculateRd(monthlyDeposit: base, advanceMonths: 12).advanceRebate, 400.0);
      expect(calc.calculateRd(monthlyDeposit: base, advanceMonths: 24).advanceRebate, 800.0);
      expect(calc.calculateRd(monthlyDeposit: base, advanceMonths: 36).advanceRebate, 1200.0);
      expect(calc.calculateRd(monthlyDeposit: base, advanceMonths: 60).advanceRebate, 2000.0);

      for (final missed in [1, 2, 3, 4]) {
        final r = calc.calculateRd(monthlyDeposit: base, defaultMonths: missed);
        expect(r.defaultFee, missed * 10.0);
        expect(r.isDiscontinuedRisk, isFalse);
      }
      final fiveMissed = calc.calculateRd(monthlyDeposit: base, defaultMonths: 5);
      expect(fiveMissed.defaultFee, 50.0);
      expect(fiveMissed.isDiscontinuedRisk, isTrue);
    });

    test('SSA 15-yr deposit vs 21-yr maturity gap & PPF monthly 5th-of-month weighting', () {
      final calc = SmallSavingsCalculator(config.smallSavings);
      final ssa = calc.calculateSsa(depositAmount: 150000, isMonthly: false);
      expect(ssa.totalDeposited, 2250000);
      expect(ssa.yearlyBreakdown.length, 21);
      for (var yr = 15; yr < 21; yr++) {
        expect(ssa.yearlyBreakdown[yr].deposit, 0.0);
        expect(ssa.yearlyBreakdown[yr].interest, greaterThan(0));
      }

      final ppfMonthly = calc.calculatePpf(depositAmount: 1000, isMonthly: true);
      expect(ppfMonthly.totalDeposited, 180000);
      // Year 1 interest uses avg 6.5 months weighting (6.5 * 1000 * 7.1% = 461.5)
      expect(ppfMonthly.yearlyBreakdown.first.interest, closeTo(461.5, 0.01));
    });

    test('KVP doubling period respects dynamic config updates', () {
      final custom = config.copyWith(
        smallSavings: config.smallSavings.copyWith(kvpDoublingMonths: 120),
      );
      final kvp = SmallSavingsCalculator(custom.smallSavings).calculateKvp(principal: 50000);
      expect(kvp.doublingMonths, 120);
      expect(kvp.years, 10);
      expect(kvp.remainingMonths, 0);
      expect(kvp.maturityValue, 100000);
    });
  });

  group('Golden PLI/RPLI, Reconciliation & Missing-Table Safety', () {
    test('PLI Santosh summary includes Sum Assured row and reconciles SA + accrued + terminal = maturity', () {
      final res = PliRpliCalculator(config).calculate(
        const PliRpliInput(
          policyType: PolicyType.santosh,
          entryAge: 30,
          selectedOption: 50,
          sumAssured: 100000,
          paymentMode: PaymentMode.monthly,
        ),
      );
      final summary = res.toSummary();
      final saRow = summary.breakdownRows.firstWhere((r) => r.labelEn == 'Sum Assured');
      expect(saRow.labelOr, 'ବୀମା ରାଶି');
      expect(saRow.value, '₹1,00,000');
      expect(summary.gainLabelEn, 'Total Est. Bonus (incl. terminal)');
      expect(summary.gainDisplay, '+₹1,04,200');
      expect(
        res.input.sumAssured + res.estimatedAccruedBonus + res.terminalBonus,
        res.totalEstimatedMaturityValue,
      );
      expect(summary.notesOr.join(' '), contains('ଟର୍ମିନାଲ ବୋନସ'));
      // Zero Odia digits anywhere in summary labels/notes
      final odiaDigits = RegExp(r'[\u0B66-\u0B6F]');
      expect(odiaDigits.hasMatch(summary.notesOr.join(' ')), isFalse);
      for (final row in summary.breakdownRows) {
        expect(odiaDigits.hasMatch(row.labelOr), isFalse);
      }
    });

    test('genuinely missing half-yearly AND monthly table cell returns unavailable (never 0 or monthly*6)', () {
      final raw = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      final santoshTables = (raw['pli_rpli_premium_tables'] as Map<String, dynamic>)['santosh']['tables']
          as Map<String, dynamic>;
      (santoshTables['half_yearly']['rates'] as Map<String, dynamic>)['30'].remove('50');
      (santoshTables['monthly']['rates'] as Map<String, dynamic>)['30'].remove('50');

      final brokenCfg = RatesConfig.fromJson(raw);
      final res = PliRpliCalculator(brokenCfg).calculate(
        const PliRpliInput(
          policyType: PolicyType.santosh,
          entryAge: 30,
          selectedOption: 50,
          sumAssured: 100000,
          paymentMode: PaymentMode.halfYearly,
        ),
      );
      expect(res.isAvailable, isFalse);
      expect(res.unavailableReasonEn, isNotNull);
    });

    test('half-yearly ₹10,000 budget rounds strictly down within budget in ₹10,000 SA multiples', () {
      final finder = PlanFinderCalculator(config);
      final res = finder.findPlanOptions(
        entryAge: 30,
        budget: 10000,
        paymentMode: PaymentMode.halfYearly,
        category: 'RPLI',
      );
      expect(res.options, isNotEmpty);
      for (final opt in res.options) {
        expect(opt.matchedSumAssured % 10000, 0);
        expect(opt.exactPeriodicPremium, lessThanOrEqualTo(10000));
        expect(opt.exceedsBudget, isFalse);
      }

      // Tiny budget flags exceedsBudget instead of pretending ₹10 covers min SA
      final tiny = finder.findPlanOptions(
        entryAge: 30,
        budget: 10,
        paymentMode: PaymentMode.monthly,
        category: 'RPLI',
      );
      expect(tiny.options.every((o) => o.exceedsBudget), isTrue);
    });

    test('DOB-to-ANB handles day before, exact birthday, day after, and Feb 29', () {
      expect(calculateAgeNextBirthday(DateTime(1995, 5, 10), referenceDate: DateTime(2026, 5, 9)), 31);
      expect(calculateAgeNextBirthday(DateTime(1995, 5, 10), referenceDate: DateTime(2026, 5, 10)), 31);
      expect(calculateAgeNextBirthday(DateTime(1995, 5, 10), referenceDate: DateTime(2026, 5, 11)), 32);
      expect(calculateAgeNextBirthday(DateTime(2004, 2, 29), referenceDate: DateTime(2028, 2, 29)), 24);
    });
  });

  group('Rupees-in-Words & Indian Comma Formatter Golden Cases', () {
    test('converts 0, 11-19, 100, 1k, 1L, 1,00,005, 10L, 1Cr, and paise accurately', () {
      expect(indianRupeesToWords(0), 'Zero');
      expect(indianRupeesToWords(11), 'Eleven');
      expect(indianRupeesToWords(12), 'Twelve');
      expect(indianRupeesToWords(13), 'Thirteen');
      expect(indianRupeesToWords(14), 'Fourteen');
      expect(indianRupeesToWords(15), 'Fifteen');
      expect(indianRupeesToWords(16), 'Sixteen');
      expect(indianRupeesToWords(17), 'Seventeen');
      expect(indianRupeesToWords(18), 'Eighteen');
      expect(indianRupeesToWords(19), 'Nineteen');
      expect(indianRupeesToWords(100), 'One Hundred');
      expect(indianRupeesToWords(1000), 'One Thousand');
      expect(indianRupeesToWords(100000), 'One Lakh');
      expect(indianRupeesToWords(100005), 'One Lakh Five');
      expect(indianRupeesToWords(1000000), 'Ten Lakh');
      expect(indianRupeesToWords(10000000), 'One Crore');
      expect(indianRupeesToWords(0.50), 'Zero and Fifty Paise');
      expect(indianRupeesToWords(99.995), 'One Hundred');
    });

    test('IndianCurrencyInputFormatter round-trips cleanly', () {
      final fmt = IndianCurrencyInputFormatter();
      for (final pair in [
        ('0', '0'),
        ('999', '999'),
        ('1000', '1,000'),
        ('12345', '12,345'),
        ('100000', '1,00,000'),
        ('1234567', '12,34,567'),
        ('10000000', '1,00,00,000'),
      ]) {
        final formatted = fmt.formatEditUpdate(
          const TextEditingValue(text: ''),
          TextEditingValue(
            text: pair.$1,
            selection: TextSelection.collapsed(offset: pair.$1.length),
          ),
        );
        expect(formatted.text, pair.$2);
        expect(parseIndianAmount(formatted.text), double.parse(pair.$1));
      }
    });
  });

  group('rates.json Schema Validator, Staleness & Recovery', () {
    test('rejects negative values, absurd typo (71%), missing keys, wrong types, bad date range, and unsupported schema', () {
      // Negative rate
      final neg = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      neg['small_savings']['rd_5yr']['rate'] = -6.7;
      expect(() => RatesConfig.fromJson(neg), throwsFormatException);

      // Absurd typo (71 instead of 7.1)
      final absurd = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      absurd['small_savings']['ppf']['rate'] = 71.0;
      expect(() => RatesConfig.fromJson(absurd), throwsFormatException);

      // Missing key
      final missing = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      missing.remove('quarter_label');
      expect(() => RatesConfig.fromJson(missing), throwsFormatException);

      // Wrong type (string instead of number)
      final wrongType = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      wrongType['small_savings']['sb']['rate'] = '4.0';
      expect(() => RatesConfig.fromJson(wrongType), throwsFormatException);

      // Reversed effective dates
      final badDates = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      badDates['effective_from'] = '2027-03-31';
      badDates['effective_to'] = '2027-01-01';
      expect(() => RatesConfig.fromJson(badDates), throwsFormatException);

      // Unsupported future schema version
      final futureSchema = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      futureSchema['schema_version'] = 99;
      expect(() => RatesConfig.fromJson(futureSchema), throwsFormatException);
    });

    test('rejects HTTP URLs, rejects older effective_from imports, and recovers corrupt active JSON from backup', () async {
      SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': bundledRawJson});
      final prefs = await SharedPreferences.getInstance();
      final service = RateSyncService(prefs: prefs);

      await expectLater(
        () => service.setGithubUrl('http://insecure.example.com/rates.json'),
        throwsFormatException,
      );

      final older = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      older['effective_from'] = '2026-07-01';
      older['effective_to'] = '2026-09-30';
      expect(
        () => service.parseImportCandidate(jsonEncode(older)),
        throwsA(isA<StaleRatesException>()),
      );

      // Trigger backup creation, then corrupt active key -> initialize recovers from backup
      final edited = config.copyWith(
        smallSavings: config.smallSavings.copyWith(rdRate: 6.9),
      );
      await service.saveLocalRates(edited);
      await prefs.setString('bpm_rates_json_v1', '{corrupted');
      final recovered = await service.initialize();
      expect(recovered.smallSavings.rdRate, 6.7);
    });
  });

  group('40-Account TD Bill PDF Pagination Smoke Test', () {
    test('builds valid multi-page A4 PDF with 40 synthetic accounts and long BO/SO/HO names', () async {
      const office = OfficeProfile(
        boName: 'Dakshinacharanpur Model Branch Office',
        soName: 'Purushottampur Sub Post Office',
        hoName: 'Berhampur Ganjam Head Office',
      );
      final entries = List.generate(
        40,
        (i) => TdCommissionEntry(
          id: 'syn_$i',
          accountNo: '80001000${(1000 + i)}',
          prNo: 'PR-2026-${i + 1}',
          date: DateTime(2026, 12, 1 + (i % 28)),
          depositorName: 'Synthetic Depositor ${i + 1}',
          depositAmount: 10000.0 + (i * 2500),
          term: TdTermOption.values[i % TdTermOption.values.length],
        ),
      );

      final pdfBytes = await TdBillPdfService.buildPdfBytes(
        office: office,
        monthYear: 'December 2026',
        billDate: DateTime(2026, 12, 31),
        entries: entries,
      );
      expect(pdfBytes.length, greaterThan(4000));
      expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
    });
  });

  group('Widget Smoke Tests (Odia Slip, Dark Mode, Rate Manager, Onboarding)', () {
    testWidgets('Odia PLI Santosh SlipPreviewScreen renders without overflow in Dark Mode', (tester) async {
      final res = PliRpliCalculator(config).calculate(
        const PliRpliInput(
          policyType: PolicyType.santosh,
          entryAge: 30,
          selectedOption: 50,
          sumAssured: 100000,
          paymentMode: PaymentMode.monthly,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          themeMode: ThemeMode.dark,
          darkTheme: ThemeData.dark(useMaterial3: true),
          home: SlipPreviewScreen(
            summary: res.toSummary(),
            quarterLabel: config.quarterLabel,
            effectiveFrom: config.effectiveFrom,
            initialIsOdia: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('ବୀମା ରାଶି'), findsOneWidget);
      expect(find.text('₹1,00,000'), findsWidgets);
      expect(find.text('ଇମେଜ ସେୟାର'), findsOneWidget);
      expect(find.text('PDF / ପ୍ରିଣ୍ଟ'), findsOneWidget);
    });

    testWidgets('RateManagerScreen shows all 4 distinct RPLI plan names, GST note, and lock switch', (tester) async {
      SharedPreferences.setMockInitialValues({'bpm_rates_json_v1': bundledRawJson});
      final prefs = await SharedPreferences.getInstance();
      final service = RateSyncService(prefs: prefs);

      await tester.pumpWidget(
        MaterialApp(
          home: RateManagerScreen(
            rateSyncService: service,
            initialRates: config,
            onRatesUpdated: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Quarterly Rate Sync'), findsOneWidget);
      expect(find.byType(Switch), findsOneWidget);

      final scroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('Gram Santosh'), 250, scrollable: scroll);
      expect(find.text('Gram Santosh'), findsOneWidget);
      expect(find.text('Gram Suraksha'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Gram Sumangal'), 200, scrollable: scroll);
      expect(find.text('Gram Sumangal'), findsOneWidget);
      expect(find.text('Gram Priya'), findsOneWidget);

      await tester.scrollUntilVisible(find.textContaining('22-09-2025'), 200, scrollable: scroll);
      expect(find.textContaining('22-09-2025'), findsOneWidget);
    });

    testWidgets('OnboardingScreen starts blank and shows unofficial disclaimer', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var done = false;

      await tester.pumpWidget(
        MaterialApp(
          home: OnboardingScreen(
            appPrefs: AppPreferences(prefs: prefs),
            tdService: TdCommissionService(prefs: prefs),
            onCompleted: () => done = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('not affiliated with'), findsOneWidget);
      expect(find.textContaining('Ghodapalan'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Skip for now'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Skip for now'));
      await tester.pumpAndSettle();
      expect(done, isTrue);
    });
  });
}
