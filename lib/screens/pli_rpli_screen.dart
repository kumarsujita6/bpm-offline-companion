import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../calculators/pli_rpli_calculator.dart';
import '../calculators/small_savings_calculator.dart';
import '../models/rates_config.dart';
import '../models/saved_quote.dart';
import '../services/local_data_repository.dart';
import '../theme/app_theme.dart';
import '../utils/indian_currency_formatter.dart';
import '../widgets/age_or_dob_input.dart';
import '../widgets/customer_summary_card.dart';
import '../widgets/motion_ui/motion_ui.dart';

class PliRpliScreen extends StatefulWidget {
  const PliRpliScreen({
    super.key,
    required this.ratesConfig,
    this.initialCategoryFilter = 'ALL',
    this.initialIsOdia = false,
    this.officeFooter,
    this.repository,
    this.savedQuote,
  });

  final RatesConfig ratesConfig;
  final String initialCategoryFilter;
  final bool initialIsOdia;
  final String? officeFooter;
  final LocalDataRepository? repository;
  final SavedQuote? savedQuote;

  @override
  State<PliRpliScreen> createState() => _PliRpliScreenState();
}

class _PliRpliScreenState extends State<PliRpliScreen> {
  late String _categoryFilter = widget.initialCategoryFilter;
  late PolicyType _policyType = widget.initialCategoryFilter == 'RPLI'
      ? PolicyType.gramSantosh
      : PolicyType.santosh;
  PaymentMode _paymentMode = PaymentMode.monthly;

  int? _effectiveAge = 30;
  final TextEditingController _spouseAgeController = TextEditingController(text: '28');
  final TextEditingController _saController = TextEditingController(text: '1,00,000');

  int _selectedOption = 50;

  @override
  void initState() {
    super.initState();
    final q = widget.savedQuote;
    if (q != null && q.kind == 'pli_rpli') {
      try {
        _policyType = PolicyType.fromJsonKey(q.schemeKey);
        _categoryFilter = _policyType.category;
      } catch (_) {}
      final modeKey = q.params['mode'] as String?;
      if (modeKey != null) {
        try {
          _paymentMode = PaymentMode.fromJsonKey(modeKey);
        } catch (_) {}
      }
      _effectiveAge = (q.params['age'] as num?)?.toInt() ?? 30;
      if (q.params['spouseAge'] != null) {
        _spouseAgeController.text = '${q.params['spouseAge']}';
      }
      if (q.params['option'] != null) {
        _selectedOption = (q.params['option'] as num).toInt();
      }
      if (q.params['sumAssured'] != null) {
        _saController.text = formatIndianNumber((q.params['sumAssured'] as num).round());
      }
    }
    _syncDefaultsForPolicy();
  }

  @override
  void dispose() {
    _spouseAgeController.dispose();
    _saController.dispose();
    super.dispose();
  }

  List<PolicyType> _filteredPolicies() {
    if (_categoryFilter == 'ALL') return PolicyType.values;
    return PolicyType.values.where((p) => p.category == _categoryFilter).toList();
  }

  int _parsedAge() => _effectiveAge ?? 30;
  int _parsedSpouseAge() => int.tryParse(_spouseAgeController.text.trim()) ?? 28;
  double _parsedSa() => parseIndianAmount(_saController.text) ?? 100000;

  List<int> _validOptionsForCurrentInputs() {
    final cfg = widget.ratesConfig.premiumConfigs[_policyType]!;
    final age = _parsedAge();
    final effectiveAge = _policyType == PolicyType.yugalSuraksha
        ? _tryYugalEffectiveAge(age, _parsedSpouseAge())
        : age;

    return cfg.options.where((opt) {
      if (cfg.termMode == 'maturity_age' || cfg.termMode == 'ceasing_age') {
        if (opt - age < 5) return false;
      } else if (cfg.maxMaturityAge != null && effectiveAge != null) {
        if (effectiveAge + opt > cfg.maxMaturityAge!) return false;
      }
      if (effectiveAge != null &&
          effectiveAge >= cfg.minEntryAge &&
          effectiveAge <= cfg.maxEntryAge) {
        final hasTarget = cfg.tables[_paymentMode]?.lookupRatePer1000(effectiveAge, opt) != null;
        final hasMonthly =
            cfg.tables[PaymentMode.monthly]?.lookupRatePer1000(effectiveAge, opt) != null;
        if (!hasTarget && !hasMonthly) return false;
      }
      return true;
    }).toList();
  }

