import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../calculators/small_savings_calculator.dart';
import '../models/calculation_result.dart';
import '../models/rates_config.dart';
import '../widgets/customer_summary_card.dart';

enum SmallSavingsScheme {
  rd('5-Yr RD', '5-Year Recurring Deposit'),
  ssa('SSA', 'Sukanya Samriddhi Account'),
  td('TD', 'Time Deposit (1/2/3/5-Yr)'),
  mis('MIS', 'Monthly Income Scheme'),
  scss('SCSS', 'Senior Citizens Savings'),
  ppf('PPF', 'Public Provident Fund'),
  nsc('NSC', 'National Savings Certificate'),
  kvp('KVP', 'Kisan Vikas Patra'),
  sb('SB', 'Savings Account');

  const SmallSavingsScheme(this.shortLabel, this.fullTitle);
  final String shortLabel;
  final String fullTitle;
}

class SmallSavingsScreen extends StatefulWidget {
  const SmallSavingsScreen({
    super.key,
    required this.ratesConfig,
    this.initialScheme = SmallSavingsScheme.rd,
  });

  final RatesConfig ratesConfig;
  final SmallSavingsScheme initialScheme;

  @override
  State<SmallSavingsScreen> createState() => _SmallSavingsScreenState();
}

class _SmallSavingsScreenState extends State<SmallSavingsScreen> {
  late SmallSavingsScheme _scheme = widget.initialScheme;
  final TextEditingController _amountController = TextEditingController(text: '1000');

  // RD options
  int _rdAdvanceMonths = 0;
  int _rdDefaultMonths = 0;

  // SSA / PPF options
  bool _isMonthlyContribution = false;

  // TD options
  int _tdYears = 5;

  // MIS options
  bool _misJoint = false;

  // SB options
  int _sbMonths = 12;

  @override
  void initState() {
    super.initState();
    _applyRecommendedDefaultAmount(_scheme);
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _applyRecommendedDefaultAmount(SmallSavingsScheme scheme) {
    final defaultText = switch (scheme) {
      SmallSavingsScheme.rd => '1000',
      SmallSavingsScheme.ssa => '10000',
      SmallSavingsScheme.td => '10000',
      SmallSavingsScheme.mis => '100000',
      SmallSavingsScheme.scss => '100000',
      SmallSavingsScheme.ppf => '10000',
      SmallSavingsScheme.nsc => '10000',
      SmallSavingsScheme.kvp => '10000',
      SmallSavingsScheme.sb => '10000',
    };
    _amountController.text = defaultText;
  }

  void _onSchemeChanged(SmallSavingsScheme next) {
    setState(() {
      _scheme = next;
      _isMonthlyContribution = false;
      _applyRecommendedDefaultAmount(next);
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
    final amount = double.tryParse(_amountController.text.replaceAll(',', '').trim());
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final summary = _computeSummary();
    final presets = _presetAmountsFor(_scheme);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Small Savings Calculators'),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.all(16),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: SmallSavingsScheme.values.map((s) {
                final selected = s == _scheme;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      s.shortLabel,
                      style: TextStyle(
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    selected: selected,
                    onSelected: (_) => _onSchemeChanged(s),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _scheme.fullTitle,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: cs.secondaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${_currentRateDisplay().toStringAsFixed(1)}% p.a.',
                          style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amountController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: _amountLabel(),
                      prefixText: '₹ ',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: presets
                        .map(
                          (amt) => ActionChip(
                            label: Text(formatInr(amt)),
                            onPressed: () {
                              setState(() {
                                _amountController.text = amt.toString();
                              });
                            },
                          ),
                        )
                        .toList(),
                  ),
                  if (_scheme == SmallSavingsScheme.rd) ...[
                    const Divider(height: 24),
                    Text(
                      'Advance Deposits (Rebate Calculator): $_rdAdvanceMonths months',
                      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [0, 6, 12, 24, 36, 60]
                          .map(
                            (m) => ChoiceChip(
                              label: Text(m == 0 ? 'None' : '$m m'),
                              selected: _rdAdvanceMonths == m,
                              onSelected: (_) => setState(() => _rdAdvanceMonths = m),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Defaulted Months (Default Fee): $_rdDefaultMonths months',
                      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Slider(
                      value: _rdDefaultMonths.toDouble(),
                      min: 0,
                      max: 6,
                      divisions: 6,
                      label: '$_rdDefaultMonths months',
                      onChanged: (v) => setState(() => _rdDefaultMonths = v.round()),
                    ),
                  ],
                  if (_scheme == SmallSavingsScheme.ssa ||
                      _scheme == SmallSavingsScheme.ppf) ...[
                    const Divider(height: 24),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Yearly Lump Sum')),
                        ButtonSegment(value: true, label: Text('Monthly Deposit')),
                      ],
                      selected: {_isMonthlyContribution},
                      onSelectionChanged: (v) => setState(() {
                        _isMonthlyContribution = v.first;
                        _amountController.text = _isMonthlyContribution ? '1000' : '10000';
                      }),
                    ),
                  ],
                  if (_scheme == SmallSavingsScheme.td) ...[
                    const Divider(height: 24),
                    Text(
                      'Select TD Tenure',
                      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 1, label: Text('1 Yr')),
                        ButtonSegment(value: 2, label: Text('2 Yr')),
                        ButtonSegment(value: 3, label: Text('3 Yr')),
                        ButtonSegment(value: 5, label: Text('5 Yr')),
                      ],
                      selected: {_tdYears},
                      onSelectionChanged: (v) => setState(() => _tdYears = v.first),
                    ),
                  ],
                  if (_scheme == SmallSavingsScheme.mis) ...[
                    const Divider(height: 24),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Single (Max ₹9L)')),
                        ButtonSegment(value: true, label: Text('Joint (Max ₹15L)')),
                      ],
                      selected: {_misJoint},
                      onSelectionChanged: (v) => setState(() => _misJoint = v.first),
                    ),
                  ],
                  if (_scheme == SmallSavingsScheme.sb) ...[
                    const Divider(height: 24),
                    Text(
                      'Estimation Period: $_sbMonths months',
                      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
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
          const SizedBox(height: 16),
          if (summary != null)
            CustomerSummaryCard(
              summary: summary,
              quarterLabel: widget.ratesConfig.quarterLabel,
            )
          else
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Enter a valid deposit amount above ₹0 to calculate.'),
              ),
            ),
        ],
      ),
    );
  }
}
