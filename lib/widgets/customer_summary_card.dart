import 'package:material_ui/material_ui.dart';

import '../models/calculation_result.dart';
import '../services/slip_generator.dart';

/// High-contrast outdoor-readable Customer Summary Card with English/Odia toggle and slip export.
class CustomerSummaryCard extends StatefulWidget {
  const CustomerSummaryCard({
    super.key,
    required this.summary,
    required this.quarterLabel,
  });

  final CalculationSummary summary;
  final String quarterLabel;

  @override
  State<CustomerSummaryCard> createState() => _CustomerSummaryCardState();
}

class _CustomerSummaryCardState extends State<CustomerSummaryCard> {
  bool _isOdia = false;
  bool _showSchedule = false;
  bool _isExporting = false;

  Future<void> _handleShareText() async {
    setState(() => _isExporting = true);
    try {
      await SlipGenerator.shareTextSlip(
        widget.summary,
        isOdia: _isOdia,
        quarterLabel: widget.quarterLabel,
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _handlePrintPdf() async {
    setState(() => _isExporting = true);
    try {
      await SlipGenerator.printOrSavePdf(
        widget.summary,
        isOdia: _isOdia,
        quarterLabel: widget.quarterLabel,
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _openFullscreenPitch() {
    showDialog<void>(
      context: context,
      builder: (ctx) => _FullscreenCustomerPitchDialog(
        summary: widget.summary,
        initialIsOdia: _isOdia,
        quarterLabel: widget.quarterLabel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = widget.summary;

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cs.primary, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.visibility, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isOdia ? 'ଗ୍ରାହକ ସାରାଂଶ (Customer View)' : 'Customer Summary Card',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: const [
                    ButtonSegment<bool>(value: false, label: Text('EN')),
                    ButtonSegment<bool>(value: true, label: Text('ଓଡ଼ିଆ')),
                  ],
                  selected: {_isOdia},
                  onSelectionChanged: (val) => setState(() => _isOdia = val.first),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _HeroPayGetBox(summary: s, isOdia: _isOdia),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: const Icon(Icons.trending_up, size: 18),
                  label: Text(
                    '${_isOdia ? s.gainLabelOr : s.gainLabelEn}: ${s.gainDisplay}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  backgroundColor: cs.secondaryContainer,
                ),
                Chip(
                  avatar: const Icon(Icons.schedule, size: 18),
                  label: Text(_isOdia ? s.tenureDisplayOr : s.tenureDisplayEn),
                ),
                Chip(
                  avatar: const Icon(Icons.percent, size: 18),
                  label: Text(s.rateBadge),
                ),
              ],
            ),
            const Divider(height: 24),
            ...s.breakdownRows.map(
              (row) => Container(
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                decoration: row.isHighlighted
                    ? BoxDecoration(
                        color: cs.primaryContainer.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(8),
                      )
                    : null,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _isOdia ? row.labelOr : row.labelEn,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: row.isHighlighted ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      row.value,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: row.isHighlighted ? FontWeight.w800 : FontWeight.w700,
                        color: row.isHighlighted ? cs.primary : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (s.scheduleRows.isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => setState(() => _showSchedule = !_showSchedule),
                icon: Icon(_showSchedule ? Icons.expand_less : Icons.table_chart_outlined),
                label: Text(
                  _showSchedule
                      ? (_isOdia ? 'ସାରଣୀ ଲୁଚାନ୍ତୁ' : 'Hide Detailed Table')
                      : (_isOdia
                          ? 'ବାର୍ଷିକ / ପର୍ଯ୍ୟାୟ ସାରଣୀ ଦେଖନ୍ତୁ (${s.scheduleRows.length})'
                          : 'View Breakdown Table (${s.scheduleRows.length} rows)'),
                ),
              ),
              if (_showSchedule) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 36,
                    dataRowMinHeight: 32,
                    dataRowMaxHeight: 40,
                    columnSpacing: 18,
                    columns: (_isOdia ? s.scheduleHeadersOr : s.scheduleHeadersEn)
                        .map(
                          (h) => DataColumn(
                            label: Text(h, style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        )
                        .toList(),
                    rows: s.scheduleRows
                        .map(
                          (cells) => DataRow(
                            cells: cells.map((c) => DataCell(Text(c))).toList(),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ],
            if ((_isOdia ? s.notesOr : s.notesEn).isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: (_isOdia ? s.notesOr : s.notesEn)
                      .map(
                        (n) => Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text('• $n', style: theme.textTheme.bodySmall),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _openFullscreenPitch,
                  icon: const Icon(Icons.fullscreen),
                  label: Text(_isOdia ? 'ଗ୍ରାହକଙ୍କୁ ଦେଖାନ୍ତୁ' : 'Show Customer'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _isExporting ? null : _handlePrintPdf,
                  icon: const Icon(Icons.picture_as_pdf),
                  label: Text(_isOdia ? 'PDF / ପ୍ରିଣ୍ଟ ସ୍ଲିପ୍' : 'Print / PDF Slip'),
                ),
                OutlinedButton.icon(
                  onPressed: _isExporting ? null : _handleShareText,
                  icon: const Icon(Icons.share),
                  label: Text(_isOdia ? 'ଟେକ୍ସଟ୍ ସେୟାର୍' : 'Share Text'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroPayGetBox extends StatelessWidget {
  const _HeroPayGetBox({required this.summary, required this.isOdia});

  final CalculationSummary summary;
  final bool isOdia;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            cs.primaryContainer,
            cs.secondaryContainer.withValues(alpha: 0.85),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.primary.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOdia ? summary.youPayLabelOr : summary.youPayLabelEn,
                  style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    summary.youPayDisplay,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.arrow_forward_rounded, size: 28, color: cs.primary),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  isOdia ? summary.youGetLabelOr : summary.youGetLabelEn,
                  style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                  textAlign: TextAlign.end,
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    summary.youGetDisplay,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: cs.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FullscreenCustomerPitchDialog extends StatefulWidget {
  const _FullscreenCustomerPitchDialog({
    required this.summary,
    required this.initialIsOdia,
    required this.quarterLabel,
  });

  final CalculationSummary summary;
  final bool initialIsOdia;
  final String quarterLabel;

  @override
  State<_FullscreenCustomerPitchDialog> createState() =>
      _FullscreenCustomerPitchDialogState();
}

class _FullscreenCustomerPitchDialogState
    extends State<_FullscreenCustomerPitchDialog> {
  late bool _isOdia = widget.initialIsOdia;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = widget.summary;
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isOdia ? 'ଗ୍ରାହକ ସୂଚନା (India Post)' : 'India Post Customer Pitch'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('EN')),
                  ButtonSegment(value: true, label: Text('ଓଡ଼ିଆ')),
                ],
                selected: {_isOdia},
                onSelectionChanged: (v) => setState(() => _isOdia = v.first),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                _isOdia ? s.titleOr : s.titleEn,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              Text(
                _isOdia ? s.subtitleOr : s.subtitleEn,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              Card(
                color: cs.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: cs.primary, width: 2),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        _isOdia ? s.youPayLabelOr : s.youPayLabelEn,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        s.youPayDisplay,
                        style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w900),
                        textAlign: TextAlign.center,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Icon(Icons.arrow_downward_rounded, size: 36, color: cs.primary),
                      ),
                      Text(
                        _isOdia ? s.youGetLabelOr : s.youGetLabelEn,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        s.youGetDisplay,
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: cs.primary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Chip(
                        label: Text(
                          '${_isOdia ? s.gainLabelOr : s.gainLabelEn}: ${s.gainDisplay}',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        backgroundColor: cs.secondaryContainer,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _isOdia ? 'ବିସ୍ତୃତ ହିସାବ' : 'Key Details',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              ...s.breakdownRows.map(
                (r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _isOdia ? r.labelOr : r.labelEn,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                      Text(
                        r.value,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => SlipGenerator.printOrSavePdf(
                        s,
                        isOdia: _isOdia,
                        quarterLabel: widget.quarterLabel,
                      ),
                      icon: const Icon(Icons.picture_as_pdf),
                      label: Text(_isOdia ? 'PDF / ପ୍ରିଣ୍ଟ' : 'Print / PDF'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => SlipGenerator.shareTextSlip(
                        s,
                        isOdia: _isOdia,
                        quarterLabel: widget.quarterLabel,
                      ),
                      icon: const Icon(Icons.share),
                      label: Text(_isOdia ? 'ସେୟାର୍' : 'Share'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
