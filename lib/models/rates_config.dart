import 'dart:convert';

/// Payment frequencies supported across PLI and RPLI plans.
enum PaymentMode {
  monthly('monthly', 'Monthly', 'ମାସିକ', 1),
  quarterly('quarterly', 'Quarterly', 'ତ୍ରୈମାସିକ', 3),
  halfYearly('half_yearly', 'Half-Yearly', 'ଅର୍ଦ୍ଧ-ବାର୍ଷିକ', 6),
  yearly('yearly', 'Yearly', 'ବାର୍ଷିକ', 12);

  const PaymentMode(this.jsonKey, this.labelEn, this.labelOr, this.monthsPerInstallment);

  final String jsonKey;
  final String labelEn;
  final String labelOr;
  final int monthsPerInstallment;

  int get installmentsPerYear => 12 ~/ monthsPerInstallment;

  static PaymentMode fromJsonKey(String key) {
    return PaymentMode.values.firstWhere(
      (m) => m.jsonKey == key,
      orElse: () => throw FormatException('Unknown payment mode: $key'),
    );
  }
}

/// Supported PLI and RPLI insurance policies.
enum PolicyType {
  santosh('santosh', 'PLI', 'Santosh (Endowment Assurance)', 'ସନ୍ତୋଷ (ଏଣ୍ଡାଓମେଣ୍ଟ)'),
  suraksha('suraksha', 'PLI', 'Suraksha (Whole Life Assurance)', 'ସୁରକ୍ଷା (ଆଜୀବନ ବୀମା)'),
  sumangal('sumangal', 'PLI', 'Sumangal (Anticipated Endowment)', 'ସୁମଙ୍ଗଳ (ମନି-ବ୍ୟାକ୍)'),
  yugalSuraksha('yugal_suraksha', 'PLI', 'Yugal Suraksha (Joint Life)', 'ଯୁଗଳ ସୁରକ୍ଷା (ଯୁଗ୍ମ ବୀମା)'),
  gramSantosh('gram_santosh', 'RPLI', 'Gram Santosh (Endowment)', 'ଗ୍ରାମ ସନ୍ତୋଷ (ଏଣ୍ଡାଓମେଣ୍ଟ)'),
  gramSuraksha('gram_suraksha', 'RPLI', 'Gram Suraksha (Whole Life)', 'ଗ୍ରାମ ସୁରକ୍ଷା (ଆଜୀବନ ବୀମା)'),
  gramSumangal('gram_sumangal', 'RPLI', 'Gram Sumangal (Money-Back)', 'ଗ୍ରାମ ସୁମଙ୍ଗଳ (ମନି-ବ୍ୟାକ୍)'),
  gramPriya('gram_priya', 'RPLI', 'Gram Priya (10-Yr Money-Back)', 'ଗ୍ରାମ ପ୍ରିୟା (10 ବର୍ଷ ମନି-ବ୍ୟାକ୍)');

  const PolicyType(this.jsonKey, this.category, this.labelEn, this.labelOr);

  final String jsonKey;
  final String category;
  final String labelEn;
  final String labelOr;

  /// Concise display label used in Rate Manager inputs so names never clip.
  String get shortName => switch (this) {
        PolicyType.santosh => 'PLI Santosh',
        PolicyType.suraksha => 'PLI Suraksha',
        PolicyType.sumangal => 'PLI Sumangal',
        PolicyType.yugalSuraksha => 'PLI Yugal',
        PolicyType.gramSantosh => 'Gram Santosh',
        PolicyType.gramSuraksha => 'Gram Suraksha',
        PolicyType.gramSumangal => 'Gram Sumangal',
        PolicyType.gramPriya => 'Gram Priya',
      };

  static PolicyType fromJsonKey(String key) {
    return PolicyType.values.firstWhere(
      (t) => t.jsonKey == key,
      orElse: () => throw FormatException('Unknown policy type: $key'),
    );
  }
}

/// One changed field shown in the "What Changed" diff preview sheet.
class RateDiffEntry {
  const RateDiffEntry({
    required this.label,
    required this.oldValue,
    required this.newValue,
  });

  final String label;
  final String oldValue;
  final String newValue;
}

/// Scheme rules metadata shown in the offline Quick-Reference Cheat Sheet.
class QuickReferenceScheme {
  const QuickReferenceScheme({
    required this.key,
    required this.title,
    required this.limits,
    required this.tenure,
    required this.lockIn,
    required this.prematureClosure,
    required this.nomination,
    required this.eligibility,
  });

  final String key;
  final String title;
  final String limits;
  final String tenure;
  final String lockIn;
  final String prematureClosure;
  final String nomination;
  final String eligibility;

