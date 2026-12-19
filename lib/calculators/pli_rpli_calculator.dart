import 'dart:math' as math;

import '../models/calculation_result.dart';
import '../models/rates_config.dart';
import 'small_savings_calculator.dart';

class PliRpliInput {
  const PliRpliInput({
    required this.policyType,
    required this.entryAge,
    this.spouseAge,
    required this.selectedOption,
    required this.sumAssured,
    required this.paymentMode,
  });

  final PolicyType policyType;
  final int entryAge;
  final int? spouseAge;
  final int selectedOption;
  final double sumAssured;
  final PaymentMode paymentMode;
}

class PliRpliResult {
  const PliRpliResult({
    required this.input,
    required this.isAvailable,
    this.unavailableReasonEn,
    this.unavailableReasonOr,
    this.availableModes = const [],
    required this.effectiveAge,
    required this.premiumPayingYears,
    required this.bonusAccrualYears,
    required this.ratePer1000,
    required this.basePremium,
    required this.highSaRebate,
    required this.modalRebateSavings,
    required this.taxablePremium,
    required this.gstYear1,
    required this.gstYear2Plus,
    required this.gstYear1Percent,
    required this.gstYear2PlusPercent,
    required this.netPayableYear1,
    required this.netPayableYear2Plus,
    required this.totalPaid,
    required this.bonusRatePer1000,
    required this.estimatedAccruedBonus,
    required this.terminalBonus,
    required this.totalEstimatedMaturityValue,
    this.isCalculatedViaModalRebate = false,
    this.survivalSchedule = const [],
  });

  final PliRpliInput input;
  final bool isAvailable;
  final String? unavailableReasonEn;
  final String? unavailableReasonOr;
  final List<PaymentMode> availableModes;

  final int effectiveAge;
  final int premiumPayingYears;
  final int bonusAccrualYears;
  final double ratePer1000;
  final double basePremium;
  final double highSaRebate;
  final double modalRebateSavings;
  final double taxablePremium;
  final double gstYear1;
  final double gstYear2Plus;
  final double gstYear1Percent;
  final double gstYear2PlusPercent;
  final double netPayableYear1;
  final double netPayableYear2Plus;
  final double totalPaid;
  final double bonusRatePer1000;
  final double estimatedAccruedBonus;
  final double terminalBonus;
  final double totalEstimatedMaturityValue;
  final bool isCalculatedViaModalRebate;
  final List<List<String>> survivalSchedule;

