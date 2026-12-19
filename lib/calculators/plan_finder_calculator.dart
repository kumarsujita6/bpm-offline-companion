import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../constants/app_info.dart';
import '../models/rates_config.dart';
import 'pli_rpli_calculator.dart';
import 'small_savings_calculator.dart';

/// Tenure filter buckets for the Smart Plan Finder (short labels avoid clipping).
enum TermFilter {
  all('All'),
  short('5–10 Yr'),
  medium('11–20 Yr'),
  long('21+ Yr');

  const TermFilter(this.label);
  final String label;

  bool matches(int termYears) {
    return switch (this) {
      TermFilter.all => true,
      TermFilter.short => termYears >= 5 && termYears <= 10,
      TermFilter.medium => termYears >= 11 && termYears <= 20,
      TermFilter.long => termYears > 20,
    };
  }
}

/// A reverse-matched PLI or RPLI policy option fitted to a customer's periodic budget.
class MatchedRpliOption {
  const MatchedRpliOption({
    required this.policyType,
    required this.planTitle,
    required this.termSubtitle,
    required this.selectedOption,
    required this.termYears,
    required this.matchedSumAssured,
    required this.exactMonthlyPremium,
    required this.budgetDifference,
    required this.totalPaid,
    required this.accruedBonus,
    required this.terminalBonus,
    required this.estimatedMaturityValue,
    required this.equivalentRdMaturity,
    this.paymentMode = PaymentMode.monthly,
    this.isCalculatedViaModalRebate = false,
    this.exceedsBudget = false,
    this.basePremiumBeforeGst = 0,
    this.gstYear1 = 0,
    this.gstYear2Plus = 0,
    this.netPayableYear2Plus = 0,
    this.gstYear1Percent = 0,
    this.gstYear2PlusPercent = 0,
    this.survivalSchedule = const [],
  });

  final PolicyType policyType;
  final String planTitle;
  final String termSubtitle;
  final int selectedOption;
  final int termYears;
  final double matchedSumAssured;

  /// Exact net periodic Year 1 premium for [paymentMode] (also exposed via [exactPeriodicPremium]).
  final double exactMonthlyPremium;
  final double budgetDifference;
  final double totalPaid;
  final double accruedBonus;
  final double terminalBonus;
  final double estimatedMaturityValue;
  final double equivalentRdMaturity;
  final PaymentMode paymentMode;
  final bool isCalculatedViaModalRebate;

  /// True when even the minimum valid Sum Assured exceeds the stated budget.
  final bool exceedsBudget;
  final double basePremiumBeforeGst;
  final double gstYear1;
  final double gstYear2Plus;
  final double netPayableYear2Plus;
  final double gstYear1Percent;
  final double gstYear2PlusPercent;
  final List<List<String>> survivalSchedule;

  double get exactPeriodicPremium => exactMonthlyPremium;
  bool get beatsRd => estimatedMaturityValue > equivalentRdMaturity;

  String get budgetDiffLabel {
    final rounded = budgetDifference.round();
    if (rounded == 0) return 'Exact budget match';
    if (rounded > 0) return '+${formatInr(rounded)} (min SA exceeds budget)';
    return '-${formatInr(rounded.abs())} below budget';
  }
}

/// Complete output of the Smart Plan Finder (5-Yr RD baseline + matched PLI/RPLI options).
class MonthlyBudgetFinderResult {
  const MonthlyBudgetFinderResult({
    required this.entryAge,
    required this.monthlyBudget,
    required this.rdBaseline,
    required this.options,
    this.paymentMode = PaymentMode.monthly,
    this.category = 'RPLI',
  });

  final int entryAge;

  /// Customer's periodic budget in [paymentMode] (also exposed via [budget]).
  final double monthlyBudget;
  final RdResult rdBaseline;
  final List<MatchedRpliOption> options;
  final PaymentMode paymentMode;
  final String category;

  double get budget => monthlyBudget;
  bool get isRdMonthlyEquivalent => paymentMode != PaymentMode.monthly;
}