  factory QuickReferenceScheme.fromJson(String key, Map<String, dynamic> json) {
    return QuickReferenceScheme(
      key: key,
      title: _reqNonEmptyString(json, 'title'),
      limits: _reqNonEmptyString(json, 'limits'),
      tenure: _reqNonEmptyString(json, 'tenure'),
      lockIn: _reqNonEmptyString(json, 'lock_in'),
      prematureClosure: _reqNonEmptyString(json, 'premature_closure'),
      nomination: _reqNonEmptyString(json, 'nomination'),
      eligibility: _reqNonEmptyString(json, 'eligibility'),
    );
  }
}

/// TD Commission BPM incentive percentages loaded from schema v2 `rules`.
class TdIncentiveRules {
  const TdIncentiveRules({
    this.oneYearPercent = 0.5,
    this.twoYearPercent = 1.0,
    this.threeYearPercent = 1.0,
    this.fiveYearPercent = 2.0,
  });

  final double oneYearPercent;
  final double twoYearPercent;
  final double threeYearPercent;
  final double fiveYearPercent;

  double rateForYears(int years) {
    return switch (years) {
      1 => oneYearPercent,
      2 => twoYearPercent,
      3 => threeYearPercent,
      5 => fiveYearPercent,
      _ => throw ArgumentError.value(years, 'years', 'TD tenure must be 1, 2, 3, or 5 years'),
    };
  }

  factory TdIncentiveRules.fromJson(Map<String, dynamic> json) {
    return TdIncentiveRules(
      oneYearPercent: _reqRange(json, '1_yr', min: 0, max: 20),
      twoYearPercent: _reqRange(json, '2_yr', min: 0, max: 20),
      threeYearPercent: _reqRange(json, '3_yr', min: 0, max: 20),
      fiveYearPercent: _reqRange(json, '5_yr', min: 0, max: 20),
    );
  }
}

/// Small Savings interest rates and scheme rules loaded from local storage.
class SmallSavingsRates {
  const SmallSavingsRates({
    required this.sbRate,
    required this.rdRate,
    required this.rdRebate6To11Per100,
    required this.rdRebate12Per100,
    required this.rdDefaultFeePer100PerMonth,
    required this.rdMaxDefaultsAllowed,
    required this.ssaRate,
    required this.ssaDepositYears,
    required this.ssaMaturityYears,
    required this.td1Yr,
    required this.td2Yr,
    required this.td3Yr,
    required this.td5Yr,
    required this.misRate,
    required this.scssRate,
    required this.ppfRate,
    required this.nscRate,
    required this.kvpRate,
    required this.kvpDoublingMonths,
  });

  final double sbRate;
  final double rdRate;
  final double rdRebate6To11Per100;
  final double rdRebate12Per100;
  final double rdDefaultFeePer100PerMonth;
  final int rdMaxDefaultsAllowed;
  final double ssaRate;
  final int ssaDepositYears;
  final int ssaMaturityYears;
  final double td1Yr;
  final double td2Yr;
  final double td3Yr;
  final double td5Yr;
  final double misRate;
  final double scssRate;
  final double ppfRate;
  final double nscRate;
  final double kvpRate;
  final int kvpDoublingMonths;

  double tdRateForYears(int years) {
    switch (years) {
      case 1:
        return td1Yr;
      case 2:
        return td2Yr;
      case 3:
        return td3Yr;
      case 5:
        return td5Yr;
      default:
        throw ArgumentError.value(years, 'years', 'TD tenure must be 1, 2, 3, or 5 years');
    }
  }

  SmallSavingsRates copyWith({
    double? sbRate,
    double? rdRate,
    double? ssaRate,
    double? td1Yr,
    double? td2Yr,
    double? td3Yr,
    double? td5Yr,
    double? misRate,
    double? scssRate,
    double? ppfRate,
    double? nscRate,
    double? kvpRate,
    int? kvpDoublingMonths,
  }) {
    return SmallSavingsRates(
      sbRate: sbRate ?? this.sbRate,
      rdRate: rdRate ?? this.rdRate,
      rdRebate6To11Per100: rdRebate6To11Per100,
      rdRebate12Per100: rdRebate12Per100,
      rdDefaultFeePer100PerMonth: rdDefaultFeePer100PerMonth,
      rdMaxDefaultsAllowed: rdMaxDefaultsAllowed,
      ssaRate: ssaRate ?? this.ssaRate,
      ssaDepositYears: ssaDepositYears,
      ssaMaturityYears: ssaMaturityYears,
      td1Yr: td1Yr ?? this.td1Yr,
      td2Yr: td2Yr ?? this.td2Yr,
      td3Yr: td3Yr ?? this.td3Yr,
      td5Yr: td5Yr ?? this.td5Yr,
      misRate: misRate ?? this.misRate,
      scssRate: scssRate ?? this.scssRate,
      ppfRate: ppfRate ?? this.ppfRate,
      nscRate: nscRate ?? this.nscRate,
      kvpRate: kvpRate ?? this.kvpRate,
      kvpDoublingMonths: kvpDoublingMonths ?? this.kvpDoublingMonths,
    );
  }