  CalculationSummary toSummary() {
    final mode = input.paymentMode;
    final isWla = input.policyType == PolicyType.suraksha ||
        input.policyType == PolicyType.gramSuraksha;
    final notesEn = <String>[
      if (isCalculatedViaModalRebate)
        'Calculated via standard modal rebate (from official Monthly rate: Q = M×3, HY = M×6×0.99, Y = M×12×0.98).',
      'Bonus rate ₹${bonusRatePer1000.toStringAsFixed(0)} per ₹1,000 SA/year is indicative based on latest declared valuation.',
      if (gstYear1Percent == 0 && gstYear2PlusPercent == 0)
        'GST is 0% (Exempt w.e.f. 22-09-2025 per MoF Notification 16/2025-CT(R)).',
      if (isWla)
        'Whole Life policy: premiums cease after $premiumPayingYears yrs; bonus accrues until age 80 ($bonusAccrualYears yrs).',
      if (terminalBonus > 0)
        'Includes indicative Terminal Bonus of ${formatInr(terminalBonus)} (₹20 per ₹10,000 SA, max ₹1,000 for term ≥ 20 yrs).',
    ];
    final notesOr = <String>[
      if (isCalculatedViaModalRebate)
        'ମାନକ ମୋଡାଲ ରିହାତି ସୂତ୍ର ଦ୍ୱାରା ଗଣନା କରାଯାଇଛି (Q = M×3, HY = M×6×0.99, Y = M×12×0.98)।',
      'ବୋନସ ଦର ₹${bonusRatePer1000.toStringAsFixed(0)} ପ୍ରତି ₹1,000 ବୀମା ରାଶି/ବର୍ଷ (ସରକାରୀ ଘୋଷଣା ଆଧାରିତ ଅନୁମାନ)।',
      if (gstYear1Percent == 0 && gstYear2PlusPercent == 0)
        '22-09-2025 ଠାରୁ PLI/RPLI ପ୍ରିମିୟମ ଉପରେ GST 0% (ଛାଡ଼)।',
      if (isWla)
        'ଆଜୀବନ ବୀମା: $premiumPayingYears ବର୍ଷ ପ୍ରିମିୟମ ଦେୟ; 80 ବର୍ଷ ବୟସ ପର୍ଯ୍ୟନ୍ତ ବୋନସ ($bonusAccrualYears ବର୍ଷ)।',
      if (terminalBonus > 0)
        'ଏଥିରେ ଟର୍ମିନାଲ ବୋନସ ${formatInr(terminalBonus)} ଅନ୍ତର୍ଭୁକ୍ତ (ପ୍ରତି ₹10,000 ବୀମା ରାଶିରେ ₹20, ସର୍ବାଧିକ ₹1,000, ଅବଧି ≥ 20 ବର୍ଷ)।',
    ];

    return CalculationSummary(
      titleEn: '${input.policyType.category} • ${input.policyType.labelEn}',
      titleOr: '${input.policyType.category} • ${input.policyType.labelOr}',
      subtitleEn: 'SA ${formatInr(input.sumAssured)} • ${mode.labelEn} • Age ${input.entryAge}',
      subtitleOr: 'ବୀମା ରାଶି ${formatInr(input.sumAssured)} • ${mode.labelOr} • ବୟସ ${input.entryAge}',
      rateBadge: 'Bonus ₹${bonusRatePer1000.toStringAsFixed(0)}/₹1k',
      youPayLabelEn: 'Net Premium (${mode.labelEn})',
      youPayLabelOr: 'ପ୍ରିମିୟମ (${mode.labelOr})',
      youPayDisplay: formatInr(netPayableYear1),
      youGetLabelEn: 'Est. Maturity Value',
      youGetLabelOr: 'ଆନୁମାନିକ ପରିପକ୍ୱତା',
      youGetDisplay: formatInr(totalEstimatedMaturityValue),
      gainLabelEn: terminalBonus > 0
          ? 'Total Est. Bonus (incl. terminal)'
          : 'Total Est. Bonus',
      gainLabelOr: terminalBonus > 0
          ? 'ମୋଟ ଆନୁମାନିକ ବୋନସ (ଟର୍ମିନାଲ ସହ)'
          : 'ମୋଟ ଆନୁମାନିକ ବୋନସ',
      gainDisplay: '+${formatInr(estimatedAccruedBonus + terminalBonus)}',
      tenureDisplayEn: '$premiumPayingYears Yrs Pay / $bonusAccrualYears Yrs Term',
      tenureDisplayOr: '$premiumPayingYears ବର୍ଷ ଦେୟ / $bonusAccrualYears ବର୍ଷ ଅବଧି',
      breakdownRows: [
        BreakdownRow(
          labelEn: isCalculatedViaModalRebate
              ? 'Derived Modal Rate (per ₹1,000 SA)'
              : 'Tabular Rate (per ₹1,000 SA)',
          labelOr: isCalculatedViaModalRebate
              ? 'ମୋଡାଲ ଦର (ପ୍ରତି ₹1,000)'
              : 'ସାରଣୀ ଦର (ପ୍ରତି ₹1,000)',
          value: '₹${ratePer1000.toStringAsFixed(2)}',
        ),
        BreakdownRow(
          labelEn: 'Base Premium (${mode.labelEn})',
          labelOr: 'ମୂଳ ପ୍ରିମିୟମ (${mode.labelOr})',
          value: formatInr(basePremium, decimals: 2),
        ),
        BreakdownRow(
          labelEn: 'High Sum Assured Rebate',
          labelOr: 'ଉଚ୍ଚ ବୀମା ରାଶି ରିହାତି',
          value: '-${formatInr(highSaRebate, decimals: 2)}',
        ),
        BreakdownRow(
          labelEn: 'Modal Rebate Savings (vs Monthly)',
          labelOr: 'ମୋଡାଲ ରିହାତି',
          value: modalRebateSavings > 0
              ? 'Saved ${formatInr(modalRebateSavings, decimals: 2)}'
              : '₹0',
        ),
        BreakdownRow(
          labelEn: 'GST Year 1 (${gstYear1Percent.toStringAsFixed(2)}%)',
          labelOr: 'ପ୍ରଥମ ବର୍ଷ GST (${gstYear1Percent.toStringAsFixed(2)}%)',
          value: formatInr(gstYear1, decimals: 2),
        ),
        BreakdownRow(
          labelEn: 'GST Year 2+ (${gstYear2PlusPercent.toStringAsFixed(2)}%)',
          labelOr: '2ୟ+ ବର୍ଷ GST (${gstYear2PlusPercent.toStringAsFixed(2)}%)',
          value: formatInr(gstYear2Plus, decimals: 2),
        ),
        BreakdownRow(
          labelEn: 'Net Payable (Yr 1 / Yr 2+)',
          labelOr: 'ନିଟ ଦେୟ (1st / 2nd+ ବର୍ଷ)',
          value: gstYear1 == gstYear2Plus
              ? formatInr(netPayableYear1)
              : '${formatInr(netPayableYear1)} / ${formatInr(netPayableYear2Plus)}',
          isHighlighted: true,
        ),
        BreakdownRow(
          labelEn: 'Total Premium Paid ($premiumPayingYears yrs)',
          labelOr: 'ମୋଟ ପ୍ରିମିୟମ ଦେୟ ($premiumPayingYears ବର୍ଷ)',
          value: formatInr(totalPaid),
        ),
        BreakdownRow(
          labelEn: 'Sum Assured',
          labelOr: 'ବୀମା ରାଶି',
          value: formatInr(input.sumAssured),
        ),
        BreakdownRow(
          labelEn: 'Estimated Accrued Bonus ($bonusAccrualYears yrs)',
          labelOr: 'ଆନୁମାନିକ ବୋନସ ($bonusAccrualYears ବର୍ଷ)',
          value: formatInr(estimatedAccruedBonus),
        ),
        if (terminalBonus > 0)
          BreakdownRow(
            labelEn: 'Terminal Bonus (≥20 yrs)',
            labelOr: 'ଟର୍ମିନାଲ ବୋନସ (≥20 ବର୍ଷ)',
            value: formatInr(terminalBonus),
          ),
        BreakdownRow(
          labelEn: 'Total Estimated Maturity Value',
          labelOr: 'ମୋଟ ଆନୁମାନିକ ପରିପକ୍ୱତା ରାଶି',
          value: formatInr(totalEstimatedMaturityValue),
          isHighlighted: true,
        ),
      ],
      scheduleHeadersEn: survivalSchedule.isNotEmpty
          ? const ['Milestone', 'Share', 'Payout']
          : const [],
      scheduleHeadersOr: survivalSchedule.isNotEmpty
          ? const ['ସମୟ', 'ଅଂଶ', 'ପ୍ରାପ୍ତି']
          : const [],
      scheduleRows: survivalSchedule,
      notesEn: notesEn,
      notesOr: notesOr,
    );
  }
}