/// One row/card inside the Lump Sum Comparison tab.
class LumpSumComparisonItem {
  const LumpSumComparisonItem({
    required this.id,
    required this.schemeName,
    required this.schemeNameOr,
    required this.tenureLabel,
    required this.tenureLabelOr,
    required this.interestRate,
    required this.periodicLabel,
    required this.periodicLabelOr,
    required this.periodicValueDisplay,
    required this.payoutStyleLabel,
    required this.payoutStyleLabelOr,
    required this.annualReturnAmount,
    required this.totalInterest,
    required this.totalReturn,
    this.note,
    this.noteOr,
  });

  final String id;
  final String schemeName;
  final String schemeNameOr;
  final String tenureLabel;
  final String tenureLabelOr;
  final double interestRate;
  final String periodicLabel;
  final String periodicLabelOr;
  final String periodicValueDisplay;
  final String payoutStyleLabel;
  final String payoutStyleLabelOr;
  final double annualReturnAmount;
  final double totalInterest;
  final double totalReturn;
  final String? note;
  final String? noteOr;
}

class LumpSumComparisonResult {
  const LumpSumComparisonResult({
    required this.principal,
    required this.items,
  });

  final double principal;
  final List<LumpSumComparisonItem> items;
}

/// Reverse-matches customer budgets (Monthly, Quarterly, Half-Yearly, Yearly)
/// against RPLI/PLI tables by rounding **down strictly within budget** in valid
/// ₹10,000 SA multiples, and compares RD and lump-sum Small Savings schemes offline.
class PlanFinderCalculator {
  const PlanFinderCalculator(this.config);

  final RatesConfig config;

  static const int sumAssuredStep = 10000;

  /// Computes the monthly equivalent deposit rounded to nearest ₹10 multiple
  /// (minimum ₹10) when a non-monthly budget is evaluated against 5-Yr RD.
  static double computeRdMonthlyDeposit({
    required double budget,
    required PaymentMode paymentMode,
  }) {
    if (paymentMode == PaymentMode.monthly) {
      return budget;
    }
    final rawMonthly = budget / paymentMode.monthsPerInstallment;
    final roundedTen = (rawMonthly / 10.0).round() * 10.0;
    return math.max(10.0, roundedTen);
  }

  /// Backward-compatible Monthly RPLI entry point.
  MonthlyBudgetFinderResult findMonthlyOptions({
    required int entryAge,
    required double monthlyBudget,
  }) {
    return findPlanOptions(
      entryAge: entryAge,
      budget: monthlyBudget,
      paymentMode: PaymentMode.monthly,
      category: 'RPLI',
    );
  }