  factory SmallSavingsRates.fromJson(Map<String, dynamic> json) {
    final sb = _reqMap(json, 'sb');
    final rd = _reqMap(json, 'rd_5yr');
    final rdRebate = _reqMap(rd, 'advance_rebate_per_100');
    final ssa = _reqMap(json, 'ssa');
    final td = _reqMap(json, 'td');
    final mis = _reqMap(json, 'mis');
    final scss = _reqMap(json, 'scss');
    final ppf = _reqMap(json, 'ppf');
    final nsc = _reqMap(json, 'nsc');
    final kvp = _reqMap(json, 'kvp');

    return SmallSavingsRates(
      sbRate: _reqRate(sb, 'rate'),
      rdRate: _reqRate(rd, 'rate'),
      rdRebate6To11Per100: _reqRange(rdRebate, '6_to_11_months', min: 0, max: 500),
      rdRebate12Per100: _reqRange(rdRebate, '12_months', min: 0, max: 500),
      rdDefaultFeePer100PerMonth: _reqRange(rd, 'default_fee_per_100_per_month', min: 0, max: 100),
      rdMaxDefaultsAllowed: _reqInt(rd, 'max_defaults_allowed', min: 1, max: 24),
      ssaRate: _reqRate(ssa, 'rate'),
      ssaDepositYears: _reqInt(ssa, 'deposit_years', min: 1, max: 30),
      ssaMaturityYears: _reqInt(ssa, 'maturity_years', min: 1, max: 40),
      td1Yr: _reqRate(td, '1_yr'),
      td2Yr: _reqRate(td, '2_yr'),
      td3Yr: _reqRate(td, '3_yr'),
      td5Yr: _reqRate(td, '5_yr'),
      misRate: _reqRate(mis, 'rate'),
      scssRate: _reqRate(scss, 'rate'),
      ppfRate: _reqRate(ppf, 'rate'),
      nscRate: _reqRate(nsc, 'rate'),
      kvpRate: _reqRate(kvp, 'rate'),
      kvpDoublingMonths: _reqInt(kvp, 'doubling_months', min: 24, max: 240),
    );
  }

  Map<String, dynamic> toJson(Map<String, dynamic> original) {
    final copy = jsonDecode(jsonEncode(original)) as Map<String, dynamic>;
    (copy['sb'] as Map<String, dynamic>)['rate'] = sbRate;
    (copy['rd_5yr'] as Map<String, dynamic>)['rate'] = rdRate;
    (copy['ssa'] as Map<String, dynamic>)['rate'] = ssaRate;
    final td = copy['td'] as Map<String, dynamic>;
    td['1_yr'] = td1Yr;
    td['2_yr'] = td2Yr;
    td['3_yr'] = td3Yr;
    td['5_yr'] = td5Yr;
    (copy['mis'] as Map<String, dynamic>)['rate'] = misRate;
    (copy['scss'] as Map<String, dynamic>)['rate'] = scssRate;
    (copy['ppf'] as Map<String, dynamic>)['rate'] = ppfRate;
    (copy['nsc'] as Map<String, dynamic>)['rate'] = nscRate;
    final kvp = copy['kvp'] as Map<String, dynamic>;
    kvp['rate'] = kvpRate;
    kvp['doubling_months'] = kvpDoublingMonths;
    return copy;
  }
}

/// GST, rebate, terminal bonus, and joint-life age-difference rules for PLI/RPLI.
class PliRpliRules {
  const PliRpliRules({
    required this.year1GstPercent,
    required this.year2PlusGstPercent,
    required this.gstNote,
    required this.modalRebatePercent,
    required this.standardHighSaRebatePer20kMonthly,
    required this.yugalAt40kRebateMonthly,
    required this.yugalPerExtra10kRebateMonthly,
    required this.terminalBonusPer10kSa,
    required this.terminalBonusMaxCap,
    required this.terminalBonusMinTermYears,
    required this.terminalBonusEligibleTypes,
    required this.yugalAgeDiffAddition,
  });

