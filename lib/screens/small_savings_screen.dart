import 'package:material_ui/material_ui.dart';

import '../calculators/small_savings_calculator.dart';
import '../models/calculation_result.dart';
import '../models/rates_config.dart';
import '../models/saved_quote.dart';
import '../services/local_data_repository.dart';
import '../theme/app_theme.dart';
import '../utils/indian_currency_formatter.dart';
import '../widgets/customer_summary_card.dart';
import '../widgets/motion_ui/motion_ui.dart';

enum SmallSavingsScheme {
  rd('5-Yr RD', '5-Year Recurring Deposit', 'rd_5yr'),
  ssa('SSA', 'Sukanya Samriddhi Account', 'ssa'),
  td('TD', 'Time Deposit (1/2/3/5-Yr)', 'td'),
  mis('MIS', 'Monthly Income Scheme', 'mis'),
  scss('SCSS', 'Senior Citizens Savings', 'scss'),
  ppf('PPF', 'Public Provident Fund', 'ppf'),
  nsc('NSC', 'National Savings Certificate', 'nsc'),
  kvp('KVP', 'Kisan Vikas Patra', 'kvp'),
  sb('SB', 'Savings Account', 'sb');

  const SmallSavingsScheme(this.shortLabel, this.fullTitle, this.rulesKey);
  final String shortLabel;
  final String fullTitle;
  final String rulesKey;
}

class SmallSavingsScreen extends StatefulWidget {
  const SmallSavingsScreen({
    super.key,
    required this.ratesConfig,
    this.initialScheme = SmallSavingsScheme.rd,
    this.initialTdYears,
    this.initialAmount,
    this.initialIsMonthly,
    this.initialIsOdia = false,
    this.officeFooter,
    this.repository,
  });

  final RatesConfig ratesConfig;
  final SmallSavingsScheme initialScheme;
  final int? initialTdYears;
  final String? initialAmount;
  final bool? initialIsMonthly;
  final bool initialIsOdia;
  final String? officeFooter;
  final LocalDataRepository? repository;

  @override
  State<SmallSavingsScreen> createState() => _SmallSavingsScreenState();
}

class _SmallSavingsScreenState extends State<SmallSavingsScreen> {
  late SmallSavingsScheme _scheme = widget.initialScheme;
  late final TextEditingController _amountController;

  // RD options
  int _rdAdvanceMonths = 0;
  int _rdDefaultMonths = 0;

  // SSA / PPF options
  late bool _isMonthlyContribution = widget.initialIsMonthly ?? false;

  // TD options
  late int _tdYears = widget.initialTdYears ?? 5;

  // MIS options
  bool _misJoint = false;