  /// Calculates the 5-Yr RD baseline (or monthly-equivalent RD) and reverse-matches
  /// all eligible Endowment & Money-Back options rounding **down within budget** (`<= budget`).
  /// If even the minimum valid Sum Assured exceeds [budget], surfaces it clearly with
  /// `exceedsBudget = true` rather than returning silent `0` or naive `monthly * 6`.
  MonthlyBudgetFinderResult findPlanOptions({
    required int entryAge,
    required double budget,
    PaymentMode paymentMode = PaymentMode.monthly,
    String category = 'RPLI',
  }) {
    if (budget <= 0) {
      throw ArgumentError('Budget must be positive.');
    }
    final normalizedCategory = category.toUpperCase() == 'PLI' ? 'PLI' : 'RPLI';

    final smallCalc = SmallSavingsCalculator(config.smallSavings);
    final pliCalc = PliRpliCalculator(config);
    final rdMonthly = computeRdMonthlyDeposit(
      budget: budget,
      paymentMode: paymentMode,
    );
    final rdBaseline = smallCalc.calculateRd(monthlyDeposit: rdMonthly);

    final matches = <MatchedRpliOption>[];
    final targetPlans = normalizedCategory == 'PLI'
        ? const [PolicyType.santosh, PolicyType.sumangal]
        : const [PolicyType.gramSantosh, PolicyType.gramSumangal];

    for (final policy in targetPlans) {
      final cfg = config.premiumConfigs[policy];
      if (cfg == null) continue;
      if (entryAge < cfg.minEntryAge || entryAge > cfg.maxEntryAge) continue;

      final modeTable = cfg.tables[paymentMode];
      final monthlyTable = cfg.tables[PaymentMode.monthly];

      final minSa = math.max(sumAssuredStep, cfg.minSumAssured);
      final maxSa = cfg.maxSumAssured;

      for (final option in cfg.options) {
        final int termYears;
        final String termSubtitle;
        if (cfg.termMode == 'maturity_age') {
          termYears = option - entryAge;
          if (termYears < 5) continue;
          termSubtitle = '$termYears Yrs (Matures at Age $option)';
        } else {
          termYears = option;
          if (cfg.maxMaturityAge != null &&
              entryAge + termYears > cfg.maxMaturityAge!) {
            continue;
          }
          termSubtitle = '$termYears Yrs (Money-Back)';
        }

        final hasTargetRate = modeTable != null &&
            modeTable.isAvailable &&
            modeTable.lookupRatePer1000(entryAge, option) != null;
        final hasMonthlyFallback = paymentMode != PaymentMode.monthly &&
            monthlyTable != null &&
            monthlyTable.isAvailable &&
            monthlyTable.lookupRatePer1000(entryAge, option) != null;

        if (!hasTargetRate && !hasMonthlyFallback) {
          continue;
        }

        PliRpliResult? highestWithinBudget;
        PliRpliResult? minSaCandidate;

        for (var sa = minSa; sa <= maxSa; sa += sumAssuredStep) {
          final candidate = pliCalc.calculate(
            PliRpliInput(
              policyType: policy,
              entryAge: entryAge,
              selectedOption: option,
              sumAssured: sa.toDouble(),
              paymentMode: paymentMode,
            ),
          );
          if (!candidate.isAvailable) continue;

          minSaCandidate ??= candidate;
          if (candidate.netPayableYear1 <= budget) {
            highestWithinBudget = candidate;
          } else {
            // Premium increases monotonically with Sum Assured.
            break;
          }
        }

        final chosen = highestWithinBudget ?? minSaCandidate;
        if (chosen == null) continue;
        final exceeds = highestWithinBudget == null;

        final avgMonthlyOutlay = chosen.totalPaid / (termYears * 12);
        final eqRd = smallCalc.calculateRd(
          monthlyDeposit: avgMonthlyOutlay,
          months: termYears * 12,
        );

        matches.add(
          MatchedRpliOption(
            policyType: policy,
            planTitle: _planTitleFor(policy),
            termSubtitle: termSubtitle,
            selectedOption: option,
            termYears: termYears,
            matchedSumAssured: chosen.input.sumAssured,
            exactMonthlyPremium: chosen.netPayableYear1,
            budgetDifference: chosen.netPayableYear1 - budget,
            totalPaid: chosen.totalPaid,
            accruedBonus: chosen.estimatedAccruedBonus,
            terminalBonus: chosen.terminalBonus,
            estimatedMaturityValue: chosen.totalEstimatedMaturityValue,
            equivalentRdMaturity: eqRd.maturityValue,
            paymentMode: paymentMode,
            isCalculatedViaModalRebate: chosen.isCalculatedViaModalRebate,
            exceedsBudget: exceeds,
            basePremiumBeforeGst: chosen.taxablePremium,
            gstYear1: chosen.gstYear1,
            gstYear2Plus: chosen.gstYear2Plus,
            netPayableYear2Plus: chosen.netPayableYear2Plus,
            gstYear1Percent: chosen.gstYear1Percent,
            gstYear2PlusPercent: chosen.gstYear2PlusPercent,
            survivalSchedule: chosen.survivalSchedule,
          ),
        );
      }
    }

    matches.sort((a, b) {
      final termCmp = a.termYears.compareTo(b.termYears);
      if (termCmp != 0) return termCmp;
      return a.policyType.index.compareTo(b.policyType.index);
    });

    return MonthlyBudgetFinderResult(
      entryAge: entryAge,
      monthlyBudget: budget,
      rdBaseline: rdBaseline,
      options: List<MatchedRpliOption>.unmodifiable(matches),
      paymentMode: paymentMode,
      category: normalizedCategory,
    );
  }

  static String _planTitleFor(PolicyType policy) {
    return switch (policy) {
      PolicyType.gramSantosh => 'Gram Santosh (EA)',
      PolicyType.gramSumangal => 'Gram Sumangal (AEA)',
      PolicyType.santosh => 'Santosh (EA)',
      PolicyType.sumangal => 'Sumangal (AEA)',
      _ => policy.labelEn,
    };
  }

