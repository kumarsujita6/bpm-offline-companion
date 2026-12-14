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
  gramPriya('gram_priya', 'RPLI', 'Gram Priya (10-Yr Money-Back)', 'ଗ୍ରାମ ପ୍ରିୟା (୧୦ ବର୍ଷ ମନି-ବ୍ୟାକ୍)');

  const PolicyType(this.jsonKey, this.category, this.labelEn, this.labelOr);

  final String jsonKey;
  final String category;
  final String labelEn;
  final String labelOr;

  static PolicyType fromJsonKey(String key) {
    return PolicyType.values.firstWhere(
      (t) => t.jsonKey == key,
      orElse: () => throw FormatException('Unknown policy type: $key'),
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
      rdRebate6To11Per100: _reqNonNeg(rdRebate, '6_to_11_months'),
      rdRebate12Per100: _reqNonNeg(rdRebate, '12_months'),
      rdDefaultFeePer100PerMonth: _reqNonNeg(rd, 'default_fee_per_100_per_month'),
      rdMaxDefaultsAllowed: _reqInt(rd, 'max_defaults_allowed', min: 1),
      ssaRate: _reqRate(ssa, 'rate'),
      ssaDepositYears: _reqInt(ssa, 'deposit_years', min: 1),
      ssaMaturityYears: _reqInt(ssa, 'maturity_years', min: 1),
      td1Yr: _reqRate(td, '1_yr'),
      td2Yr: _reqRate(td, '2_yr'),
      td3Yr: _reqRate(td, '3_yr'),
      td5Yr: _reqRate(td, '5_yr'),
      misRate: _reqRate(mis, 'rate'),
      scssRate: _reqRate(scss, 'rate'),
      ppfRate: _reqRate(ppf, 'rate'),
      nscRate: _reqRate(nsc, 'rate'),
      kvpRate: _reqRate(kvp, 'rate'),
      kvpDoublingMonths: _reqInt(kvp, 'doubling_months', min: 12),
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
      modalMap[mode] = _reqNonNeg(modal, mode.jsonKey);
    }

    final sched = <int, int>{};
    for (final entry in schedRaw.entries) {
      final k = int.tryParse(entry.key);
      if (k == null || entry.value is! num) {
        throw const FormatException('Invalid yugal_suraksha_age_diff_addition entry');
      }
      sched[k] = (entry.value as num).toInt();
    }

    final eligibleRaw = tb['eligible_types'];
    if (eligibleRaw is! List) {
      throw const FormatException('terminal_bonus.eligible_types must be a list');
    }

    return PliRpliRules(
      year1GstPercent: _reqNonNeg(gst, 'year_1_percent'),
      year2PlusGstPercent: _reqNonNeg(gst, 'year_2_plus_percent'),
      gstNote: (gst['note'] as String?) ?? '',
      modalRebatePercent: modalMap,
      standardHighSaRebatePer20kMonthly: _reqNonNeg(highSa, 'standard_per_20000_monthly'),
      yugalAt40kRebateMonthly: _reqNonNeg(highSa, 'yugal_suraksha_at_40000_monthly'),
      yugalPerExtra10kRebateMonthly: _reqNonNeg(highSa, 'yugal_suraksha_per_extra_10000_monthly'),
      terminalBonusPer10kSa: _reqNonNeg(tb, 'per_10000_sa'),
      terminalBonusMaxCap: _reqNonNeg(tb, 'max_cap'),
      terminalBonusMinTermYears: _reqInt(tb, 'min_term_years', min: 1),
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
        if (col == null || colEntry.value is! num) {
          throw FormatException('Invalid column value for age $age: ${colEntry.key}');
        }
        inner[col] = (colEntry.value as num).toDouble();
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
      minEntryAge: _reqInt(json, 'min_entry_age', min: 1),
      maxEntryAge: _reqInt(json, 'max_entry_age', min: 1),
      maxMaturityAge: (json['max_maturity_age'] as num?)?.toInt(),
      maturityAge: (json['maturity_age'] as num?)?.toInt(),
      minSumAssured: _reqInt(json, 'min_sum_assured', min: 1000),
      maxSumAssured: _reqInt(json, 'max_sum_assured', min: 1000),
      note: json['note'] as String?,
      survivalBenefits: survivalParsed,
      tables: parsedTables,
    );
  }
}