  int? _tryYugalEffectiveAge(int a1, int a2) {
    final diff = (a1 - a2).abs();
    final add = widget.ratesConfig.pliRpliRules.yugalAgeDiffAddition[diff];
    if (add == null) return null;
    return (a1 < a2 ? a1 : a2) + add;
  }

  void _syncDefaultsForPolicy() {
    final cfg = widget.ratesConfig.premiumConfigs[_policyType]!;

    final valid = _validOptionsForCurrentInputs();
    if (valid.isNotEmpty && !valid.contains(_selectedOption)) {
      _selectedOption = valid.contains(50)
          ? 50
          : valid.contains(20)
              ? 20
              : valid.first;
    }

    final sa = _parsedSa();
    if (sa < cfg.minSumAssured || sa > cfg.maxSumAssured) {
      _saController.text = formatIndianNumber(100000);
    }

    final hasSelected = cfg.tables[_paymentMode]?.isAvailable ?? false;
    final hasMonthly = cfg.tables[PaymentMode.monthly]?.isAvailable ?? false;
    if (!hasSelected && !hasMonthly) {
      final firstVerified = PaymentMode.values.firstWhere(
        (m) => cfg.tables[m]?.isAvailable ?? false,
        orElse: () => PaymentMode.monthly,
      );
      _paymentMode = firstVerified;
    }
  }

  void _resetPrivacy() {
    setState(() {
      _saController.clear();
    });
  }