/// Official India Post PLI & RPLI Premium and Maturity Engine.
class PliRpliCalculator {
  const PliRpliCalculator(this.config);

  final RatesConfig config;

  /// Computes effective equivalent age for Yugal Suraksha using the official Schedule.
  int computeYugalEquivalentAge(int age1, int age2) {
    final lower = math.min(age1, age2);
    final diff = (age1 - age2).abs();
    final addition = config.pliRpliRules.yugalAgeDiffAddition[diff];
    if (addition == null) {
      throw ArgumentError('Age difference $diff exceeds Yugal Suraksha schedule limit (0-30 yrs).');
    }
    return lower + addition;
  }

  /// Calculates premium, rebates, GST slabs, total paid, bonus, and maturity value.
  PliRpliResult calculate(PliRpliInput input) {
    final policyConfig = config.premiumConfigs[input.policyType]!;
    final bonusRate = config.bonusRates[input.policyType]!;
    final rules = config.pliRpliRules;

    if (input.sumAssured < policyConfig.minSumAssured ||
        input.sumAssured > policyConfig.maxSumAssured) {
      throw ArgumentError(
        'Sum Assured must be between ${formatInr(policyConfig.minSumAssured)} and ${formatInr(policyConfig.maxSumAssured)}.',
      );
    }

    int effectiveAge = input.entryAge;
    if (input.policyType == PolicyType.yugalSuraksha) {
      final spouse = input.spouseAge ?? input.entryAge;
      effectiveAge = computeYugalEquivalentAge(input.entryAge, spouse);
    }

    if (effectiveAge < policyConfig.minEntryAge || effectiveAge > policyConfig.maxEntryAge) {
      throw ArgumentError(
        'Effective entry age ($effectiveAge) must be between ${policyConfig.minEntryAge} and ${policyConfig.maxEntryAge}.',
      );
    }

    final int premiumPayingYears;
    final int bonusAccrualYears;
    switch (policyConfig.termMode) {
      case 'maturity_age':
        premiumPayingYears = input.selectedOption - input.entryAge;
        bonusAccrualYears = premiumPayingYears;
        if (premiumPayingYears < 5) {
          throw ArgumentError('Minimum policy term is 5 years.');
        }
      case 'ceasing_age':
        premiumPayingYears = input.selectedOption - input.entryAge;
        bonusAccrualYears = (policyConfig.maturityAge ?? 80) - input.entryAge;
        if (premiumPayingYears < 5) {
          throw ArgumentError('Minimum premium-paying term is 5 years.');
        }
      case 'policy_term':
        premiumPayingYears = input.selectedOption;
        bonusAccrualYears = input.selectedOption;
        if (policyConfig.maxMaturityAge != null &&
            effectiveAge + input.selectedOption > policyConfig.maxMaturityAge!) {
          throw ArgumentError(
            'Effective age + term cannot exceed ${policyConfig.maxMaturityAge}.',
          );
        }
      default:
        throw StateError('Unsupported term mode: ${policyConfig.termMode}');
    }

    final monthlyTable = policyConfig.tables[PaymentMode.monthly];
    final hasMonthlyFallback = monthlyTable != null &&
        monthlyTable.isAvailable &&
        monthlyTable.lookupRatePer1000(effectiveAge, input.selectedOption) != null;

    final availableModes = policyConfig.tables.entries
        .where(
          (e) =>
              (e.value.isAvailable &&
                  e.value.lookupRatePer1000(effectiveAge, input.selectedOption) !=
                      null) ||
              (hasMonthlyFallback && e.key != PaymentMode.monthly),
        )
        .map((e) => e.key)
        .toList();

    final modeTable = policyConfig.tables[input.paymentMode]!;
    final double? tabularRate = modeTable.isAvailable
        ? modeTable.lookupRatePer1000(effectiveAge, input.selectedOption)
        : null;
    final double? monthlyRate =
        (monthlyTable != null && monthlyTable.isAvailable)
            ? monthlyTable.lookupRatePer1000(effectiveAge, input.selectedOption)
            : null;

    final unitsOf1000 = input.sumAssured / 1000.0;
    final monthsInMode = input.paymentMode.monthsPerInstallment;
    final bool isCalculatedViaModalRebate;
    final double ratePer1000;
    final double basePremium;

    if (tabularRate != null) {
      isCalculatedViaModalRebate = false;
      ratePer1000 = tabularRate;
      basePremium = unitsOf1000 * ratePer1000;
    } else if (input.paymentMode != PaymentMode.monthly && monthlyRate != null) {
      isCalculatedViaModalRebate = true;
      final modalFactor = switch (input.paymentMode) {
        PaymentMode.monthly => 1.0,
        PaymentMode.quarterly => 1.0,
        PaymentMode.halfYearly => 0.99,
        PaymentMode.yearly => 0.98,
      };
      ratePer1000 =
          double.parse((monthlyRate * monthsInMode * modalFactor).toStringAsFixed(2));
      basePremium =
          (unitsOf1000 * monthlyRate * monthsInMode * modalFactor).roundToDouble();
    } else {
      return _unavailableResult(
        input: input,
        effectiveAge: effectiveAge,
        premiumPayingYears: premiumPayingYears,
        bonusAccrualYears: bonusAccrualYears,
        bonusRate: bonusRate,
        availableModes: availableModes,
        reasonEn: !modeTable.isAvailable
            ? 'Official ${input.paymentMode.labelEn} premium table (${modeTable.expectedDocument ?? 'missing PDF'}) is not yet loaded. Available modes: ${availableModes.map((m) => m.labelEn).join(', ')}.'
            : 'No tabular rate found for age $effectiveAge and option ${input.selectedOption} in official PDF. ${policyConfig.note ?? ''}',
        reasonOr: !modeTable.isAvailable
            ? '${input.paymentMode.labelOr} ପ୍ରିମିୟମ ସାରଣୀ ଉପଲବ୍ଧ ନାହିଁ। ଉପଲବ୍ଧ ମୋଡ: ${availableModes.map((m) => m.labelOr).join(', ')}।'
            : 'ବୟସ $effectiveAge ଏବଂ ବିକଳ୍ପ ${input.selectedOption} ପାଇଁ ସରକାରୀ ସାରଣୀରେ ଦର ନାହିଁ।',
      );
    }

    final double highSaRebate;
    if (input.policyType == PolicyType.yugalSuraksha) {
      if (input.sumAssured >= 40000) {
        final extraBlocks = ((input.sumAssured - 40000) ~/ 10000);
        highSaRebate =
            (rules.yugalAt40kRebateMonthly + extraBlocks * rules.yugalPerExtra10kRebateMonthly) *
                monthsInMode;
      } else {
        highSaRebate = 0.0;
      }
    } else {
      highSaRebate =
          (input.sumAssured ~/ 20000) * rules.standardHighSaRebatePer20kMonthly * monthsInMode;
    }

    // Show implicit modal savings compared to monthly mode when monthly table exists.
    double modalRebateSavings = 0.0;
    if (input.paymentMode != PaymentMode.monthly && monthlyRate != null) {
      final monthlyEquivalent = unitsOf1000 * monthlyRate * monthsInMode;
      modalRebateSavings = math.max(0.0, monthlyEquivalent - basePremium);
    }

    // Per India Post table note: net premium rounded off to next rupee (nearest rupee for modal fallback).
    final rawAfterRebate = math.max(0.0, basePremium - highSaRebate);
    final taxablePremium = isCalculatedViaModalRebate
        ? rawAfterRebate.roundToDouble()
        : rawAfterRebate.ceilToDouble();

    final gst1 = taxablePremium * (rules.year1GstPercent / 100.0);
    final gst2 = taxablePremium * (rules.year2PlusGstPercent / 100.0);
    final netYr1 = isCalculatedViaModalRebate
        ? (taxablePremium + gst1).roundToDouble()
        : (taxablePremium + gst1).ceilToDouble();
    final netYr2Plus = isCalculatedViaModalRebate
        ? (taxablePremium + gst2).roundToDouble()
        : (taxablePremium + gst2).ceilToDouble();

    final perYear = input.paymentMode.installmentsPerYear;
    final totalPaid =
        (netYr1 * perYear) + (netYr2Plus * perYear * math.max(0, premiumPayingYears - 1));

    final annualBonus = unitsOf1000 * bonusRate;
    final accruedBonus = annualBonus * bonusAccrualYears;

    double terminalBonus = 0.0;
    if (rules.terminalBonusEligibleTypes.contains(input.policyType.jsonKey) &&
        bonusAccrualYears >= rules.terminalBonusMinTermYears) {
      terminalBonus = math.min(
        (input.sumAssured / 10000.0) * rules.terminalBonusPer10kSa,
        rules.terminalBonusMaxCap,
      );
    }

    final totalMaturity = input.sumAssured + accruedBonus + terminalBonus;

    final survivalRows = <List<String>>[];
    final survivalRule = policyConfig.survivalBenefits[input.selectedOption];
    if (survivalRule != null) {
      for (int i = 0; i < survivalRule.length; i++) {
        final yr = survivalRule[i][0];
        final pct = survivalRule[i][1];
        final isLast = i == survivalRule.length - 1;
        final amount = (input.sumAssured * pct / 100.0) + (isLast ? accruedBonus : 0.0);
        survivalRows.add([
          'Year $yr',
          isLast ? '$pct% SA + Bonus' : '$pct% SA',
          formatInr(amount.round()),
        ]);
      }
    }

    return PliRpliResult(
      input: input,
      isAvailable: true,
      availableModes: availableModes,
      effectiveAge: effectiveAge,
      premiumPayingYears: premiumPayingYears,
      bonusAccrualYears: bonusAccrualYears,
      ratePer1000: ratePer1000,
      basePremium: basePremium,
      highSaRebate: highSaRebate,
      modalRebateSavings: modalRebateSavings,
      taxablePremium: taxablePremium,
      gstYear1: gst1,
      gstYear2Plus: gst2,
      gstYear1Percent: rules.year1GstPercent,
      gstYear2PlusPercent: rules.year2PlusGstPercent,
      netPayableYear1: netYr1,
      netPayableYear2Plus: netYr2Plus,
      totalPaid: totalPaid,
      bonusRatePer1000: bonusRate,
      estimatedAccruedBonus: accruedBonus,
      terminalBonus: terminalBonus,
      totalEstimatedMaturityValue: totalMaturity,
      isCalculatedViaModalRebate: isCalculatedViaModalRebate,
      survivalSchedule: survivalRows,
    );
  }