/// Complete offline rates configuration loaded from SharedPreferences.
class RatesConfig {
  const RatesConfig({
    required this.schemaVersion,
    required this.quarterLabel,
    required this.lastVerifiedDate,
    required this.smallSavings,
    required this.pliRpliRules,
    required this.bonusRates,
    required this.premiumConfigs,
    required this.rawJson,
  });

  final int schemaVersion;
  final String quarterLabel;
  final String lastVerifiedDate;
  final SmallSavingsRates smallSavings;
  final PliRpliRules pliRpliRules;
  final Map<PolicyType, double> bonusRates;
  final Map<PolicyType, PolicyPremiumConfig> premiumConfigs;
  final Map<String, dynamic> rawJson;

  /// Parses and validates a decoded JSON object; throws [FormatException] on invalid schema.
  factory RatesConfig.fromJson(Map<String, dynamic> json) {
    final schemaVersion = _reqInt(json, 'schema_version', min: 1);
    final quarterLabel = _reqNonEmptyString(json, 'quarter_label');
    final lastVerifiedDate = _reqNonEmptyString(json, 'last_verified_date');
    final smallSavings = SmallSavingsRates.fromJson(_reqMap(json, 'small_savings'));
    final rules = PliRpliRules.fromJson(_reqMap(json, 'pli_rpli_rules'));

    final bonusRaw = _reqMap(json, 'pli_rpli_bonus_rates');
    final bonuses = <PolicyType, double>{};
    for (final type in PolicyType.values) {
      final entry = _reqMap(bonusRaw, type.jsonKey);
      bonuses[type] = _reqNonNeg(entry, 'bonus_per_1000');
    }

    final tablesRaw = _reqMap(json, 'pli_rpli_premium_tables');
    final configs = <PolicyType, PolicyPremiumConfig>{};
    for (final type in PolicyType.values) {
      configs[type] = PolicyPremiumConfig.fromJson(_reqMap(tablesRaw, type.jsonKey));
    }

    return RatesConfig(
      schemaVersion: schemaVersion,
      quarterLabel: quarterLabel,
      lastVerifiedDate: lastVerifiedDate,
      smallSavings: smallSavings,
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

  RatesConfig copyWith({
    String? quarterLabel,
    String? lastVerifiedDate,
    SmallSavingsRates? smallSavings,
    PliRpliRules? pliRpliRules,
    Map<PolicyType, double>? bonusRates,
  }) {
    final updatedRaw = jsonDecode(jsonEncode(rawJson)) as Map<String, dynamic>;
    final newQuarter = quarterLabel ?? this.quarterLabel;
    final newDate = lastVerifiedDate ?? this.lastVerifiedDate;
    final newSmallSavings = smallSavings ?? this.smallSavings;
    final newRules = pliRpliRules ?? this.pliRpliRules;
    final newBonuses = bonusRates ?? this.bonusRates;

    updatedRaw['quarter_label'] = newQuarter;
    updatedRaw['last_verified_date'] = newDate;
    updatedRaw['small_savings'] = newSmallSavings.toJson(updatedRaw['small_savings'] as Map<String, dynamic>);
    updatedRaw['pli_rpli_rules'] = newRules.toJson(updatedRaw['pli_rpli_rules'] as Map<String, dynamic>);
    final bonusMap = updatedRaw['pli_rpli_bonus_rates'] as Map<String, dynamic>;
    for (final entry in newBonuses.entries) {
      (bonusMap[entry.key.jsonKey] as Map<String, dynamic>)['bonus_per_1000'] = entry.value;
    }

    return RatesConfig(
      schemaVersion: schemaVersion,
      quarterLabel: newQuarter,
      lastVerifiedDate: newDate,
      smallSavings: newSmallSavings,
      pliRpliRules: newRules,
      bonusRates: newBonuses,
      premiumConfigs: premiumConfigs,
      rawJson: updatedRaw,
    );
  }

  String toJsonString() => jsonEncode(rawJson);
}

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

double _reqRate(Map<String, dynamic> parent, String key) {
  final val = parent[key];
  if (val is! num || val <= 0 || val > 50) {
    throw FormatException('Invalid interest rate for $key: $val');
  }
  return val.toDouble();
}

double _reqNonNeg(Map<String, dynamic> parent, String key) {
  final val = parent[key];
  if (val is! num || val < 0) {
    throw FormatException('Invalid non-negative number for $key: $val');
  }
  return val.toDouble();
}

int _reqInt(Map<String, dynamic> parent, String key, {required int min}) {
  final val = parent[key];
  if (val is! num || val.toInt() < min) {
    throw FormatException('Invalid integer for $key: $val');
  }
  return val.toInt();
}
