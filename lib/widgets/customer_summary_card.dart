import 'package:material_ui/material_ui.dart';

import '../models/calculation_result.dart';
import '../screens/slip_preview_screen.dart';
import '../services/slip_generator.dart';
import '../theme/app_theme.dart';
import 'motion_ui/motion_ui.dart';

/// High-contrast outdoor-readable Customer Summary Card with English/Odia toggle,
/// fullscreen customer view, privacy reset callback, and HarfBuzz-shaped slip preview.
class CustomerSummaryCard extends StatefulWidget {
  const CustomerSummaryCard({
    super.key,
    required this.summary,
    required this.quarterLabel,
    this.effectiveFrom,
    this.officeFooter,
    this.initialIsOdia = false,
    this.onResetRequested,
  });

  final CalculationSummary summary;
  final String quarterLabel;
  final String? effectiveFrom;
  final String? officeFooter;
  final bool initialIsOdia;
  final VoidCallback? onResetRequested;

  @override
  State<CustomerSummaryCard> createState() => _CustomerSummaryCardState();
}

class _CustomerSummaryCardState extends State<CustomerSummaryCard> {
  static const _fontFallback = <String>['NotoSansOriya'];

  late bool _isOdia = widget.initialIsOdia;
  bool _showSchedule = false;
  bool _isExporting = false;