  final double year1GstPercent;
  final double year2PlusGstPercent;
  final String gstNote;
  final Map<PaymentMode, double> modalRebatePercent;
  final double standardHighSaRebatePer20kMonthly;
  final double yugalAt40kRebateMonthly;
  final double yugalPerExtra10kRebateMonthly;
  final double terminalBonusPer10kSa;
  final double terminalBonusMaxCap;
  final int terminalBonusMinTermYears;
  final Set<String> terminalBonusEligibleTypes;
  final Map<int, int> yugalAgeDiffAddition;

  PliRpliRules copyWith({
    double? year1GstPercent,
    double? year2PlusGstPercent,
  }) {
    return PliRpliRules(
      year1GstPercent: year1GstPercent ?? this.year1GstPercent,
      year2PlusGstPercent: year2PlusGstPercent ?? this.year2PlusGstPercent,
      gstNote: gstNote,
      modalRebatePercent: modalRebatePercent,
      standardHighSaRebatePer20kMonthly: standardHighSaRebatePer20kMonthly,
      yugalAt40kRebateMonthly: yugalAt40kRebateMonthly,
      yugalPerExtra10kRebateMonthly: yugalPerExtra10kRebateMonthly,
      terminalBonusPer10kSa: terminalBonusPer10kSa,
      terminalBonusMaxCap: terminalBonusMaxCap,
      terminalBonusMinTermYears: terminalBonusMinTermYears,
      terminalBonusEligibleTypes: terminalBonusEligibleTypes,
      yugalAgeDiffAddition: yugalAgeDiffAddition,
    );
  }

  factory PliRpliRules.fromJson(Map<String, dynamic> json) {
    final gst = _reqMap(json, 'gst');
    final modal = _reqMap(json, 'modal_rebate_percent');
    final highSa = _reqMap(json, 'high_sum_assured_rebate');
    final tb = _reqMap(json, 'terminal_bonus');
    final schedRaw = _reqMap(json, 'yugal_suraksha_age_diff_addition');

    final modalMap = <PaymentMode, double>{};
    for (final mode in PaymentMode.values) {
      modalMap[mode] = _reqRange(modal, mode.jsonKey, min: 0, max: 20);
    }

    final sched = <int, int>{};
    for (final entry in schedRaw.entries) {
      final k = int.tryParse(entry.key);
      if (k == null || entry.value is! num || !(entry.value as num).isFinite) {
        throw const FormatException('Invalid yugal_suraksha_age_diff_addition entry');
      }
      final add = (entry.value as num).toInt();
      if (add < 0 || add > 30) {
        throw FormatException('Out-of-bounds yugal_suraksha_age_diff_addition value: $add');
      }
      sched[k] = add;
    }

    final eligibleRaw = tb['eligible_types'];
    if (eligibleRaw is! List) {
      throw const FormatException('terminal_bonus.eligible_types must be a list');
    }

    return PliRpliRules(
      year1GstPercent: _reqRange(gst, 'year_1_percent', min: 0, max: 30),
      year2PlusGstPercent: _reqRange(gst, 'year_2_plus_percent', min: 0, max: 30),
      gstNote: (gst['note'] as String?) ?? '',
      modalRebatePercent: modalMap,
      standardHighSaRebatePer20kMonthly:
          _reqRange(highSa, 'standard_per_20000_monthly', min: 0, max: 100),
      yugalAt40kRebateMonthly:
          _reqRange(highSa, 'yugal_suraksha_at_40000_monthly', min: 0, max: 100),
      yugalPerExtra10kRebateMonthly:
          _reqRange(highSa, 'yugal_suraksha_per_extra_10000_monthly', min: 0, max: 100),
      terminalBonusPer10kSa: _reqRange(tb, 'per_10000_sa', min: 0, max: 500),
      terminalBonusMaxCap: _reqRange(tb, 'max_cap', min: 0, max: 10000),
      terminalBonusMinTermYears: _reqInt(tb, 'min_term_years', min: 1, max: 50),
      terminalBonusEligibleTypes: eligibleRaw.map((e) => e.toString()).toSet(),
      yugalAgeDiffAddition: sched,
    );
  }

  Map<String, dynamic> toJson(Map<String, dynamic> original) {
    final copy = jsonDecode(jsonEncode(original)) as Map<String, dynamic>;
    final gst = copy['gst'] as Map<String, dynamic>;
    gst['year_1_percent'] = year1GstPercent;
    gst['year_2_plus_percent'] = year2PlusGstPercent;
    return copy;
  }
}

/// Tabular premium rate matrix for one policy and one payment mode.
class PremiumModeTable {
  const PremiumModeTable({
    required this.status,
    required this.source,
    required this.expectedDocument,
    required this.rates,
  });