  /// Compares TD (1/2/3/5 Yr), MIS, optional SCSS (60+), NSC, and KVP for a lump sum [principal].
  LumpSumComparisonResult compareLumpSum(
    double principal, {
    bool includeScss = false,
  }) {
    if (principal <= 0) {
      throw ArgumentError('Deposit amount must be positive.');
    }

    final smallCalc = SmallSavingsCalculator(config.smallSavings);
    final items = <LumpSumComparisonItem>[];

    for (final years in const [1, 2, 3, 5]) {
      final td = smallCalc.calculateTd(principal: principal, tenureYears: years);
      items.add(
        LumpSumComparisonItem(
          id: 'td$years',
          schemeName: '$years-Year Time Deposit (TD)',
          schemeNameOr: '$years-ବର୍ଷୀୟ ଟାଇମ ଡିପୋଜିଟ (TD)',
          tenureLabel: '$years Yr${years > 1 ? 's' : ''}',
          tenureLabelOr: '$years ବର୍ଷ',
          interestRate: td.interestRate,
          periodicLabel: 'Annual Interest',
          periodicLabelOr: 'ବାର୍ଷିକ ସୁଧ',
          periodicValueDisplay: '${formatInr(td.annualInterestPayout.round())}/yr',
          payoutStyleLabel: 'Paid annually',
          payoutStyleLabelOr: 'ବାର୍ଷିକ ଦେୟ',
          annualReturnAmount: td.annualInterestPayout,
          totalInterest: td.totalInterest,
          totalReturn: td.totalReturn,
          note: 'Quarterly compounded, paid annually',
          noteOr: 'ତ୍ରୈମାସିକ ଚକ୍ରବୃଦ୍ଧି, ବାର୍ଷିକ ପ୍ରଦାନ',
        ),
      );
    }

    final mis = smallCalc.calculateMis(principal: principal);
    items.add(
      LumpSumComparisonItem(
        id: 'mis',
        schemeName: 'Monthly Income Scheme (MIS)',
        schemeNameOr: 'ମାସିକ ଆୟ ଯୋଜନା (MIS)',
        tenureLabel: '5 Yrs',
        tenureLabelOr: '5 ବର୍ଷ',
        interestRate: mis.interestRate,
        periodicLabel: 'Monthly Income',
        periodicLabelOr: 'ମାସିକ ଆୟ',
        periodicValueDisplay: '${formatInr(mis.periodicPayout.round())}/mo',
        payoutStyleLabel: 'Monthly payout',
        payoutStyleLabelOr: 'ମାସିକ ଦେୟ',
        annualReturnAmount: mis.annualInterest,
        totalInterest: mis.totalInterest5Years,
        totalReturn: mis.totalReturn,
        note: principal > 900000
            ? 'Joint limit ₹15L (Single max ₹9L)'
            : 'Principal returned after 5 years',
        noteOr: principal > 900000
            ? 'ଯୁଗ୍ମ ସୀମା ₹15L (ଏକକ ₹9L)'
            : '5 ବର୍ଷ ପରେ ମୂଳଧନ ଫେରସ୍ତ',
      ),
    );

    if (includeScss) {
      final scss = smallCalc.calculateScss(principal: principal);
      items.add(
        LumpSumComparisonItem(
          id: 'scss',
          schemeName: 'Senior Citizens Savings (SCSS)',
          schemeNameOr: 'ବରିଷ୍ଠ ନାଗରିକ ସଞ୍ଚୟ (SCSS)',
          tenureLabel: '5 Yrs',
          tenureLabelOr: '5 ବର୍ଷ',
          interestRate: scss.interestRate,
          periodicLabel: 'Quarterly Income',
          periodicLabelOr: 'ତ୍ରୈମାସିକ ଆୟ',
          periodicValueDisplay: '${formatInr(scss.periodicPayout.round())}/qtr',
          payoutStyleLabel: 'Quarterly payout',
          payoutStyleLabelOr: 'ତ୍ରୈମାସିକ ଦେୟ',
          annualReturnAmount: scss.annualInterest,
          totalInterest: scss.totalInterest5Years,
          totalReturn: scss.totalReturn,
          note: principal > 3000000
              ? 'Exceeds SCSS max deposit limit (₹30L)'
              : 'Age 60+ (55+ retired) • Max ₹30L',
          noteOr: principal > 3000000
              ? 'SCSS ସର୍ବାଧିକ ସୀମା (₹30L) ଠାରୁ ଅଧିକ'
              : 'ବୟସ 60+ • ସର୍ବାଧିକ ₹30L',
        ),
      );
    }

    final nsc = smallCalc.calculateNsc(principal: principal);
    items.add(
      LumpSumComparisonItem(
        id: 'nsc',
        schemeName: 'National Savings Certificate (NSC)',
        schemeNameOr: 'ଜାତୀୟ ସଞ୍ଚୟ ପ୍ରମାଣପତ୍ର (NSC)',
        tenureLabel: '5 Yrs',
        tenureLabelOr: '5 ବର୍ଷ',
        interestRate: nsc.interestRate,
        periodicLabel: 'Avg. Annual Gain',
        periodicLabelOr: 'ହାରାହାରି ବାର୍ଷିକ ଲାଭ',
        periodicValueDisplay: '${formatInr((nsc.totalInterest / 5).round())}/yr',
        payoutStyleLabel: 'At maturity',
        payoutStyleLabelOr: 'ପରିପକ୍ୱତାରେ ଦେୟ',
        annualReturnAmount: nsc.totalInterest / 5,
        totalInterest: nsc.totalInterest,
        totalReturn: nsc.maturityValue,
        note: 'Compounded annually • 80C eligible',
        noteOr: 'ବାର୍ଷିକ ଚକ୍ରବୃଦ୍ଧି • 80C ଯୋଗ୍ୟ',
      ),
    );

    final kvp = smallCalc.calculateKvp(principal: principal);
    final kvpYearsFloat = kvp.doublingMonths / 12.0;
    items.add(
      LumpSumComparisonItem(
        id: 'kvp',
        schemeName: 'Kisan Vikas Patra (KVP)',
        schemeNameOr: 'କିଷାନ ବିକାଶ ପତ୍ର (KVP)',
        tenureLabel: '${kvp.years}y ${kvp.remainingMonths}m',
        tenureLabelOr: '${kvp.years}ବର୍ଷ ${kvp.remainingMonths}ମାସ',
        interestRate: kvp.interestRate,
        periodicLabel: 'Doubles In',
        periodicLabelOr: 'ଦୁଇଗୁଣ ଅବଧି',
        periodicValueDisplay: '${kvp.doublingMonths} months',
        payoutStyleLabel: 'At maturity',
        payoutStyleLabelOr: 'ପରିପକ୍ୱତାରେ ଦେୟ',
        annualReturnAmount: kvp.interestEarned / kvpYearsFloat,
        totalInterest: kvp.interestEarned,
        totalReturn: kvp.maturityValue,
        note: 'Money doubles (2x) at maturity',
        noteOr: 'ପରିପକ୍ୱତାରେ ରାଶି 2 ଗୁଣ ହୁଏ',
      ),
    );

    return LumpSumComparisonResult(
      principal: principal,
      items: List<LumpSumComparisonItem>.unmodifiable(items),
    );
  }

