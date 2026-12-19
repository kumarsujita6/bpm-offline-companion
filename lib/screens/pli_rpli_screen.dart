import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../calculators/pli_rpli_calculator.dart';
import '../calculators/small_savings_calculator.dart';
import '../models/rates_config.dart';
import '../models/saved_quote.dart';
import '../services/local_data_repository.dart';
import '../utils/indian_currency_formatter.dart';
import '../widgets/age_or_dob_input.dart';
import '../widgets/customer_summary_card.dart';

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

    return Scaffold(
      appBar: AppBar(
        title: const Text('PLI & RPLI Calculator'),
        actions: [
          if (result != null && result.isAvailable && widget.repository != null)
            IconButton(
              tooltip: 'Save Quote (Zero-PII)',
              icon: const Icon(Icons.bookmark_add_outlined),
              onPressed: () => _saveZeroPiiQuote(result!),
            ),
        ],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ALL', label: Text('All Plans')),
              ButtonSegment(value: 'PLI', label: Text('PLI (Govt/Emp)')),
              ButtonSegment(value: 'RPLI', label: Text('RPLI (Rural)')),
            ],
            selected: {_categoryFilter},
            onSelectionChanged: (v) {
              setState(() {
                _categoryFilter = v.first;
                final list = _filteredPolicies();
                if (!list.contains(_policyType)) {
                  _policyType = list.first;
                  _syncDefaultsForPolicy();
                }
              });
            },
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<PolicyType>(
                    initialValue: _policyType,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Select Policy Plan',
                      border: const OutlineInputBorder(),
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
                      decoration: InputDecoration(
                        labelText: 'Spouse Age',
                        helperText: () {
                          final eq = _tryYugalEffectiveAge(
                            _parsedAge(),
                            _parsedSpouseAge(),
                          );
                          return eq == null ? 'Diff max 30 yrs' : 'Eq. Age: $eq';
                        }(),
                        border: const OutlineInputBorder(),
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
                        border: const OutlineInputBorder(),
                      ),
                      items: validOptions
                          .map(
                            (opt) => DropdownMenuItem(
                              value: opt,
                              child: Text(_optionLabel(cfg, opt)),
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
                    decoration: InputDecoration(
                      labelText: 'Sum Assured (₹)',
                      prefixText: '₹ ',
                      helperText:
                          'Min ${formatInr(cfg.minSumAssured)} • Max ${formatInr(cfg.maxSumAssured)}',
                      border: const OutlineInputBorder(),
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
                              child: ActionChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(formatInr(sa)),
                                onPressed: () => setState(
                                  () => _saController.text = formatIndianNumber(sa),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Payment Mode',
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: PaymentMode.values.map((m) {
                      final hasTable = cfg.tables[m]?.isAvailable ?? false;
                      final hasMonthlyFallback =
                          m != PaymentMode.monthly &&
                          (cfg.tables[PaymentMode.monthly]?.isAvailable ?? false);
                      final selected = m == _paymentMode;
                      return ChoiceChip(
                        avatar: Icon(
                          hasTable
                              ? Icons.check_circle_outline
                              : hasMonthlyFallback
                                  ? Icons.calculate_outlined
                                  : Icons.warning_amber_rounded,
                          size: 16,
                          color: (hasTable || hasMonthlyFallback) ? null : cs.error,
                        ),
                        label: Text(m.labelEn),
                        selected: selected,
                        onSelected: (_) => setState(() => _paymentMode = m),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (validationError != null)
            Card(
              color: cs.errorContainer,
              child: Padding(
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
              ),
            )
          else if (result != null && !result.isAvailable)
            Card(
              color: cs.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.table_rows_outlined, color: cs.onTertiaryContainer),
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
                              (m) => FilledButton.tonal(
                                onPressed: () => setState(() => _paymentMode = m),
                                child: Text('Switch to ${m.labelEn}'),
                              ),
                            )
                            .toList(),
                      ),
                  ],
                ),
              ),
            )
          else if (result != null) ...[
            if (result.isCalculatedViaModalRebate) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer.withValues(alpha: 0.65),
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
            CustomerSummaryCard(
              summary: result.toSummary(),
              quarterLabel: widget.ratesConfig.quarterLabel,
              effectiveFrom: widget.ratesConfig.effectiveFrom,
              officeFooter: widget.officeFooter,
              initialIsOdia: widget.initialIsOdia,
              onResetRequested: _resetPrivacy,
            ),
          ],
        ],
      ),
    );
  }
}