  final String status;
  final String? source;
  final String? expectedDocument;
  final Map<int, Map<int, double>> rates;

  bool get isAvailable => status == 'VERIFIED_OFFICIAL' && rates.isNotEmpty;

  double? lookupRatePer1000(int age, int optionValue) {
    return rates[age]?[optionValue];
  }

  factory PremiumModeTable.fromJson(Map<String, dynamic> json) {
    final status = (json['status'] as String?) ?? '';
    if (status != 'VERIFIED_OFFICIAL' && status != 'MISSING_OFFICIAL_TABLE') {
      throw FormatException('Invalid table status: $status');
    }
    final ratesRaw = json['rates'];
    if (ratesRaw is! Map<String, dynamic>) {
      throw const FormatException('Table rates must be an object');
    }
    final parsed = <int, Map<int, double>>{};
    for (final ageEntry in ratesRaw.entries) {
      final age = int.tryParse(ageEntry.key);
      if (age == null || ageEntry.value is! Map<String, dynamic>) {
        throw FormatException('Invalid age row in premium table: ${ageEntry.key}');
      }
      final inner = <int, double>{};
      for (final colEntry in (ageEntry.value as Map<String, dynamic>).entries) {
        final col = int.tryParse(colEntry.key);
        final v = colEntry.value;
        if (col == null || v is! num || !v.isFinite || v <= 0 || v > 1000) {
          throw FormatException('Invalid column value for age $age: ${colEntry.key}=$v');
        }
        inner[col] = v.toDouble();
      }
      parsed[age] = inner;
    }
    return PremiumModeTable(
      status: status,
      source: json['source'] as String?,
      expectedDocument: json['expected_document'] as String?,
      rates: parsed,
    );
  }
}

/// Policy configuration and mode-wise premium tables for a PLI/RPLI product.
class PolicyPremiumConfig {
  const PolicyPremiumConfig({
    required this.category,
    required this.termMode,
    required this.options,
    required this.minEntryAge,
    required this.maxEntryAge,
    required this.maxMaturityAge,
    required this.maturityAge,
    required this.minSumAssured,
    required this.maxSumAssured,
    required this.note,
    required this.survivalBenefits,
    required this.tables,
  });

  final String category;
  final String termMode;
  final List<int> options;
  final int minEntryAge;
  final int maxEntryAge;
  final int? maxMaturityAge;
  final int? maturityAge;
  final int minSumAssured;
  final int maxSumAssured;
  final String? note;
  final Map<int, List<List<int>>> survivalBenefits;
  final Map<PaymentMode, PremiumModeTable> tables;

  factory PolicyPremiumConfig.fromJson(Map<String, dynamic> json) {
    final optionsRaw = json['options'];
    if (optionsRaw is! List || optionsRaw.isEmpty) {
      throw const FormatException('Policy options must be a non-empty list');
    }
    final tablesRaw = _reqMap(json, 'tables');
    final parsedTables = <PaymentMode, PremiumModeTable>{};
    for (final mode in PaymentMode.values) {
      parsedTables[mode] = PremiumModeTable.fromJson(_reqMap(tablesRaw, mode.jsonKey));
    }

    final survivalParsed = <int, List<List<int>>>{};
    final survivalRaw = json['survival_benefits'];
    if (survivalRaw is Map<String, dynamic>) {
      for (final e in survivalRaw.entries) {
        final term = int.parse(e.key);
        final list = (e.value as List)
            .map((item) => (item as List).map((n) => (n as num).toInt()).toList())
            .toList();
        survivalParsed[term] = list;
      }
    }

    return PolicyPremiumConfig(
      category: (json['category'] as String?) ?? '',
      termMode: (json['term_mode'] as String?) ?? '',
      options: optionsRaw.map((e) => (e as num).toInt()).toList(),
      minEntryAge: _reqInt(json, 'min_entry_age', min: 1, max: 80),
      maxEntryAge: _reqInt(json, 'max_entry_age', min: 1, max: 80),
      maxMaturityAge: (json['max_maturity_age'] as num?)?.toInt(),
      maturityAge: (json['maturity_age'] as num?)?.toInt(),
      minSumAssured: _reqInt(json, 'min_sum_assured', min: 1000, max: 10000000),
      maxSumAssured: _reqInt(json, 'max_sum_assured', min: 1000, max: 50000000),
      note: json['note'] as String?,
      survivalBenefits: survivalParsed,
      tables: parsedTables,
    );
  }
}