  /// Backward-compatible alias for [buildPlanFinderShareText].
  String buildMonthlyFinderShareText(
    MonthlyBudgetFinderResult result, {
    List<MatchedRpliOption>? optionsOverride,
  }) {
    return buildPlanFinderShareText(result, optionsOverride: optionsOverride);
  }

  /// Generates a clean WhatsApp-ready breakdown of RD + auto-matched PLI/RPLI plans.
  String buildPlanFinderShareText(
    MonthlyBudgetFinderResult result, {
    List<MatchedRpliOption>? optionsOverride,
  }) {
    final rd = result.rdBaseline;
    final list = optionsOverride ?? result.options;
    final mode = result.paymentMode;
    final modeLabel = mode.labelEn;

    final buf = StringBuffer()
      ..writeln('*INDIA POST • Plan Finder Summary*')
      ..writeln(
        'Age (Next Bday): ${result.entryAge} yrs • $modeLabel Deposit: ${formatInr(result.budget)}',
      )
      ..writeln('--------------------------------');

    if (result.isRdMonthlyEquivalent) {
      buf
        ..writeln(
          '*5-Yr RD Equivalent (~${formatInr(rd.monthlyDeposit)}/mo — RD requires monthly deposits)*',
        )
        ..writeln('• Interest Rate: ${rd.interestRate.toStringAsFixed(1)}% p.a. (Guaranteed)');
    } else {
      buf.writeln(
        '*5-Yr Post Office RD (${rd.interestRate.toStringAsFixed(1)}% p.a. • Guaranteed)*',
      );
    }

    buf
      ..writeln('• Monthly Deposit: ${formatInr(rd.monthlyDeposit)}')
      ..writeln('• Total Deposited: ${formatInr(rd.totalDeposited)}')
      ..writeln('• Interest Earned: +${formatInr(rd.interestEarned.round())}')
      ..writeln('• Maturity (5 Yrs): ${formatInr(rd.maturityValue.round())}')
      ..writeln('• Life Cover: None');

    if (list.isNotEmpty) {
      buf.writeln('--------------------------------');
      buf.writeln(
        '*Auto-Matched ${result.category} Options (Day-1 Cover • Illustrative Non-Guaranteed Bonus):*',
      );
      for (final opt in list) {
        final beatsTag = opt.beatsRd ? ' [Beats RD]' : '';
        buf
          ..writeln()
          ..writeln('*${opt.planTitle} • ${opt.termSubtitle}*$beatsTag')
          ..writeln('• Sum Assured (Day-1 Cover): ${formatInr(opt.matchedSumAssured)}')
          ..writeln(
            '• Modal Pre-GST: ${formatInr(opt.basePremiumBeforeGst)} | GST Yr1/Yr2+: ${opt.gstYear1Percent}% / ${opt.gstYear2PlusPercent}%',
          )
          ..writeln(
            '• $modeLabel Premium: ${formatInr(opt.exactPeriodicPremium)} (${opt.budgetDiffLabel})',
          )
          ..writeln('• Total Paid: ${formatInr(opt.totalPaid.round())}')
          ..writeln(
            '• Est. Maturity (SA + Bonus): ${formatInr(opt.estimatedMaturityValue.round())}',
          );
        if (opt.isCalculatedViaModalRebate) {
          buf.writeln('• Note: Calculated via standard modal rebate');
        }
      }
    }

    buf
      ..writeln('--------------------------------')
      ..writeln('Rates: ${config.quarterLabel} (Effective: ${config.effectiveFrom})')
      ..writeln('Generated: ${DateFormat('dd-MMM-yyyy HH:mm').format(DateTime.now())}')
      ..writeln(AppInfo.slipDisclaimerEn)
      ..write(AppInfo.slipFooter);
    return buf.toString();
  }