  Future<void> _saveZeroPiiQuote(PliRpliResult result) async {
    final repo = widget.repository;
    if (repo == null) return;
    final tagCtrl = TextEditingController();
    final nickname = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Quote (Zero-PII)'),
        content: TextField(
          controller: tagCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Optional tag (no name/phone/policy no.)',
            hintText: 'e.g. Gram Santosh Age 30',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, tagCtrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    tagCtrl.dispose();
    if (nickname == null) return;

    final summary = result.toSummary();
    await repo.saveQuote(
      SavedQuote(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        nickname: nickname,
        kind: 'pli_rpli',
        schemeKey: _policyType.jsonKey,
        title: '${_policyType.category} • ${_policyType.shortName}',
        params: {
          'age': result.input.entryAge,
          'spouseAge': result.input.spouseAge,
          'option': result.input.selectedOption,
          'sumAssured': result.input.sumAssured,
          'mode': result.input.paymentMode.jsonKey,
        },
        payDisplay: summary.youPayDisplay,
        getDisplay: summary.youGetDisplay,
        quarterLabel: widget.ratesConfig.quarterLabel,
        effectiveFrom: widget.ratesConfig.effectiveFrom,
        createdAt: DateTime.now(),
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Quote saved offline (Zero-PII).'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _optionLabel(PolicyPremiumConfig cfg, int val) {
    return switch (cfg.termMode) {
      'maturity_age' => 'Age $val (${val - _parsedAge()} yrs)',
      'ceasing_age' => 'Cease $val (${val - _parsedAge()} yr pay)',
      'policy_term' => '$val Years',
      _ => '$val',
    };
  }

  String _optionFieldTitle(PolicyPremiumConfig cfg) {
    return switch (cfg.termMode) {
      'maturity_age' => 'Maturity Age',
      'ceasing_age' => 'Premium Ceasing Age (Cover till 80)',
      'policy_term' => 'Policy Term',
      _ => 'Term',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final policies = _filteredPolicies();
    final cfg = widget.ratesConfig.premiumConfigs[_policyType]!;
    final bonus = widget.ratesConfig.bonusRates[_policyType] ?? 0;
    final validOptions = _validOptionsForCurrentInputs();
    final activeOption = validOptions.contains(_selectedOption)
        ? _selectedOption
        : (validOptions.isNotEmpty ? validOptions.first : cfg.options.first);

    PliRpliResult? result;
    String? validationError;

    try {
      final age = _effectiveAge;
      final sa = parseIndianAmount(_saController.text);
      if (age == null) {
        validationError = 'Enter a valid Entry Age or Date of Birth.';
      } else if (age < cfg.minEntryAge || age > cfg.maxEntryAge) {
        validationError =
            'Entry age ($age yrs) must be between ${cfg.minEntryAge} and ${cfg.maxEntryAge} yrs for ${_policyType.labelEn}.';
      } else if (sa == null || sa <= 0) {
        validationError = 'Enter a valid Sum Assured.';
      } else if (validOptions.isEmpty) {
        validationError = 'No valid maturity/term option for age $age.';
      } else {
        final calc = PliRpliCalculator(widget.ratesConfig);
        result = calc.calculate(
          PliRpliInput(
            policyType: _policyType,
            entryAge: age,
            spouseAge: _policyType == PolicyType.yugalSuraksha
                ? int.tryParse(_spouseAgeController.text.trim())
                : null,
            selectedOption: activeOption,
            sumAssured: sa,
            paymentMode: _paymentMode,
          ),
        );
      }
    } on ArgumentError catch (e) {
      validationError = e.message.toString();
    }

    final isDark = theme.brightness == Brightness.dark;
    final categoryIndex = switch (_categoryFilter) {
      'PLI' => 1,
      'RPLI' => 2,
      _ => 0,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('PLI & RPLI Calculator'),
        actions: [
          if (result != null && result.isAvailable && widget.repository != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: AppIconButton(
                tooltip: 'Save Quote (Zero-PII)',
                icon: Icons.bookmark_add_outlined,
                size: 40,
                iconSize: 19,
                onPressed: () => _saveZeroPiiQuote(result!),
              ),
            ),
        ],
      ),
      body: AppAmbientBackdrop(
        accentColor: isDark ? AppColors.goldDark : AppColors.amberLight,
        child: BackdropGroup(
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              AppSlidingPill(
                labels: const ['All Plans', 'PLI (Govt/Emp)', 'RPLI (Rural)'],
                selectedIndex: categoryIndex,
                onChanged: (idx) {
                  final next = const ['ALL', 'PLI', 'RPLI'][idx];
                  setState(() {
                    _categoryFilter = next;
                    final list = _filteredPolicies();
                    if (!list.contains(_policyType)) {
                      _policyType = list.first;
                      _syncDefaultsForPolicy();
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              MotionEnter(
                offsetY: 10,
                child: AppGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<PolicyType>(
                        initialValue: _policyType,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Select Policy Plan',
                          helperText:
                              'Declared Bonus: ₹${bonus.toStringAsFixed(0)} per ₹1,000 SA/year',
                        ),
                        items: policies
                            .map(
                              (p) => DropdownMenuItem(
                                value: p,
                                child: Text('${p.category} • ${p.labelEn}'),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val == null) return;
                          setState(() {
                            _policyType = val;
                            _syncDefaultsForPolicy();
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      AgeOrDobInput(
                        initialAge: _effectiveAge ?? 30,
                        ageLabel: _policyType == PolicyType.yugalSuraksha
                            ? 'Proponent Age (Next Bday)'
                            : 'Entry Age (Next Bday)',
                        ageHelperText: '${cfg.minEntryAge}-${cfg.maxEntryAge} yrs',
                        onEffectiveAgeChanged: (age) => setState(() {
                          _effectiveAge = age;
                        }),
                      ),
                      if (_policyType == PolicyType.yugalSuraksha) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _spouseAgeController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          style: AppTypography.tabular(theme.textTheme.bodyLarge),
                          decoration: InputDecoration(
                            labelText: 'Spouse Age',
                            helperText: () {
                              final eq = _tryYugalEffectiveAge(
                                _parsedAge(),
                                _parsedSpouseAge(),
                              );
                              return eq == null ? 'Diff max 30 yrs' : 'Eq. Age: $eq';
                            }(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (validOptions.isNotEmpty)
                        DropdownButtonFormField<int>(
                          initialValue: activeOption,
                          decoration: InputDecoration(
                            labelText: _optionFieldTitle(cfg),
                          ),
                          items: validOptions
                              .map(
                                (opt) => DropdownMenuItem(
                                  value: opt,
                                  child: Text(
                                    _optionLabel(cfg, opt),
                                    style: AppTypography.tabular(null),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _selectedOption = v);
                          },
                        ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _saController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [IndianCurrencyInputFormatter()],
                        style: AppTypography.tabular(
                          theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        decoration: InputDecoration(
                          labelText: 'Sum Assured (₹)',
                          prefixText: '₹ ',
                          helperText:
                              'Min ${formatInr(cfg.minSumAssured)} • Max ${formatInr(cfg.maxSumAssured)}',
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            if (cfg.minSumAssured <= 10000) 10000,
                            20000,
                            50000,
                            100000,
                            200000,
                            500000,
                          ]
                              .map(
                                (sa) => Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: SpringPress(
                                    pressedScale: 0.92,
                                    onTap: () => setState(
                                      () => _saController.text =
                                          formatIndianNumber(sa),
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white.withValues(alpha: 0.06)
                                            : Colors.black.withValues(alpha: 0.04),
                                        borderRadius:
                                            BorderRadius.circular(AppRadii.pill),
                                        border: Border.all(
                                          color: AppColors.border(context),
                                        ),
                                      ),
                                      child: Text(
                                        formatInr(sa),
                                        style: AppTypography.tabular(
                                          theme.textTheme.labelMedium?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Payment Mode',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 3.3,
                        children: PaymentMode.values.map((m) {
                          final hasTable = cfg.tables[m]?.isAvailable ?? false;
                          final hasMonthlyFallback =
                              m != PaymentMode.monthly &&
                              (cfg.tables[PaymentMode.monthly]?.isAvailable ?? false);
                          final selected = m == _paymentMode;
                          final statusColor = selected
                              ? cs.onPrimaryContainer
                              : (hasTable || hasMonthlyFallback
                                  ? cs.onSurfaceVariant
                                  : cs.error);

                          return SpringPress(
                            pressedScale: 0.94,
                            onTap: () => setState(() => _paymentMode = m),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              curve: MotionCurves.easeOutExpo,
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: selected
                                    ? cs.primaryContainer
                                    : (isDark
                                        ? Colors.white.withValues(alpha: 0.05)
                                        : Colors.black.withValues(alpha: 0.035)),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: selected
                                      ? cs.primary.withValues(alpha: 0.7)
                                      : AppColors.border(context),
                                  width: selected ? 1.3 : 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    hasTable
                                        ? Icons.check_circle_outline
                                        : hasMonthlyFallback
                                            ? Icons.calculate_outlined
                                            : Icons.warning_amber_rounded,
                                    size: 15,
                                    color: statusColor,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      m.labelEn,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelLarge?.copyWith(
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: selected
                                            ? cs.onPrimaryContainer
                                            : cs.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (validationError != null)
                AppGlassCard(
                  tintColor: cs.errorContainer,
                  tintOpacity: isDark ? 0.65 : 0.85,
                  borderColor: cs.error.withValues(alpha: 0.4),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, color: cs.onErrorContainer),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          validationError,
                          style: TextStyle(
                            color: cs.onErrorContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (result != null && !result.isAvailable)
                AppGlassCard(
                  tintColor: cs.tertiaryContainer,
                  tintOpacity: isDark ? 0.65 : 0.85,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.table_rows_outlined,
                            color: cs.onTertiaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Official Rate Table Missing for ${_paymentMode.labelEn}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: cs.onTertiaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(result.unavailableReasonEn ?? ''),
                      const SizedBox(height: 12),
                      if (result.availableModes.isNotEmpty)
                        Wrap(
                          spacing: 8,
                          children: result.availableModes
                              .map(
                                (m) => AppActionButton(
                                  label: 'Switch to ${m.labelEn}',
                                  minHeight: 40,
                                  isPrimary: false,
                                  onPressed: () =>
                                      setState(() => _paymentMode = m),
                                ),
                              )
                              .toList(),
                        ),
                    ],
                  ),
                )
              else if (result != null) ...[
                if (result.isCalculatedViaModalRebate) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: cs.secondaryContainer.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: cs.onSecondaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Calculated via standard modal rebate',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: cs.onSecondaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                MotionEnter(
                  delay: const Duration(milliseconds: 35),
                  offsetY: 12,
                  child: CustomerSummaryCard(
                    summary: result.toSummary(),
                    quarterLabel: widget.ratesConfig.quarterLabel,
                    effectiveFrom: widget.ratesConfig.effectiveFrom,
                    officeFooter: widget.officeFooter,
                    initialIsOdia: widget.initialIsOdia,
                    onResetRequested: _resetPrivacy,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