  PliRpliResult _unavailableResult({
    required PliRpliInput input,
    required int effectiveAge,
    required int premiumPayingYears,
    required int bonusAccrualYears,
    required double bonusRate,
    required List<PaymentMode> availableModes,
    required String reasonEn,
    required String reasonOr,
  }) {
    return PliRpliResult(
      input: input,
      isAvailable: false,
      unavailableReasonEn: reasonEn,
      unavailableReasonOr: reasonOr,
      availableModes: availableModes,
      effectiveAge: effectiveAge,
      premiumPayingYears: premiumPayingYears,
      bonusAccrualYears: bonusAccrualYears,
      ratePer1000: 0,
      basePremium: 0,
      highSaRebate: 0,
      modalRebateSavings: 0,
      taxablePremium: 0,
      gstYear1: 0,
      gstYear2Plus: 0,
      gstYear1Percent: config.pliRpliRules.year1GstPercent,
      gstYear2PlusPercent: config.pliRpliRules.year2PlusGstPercent,
      netPayableYear1: 0,
      netPayableYear2Plus: 0,
      totalPaid: 0,
      bonusRatePer1000: bonusRate,
      estimatedAccruedBonus: 0,
      terminalBonus: 0,
      totalEstimatedMaturityValue: 0,
    );
  }
}