/// Complete offline rates configuration loaded from SharedPreferences (supports v1 & v2).
class RatesConfig {
  const RatesConfig({
    required this.schemaVersion,
    required this.quarterLabel,
    required this.effectiveFrom,
    required this.effectiveTo,
    required this.lastVerifiedDate,
    required this.sourceCircular,
    required this.gstCircularNote,
    required this.smallSavings,
    required this.tdIncentiveRules,
    required this.quickReference,
    required this.pliRpliRules,
    required this.bonusRates,
    required this.premiumConfigs,
    required this.rawJson,
  });

  static const int currentSchemaVersion = 2;

  final int schemaVersion;
  final String quarterLabel;
  final String effectiveFrom;
  final String effectiveTo;
  final String lastVerifiedDate;
  final String sourceCircular;
  final String gstCircularNote;
  final SmallSavingsRates smallSavings;
  final TdIncentiveRules tdIncentiveRules;
  final Map<String, QuickReferenceScheme> quickReference;
  final PliRpliRules pliRpliRules;
  final Map<PolicyType, double> bonusRates;
  final Map<PolicyType, PolicyPremiumConfig> premiumConfigs;
  final Map<String, dynamic> rawJson;

  /// Parses and strictly validates schema v1 (legacy cached) or v2 JSON.
  factory RatesConfig.fromJson(Map<String, dynamic> json) {
    final schemaVersion = _reqInt(json, 'schema_version', min: 1, max: currentSchemaVersion);
    final quarterLabel = _reqNonEmptyString(json, 'quarter_label');
    final lastVerifiedDate = _reqIsoDate(json, 'last_verified_date');
    final smallSavings = SmallSavingsRates.fromJson(_reqMap(json, 'small_savings'));
    final rules = PliRpliRules.fromJson(_reqMap(json, 'pli_rpli_rules'));

    // Top-level schema v2 metadata with backward-compatible inference for v1 payloads.
    final String effectiveFrom;
    final String effectiveTo;
    final String sourceCircular;
    final String gstCircularNote;

    if (schemaVersion >= 2) {
      effectiveFrom = _reqIsoDate(json, 'effective_from');
      effectiveTo = _reqIsoDate(json, 'effective_to');
      final fromDt = DateTime.parse(effectiveFrom);
      final toDt = DateTime.parse(effectiveTo);
      if (toDt.isBefore(fromDt)) {
        throw FormatException(
          'effective_to ($effectiveTo) cannot be before effective_from ($effectiveFrom)',
        );
      }
      sourceCircular = _reqNonEmptyString(json, 'source_circular');
      gstCircularNote = _reqNonEmptyString(json, 'gst_circular_note');
    } else {
      final inferred = _inferQuarterBounds(quarterLabel, lastVerifiedDate);
      effectiveFrom = _optionalIsoDate(json, 'effective_from') ?? inferred.$1;
      effectiveTo = _optionalIsoDate(json, 'effective_to') ?? inferred.$2;
      final sources = json['sources'];
      sourceCircular = (json['source_circular'] as String?)?.trim().isNotEmpty == true
          ? (json['source_circular'] as String).trim()
          : (sources is Map<String, dynamic> && sources['small_savings'] is String)
              ? (sources['small_savings'] as String).trim()
              : 'India Post / Ministry of Finance Small Savings Notification';
      gstCircularNote = (json['gst_circular_note'] as String?)?.trim().isNotEmpty == true
          ? (json['gst_circular_note'] as String).trim()
          : rules.gstNote;
    }

    TdIncentiveRules tdIncentiveRules = const TdIncentiveRules();
    final quickRef = <String, QuickReferenceScheme>{};
    final v2Rules = json['rules'];
    if (v2Rules is Map<String, dynamic>) {
      if (v2Rules['td_incentive_percent'] is Map<String, dynamic>) {
        tdIncentiveRules = TdIncentiveRules.fromJson(
          v2Rules['td_incentive_percent'] as Map<String, dynamic>,
        );
      }
      if (v2Rules['quick_reference'] is Map<String, dynamic>) {
        final qrMap = v2Rules['quick_reference'] as Map<String, dynamic>;
        for (final entry in qrMap.entries) {
          if (entry.value is Map<String, dynamic>) {
            quickRef[entry.key] = QuickReferenceScheme.fromJson(
              entry.key,
              entry.value as Map<String, dynamic>,
            );
          }
        }
      }
    }

    final bonusRaw = _reqMap(json, 'pli_rpli_bonus_rates');
    final bonuses = <PolicyType, double>{};
    for (final type in PolicyType.values) {
      final entry = _reqMap(bonusRaw, type.jsonKey);
      bonuses[type] = _reqRange(entry, 'bonus_per_1000', min: 0, max: 250);
    }

    final tablesRaw = _reqMap(json, 'pli_rpli_premium_tables');
    final configs = <PolicyType, PolicyPremiumConfig>{};
    for (final type in PolicyType.values) {
      configs[type] = PolicyPremiumConfig.fromJson(_reqMap(tablesRaw, type.jsonKey));
    }

    return RatesConfig(
      schemaVersion: schemaVersion,
      quarterLabel: quarterLabel,
      effectiveFrom: effectiveFrom,
      effectiveTo: effectiveTo,
      lastVerifiedDate: lastVerifiedDate,
      sourceCircular: sourceCircular,
      gstCircularNote: gstCircularNote,
      smallSavings: smallSavings,
      tdIncentiveRules: tdIncentiveRules,
      quickReference: Map<String, QuickReferenceScheme>.unmodifiable(quickRef),
      pliRpliRules: rules,
      bonusRates: bonuses,
      premiumConfigs: configs,
      rawJson: json,
    );
  }