  /// Generates a clean WhatsApp-ready Lump Sum Comparison message (EN or Odia).
  String buildLumpSumShareText(
    LumpSumComparisonResult result, {
    bool isOdia = false,
  }) {
    final buf = StringBuffer()
      ..writeln(
        isOdia ? '*INDIA POST • ଏକକାଳୀନ ଜମା ତୁଳନା*' : '*INDIA POST • Lump Sum Comparison*',
      )
      ..writeln(
        isOdia
            ? 'ଜମା ରାଶି: ${formatInr(result.principal)}'
            : 'One-Time Deposit: ${formatInr(result.principal)}',
      )
      ..writeln('--------------------------------');

    for (final item in result.items) {
      buf
        ..writeln(
          '*${isOdia ? item.schemeNameOr : item.schemeName}* (${item.interestRate.toStringAsFixed(1)}% p.a. • ${isOdia ? item.tenureLabelOr : item.tenureLabel} • ${isOdia ? item.payoutStyleLabelOr : item.payoutStyleLabel})',
        )
        ..writeln(
          '• ${isOdia ? item.periodicLabelOr : item.periodicLabel}: ${item.periodicValueDisplay} | ${isOdia ? 'ମୋଟ ସୁଧ' : 'Total Int'}: +${formatInr(item.totalInterest.round())}',
        )
        ..writeln(
          '• ${isOdia ? 'ମୋଟ ଫେରସ୍ତ' : 'Total Return'}: ${formatInr(item.totalReturn.round())}',
        )
        ..writeln();
    }

    buf
      ..writeln('--------------------------------')
      ..writeln('Rates: ${config.quarterLabel} (Effective: ${config.effectiveFrom})')
      ..writeln('Generated: ${DateFormat('dd-MMM-yyyy HH:mm').format(DateTime.now())}')
      ..writeln(isOdia ? AppInfo.slipDisclaimerOr : AppInfo.slipDisclaimerEn)
      ..write(AppInfo.slipFooter);
    return buf.toString();
  }
}
