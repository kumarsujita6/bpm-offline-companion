import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../calculators/plan_finder_calculator.dart';
import '../calculators/small_savings_calculator.dart';
import '../models/rates_config.dart';
import '../utils/indian_currency_formatter.dart';
import '../widgets/age_or_dob_input.dart';

class SchemeComparisonScreen extends StatefulWidget {
  const SchemeComparisonScreen({
    super.key,
    required this.ratesConfig,
    this.initialIsOdia = false,
  });

  final RatesConfig ratesConfig;
  final bool initialIsOdia;

  @override
  State<SchemeComparisonScreen> createState() => _SchemeComparisonScreenState();
}

class _SchemeComparisonScreenState extends State<SchemeComparisonScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _budgetCtrl;
  late final TextEditingController _lumpSumCtrl;

  String _planCategory = 'RPLI';
  PaymentMode _paymentMode = PaymentMode.monthly;
  int? _effectiveAge = 30;
  TermFilter _termFilter = TermFilter.all;
  late bool _lumpSumOdia = widget.initialIsOdia;
  bool _includeScss = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _budgetCtrl = TextEditingController(
      text: formatIndianNumber(_defaultBudgetIntFor(_paymentMode)),
    );
    _lumpSumCtrl = TextEditingController(text: formatIndianNumber(100000));
  }

  @override
  void dispose() {
    _tabController.dispose();
    _budgetCtrl.dispose();
    _lumpSumCtrl.dispose();
    super.dispose();
  }

  static int _defaultBudgetIntFor(PaymentMode mode) {
    return switch (mode) {
      PaymentMode.monthly => 1000,
      PaymentMode.quarterly => 5000,
      PaymentMode.halfYearly => 10000,
      PaymentMode.yearly => 20000,
    };
  }

  static List<int> _quickChipsFor(PaymentMode mode) {
    return switch (mode) {
      PaymentMode.monthly => const [500, 1000, 2000, 5000],
      PaymentMode.quarterly => const [2000, 5000, 10000, 20000],
      PaymentMode.halfYearly => const [5000, 10000, 20000, 50000],
      PaymentMode.yearly => const [10000, 20000, 50000, 100000],
    };
  }

  static String _shortAmtChip(int amt) {
    if (amt >= 100000) return '₹${amt ~/ 100000}L';
    if (amt >= 1000) return '₹${amt ~/ 1000}k';
    return '₹$amt';
  }

  void _onPaymentModeChanged(PaymentMode next) {
    if (next == _paymentMode) return;
    HapticFeedback.selectionClick();
    final prevDefault = _defaultBudgetIntFor(_paymentMode);
    final currentVal = parseIndianAmount(_budgetCtrl.text)?.round();
    setState(() {
      if (currentVal == prevDefault) {
        _budgetCtrl.text = formatIndianNumber(_defaultBudgetIntFor(next));
      }
      _paymentMode = next;
    });
  }

  double? _parsedBudget() {
    final v = parseIndianAmount(_budgetCtrl.text);
    return (v != null && v > 0) ? v : null;
  }

  double? _parsedLumpSum() {
    final v = parseIndianAmount(_lumpSumCtrl.text);
    return (v != null && v > 0) ? v : null;
  }

  Future<void> _sharePlanFinder(
    PlanFinderCalculator calc,
    MonthlyBudgetFinderResult res,
    List<MatchedRpliOption> filtered,
  ) async {
    HapticFeedback.selectionClick();
    final text = calc.buildPlanFinderShareText(res, optionsOverride: filtered);
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject:
            'India Post Plan Finder (${formatInr(res.budget)} / ${res.paymentMode.labelEn})',
      ),
    );
  }

  Future<void> _shareLumpSum(
    PlanFinderCalculator calc,
    LumpSumComparisonResult res,
  ) async {
    HapticFeedback.selectionClick();
    final text = calc.buildLumpSumShareText(res, isOdia: _lumpSumOdia);
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: 'India Post Lump Sum Comparison (${formatInr(res.principal)})',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan Finder & Compare'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: cs.primary,
          labelColor: cs.primary,
          unselectedLabelColor: cs.onSurfaceVariant,
          labelStyle: const TextStyle(fontWeight: FontWeight.w800),
          tabs: const [
            Tab(text: 'Smart Plan Finder'),
            Tab(text: 'Lump Sum Comparison'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPlanFinderTab(context),
          _buildLumpSumTab(context),
        ],
      ),
    );
  }

  Widget _buildPlanFinderTab(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final calc = PlanFinderCalculator(widget.ratesConfig);
    final budget = _parsedBudget();
    final age = _effectiveAge;
    final quickChips = _quickChipsFor(_paymentMode);

    MonthlyBudgetFinderResult? finderResult;
    List<MatchedRpliOption> filteredOptions = const [];
    if (budget != null && age != null && age > 0) {
      finderResult = calc.findPlanOptions(
        entryAge: age,
        budget: budget,
        paymentMode: _paymentMode,
        category: _planCategory,
      );
      filteredOptions = finderResult.options
          .where((o) => _termFilter.matches(o.termYears))
          .toList(growable: false);
    }

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'RPLI', label: Text('RPLI (Rural)')),
                    ButtonSegment(value: 'PLI', label: Text('PLI (Govt)')),
                  ],
                  selected: {_planCategory},
                  onSelectionChanged: (v) {
                    HapticFeedback.selectionClick();
                    setState(() => _planCategory = v.first);
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  'Customer Profile & Budget',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                AgeOrDobInput(
                  initialAge: 30,
                  ageLabel: 'Customer Age (Next Bday)',
                  ageHelperText: '$_planCategory eligible ages: 19–55 yrs',
                  onEffectiveAgeChanged: (nextAge) =>
                      setState(() => _effectiveAge = nextAge),
                ),
                const SizedBox(height: 12),
                Text(
                  'Payment Frequency',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                // Balanced 2x2 grid — never strands "Yearly" alone on row 2
                Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: _freqTile(PaymentMode.monthly)),
                        const SizedBox(width: 8),
                        Expanded(child: _freqTile(PaymentMode.quarterly)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: _freqTile(PaymentMode.halfYearly)),
                        const SizedBox(width: 8),
                        Expanded(child: _freqTile(PaymentMode.yearly)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _budgetCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [IndianCurrencyInputFormatter()],
                  decoration: InputDecoration(
                    labelText: '${_paymentMode.labelEn} Budget (₹)',
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Row(
                  children: quickChips
                      .map(
                        (amt) => Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(_shortAmtChip(amt)),
                              ),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                setState(
                                  () => _budgetCtrl.text = formatIndianNumber(amt),
                                );
                              },
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                Text(
                  'Filter by Term',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: TermFilter.values.map((filter) {
                    final selected = filter == _termFilter;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          showCheckmark: false,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              filter.label,
                              style: TextStyle(
                                fontWeight:
                                    selected ? FontWeight.w800 : FontWeight.w600,
                              ),
                            ),
                          ),
                          selected: selected,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            setState(() => _termFilter = filter);
                          },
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
        if (budget == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Enter a ${_paymentMode.labelEn.toLowerCase()} budget above ₹0 to find plans.',
              ),
            ),
          )
        else if (age == null || age <= 0)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Enter a valid Customer Age or Date of Birth.'),
            ),
          )
        else if (finderResult != null) ...[
          _PinnedRdBaselineCard(result: finderResult),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Auto-Matched $_planCategory Options (${filteredOptions.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () =>
                    _sharePlanFinder(calc, finderResult!, filteredOptions),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.share, size: 16),
                label: const Text('Share'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (age < 19 || age > 55)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: cs.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _planCategory == 'PLI'
                            ? 'PLI plans require Age Next Birthday between 19 and 55 yrs (Sumangal: 19–45 yrs). 5-Yr Post Office RD remains available at any age.'
                            : 'RPLI plans require Age Next Birthday between 19 and 55 yrs (Gram Sumangal: 19–40 yrs). 5-Yr Post Office RD remains available at any age.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (filteredOptions.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'No $_planCategory plans match "${_termFilter.label}" for Age $age. Try selecting All.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            )
          else
            for (var i = 0; i < filteredOptions.length; i++) ...[
              _MatchedRpliCard(option: filteredOptions[i]),
              if (i < filteredOptions.length - 1) const SizedBox(height: 12),
            ],
        ],
      ],
    );
  }

  Widget _freqTile(PaymentMode mode) {
    final selected = mode == _paymentMode;
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      showCheckmark: false,
      label: SizedBox(
        width: double.infinity,
        child: Text(
          mode.labelEn,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
      selected: selected,
      onSelected: (_) => _onPaymentModeChanged(mode),
    );
  }

  Widget _buildLumpSumTab(BuildContext context) {
    final theme = Theme.of(context);
    final calc = PlanFinderCalculator(widget.ratesConfig);
    final principal = _parsedLumpSum();
    final comparison = principal != null
        ? calc.compareLumpSum(principal, includeScss: _includeScss)
        : null;

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _lumpSumOdia ? 'ଏକକାଳୀନ ଜମା ରାଶି' : 'One-Time Deposit Amount',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _lumpSumCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [IndianCurrencyInputFormatter()],
                  decoration: InputDecoration(
                    labelText: _lumpSumOdia ? 'ଜମା ରାଶି (₹)' : 'Deposit Amount (₹)',
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                // Compact single-row presets: ₹25k, ₹50k, ₹1L, ₹2L, ₹5L
                Row(
                  children: const [25000, 50000, 100000, 200000, 500000]
                      .map(
                        (amt) => Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(_shortAmtChip(amt)),
                              ),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                setState(
                                  () => _lumpSumCtrl.text = formatIndianNumber(amt),
                                );
                              },
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 6),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    _lumpSumOdia ? 'ବରିଷ୍ଠ ନାଗରିକ (60+)' : 'Senior Citizen (60+)',
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    _lumpSumOdia
                        ? 'SCSS (8.2% ତ୍ରୈମାସିକ ଦେୟ) ଅନ୍ତର୍ଭୁକ୍ତ କରନ୍ତୁ'
                        : 'Include SCSS (8.2% quarterly payout)',
                    style: theme.textTheme.bodySmall,
                  ),
                  value: _includeScss,
                  onChanged: (v) => setState(() => _includeScss = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (comparison == null)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Enter a deposit amount above ₹0 to compare.'),
            ),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  _lumpSumOdia
                      ? 'ଯୋଜନା ତୁଳନା'
                      : (_includeScss
                          ? 'TD, MIS, SCSS, NSC & KVP'
                          : 'TD, MIS, NSC & KVP'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                segments: const [
                  ButtonSegment(value: false, label: Text('EN')),
                  ButtonSegment(value: true, label: Text('ଓଡ଼ିଆ')),
                ],
                selected: {_lumpSumOdia},
                onSelectionChanged: (v) => setState(() => _lumpSumOdia = v.first),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _shareLumpSum(calc, comparison),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.share, size: 16),
                label: const Text('Share'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < comparison.items.length; i++) ...[
            _LumpSumCard(item: comparison.items[i], isOdia: _lumpSumOdia),
            if (i < comparison.items.length - 1) const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _PinnedRdBaselineCard extends StatelessWidget {
  const _PinnedRdBaselineCard({required this.result});

  final MonthlyBudgetFinderResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final rd = result.rdBaseline;
    final isEquivalent = result.isRdMonthlyEquivalent;

    final title = isEquivalent
        ? '5-Yr RD Equivalent (~${formatInr(rd.monthlyDeposit)}/mo — RD requires monthly deposits)'
        : '5-Year Post Office RD (Baseline)';

    final subtitle = isEquivalent
        ? 'From ${formatInr(result.budget)} ${result.paymentMode.labelEn} • 60 Months • ${rd.interestRate.toStringAsFixed(1)}% p.a.'
        : '${formatInr(rd.monthlyDeposit)}/mo • 60 Months • ${rd.interestRate.toStringAsFixed(1)}% p.a.';

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.45), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.push_pin_outlined, size: 18, color: cs.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Guaranteed interest (Govt notified rate)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF15803D),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Total Deposited',
                    value: formatInr(rd.totalDeposited),
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    label: 'Interest Earned',
                    value: '+${formatInr(rd.interestEarned.round())}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Maturity Value',
                    value: formatInr(rd.maturityValue.round()),
                    emphasize: true,
                  ),
                ),
                const Expanded(
                  child: _MetricTile(
                    label: 'Life Cover',
                    value: 'None',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MatchedRpliCard extends StatelessWidget {
  const _MatchedRpliCard({required this.option});

  final MatchedRpliOption option;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final beatsBg = isDark ? const Color(0xFF10331D) : const Color(0xFFE8F5E9);
    final beatsFg = isDark ? const Color(0xFF69F0AE) : const Color(0xFF1B5E20);
    final modeLabel = option.paymentMode.labelEn;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.planTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        option.termSubtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (option.beatsRd)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: beatsBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.trending_up, size: 14, color: beatsFg),
                        const SizedBox(width: 4),
                        Text(
                          'Beats RD',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: beatsFg,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Illustrative / non-guaranteed bonus',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSecondaryContainer,
                    ),
                  ),
                ),
                if (option.exceedsBudget)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: cs.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Min SA exceeds budget',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onErrorContainer,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Full Life Cover from Day 1: ${formatInr(option.matchedSumAssured)}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: cs.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Matched Sum Assured',
                    value: formatInr(option.matchedSumAssured),
                    subtext: 'Modal pre-GST: ${formatInr(option.basePremiumBeforeGst)}',
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    label: '$modeLabel Premium',
                    value: '${formatInr(option.exactPeriodicPremium)} / $modeLabel',
                    subtext: option.budgetDiffLabel,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'GST Yr 1 (${option.gstYear1Percent.toStringAsFixed(2)}%): ${formatInr(option.gstYear1, decimals: 2)}  •  Yr 2+ (${option.gstYear2PlusPercent.toStringAsFixed(2)}%): ${formatInr(option.gstYear2Plus, decimals: 2)}  •  Payable Yr 2+: ${formatInr(option.netPayableYear2Plus)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Total Paid (${option.termYears} yrs)',
                    value: formatInr(option.totalPaid.round()),
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    label: 'Est. Maturity (SA + Bonus)',
                    value: formatInr(option.estimatedMaturityValue.round()),
                    emphasize: true,
                    subtext:
                        'Eq. ${option.termYears}-Yr RD: ${formatInr(option.equivalentRdMaturity.round())}',
                  ),
                ),
              ],
            ),
            if (option.isCalculatedViaModalRebate) ...[
              const SizedBox(height: 6),
              Text(
                'Calculated via standard modal rebate',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            if (option.survivalSchedule.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: option.survivalSchedule
                    .map(
                      (row) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${row[0]}: ${row[2]}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LumpSumCard extends StatelessWidget {
  const _LumpSumCard({required this.item, required this.isOdia});

  final LumpSumComparisonItem item;
  final bool isOdia;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isOdia ? item.schemeNameOr : item.schemeName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    '${item.interestRate.toStringAsFixed(1)}% • ${isOdia ? item.tenureLabelOr : item.tenureLabel}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: cs.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: cs.secondaryContainer.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                isOdia ? item.payoutStyleLabelOr : item.payoutStyleLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSecondaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: isOdia ? item.periodicLabelOr : item.periodicLabel,
                    value: item.periodicValueDisplay,
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    label: isOdia ? 'ମୋଟ ସୁଧ' : 'Total Interest',
                    value: '+${formatInr(item.totalInterest.round())}',
                  ),
                ),
                Expanded(
                  child: _MetricTile(
                    label: isOdia ? 'ମୋଟ ଫେରସ୍ତ' : 'Total Return',
                    value: formatInr(item.totalReturn.round()),
                    emphasize: true,
                  ),
                ),
              ],
            ),
            if ((isOdia ? item.noteOr : item.note) != null) ...[
              const SizedBox(height: 6),
              Text(
                (isOdia ? item.noteOr : item.note)!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.subtext,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final String? subtext;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: cs.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: emphasize ? cs.primary : null,
          ),
        ),
        if (subtext != null)
          Text(
            subtext!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