  /// Validates raw JSON string and returns parsed [RatesConfig].
  static RatesConfig parseAndValidate(String jsonString) {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Root JSON must be an object');
    }
    return RatesConfig.fromJson(decoded);
  }

  /// Computes a human-readable diff between [previous] and this config for preview sheets.
  List<RateDiffEntry> diffFrom(RatesConfig previous) {
    final changes = <RateDiffEntry>[];
    void addIfChanged(String label, Object oldVal, Object newVal) {
      if (oldVal.toString() != newVal.toString()) {
        changes.add(RateDiffEntry(
          label: label,
          oldValue: oldVal.toString(),
          newValue: newVal.toString(),
        ));
      }
    }

    addIfChanged('Quarter Label', previous.quarterLabel, quarterLabel);
    addIfChanged('Effective From', previous.effectiveFrom, effectiveFrom);
    addIfChanged('Effective To', previous.effectiveTo, effectiveTo);
    addIfChanged('Verified Date', previous.lastVerifiedDate, lastVerifiedDate);

    final oldS = previous.smallSavings;
    final newS = smallSavings;
    addIfChanged('SB (%)', oldS.sbRate, newS.sbRate);
    addIfChanged('5-Yr RD (%)', oldS.rdRate, newS.rdRate);
    addIfChanged('SSA (%)', oldS.ssaRate, newS.ssaRate);
    addIfChanged('1-Yr TD (%)', oldS.td1Yr, newS.td1Yr);
    addIfChanged('2-Yr TD (%)', oldS.td2Yr, newS.td2Yr);
    addIfChanged('3-Yr TD (%)', oldS.td3Yr, newS.td3Yr);
    addIfChanged('5-Yr TD (%)', oldS.td5Yr, newS.td5Yr);
    addIfChanged('MIS (%)', oldS.misRate, newS.misRate);
    addIfChanged('SCSS (%)', oldS.scssRate, newS.scssRate);
    addIfChanged('PPF (%)', oldS.ppfRate, newS.ppfRate);
    addIfChanged('NSC (%)', oldS.nscRate, newS.nscRate);
    addIfChanged('KVP (%)', oldS.kvpRate, newS.kvpRate);
    addIfChanged('KVP Doubling Months', oldS.kvpDoublingMonths, newS.kvpDoublingMonths);

    addIfChanged('GST Year 1 (%)', previous.pliRpliRules.year1GstPercent, pliRpliRules.year1GstPercent);
    addIfChanged('GST Year 2+ (%)', previous.pliRpliRules.year2PlusGstPercent, pliRpliRules.year2PlusGstPercent);

    for (final p in PolicyType.values) {
      addIfChanged('${p.shortName} Bonus', previous.bonusRates[p] ?? 0, bonusRates[p] ?? 0);
    }

    return changes;
  }

  RatesConfig copyWith({
    String? quarterLabel,
    String? effectiveFrom,
    String? effectiveTo,
    String? lastVerifiedDate,
    String? sourceCircular,
    SmallSavingsRates? smallSavings,
    PliRpliRules? pliRpliRules,
    Map<PolicyType, double>? bonusRates,
  }) {
    final updatedRaw = jsonDecode(jsonEncode(rawJson)) as Map<String, dynamic>;
    final newQuarter = quarterLabel ?? this.quarterLabel;
    final newEffFrom = effectiveFrom ?? this.effectiveFrom;
    final newEffTo = effectiveTo ?? this.effectiveTo;
    final newDate = lastVerifiedDate ?? this.lastVerifiedDate;
    final newCircular = sourceCircular ?? this.sourceCircular;
    final newSmallSavings = smallSavings ?? this.smallSavings;
    final newRules = pliRpliRules ?? this.pliRpliRules;
    final newBonuses = bonusRates ?? this.bonusRates;

    updatedRaw['quarter_label'] = newQuarter;
    updatedRaw['effective_from'] = newEffFrom;
    updatedRaw['effective_to'] = newEffTo;
    updatedRaw['last_verified_date'] = newDate;
    updatedRaw['source_circular'] = newCircular;
    updatedRaw['small_savings'] =
        newSmallSavings.toJson(updatedRaw['small_savings'] as Map<String, dynamic>);
    updatedRaw['pli_rpli_rules'] =
        newRules.toJson(updatedRaw['pli_rpli_rules'] as Map<String, dynamic>);
    final bonusMap = updatedRaw['pli_rpli_bonus_rates'] as Map<String, dynamic>;
    for (final entry in newBonuses.entries) {
      (bonusMap[entry.key.jsonKey] as Map<String, dynamic>)['bonus_per_1000'] = entry.value;
    }

    return RatesConfig(
      schemaVersion: schemaVersion,
      quarterLabel: newQuarter,
      effectiveFrom: newEffFrom,
      effectiveTo: newEffTo,
      lastVerifiedDate: newDate,
      sourceCircular: newCircular,
      gstCircularNote: gstCircularNote,
      smallSavings: newSmallSavings,
      tdIncentiveRules: tdIncentiveRules,
      quickReference: quickReference,
      pliRpliRules: newRules,
      bonusRates: newBonuses,
      premiumConfigs: premiumConfigs,
      rawJson: updatedRaw,
    );
  }

  String toJsonString({bool pretty = false}) =>
      pretty ? const JsonEncoder.withIndent('  ').convert(rawJson) : jsonEncode(rawJson);
}