  // SB options
  int _sbMonths = 12;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController();
    final initAmt = widget.initialAmount;
    if (initAmt != null && parseIndianAmount(initAmt) != null) {
      _amountController.text = formatIndianNumber(parseIndianAmount(initAmt)!.round());
    } else {
      _applyRecommendedDefaultAmount(_scheme);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _applyRecommendedDefaultAmount(SmallSavingsScheme scheme) {
    final defaultAmt = switch (scheme) {
      SmallSavingsScheme.rd => 1000,
      SmallSavingsScheme.ssa => 10000,
      SmallSavingsScheme.td => 10000,
      SmallSavingsScheme.mis => 100000,
      SmallSavingsScheme.scss => 100000,
      SmallSavingsScheme.ppf => 10000,
      SmallSavingsScheme.nsc => 10000,
      SmallSavingsScheme.kvp => 10000,
      SmallSavingsScheme.sb => 10000,
    };
    _amountController.text = formatIndianNumber(defaultAmt);
  }

  void _onSchemeChanged(SmallSavingsScheme next) {
    setState(() {
      _scheme = next;
      _isMonthlyContribution = false;
      _applyRecommendedDefaultAmount(next);
    });
  }

  void _resetPrivacy() {
    setState(() {
      _amountController.clear();
      _rdAdvanceMonths = 0;
      _rdDefaultMonths = 0;
    });
  }

  List<int> _presetAmountsFor(SmallSavingsScheme scheme) {
    switch (scheme) {
      case SmallSavingsScheme.rd:
        return const [500, 1000, 2000, 5000, 10000];
      case SmallSavingsScheme.ssa:
      case SmallSavingsScheme.ppf:
        return _isMonthlyContribution
            ? const [500, 1000, 5000, 10000, 12500]
            : const [1000, 10000, 50000, 100000, 150000];
      case SmallSavingsScheme.td:
      case SmallSavingsScheme.nsc:
      case SmallSavingsScheme.kvp:
      case SmallSavingsScheme.sb:
        return const [5000, 10000, 50000, 100000, 500000];
      case SmallSavingsScheme.mis:
      case SmallSavingsScheme.scss:
        return const [10000, 50000, 100000, 500000, 900000];
    }
  }

  String _compactPresetLabel(int amt) {
    if (amt >= 100000) {
      final l = amt / 100000;
      return '₹${l % 1 == 0 ? l.toInt() : l.toStringAsFixed(2)}L';
    }
    if (amt >= 1000 && amt % 1000 == 0) {
      return '₹${amt ~/ 1000}k';
    }
    if (amt >= 1000) {
      return '₹${(amt / 1000).toStringAsFixed(1)}k';
    }
    return '₹$amt';
  }

  String _amountLabel() {
    switch (_scheme) {
      case SmallSavingsScheme.rd:
        return 'Monthly Deposit (₹)';
      case SmallSavingsScheme.ssa:
      case SmallSavingsScheme.ppf:
        return _isMonthlyContribution ? 'Monthly Deposit (₹)' : 'Annual Deposit (₹)';
      case SmallSavingsScheme.sb:
        return 'Average Balance (₹)';
      case SmallSavingsScheme.td:
      case SmallSavingsScheme.mis:
      case SmallSavingsScheme.scss:
      case SmallSavingsScheme.nsc:
      case SmallSavingsScheme.kvp:
        return 'Deposit Amount (₹)';
    }
  }

  double _currentRateDisplay() {
    final s = widget.ratesConfig.smallSavings;
    return switch (_scheme) {
      SmallSavingsScheme.rd => s.rdRate,
      SmallSavingsScheme.ssa => s.ssaRate,
      SmallSavingsScheme.td => s.tdRateForYears(_tdYears),
      SmallSavingsScheme.mis => s.misRate,
      SmallSavingsScheme.scss => s.scssRate,
      SmallSavingsScheme.ppf => s.ppfRate,
      SmallSavingsScheme.nsc => s.nscRate,
      SmallSavingsScheme.kvp => s.kvpRate,
      SmallSavingsScheme.sb => s.sbRate,
    };
  }

  CalculationSummary? _computeSummary() {
    final amount = parseIndianAmount(_amountController.text);
    if (amount == null || amount <= 0) return null;

    final calc = SmallSavingsCalculator(widget.ratesConfig.smallSavings);
    switch (_scheme) {
      case SmallSavingsScheme.rd:
        return calc
            .calculateRd(
              monthlyDeposit: amount,
              advanceMonths: _rdAdvanceMonths,
              defaultMonths: _rdDefaultMonths,
            )
            .toSummary();
      case SmallSavingsScheme.ssa:
        return calc
            .calculateSsa(depositAmount: amount, isMonthly: _isMonthlyContribution)
            .toSummary();
      case SmallSavingsScheme.td:
        return calc.calculateTd(principal: amount, tenureYears: _tdYears).toSummary();
      case SmallSavingsScheme.mis:
        return calc.calculateMis(principal: amount, isJoint: _misJoint).toSummary();
      case SmallSavingsScheme.scss:
        return calc.calculateScss(principal: amount).toSummary();
      case SmallSavingsScheme.ppf:
        return calc
            .calculatePpf(depositAmount: amount, isMonthly: _isMonthlyContribution)
            .toSummary();
      case SmallSavingsScheme.nsc:
        return calc.calculateNsc(principal: amount).toSummary();
      case SmallSavingsScheme.kvp:
        return calc.calculateKvp(principal: amount).toSummary();
      case SmallSavingsScheme.sb:
        return calc.calculateSb(averageBalance: amount, months: _sbMonths).toSummary();
    }
  }

  Future<void> _saveZeroPiiQuote(CalculationSummary summary) async {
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
            labelText: 'Optional tag (no name/phone/A/c)',
            hintText: 'e.g. Daughter SSA age 5',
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

    final amount = parseIndianAmount(_amountController.text) ?? 0;
    await repo.saveQuote(
      SavedQuote(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        nickname: nickname,
        kind: 'small_savings',
        schemeKey: _scheme.name,
        title: _scheme.fullTitle,
        params: {
          'amount': amount,
          'tdYears': _tdYears,
          'isMonthly': _isMonthlyContribution,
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

  void _showCheatSheet() {
    final ref = widget.ratesConfig.quickReference;
    showAppGlassSheet<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final items = ref.values.toList();
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Quick-Reference Cheat Sheet',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                'Loaded offline from rates.json • Verify final rules with DoP circulars',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: items.isEmpty
                    ? const Center(child: Text('No quick-reference metadata available.'))
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final r = items[idx];
                          final highlight = r.key == _scheme.rulesKey;
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: highlight
                                  ? cs.primaryContainer.withValues(alpha: 0.35)
                                  : Colors.white.withValues(
                                      alpha: theme.brightness == Brightness.dark ? 0.05 : 0.7,
                                    ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: highlight
                                    ? cs.primary.withValues(alpha: 0.45)
                                    : AppColors.border(ctx),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.title,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: highlight ? cs.primary : null,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                _CheatRow('Limits', r.limits),
                                _CheatRow('Tenure', r.tenure),
                                _CheatRow('Lock-in', r.lockIn),
                                _CheatRow('Premature', r.prematureClosure),
                                _CheatRow('Nomination', r.nomination),
                                _CheatRow('Eligibility', r.eligibility),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final summary = _computeSummary();
    final presets = _presetAmountsFor(_scheme);
    final parsedAmt = parseIndianAmount(_amountController.text) ?? 0;
    final rdFeePerMonth =
        (parsedAmt / 100.0) * widget.ratesConfig.smallSavings.rdDefaultFeePer100PerMonth;
    final totalRdDefaultFee = rdFeePerMonth * _rdDefaultMonths;
    final maxDefaults = widget.ratesConfig.smallSavings.rdMaxDefaultsAllowed;

    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Small Savings Calculators'),
        actions: [
          if (summary != null && widget.repository != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: AppIconButton(
                tooltip: 'Save Quote (Zero-PII)',
                icon: Icons.bookmark_add_outlined,
                size: 40,
                iconSize: 19,
                onPressed: () => _saveZeroPiiQuote(summary),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: AppIconButton(
              tooltip: 'Scheme Cheat Sheet',
              icon: Icons.menu_book_outlined,
              size: 40,
              iconSize: 19,
              onPressed: _showCheatSheet,
            ),
          ),
        ],
      ),
      body: AppAmbientBackdrop(
        child: BackdropGroup(
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              // Discoverable horizontal scheme selector with SpringPress pills
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: SmallSavingsScheme.values.map((s) {
                    final selected = s == _scheme;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SpringPress(
                        pressedScale: 0.93,
                        onTap: () => _onSchemeChanged(s),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: MotionCurves.easeOutExpo,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? cs.primary
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : Colors.white),
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                            border: Border.all(
                              color: selected
                                  ? cs.primary
                                  : AppColors.border(context, strong: true),
                            ),
                          ),
                          child: Text(
                            s.shortLabel,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: selected ? Colors.white : cs.onSurface,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              MotionEnter(
                offsetY: 10,
                child: AppGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _scheme.fullTitle,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: cs.secondaryContainer,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${_currentRateDisplay().toStringAsFixed(1)}% p.a.',
                              style: AppTypography.tabular(
                                theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: cs.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _amountController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [IndianCurrencyInputFormatter()],
                        style: AppTypography.tabular(theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        )),
                        decoration: InputDecoration(
                          labelText: _amountLabel(),
                          prefixText: '₹ ',
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: presets
                              .map(
                                (amt) => Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: SpringPress(
                                    pressedScale: 0.92,
                                    onTap: () {
                                      setState(() {
                                        _amountController.text =
                                            formatIndianNumber(amt);
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white.withValues(alpha: 0.06)
                                            : Colors.black.withValues(alpha: 0.04),
                                        borderRadius: BorderRadius.circular(AppRadii.pill),
                                        border: Border.all(
                                          color: AppColors.border(context),
                                        ),
                                      ),
                                      child: Text(
                                        _compactPresetLabel(amt),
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
                      if (_scheme == SmallSavingsScheme.rd) ...[
                        const Divider(height: 20),
                        Text(
                          'Advance Deposit (Rebate): ${_rdAdvanceMonths == 0 ? 'None' : '$_rdAdvanceMonths mos'}',
                          style: AppTypography.tabular(
                            theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [0, 6, 12, 24, 36, 60]
                                .map(
                                  (m) => Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: SpringPress(
                                      pressedScale: 0.92,
                                      onTap: () =>
                                          setState(() => _rdAdvanceMonths = m),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _rdAdvanceMonths == m
                                              ? cs.primaryContainer
                                              : (isDark
                                                  ? Colors.white.withValues(alpha: 0.05)
                                                  : Colors.black.withValues(alpha: 0.035)),
                                          borderRadius:
                                              BorderRadius.circular(AppRadii.pill),
                                          border: Border.all(
                                            color: _rdAdvanceMonths == m
                                                ? cs.primary.withValues(alpha: 0.6)
                                                : AppColors.border(context),
                                          ),
                                        ),
                                        child: Text(
                                          m == 0 ? 'None' : '${m}m',
                                          style: AppTypography.tabular(
                                            theme.textTheme.labelMedium?.copyWith(
                                              fontWeight: _rdAdvanceMonths == m
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              color: _rdAdvanceMonths == m
                                                  ? cs.onPrimaryContainer
                                                  : cs.onSurface,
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
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Defaulted Months: $_rdDefaultMonths',
                                style: AppTypography.tabular(
                                  theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              _rdDefaultMonths > 0
                                  ? 'Fee: ${formatInr(totalRdDefaultFee, decimals: 2)}'
                                  : 'Fee: ₹0',
                              style: AppTypography.tabular(
                                theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: _rdDefaultMonths > maxDefaults
                                      ? cs.error
                                      : cs.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            AppIconButton(
                              tooltip: 'Decrease defaulted months',
                              icon: Icons.remove,
                              size: 36,
                              iconSize: 17,
                              onPressed: _rdDefaultMonths > 0
                                  ? () => setState(() => _rdDefaultMonths--)
                                  : null,
                            ),
                            const Padding(
                              padding: EdgeInsets.only(left: 6),
                              child: Text(
                                '0',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Slider(
                                value: _rdDefaultMonths.toDouble(),
                                min: 0,
                                max: 6,
                                divisions: 6,
                                label: '$_rdDefaultMonths mo',
                                onChanged: (v) =>
                                    setState(() => _rdDefaultMonths = v.round()),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.only(right: 6),
                              child: Text(
                                '6',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                            ),
                            AppIconButton(
                              tooltip: 'Increase defaulted months',
                              icon: Icons.add,
                              size: 36,
                              iconSize: 17,
                              onPressed: _rdDefaultMonths < 6
                                  ? () => setState(() => _rdDefaultMonths++)
                                  : null,
                            ),
                          ],
                        ),
                        if (_rdDefaultMonths > maxDefaults)
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: cs.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Discontinued / Revival Alert: >$maxDefaults missed months discontinues the RD account. Revival must be completed within 2 months.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onErrorContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                      if (_scheme == SmallSavingsScheme.ssa ||
                          _scheme == SmallSavingsScheme.ppf) ...[
                        const Divider(height: 20),
                        AppSlidingPill(
                          labels: const ['Yearly Lump Sum', 'Monthly Deposit'],
                          selectedIndex: _isMonthlyContribution ? 1 : 0,
                          onChanged: (idx) => setState(() {
                            _isMonthlyContribution = idx == 1;
                            _amountController.text = formatIndianNumber(
                              _isMonthlyContribution ? 1000 : 10000,
                            );
                          }),
                        ),
                      ],
                      if (_scheme == SmallSavingsScheme.td) ...[
                        const Divider(height: 20),
                        Text(
                          'Select TD Tenure',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        AppSlidingPill(
                          labels: const ['1 Yr', '2 Yr', '3 Yr', '5 Yr'],
                          selectedIndex: switch (_tdYears) {
                            1 => 0,
                            2 => 1,
                            3 => 2,
                            _ => 3,
                          },
                          onChanged: (idx) => setState(() {
                            _tdYears = const [1, 2, 3, 5][idx];
                          }),
                        ),
                      ],
                      if (_scheme == SmallSavingsScheme.mis) ...[
                        const Divider(height: 20),
                        AppSlidingPill(
                          labels: const ['Single (Max ₹9L)', 'Joint (Max ₹15L)'],
                          selectedIndex: _misJoint ? 1 : 0,
                          onChanged: (idx) =>
                              setState(() => _misJoint = idx == 1),
                        ),
                      ],
                      if (_scheme == SmallSavingsScheme.sb) ...[
                        const Divider(height: 20),
                        Text(
                          'Estimation Period: $_sbMonths months',
                          style: AppTypography.tabular(
                            theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Slider(
                          value: _sbMonths.toDouble(),
                          min: 1,
                          max: 12,
                          divisions: 11,
                          label: '$_sbMonths months',
                          onChanged: (v) => setState(() => _sbMonths = v.round()),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (summary != null)
                MotionEnter(
                  delay: const Duration(milliseconds: 35),
                  offsetY: 12,
                  child: CustomerSummaryCard(
                    summary: summary,
                    quarterLabel: widget.ratesConfig.quarterLabel,
                    effectiveFrom: widget.ratesConfig.effectiveFrom,
                    officeFooter: widget.officeFooter,
                    initialIsOdia: widget.initialIsOdia,
                    onResetRequested: _resetPrivacy,
                  ),
                )
              else
                const AppGlassCard(
                  padding: EdgeInsets.all(16),
                  child: Text('Enter a valid deposit amount above ₹0 to calculate.'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheatRow extends StatelessWidget {
  const _CheatRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 78,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
