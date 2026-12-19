import 'dart:convert';
import 'dart:io';

import 'package:bpmhelper/calculators/pli_rpli_calculator.dart';
import 'package:bpmhelper/calculators/small_savings_calculator.dart';
import 'package:bpmhelper/models/rates_config.dart';
import 'package:bpmhelper/models/td_commission_bill.dart';
import 'package:bpmhelper/services/rate_sync_service.dart';
import 'package:bpmhelper/services/slip_generator.dart';
import 'package:bpmhelper/services/td_bill_pdf_service.dart';
import 'package:bpmhelper/services/td_commission_service.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String bundledRawJson;
  late RatesConfig config;

  setUpAll(() {
    bundledRawJson = File('assets/data/rates.json').readAsStringSync();
    config = RatesConfig.parseAndValidate(bundledRawJson);
  });

  group('Offline RateSyncService & Schema Validation', () {
    test('loads bundled defaults into SharedPreferences and supports offline edits + GitHub sync + reset', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final modifiedMap = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      modifiedMap['quarter_label'] = 'Q4 FY 2026-27 (Test)';
      (modifiedMap['small_savings'] as Map<String, dynamic>)['rd_5yr']['rate'] = 7.0;

      final fakeClient = _FakeHttpClient((req) async {
        if (req.url.toString().contains('bad.json')) {
          return http.Response(
            '{"invalid": true}',
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode(modifiedMap),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = RateSyncService(prefs: prefs, httpClient: fakeClient);
      final initCfg = await service.initialize();
      expect(initCfg.smallSavings.rdRate, 6.7);
      expect(service.isLocallyModified(), isFalse);

      // Offline manual edit
      final edited = initCfg.copyWith(
        smallSavings: initCfg.smallSavings.copyWith(rdRate: 6.9),
      );
      await service.saveLocalRates(edited);
      expect(service.loadLocalRates().smallSavings.rdRate, 6.9);
      expect(service.isLocallyModified(), isTrue);

      // Invalid remote JSON is rejected without overwriting local storage
      await expectLater(
        () => service.syncFromGithub(url: 'https://raw.githubusercontent.com/org/repo/main/bad.json'),
        throwsFormatException,
      );
      expect(service.loadLocalRates().smallSavings.rdRate, 6.9);

      // Valid remote JSON updates local storage and timestamp
      final synced = await service.syncFromGithub(
        url: 'https://raw.githubusercontent.com/org/repo/main/rates.json',
      );
      expect(synced.quarterLabel, 'Q4 FY 2026-27 (Test)');
      expect(synced.smallSavings.rdRate, 7.0);
      expect(service.getLastSyncedAt(), isNotNull);

      // Reset to bundled defaults
      final reset = await service.resetToBundledDefaults();
      expect(reset.smallSavings.rdRate, 6.7);
      expect(service.isLocallyModified(), isFalse);
    });

    test('uses built-in GitHub Raw URL by default and silent auto-sync updates only when newer', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      // 1. Default URL check & offline failure returns null silently
      final offlineClient = _FakeHttpClient((_) async => throw const SocketException('Offline'));
      final offlineService = RateSyncService(prefs: prefs, httpClient: offlineClient);
      await offlineService.initialize();
      expect(offlineService.getGithubUrl(), RateSyncService.defaultGithubUrl);
      expect(offlineService.isUsingCustomUrl(), isFalse);
      expect(await offlineService.tryAutoSyncOnStartup(), isNull);

      // 2. Same quarter_label and last_verified_date returns null (no redundant update)
      final sameClient = _FakeHttpClient((req) async {
        expect(req.url.toString(), RateSyncService.defaultGithubUrl);
        return http.Response(
          bundledRawJson,
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final sameService = RateSyncService(prefs: prefs, httpClient: sameClient);
      expect(await sameService.tryAutoSyncOnStartup(), isNull);

      // 3. Newer last_verified_date saves and returns updated RatesConfig
      final newerMap = jsonDecode(bundledRawJson) as Map<String, dynamic>;
      newerMap['quarter_label'] = 'Q4 FY 2026-27 (01 Jan 2027 - 31 Mar 2027)';
      newerMap['last_verified_date'] = '2027-01-01';
      (newerMap['small_savings'] as Map<String, dynamic>)['rd_5yr']['rate'] = 6.8;

      final newerClient = _FakeHttpClient(
        (_) async => http.Response(
          jsonEncode(newerMap),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final newerService = RateSyncService(prefs: prefs, httpClient: newerClient);
      final updated = await newerService.tryAutoSyncOnStartup();
      expect(updated, isNotNull);
      expect(updated!.smallSavings.rdRate, 6.8);
      expect(newerService.loadLocalRates().quarterLabel, 'Q4 FY 2026-27 (01 Jan 2027 - 31 Mar 2027)');
    });
  });

  group('Small Savings Engine (Official DoP Sample Figures)', () {
    test('5-Yr RD: Rs 1,000/mo at 6.7% matures to Rs 71,366 + advance rebate & default fee', () {
      final calc = SmallSavingsCalculator(config.smallSavings);
      final rd = calc.calculateRd(
        monthlyDeposit: 1000,
        advanceMonths: 12,
        defaultMonths: 3,
      );
      expect(rd.totalDeposited, 60000);
      expect(rd.maturityValue.round(), 71366);
      expect(rd.interestEarned.round(), 11366);
      expect(rd.advanceRebate, 400); // Rs 40 per Rs 100 * 10
      expect(rd.defaultFee, 30); // Rs 1 per Rs 100 * 10 * 3 months
      expect(rd.isDiscontinuedRisk, isFalse);

      final discontinued = calc.calculateRd(monthlyDeposit: 500, advanceMonths: 6, defaultMonths: 5);
      expect(discontinued.advanceRebate, 50); // Rs 10 per Rs 100 * 5
      expect(discontinued.isDiscontinuedRisk, isTrue);
    });

    test('SSA: Rs 10,000/yr at 8.2% for 15-yr deposit matures at 21 yrs to Rs 4,78,808', () {
      final calc = SmallSavingsCalculator(config.smallSavings);
      final ssa = calc.calculateSsa(depositAmount: 10000, isMonthly: false);
      expect(ssa.totalDeposited, 150000);
      expect(ssa.yearlyBreakdown.length, 21);
      expect(ssa.yearlyBreakdown[15].deposit, 0); // Year 16 has no deposit
      expect(ssa.maturityValue.round(), 478808);
    });

    test('TD (1, 2, 3, 5 Yr) on Rs 10,000 matches official annual interest payouts', () {
      final calc = SmallSavingsCalculator(config.smallSavings);
      expect(calc.calculateTd(principal: 10000, tenureYears: 1).annualInterestPayout.round(), 708);
      expect(calc.calculateTd(principal: 10000, tenureYears: 2).annualInterestPayout.round(), 719);
      expect(calc.calculateTd(principal: 10000, tenureYears: 3).annualInterestPayout.round(), 729);
      expect(calc.calculateTd(principal: 10000, tenureYears: 5).annualInterestPayout.round(), 771);
    });

    test('MIS, SCSS, PPF, NSC, KVP, and SB match official India Post figures', () {
      final calc = SmallSavingsCalculator(config.smallSavings);
      // MIS Rs 10,000 @ 7.4% => ~Rs 62/mo; Rs 1,50,000 => Rs 925/mo
      expect(calc.calculateMis(principal: 10000).periodicPayout.round(), 62);
      expect(calc.calculateMis(principal: 150000).periodicPayout, closeTo(925.0, 0.01));

      // SCSS Rs 10,000 @ 8.2% => Rs 205/qtr
      expect(calc.calculateScss(principal: 10000).periodicPayout, closeTo(205.0, 0.01));

      // PPF Rs 1,50,000/yr @ 7.1% for 15 yrs => Rs 40,68,209
      expect(calc.calculatePpf(depositAmount: 150000).maturityValue.round(), 4068209);

      // NSC Rs 10,000 @ 7.7% for 5 yrs => Rs 14,490
      expect(calc.calculateNsc(principal: 10000).maturityValue.round(), 14490);

      // KVP Rs 50,000 => doubles in 115 months to Rs 1,00,000
      final kvp = calc.calculateKvp(principal: 50000);
      expect(kvp.doublingMonths, 115);
      expect(kvp.maturityValue, 100000);

      // SB Rs 50,000 @ 4.0% for 12 months => Rs 2,000 interest
      expect(calc.calculateSb(averageBalance: 50000).interestEarned, 2000);
    });
  });

  group('PLI & RPLI Engine (Official Tables, GST Slabs & Missing Table Safety)', () {
    test('PLI Santosh Age 30, Mat 50, SA 1,00,000 Monthly matches Table II + Bonus', () {
      final calc = PliRpliCalculator(config);
      final res = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.santosh,
          entryAge: 30,
          selectedOption: 50,
          sumAssured: 100000,
          paymentMode: PaymentMode.monthly,
        ),
      );
      expect(res.isAvailable, isTrue);
      expect(res.ratePer1000, 4.0); // Rs 20 / 5000 = Rs 4.00 per 1000
      expect(res.basePremium, 400.0);
      expect(res.highSaRebate, 5.0);
      expect(res.netPayableYear1, 395.0);
      expect(res.totalPaid, 395.0 * 240);
      expect(res.estimatedAccruedBonus, 104000.0); // 100 * 52 * 20
      expect(res.terminalBonus, 200.0);
      expect(res.totalEstimatedMaturityValue, 204200.0);
    });

    test('PLI Santosh applies Year 1 vs Year 2+ GST slabs when configured', () {
      final legacyGstConfig = config.copyWith(
        pliRpliRules: config.pliRpliRules.copyWith(
          year1GstPercent: 4.5,
          year2PlusGstPercent: 2.25,
        ),
      );
      final calc = PliRpliCalculator(legacyGstConfig);
      final res = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.santosh,
          entryAge: 30,
          selectedOption: 50,
          sumAssured: 100000,
          paymentMode: PaymentMode.monthly,
        ),
      );
      expect(res.gstYear1, closeTo(395 * 0.045, 0.01));
      expect(res.gstYear2Plus, closeTo(395 * 0.0225, 0.01));
      expect(res.netPayableYear1, greaterThan(res.netPayableYear2Plus));
    });

    test('RPLI Gram Santosh Age 30, Mat 50, SA 1,00,000 Yearly matches Table IX + Bonus', () {
      final calc = PliRpliCalculator(config);
      final res = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.gramSantosh,
          entryAge: 30,
          selectedOption: 50,
          sumAssured: 100000,
          paymentMode: PaymentMode.yearly,
        ),
      );
      expect(res.isAvailable, isTrue);
      expect(res.ratePer1000, 45.95);
      expect(res.basePremium, 4595.0);
      expect(res.highSaRebate, 60.0);
      expect(res.netPayableYear1, 4535.0);
      expect(res.estimatedAccruedBonus, 96000.0); // 100 * 48 * 20
      expect(res.totalEstimatedMaturityValue, 196200.0);
    });

    test('RPLI Gram Priya Age 29 Monthly parses fixed comma rate (9.75) and survival payouts', () {
      final calc = PliRpliCalculator(config);
      final res = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.gramPriya,
          entryAge: 29,
          selectedOption: 10,
          sumAssured: 50000,
          paymentMode: PaymentMode.monthly,
        ),
      );
      expect(res.isAvailable, isTrue);
      expect(res.ratePer1000, 9.75);
      expect(res.survivalSchedule.length, 3);
      expect(res.estimatedAccruedBonus, 22500.0); // 50 * 45 * 10
    });

    test('PLI Yugal Suraksha computes equivalent age from Schedule and uses modal rebate safeguard when modal table is missing', () {
      final calc = PliRpliCalculator(config);
      expect(calc.computeYugalEquivalentAge(30, 21), 26); // diff 9 => +5 to 21

      final valid = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.yugalSuraksha,
          entryAge: 30,
          spouseAge: 21,
          selectedOption: 15,
          sumAssured: 100000,
          paymentMode: PaymentMode.monthly,
        ),
      );
      expect(valid.isAvailable, isTrue);
      expect(valid.effectiveAge, 26);
      expect(valid.highSaRebate, 7.0); // Rs 1 at 40k + Rs 6 for 60k excess

      // PLI Suraksha lacks official Quarterly table, so modal rebate fallback computes Q = M * 3.
      final surakshaQuarterly = calc.calculate(
        const PliRpliInput(
          policyType: PolicyType.suraksha,
          entryAge: 30,
          selectedOption: 60,
          sumAssured: 100000,
          paymentMode: PaymentMode.quarterly,
        ),
      );
      expect(surakshaQuarterly.isAvailable, isTrue);
      expect(surakshaQuarterly.isCalculatedViaModalRebate, isTrue);
      expect(surakshaQuarterly.basePremium, 600.0); // 100 * 2.0 * 3
      expect(surakshaQuarterly.netPayableYear1, 585.0); // 600 - 15 high SA rebate
      expect(
        surakshaQuarterly.toSummary().notesEn.join(' '),
        contains('Calculated via standard modal rebate'),
      );
    });

    test('SlipGenerator creates valid offline English and Odia text slips and embeds PNG cleanly in PDF', () async {
      final rd = SmallSavingsCalculator(config.smallSavings).calculateRd(monthlyDeposit: 1000);
      final summary = rd.toSummary();

      final textEn = SlipGenerator.buildTextSlip(
        summary,
        isOdia: false,
        quarterLabel: config.quarterLabel,
        effectiveFrom: config.effectiveFrom,
      );
      final textOr = SlipGenerator.buildTextSlip(
        summary,
        isOdia: true,
        quarterLabel: config.quarterLabel,
        effectiveFrom: config.effectiveFrom,
      );
      expect(textEn, contains('₹71,366'));
      expect(textEn, contains('Effective: 2026-10-01'));
      expect(textEn, contains('Prepared via Post Office Companion | Ghodapalan BO, KabiSuryanagar SO'));
      expect(textOr, contains('5-ବର୍ଷୀୟ ରେକରିଂ ଡିପୋଜିଟ'));
      expect(textOr, contains('Prepared via Post Office Companion | Ghodapalan BO, KabiSuryanagar SO'));

      // Minimal valid 1x1 white PNG bytes for PDF embedding smoke check
      final tinyPng = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      );
      final pdfBytes = await SlipGenerator.buildPdfFromImageBytes(tinyPng);
      expect(pdfBytes.length, greaterThan(500));
      expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
    });
  });

  group('TD Commission Bill Engine, Words Converter & A4 PDF', () {
    test('calculates TD incentive rates (0.5% / 1.0% / 1.0% / 2.0%) accurately', () {
      final d = DateTime(2026, 12, 14);
      final e1 = TdCommissionEntry(
        id: '1',
        accountNo: '10001',
        prNo: 'PR01',
        date: d,
        depositorName: 'Ramesh',
        depositAmount: 10000,
        term: TdTermOption.oneYear,
      );
      final e2 = e1.copyWith(id: '2', depositAmount: 25000, term: TdTermOption.twoYear);
      final e3 = e1.copyWith(id: '3', depositAmount: 15000, term: TdTermOption.threeYear);
      final e5 = e1.copyWith(id: '4', depositAmount: 50000, term: TdTermOption.fiveYear);

      expect(e1.ratePercent, 0.5);
      expect(e1.incentiveAmount, 50.0);
      expect(e2.ratePercent, 1.0);
      expect(e2.incentiveAmount, 250.0);
      expect(e3.ratePercent, 1.0);
      expect(e3.incentiveAmount, 150.0);
      expect(e5.ratePercent, 2.0);
      expect(e5.incentiveAmount, 1000.0);

      final odd = e1.copyWith(depositAmount: 12345, term: TdTermOption.oneYear);
      expect(odd.incentiveAmount, 61.73);
    });

    test('converts Indian Rupees amounts to words cleanly (Crore / Lakh / Thousand / Hundred / Paise)', () {
      expect(indianRupeesToWords(0), 'Zero');
      expect(indianRupeesToWords(500), 'Five Hundred');
      expect(indianRupeesToWords(1250), 'One Thousand Two Hundred Fifty');
      expect(indianRupeesToWords(125450), 'One Lakh Twenty Five Thousand Four Hundred Fifty');
      expect(indianRupeesToWords(10203040), 'One Crore Two Lakh Three Thousand Forty');
      expect(indianRupeesToWords(1234.50), 'One Thousand Two Hundred Thirty Four and Fifty Paise');
      expect(indianRupeesToWords(99.999), 'One Hundred');
    });

    test('persists office profile and monthly drafts cleanly and builds multi-page official A4 PDF', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = TdCommissionService(prefs: prefs);

      const profile = OfficeProfile(
        boName: 'Ghodapalan',
        soName: 'KabiSuryanagar S.O.',
        hoName: 'Berhampur',
      );
      await service.saveOfficeProfile(profile);
      final loaded = service.loadOfficeProfile();
      expect(loaded.formattedBo, 'Ghodapalan BO');
      expect(loaded.formattedSo, 'KabiSuryanagar SO');
      expect(loaded.formattedHo, 'Berhampur HO');

      final decEntries = List.generate(
        30,
        (i) => TdCommissionEntry(
          id: 'id_$i',
          accountNo: '45000${100 + i}',
          prNo: 'PR-${i + 1}',
          date: DateTime(2026, 12, 1 + (i % 28)),
          depositorName: 'Depositor ${i + 1}',
          depositAmount: 10000.0 + (i * 500),
          term: TdTermOption.fiveYear,
        ),
      );
      for (final e in decEntries) {
        await service.addEntry('December 2026', e);
      }
      expect(service.loadEntriesForMonth('December 2026').length, 30);
      expect(service.loadEntriesForMonth('January 2027'), isEmpty);

      expect(TdBillPdfService.buildFileName('December 2026'), 'TD_Incentive_Bill_December_2026.pdf');

      final pdfBytes = await TdBillPdfService.buildPdfBytes(
        office: loaded,
        monthYear: 'December 2026',
        billDate: DateTime(2026, 12, 31),
        entries: decEntries,
      );
      expect(pdfBytes.length, greaterThan(2000));
      expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
    });
  });
}