(String, String) _inferQuarterBounds(String quarterLabel, String fallbackDate) {
  final parsedFallback = DateTime.tryParse(fallbackDate) ?? DateTime(2026, 10, 1);
  final y = parsedFallback.year;
  final m = parsedFallback.month;
  if (quarterLabel.contains('Q1') || (m >= 4 && m <= 6)) {
    return ('$y-04-01', '$y-06-30');
  }
  if (quarterLabel.contains('Q2') || (m >= 7 && m <= 9)) {
    return ('$y-07-01', '$y-09-30');
  }
  if (quarterLabel.contains('Q3') || (m >= 10 && m <= 12)) {
    return ('$y-10-01', '$y-12-31');
  }
  return ('$y-01-01', '$y-03-31');
}

final RegExp _isoDateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');

Map<String, dynamic> _reqMap(Map<String, dynamic> parent, String key) {
  final val = parent[key];
  if (val is! Map<String, dynamic>) {
    throw FormatException('Missing or invalid object field: $key');
  }
  return val;
}

String _reqNonEmptyString(Map<String, dynamic> parent, String key) {
  final val = parent[key];
  if (val is! String || val.trim().isEmpty) {
    throw FormatException('Missing or empty string field: $key');
  }
  return val.trim();
}

String _reqIsoDate(Map<String, dynamic> parent, String key) {
  final s = _reqNonEmptyString(parent, key);
  if (!_isoDateRegex.hasMatch(s) || DateTime.tryParse(s) == null) {
    throw FormatException('Invalid YYYY-MM-DD date for $key: $s');
  }
  return s;
}

String? _optionalIsoDate(Map<String, dynamic> parent, String key) {
  final val = parent[key];
  if (val is! String || val.trim().isEmpty) return null;
  final s = val.trim();
  if (!_isoDateRegex.hasMatch(s) || DateTime.tryParse(s) == null) return null;
  return s;
}

double _reqRate(Map<String, dynamic> parent, String key) {
  return _reqRange(parent, key, min: 0.5, max: 25.0);
}

double _reqRange(
  Map<String, dynamic> parent,
  String key, {
  required double min,
  required double max,
}) {
  final val = parent[key];
  if (val is! num || !val.isFinite || val < min || val > max) {
    throw FormatException('Invalid numeric value for $key: $val (expected $min..$max)');
  }
  return val.toDouble();
}

int _reqInt(
  Map<String, dynamic> parent,
  String key, {
  required int min,
  int? max,
}) {
  final val = parent[key];
  if (val is! num || !val.isFinite || val != val.roundToDouble()) {
    throw FormatException('Invalid integer for $key: $val');
  }
  final intVal = val.toInt();
  if (intVal < min || (max != null && intVal > max)) {
    throw FormatException('Out-of-bounds integer for $key: $intVal');
  }
  return intVal;
}