  Future<void> _handleShareText() async {
    setState(() => _isExporting = true);
    try {
      await SlipGenerator.shareTextSlip(
        widget.summary,
        isOdia: _isOdia,
        quarterLabel: widget.quarterLabel,
        effectiveFrom: widget.effectiveFrom,
        officeFooter: widget.officeFooter,
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _openSlipPreview({bool? isOdiaOverride}) {
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => SlipPreviewScreen(
          summary: widget.summary,
          quarterLabel: widget.quarterLabel,
          effectiveFrom: widget.effectiveFrom,
          officeFooter: widget.officeFooter,
          initialIsOdia: isOdiaOverride ?? _isOdia,
        ),
      ),
    );
  }

  void _openFullscreenPitch() {
    showDialog<void>(
      context: context,
      builder: (ctx) => _FullscreenCustomerPitchDialog(
        summary: widget.summary,
        initialIsOdia: _isOdia,
        quarterLabel: widget.quarterLabel,
        effectiveFrom: widget.effectiveFrom,
        officeFooter: widget.officeFooter,
        onResetRequested: widget.onResetRequested,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final s = widget.summary;
    final beamKey = '${s.titleEn}_${s.youPayDisplay}_${s.youGetDisplay}_$_isOdia';

    return DefaultTextStyle.merge(
      style: const TextStyle(
        fontFamily: 'NotoSans',
        fontFamilyFallback: _fontFallback,
      ),
      child: BorderBeam(
        borderRadius: AppRadii.heroBorder,
        beamColor: AppColors.beamAccent(context),
        strokeWidth: 1.25,
        triggerKey: beamKey,
        loop: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkHeroCard : AppColors.lightSurface,
            gradient: RadialGradient(
              center: const Alignment(-0.85, -0.9),
              radius: 1.3,
              colors: [
                cs.primary.withValues(alpha: isDark ? 0.075 : 0.045),
                isDark ? AppColors.darkHeroCard : AppColors.lightSurface,
              ],
            ),
            borderRadius: AppRadii.heroBorder,
            border: Border.all(
              color: cs.primary.withValues(alpha: isDark ? 0.34 : 0.24),
              width: 1,
            ),
            boxShadow: isDark ? null : AppColors.lightCardShadow,
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.visibility, color: cs.primary, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _isOdia
                          ? 'ଗ୍ରାହକ ସାରାଂଶ (Customer View)'
                          : 'Customer Summary Card',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 112,
                    child: AppSlidingPill(
                      labels: const ['EN', 'ଓଡ଼ିଆ'],
                      selectedIndex: _isOdia ? 1 : 0,
                      height: 36,
                      isPrimary: true,
                      onChanged: (idx) => setState(() => _isOdia = idx == 1),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AppIconButton(
                    tooltip: _isOdia
                        ? 'ଗ୍ରାହକଙ୍କୁ ଦେଖାନ୍ତୁ (Fullscreen)'
                        : 'Show Customer (Fullscreen)',
                    icon: Icons.fullscreen_rounded,
                    color: cs.primary,
                    size: 38,
                    iconSize: 19,
                    onPressed: _openFullscreenPitch,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _HeroPayGetBox(summary: s, isOdia: _isOdia),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(
                    avatar: const Icon(Icons.trending_up, size: 15),
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${_isOdia ? s.gainLabelOr : s.gainLabelEn}: ${s.gainDisplay}',
                      style: AppTypography.tabular(
                        const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ),
                    backgroundColor: cs.secondaryContainer,
                  ),
                  Chip(
                    avatar: const Icon(Icons.schedule, size: 15),
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      _isOdia ? s.tenureDisplayOr : s.tenureDisplayEn,
                      style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                    ),
                  ),
                  Chip(
                    avatar: const Icon(Icons.percent, size: 15),
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      s.rateBadge,
                      style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
              const Divider(height: 22),
              ...s.breakdownRows.map(
                (row) => Container(
                  padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                  decoration: row.isHighlighted
                      ? BoxDecoration(
                          color: cs.primaryContainer.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                        )
                      : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _isOdia ? row.labelOr : row.labelEn,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: row.isHighlighted
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        row.value,
                        style: AppTypography.tabular(
                          theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: row.isHighlighted
                                ? FontWeight.w800
                                : FontWeight.w700,
                            color: row.isHighlighted ? cs.primary : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (s.scheduleRows.isNotEmpty) ...[
                const SizedBox(height: 10),
                AppActionButton(
                  label: _showSchedule
                      ? (_isOdia ? 'ସାରଣୀ ଲୁଚାନ୍ତୁ' : 'Hide Detailed Table')
                      : (_isOdia
                          ? 'ବାର୍ଷିକ / ପର୍ଯ୍ୟାୟ ସାରଣୀ ଦେଖନ୍ତୁ (${s.scheduleRows.length})'
                          : 'View Breakdown Table (${s.scheduleRows.length} rows)'),
                  isPrimary: false,
                  icon: MorphIcon(
                    icon: _showSchedule
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    stateKey: _showSchedule,
                    size: 19,
                  ),
                  onPressed: () =>
                      setState(() => _showSchedule = !_showSchedule),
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
                      columns: (_isOdia
                              ? s.scheduleHeadersOr
                              : s.scheduleHeadersEn)
                          .map(
                            (h) => DataColumn(
                              label: Text(
                                h,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          )
                          .toList(),
                      rows: s.scheduleRows
                          .map(
                            (cells) => DataRow(
                              cells: cells
                                  .map(
                                    (c) => DataCell(
                                      Text(
                                        c,
                                        style: AppTypography.tabular(
                                          theme.textTheme.bodySmall,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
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
                    color: isDark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.lightSurfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? AppColors.darkChipBorder
                          : AppColors.lightChipBorder,
                    ),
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
                  AppActionButton(
                    label: _isOdia ? 'ଗ୍ରାହକଙ୍କୁ ଦେଖାନ୍ତୁ' : 'Show Customer',
                    icon: const Icon(Icons.fullscreen_rounded),
                    onPressed: _openFullscreenPitch,
                  ),
                  AppActionButton(
                    label: _isOdia ? 'ସ୍ଲିପ / PDF' : 'Slip / PDF',
                    isPrimary: false,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    onPressed: _isExporting ? null : _openSlipPreview,
                  ),
                  AppActionButton(
                    label: _isOdia ? 'ଟେକ୍ସଟ ସେୟାର' : 'Share Text',
                    isPrimary: false,
                    icon: const Icon(Icons.share_outlined),
                    onPressed: _isExporting ? null : _handleShareText,
                  ),
                ],
              ),
            ],
            ),
          ),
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
    final isDark = theme.brightness == Brightness.dark;
    final payNum = AppCurrencyFlow.parseNumeric(summary.youPayDisplay);
    final getNum = AppCurrencyFlow.parseNumeric(summary.youGetDisplay);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            cs.primary.withValues(alpha: isDark ? 0.075 : 0.05),
            (isDark ? AppColors.goldDark : cs.primary).withValues(
              alpha: isDark ? 0.04 : 0.02,
            ),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: cs.primary.withValues(alpha: isDark ? 0.28 : 0.22),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOdia ? summary.youPayLabelOr : summary.youPayLabelEn,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                AppCurrencyFlow(
                  value: payNum,
                  formattedText: summary.youPayDisplay,
                  alignment: Alignment.centerLeft,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : AppColors.lightText,
                    letterSpacing: -0.4,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.arrow_forward_rounded, size: 26, color: cs.primary),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  isOdia ? summary.youGetLabelOr : summary.youGetLabelEn,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.end,
                ),
                const SizedBox(height: 4),
                AppCurrencyFlow(
                  value: getNum,
                  formattedText: summary.youGetDisplay,
                  alignment: Alignment.centerRight,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: isDark ? AppColors.goldDark : cs.primary,
                    letterSpacing: -0.4,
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
    this.effectiveFrom,
    this.officeFooter,
    this.onResetRequested,
  });

  final CalculationSummary summary;
  final bool initialIsOdia;
  final String quarterLabel;
  final String? effectiveFrom;
  final String? officeFooter;
  final VoidCallback? onResetRequested;

  @override
  State<_FullscreenCustomerPitchDialog> createState() =>
      _FullscreenCustomerPitchDialogState();
}

class _FullscreenCustomerPitchDialogState
    extends State<_FullscreenCustomerPitchDialog> {
  static const _fontFallback = <String>['NotoSansOriya'];
  late bool _isOdia = widget.initialIsOdia;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = widget.summary;
    return Dialog.fullscreen(
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          fontFamily: 'NotoSans',
          fontFamilyFallback: _fontFallback,
        ),
        child: Scaffold(
          appBar: AppBar(
            title: Text(_isOdia ? 'ଗ୍ରାହକ ସୂଚନା' : 'Customer Pitch'),
            actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: SizedBox(
                    width: 112,
                    child: AppSlidingPill(
                      labels: const ['EN', 'ଓଡ଼ିଆ'],
                      selectedIndex: _isOdia ? 1 : 0,
                      height: 36,
                      onChanged: (idx) => setState(() => _isOdia = idx == 1),
                    ),
                  ),
                ),
              if (widget.onResetRequested != null)
                IconButton(
                  tooltip: _isOdia ? 'ହିସାବ ସଫା କରନ୍ତୁ' : 'Reset / Clear',
                  icon: const Icon(Icons.restart_alt_rounded),
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onResetRequested?.call();
                  },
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
                        const SizedBox(width: 10),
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
                        onPressed: () {
                          Navigator.of(context).push(
                            AppPageRoute<void>(
                              builder: (_) => SlipPreviewScreen(
                                summary: s,
                                quarterLabel: widget.quarterLabel,
                                effectiveFrom: widget.effectiveFrom,
                                officeFooter: widget.officeFooter,
                                initialIsOdia: _isOdia,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.picture_as_pdf),
                        label: Text(_isOdia ? 'ସ୍ଲିପ / PDF' : 'Slip / PDF'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => SlipGenerator.shareTextSlip(
                          s,
                          isOdia: _isOdia,
                          quarterLabel: widget.quarterLabel,
                          effectiveFrom: widget.effectiveFrom,
                          officeFooter: widget.officeFooter,
                        ),
                        icon: const Icon(Icons.share),
                        label: Text(_isOdia ? 'ସେୟାର' : 'Share'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
