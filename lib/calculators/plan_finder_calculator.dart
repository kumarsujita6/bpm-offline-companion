import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../constants/app_info.dart';
import '../models/rates_config.dart';
import 'pli_rpli_calculator.dart';
import 'small_savings_calculator.dart';

/// Tenure filter buckets for the Smart Plan Finder.
enum TermFilter {
  all('All Terms'),
  short('Short (5–10 Yr)'),
  medium('Medium (11–20 Yr)'),
  long('Long (20+ Yr)');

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
    this.survivalSchedule = const [],
  });

  final PolicyType policyType;
  final String planTitle;
  final String termSubtitle;
  final int selectedOption;
  final int termYears;
  final double matchedSumAssured;

  /// Exact net periodic premium for [paymentMode] (kept named [exactMonthlyPremium]
  /// for backward compatibility; also exposed via [exactPeriodicPremium]).
  final double exactMonthlyPremium;
  final double budgetDifference;
  final double totalPaid;
  final double accruedBonus;
  final double terminalBonus;
  final double estimatedMaturityValue;
  final double equivalentRdMaturity;
  final PaymentMode paymentMode;
  final bool isCalculatedViaModalRebate;
  final List<List<String>> survivalSchedule;

  double get exactPeriodicPremium => exactMonthlyPremium;

  bool get beatsRd => estimatedMaturityValue > equivalentRdMaturity;

  String get budgetDiffLabel {
    final rounded = budgetDifference.round();
    if (rounded == 0) return 'Exact budget match';
    if (rounded > 0) return '+${formatInr(rounded)} above budget';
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
    required this.tenureLabel,
    required this.interestRate,
    required this.periodicLabel,
    required this.periodicValueDisplay,
    required this.annualReturnAmount,
    required this.totalInterest,
    required this.totalReturn,
    this.note,
  });

  final String id;
  final String schemeName;
  final String tenureLabel;
  final double interestRate;
  final String periodicLabel;
  final String periodicValueDisplay;
  final double annualReturnAmount;
  final double totalInterest;
  final double totalReturn;
  final String? note;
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
/// against RPLI/PLI tables and compares RD and lump-sum Small Savings schemes offline.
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
  /// all eligible Endowment & Money-Back options for [entryAge], [budget], [paymentMode],
  /// and [category] (`'RPLI'` or `'PLI'`).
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

        PliRpliResult? bestResult;
        var bestDiff = double.infinity;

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

          final diff = (candidate.netPayableYear1 - budget).abs();
          final isStrictlyCloser = diff < bestDiff - 1e-9;
          final isTieFavoringWithinBudget =
              (diff - bestDiff).abs() <= 1e-9 &&
              bestResult != null &&
              candidate.netPayableYear1 <= budget &&
              bestResult.netPayableYear1 > budget;

          if (isStrictlyCloser || isTieFavoringWithinBudget) {
            bestDiff = diff;
            bestResult = candidate;
          }
        }

        if (bestResult == null) continue;

        final avgMonthlyOutlay = bestResult.totalPaid / (termYears * 12);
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
            matchedSumAssured: bestResult.input.sumAssured,
            exactMonthlyPremium: bestResult.netPayableYear1,
            budgetDifference: bestResult.netPayableYear1 - budget,
            totalPaid: bestResult.totalPaid,
            accruedBonus: bestResult.estimatedAccruedBonus,
            terminalBonus: bestResult.terminalBonus,
            estimatedMaturityValue: bestResult.totalEstimatedMaturityValue,
            equivalentRdMaturity: eqRd.maturityValue,
            paymentMode: paymentMode,
            isCalculatedViaModalRebate: bestResult.isCalculatedViaModalRebate,
            survivalSchedule: bestResult.survivalSchedule,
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

  /// Compares TD (1/2/3/5 Yr), MIS, NSC, and KVP for a lump sum [principal].
  LumpSumComparisonResult compareLumpSum(double principal) {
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
          tenureLabel: '$years Yr${years > 1 ? 's' : ''}',
          interestRate: td.interestRate,
          periodicLabel: 'Annual Interest',
          periodicValueDisplay: '${formatInr(td.annualInterestPayout.round())}/yr',
          annualReturnAmount: td.annualInterestPayout,
          totalInterest: td.totalInterest,
          totalReturn: td.totalReturn,
          note: 'Quarterly compounded, paid annually',
        ),
      );
    }

    final mis = smallCalc.calculateMis(principal: principal);
    items.add(
      LumpSumComparisonItem(
        id: 'mis',
        schemeName: 'Monthly Income Scheme (MIS)',
        tenureLabel: '5 Yrs',
        interestRate: mis.interestRate,
        periodicLabel: 'Monthly Income',
        periodicValueDisplay: '${formatInr(mis.periodicPayout.round())}/mo',
        annualReturnAmount: mis.annualInterest,
        totalInterest: mis.totalInterest5Years,
        totalReturn: mis.totalReturn,
        note: principal > 900000
            ? 'Joint limit ₹15L (Single max ₹9L)'
            : 'Paid monthly • Principal back at 5 yrs',
      ),
    );

    final nsc = smallCalc.calculateNsc(principal: principal);
    items.add(
      LumpSumComparisonItem(
        id: 'nsc',
        schemeName: 'National Savings Certificate (NSC)',
        tenureLabel: '5 Yrs',
        interestRate: nsc.interestRate,
        periodicLabel: 'Avg. Annual Gain',
        periodicValueDisplay: '${formatInr((nsc.totalInterest / 5).round())}/yr',
        annualReturnAmount: nsc.totalInterest / 5,
        totalInterest: nsc.totalInterest,
        totalReturn: nsc.maturityValue,
        note: 'Compounded annually • 80C eligible',
      ),
    );

    final kvp = smallCalc.calculateKvp(principal: principal);
    final kvpYearsFloat = kvp.doublingMonths / 12.0;
    items.add(
      LumpSumComparisonItem(
        id: 'kvp',
        schemeName: 'Kisan Vikas Patra (KVP)',
        tenureLabel: '${kvp.years}y ${kvp.remainingMonths}m',
        interestRate: kvp.interestRate,
        periodicLabel: 'Doubles In',
        periodicValueDisplay: '${kvp.doublingMonths} months',
        annualReturnAmount: kvp.interestEarned / kvpYearsFloat,
        totalInterest: kvp.interestEarned,
        totalReturn: kvp.maturityValue,
        note: 'Money doubles (2x) at maturity',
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
        ..writeln('• Interest Rate: ${rd.interestRate.toStringAsFixed(1)}% p.a.');
    } else {
      buf.writeln(
        '*5-Yr Post Office RD (${rd.interestRate.toStringAsFixed(1)}% p.a.)*',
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
        '*Auto-Matched ${result.category} Options (With Day-1 Life Cover):*',
      );
      for (final opt in list) {
        final beatsTag = opt.beatsRd ? ' [Beats RD]' : '';
        buf
          ..writeln()
          ..writeln('*${opt.planTitle} • ${opt.termSubtitle}*$beatsTag')
          ..writeln('• Sum Assured (Day-1 Cover): ${formatInr(opt.matchedSumAssured)}')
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
      ..writeln('Rates: ${config.quarterLabel}')
      ..writeln('Generated: ${DateFormat('dd-MMM-yyyy HH:mm').format(DateTime.now())}')
      ..write(AppInfo.slipFooter);
    return buf.toString();
  }

  /// Generates a clean WhatsApp-ready Lump Sum Comparison message.
  String buildLumpSumShareText(LumpSumComparisonResult result) {
    final buf = StringBuffer()
      ..writeln('*INDIA POST • Lump Sum Comparison*')
      ..writeln('One-Time Deposit: ${formatInr(result.principal)}')
      ..writeln('--------------------------------');

    for (final item in result.items) {
      buf
        ..writeln(
          '*${item.schemeName}* (${item.interestRate.toStringAsFixed(1)}% p.a. • ${item.tenureLabel})',
        )
        ..writeln(
          '• ${item.periodicLabel}: ${item.periodicValueDisplay} | Total Int: +${formatInr(item.totalInterest.round())}',
        )
        ..writeln('• Total Return / Maturity: ${formatInr(item.totalReturn.round())}')
        ..writeln();
    }

    buf
      ..writeln('--------------------------------')
      ..writeln('Rates: ${config.quarterLabel}')
      ..writeln('Generated: ${DateFormat('dd-MMM-yyyy HH:mm').format(DateTime.now())}')
      ..write(AppInfo.slipFooter);
    return buf.toString();
  }
}
