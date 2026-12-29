import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/rates_config.dart';
import '../models/td_commission_bill.dart';
import '../services/td_bill_pdf_service.dart';
import '../services/td_commission_service.dart';
import '../theme/app_theme.dart';
import '../utils/indian_currency_formatter.dart';
import '../widgets/motion_ui/motion_ui.dart';

class TdCommissionBillScreen extends StatefulWidget {
  const TdCommissionBillScreen({
    super.key,
    required this.service,
    this.tdIncentiveRules,
  });

  final TdCommissionService service;
  final TdIncentiveRules? tdIncentiveRules;

  @override
  State<TdCommissionBillScreen> createState() => _TdCommissionBillScreenState();
}

class _TdCommissionBillScreenState extends State<TdCommissionBillScreen> {
  late OfficeProfile _officeProfile;
  late String _activeMonth;
  late List<String> _months;
  late List<TdCommissionEntry> _entries;
  DateTime _billDate = DateTime.now();

  late final TextEditingController _boCtrl;
  late final TextEditingController _soCtrl;
  late final TextEditingController _hoCtrl;

  bool _officeExpanded = false;
  bool _isExporting = false;

  TdIncentiveRules get _rules => widget.tdIncentiveRules ?? const TdIncentiveRules();

  @override
  void initState() {
    super.initState();
    _officeProfile = widget.service.loadOfficeProfile();
    _activeMonth = widget.service.getActiveMonth();
    _months = widget.service.getAvailableMonths();
    _entries = widget.service.loadEntriesForMonth(_activeMonth);
    _officeExpanded = !_officeProfile.isComplete;

    _boCtrl = TextEditingController(text: _officeProfile.boName);
    _soCtrl = TextEditingController(text: _officeProfile.soName);
    _hoCtrl = TextEditingController(text: _officeProfile.hoName);
  }

  @override
  void dispose() {
    _boCtrl.dispose();
    _soCtrl.dispose();
    _hoCtrl.dispose();
    super.dispose();
  }

  double _incentiveFor(TdCommissionEntry e) {
    final pct = _rules.rateForYears(e.term.years);
    return ((e.depositAmount * pct) / 100.0 * 100).round() / 100.0;
  }

  double get _totalDeposit =>
      _entries.fold<double>(0.0, (sum, e) => sum + e.depositAmount);

  double get _totalIncentive {
    final raw = _entries.fold<double>(0.0, (sum, e) => sum + _incentiveFor(e));
    return (raw * 100).round() / 100.0;
  }

  Future<void> _saveOfficeProfile() async {
    final next = OfficeProfile(
      boName: _boCtrl.text.trim(),
      soName: _soCtrl.text.trim(),
      hoName: _hoCtrl.text.trim(),
    );
    await widget.service.saveOfficeProfile(next);
    if (!mounted) return;
    setState(() {
      _officeProfile = next;
      _officeExpanded = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Office profile saved for future bills.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _switchMonth(String monthKey) async {
    await widget.service.setActiveMonth(monthKey);
    if (!mounted) return;
    setState(() {
      _activeMonth = monthKey;
      _months = widget.service.getAvailableMonths();
      _entries = widget.service.loadEntriesForMonth(monthKey);
    });
  }

  Future<void> _rolloverNewMonth() async {
    final current = TdCommissionService.parseMonthKey(_activeMonth) ?? DateTime.now();
    final next = DateTime(current.year, current.month + 1, 1);
    final nextKey = TdCommissionService.formatMonthKey(next);
    await _switchMonth(nextKey);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Opened $nextKey (BO / SO / HO profile kept).'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _pickCustomMonth() async {
    final now = DateTime.now();
    final initial = TdCommissionService.parseMonthKey(_activeMonth) ?? now;
    int selectedMonth = initial.month;
    int selectedYear = initial.year;

    const monthNames = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Select Bill Month & Year'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: selectedMonth,
                decoration: const InputDecoration(
                  labelText: 'Month',
                  border: OutlineInputBorder(),
                ),
                items: List.generate(
                  12,
                  (i) => DropdownMenuItem(value: i + 1, child: Text(monthNames[i])),
                ),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedMonth = v);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: selectedYear,
                decoration: const InputDecoration(
                  labelText: 'Year',
                  border: OutlineInputBorder(),
                ),
                items: List.generate(6, (i) => now.year - 1 + i)
                    .map((y) => DropdownMenuItem(value: y, child: Text('$y')))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedYear = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                ctx,
                '${monthNames[selectedMonth - 1]} $selectedYear',
              ),
              child: const Text('Open Month'),
            ),
          ],
        ),
      ),
    );
    if (chosen != null) {
      await _switchMonth(chosen);
    }
  }

  Future<void> _pickBillDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _billDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => _billDate = picked);
    }
  }

  Future<void> _confirmStartFreshMonth() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Clear $_activeMonth Entries?'),
        content: Text(
          'This removes all ${_entries.length} saved TD accounts for $_activeMonth so you can start fresh. Your Office Profile and other months remain safe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Month'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final cleared = await widget.service.clearMonth(_activeMonth);
    if (mounted) setState(() => _entries = cleared);
  }

  Future<void> _openEntryDialog({TdCommissionEntry? existing}) async {
    final prevMonthAccts = widget.service.previousMonthAccountNumbers(_activeMonth);
    final currentAccts = _entries
        .where((e) => e.id != existing?.id)
        .map((e) => e.accountNo.trim().toUpperCase())
        .toSet();

    final saved = await showAppGlassSheet<TdCommissionEntry>(
      context: context,
      builder: (ctx) => _TdEntryFormSheet(
        existing: existing,
        rules: _rules,
        currentMonthAccounts: currentAccts,
        previousMonthAccounts: prevMonthAccts,
      ),
    );
    if (saved == null) return;

    final updatedList = existing == null
        ? await widget.service.addEntry(_activeMonth, saved)
        : await widget.service.updateEntry(_activeMonth, saved);
    if (mounted) {
      setState(() {
        _entries = updatedList;
        _months = widget.service.getAvailableMonths();
      });
    }
  }

  Future<void> _deleteEntry(TdCommissionEntry entry, int index) async {
    final updated = await widget.service.deleteEntry(_activeMonth, entry.id);
    if (!mounted) return;
    setState(() => _entries = updated);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Removed A/c ${entry.accountNo}'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              final restored = await widget.service.restoreEntry(
                _activeMonth,
                entry,
                atIndex: index,
              );
              if (mounted) setState(() => _entries = restored);
            },
          ),
        ),
      );
  }

  Future<void> _handlePreviewPdf() async {
    if (!_validateReadyForPdf()) return;
    setState(() => _isExporting = true);
    try {
      await TdBillPdfService.previewOrPrintPdf(
        office: _officeProfile,
        monthYear: _activeMonth,
        billDate: _billDate,
        entries: _entries,
        incentiveRules: _rules,
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _handleSharePdf() async {
    if (!_validateReadyForPdf()) return;
    setState(() => _isExporting = true);
    try {
      await TdBillPdfService.sharePdf(
        office: _officeProfile,
        monthYear: _activeMonth,
        billDate: _billDate,
        entries: _entries,
        incentiveRules: _rules,
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  bool _validateReadyForPdf() {
    if (_entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least one TD account entry before generating the bill PDF.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final totalIncentive = _totalIncentive;
    final wordsOnly = '${indianRupeesToWords(totalIncentive)} Only';

    final isDark = theme.brightness == Brightness.dark;
    final totalFormatted = '₹${TdBillPdfService.formatAmount(totalIncentive)}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('TD Commission Bill'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Bill Actions',
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              switch (value) {
                case 'new_month':
                  _rolloverNewMonth();
                case 'pick_month':
                  _pickCustomMonth();
                case 'edit_office':
                  setState(() => _officeExpanded = true);
                case 'clear':
                  _confirmStartFreshMonth();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'new_month',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.calendar_today_outlined),
                  title: Text('New Month (Keep Profile)'),
                ),
              ),
              const PopupMenuItem(
                value: 'pick_month',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.date_range_outlined),
                  title: Text('Open Other Month / Year'),
                ),
              ),
              const PopupMenuItem(
                value: 'edit_office',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.account_balance_outlined),
                  title: Text('Edit Office Profile'),
                ),
              ),
              if (_entries.isNotEmpty)
                const PopupMenuItem(
                  value: 'clear',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.cleaning_services_outlined),
                    title: Text('Clear Current Month'),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: AppAmbientBackdrop(
        accentColor: isDark ? AppColors.royalBlueBright : AppColors.royalBlue,
        child: BackdropGroup(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  children: [
                    // Office Profile Card
                    AppGlassCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            leading: Icon(Icons.account_balance, color: cs.primary),
                            title: Text(
                              _officeProfile.isComplete
                                  ? _officeProfile.bannerLine
                                  : 'Set Office Profile (BO / SO / HO)',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            subtitle: Text(
                              _officeProfile.isComplete
                                  ? 'Saved offline for future monthly bills'
                                  : 'Enter once — auto-filled in all bills',
                            ),
                            trailing: AppIconButton(
                              tooltip: _officeExpanded
                                  ? 'Collapse Office Profile'
                                  : 'Edit Office Profile',
                              icon: _officeExpanded
                                  ? Icons.expand_less_rounded
                                  : Icons.edit_outlined,
                              stateKey: _officeExpanded,
                              size: 36,
                              iconSize: 18,
                              onPressed: () => setState(
                                () => _officeExpanded = !_officeExpanded,
                              ),
                            ),
                          ),
                          if (_officeExpanded)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextField(
                                    controller: _boCtrl,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: const InputDecoration(
                                      labelText: 'BO Name',
                                      hintText: 'e.g. Your Branch Office',
                                      isDense: true,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _soCtrl,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          decoration: const InputDecoration(
                                            labelText: 'SO Name',
                                            hintText: 'e.g. Your Sub Office',
                                            isDense: true,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: _hoCtrl,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          decoration: const InputDecoration(
                                            labelText: 'HO Name',
                                            hintText: 'e.g. Your Head Office',
                                            isDense: true,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  AppActionButton(
                                    label: 'Save Office Details',
                                    minHeight: 42,
                                    icon: const Icon(Icons.save_outlined),
                                    onPressed: _saveOfficeProfile,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Month & Bill Date Row
                    AppGlassCard(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<String>(
                              initialValue: _months.contains(_activeMonth)
                                  ? _activeMonth
                                  : null,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Bill Month',
                                isDense: true,
                              ),
                              items: _months
                                  .map(
                                    (m) => DropdownMenuItem(
                                      value: m,
                                      child: Text(m),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) _switchMonth(v);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: InkWell(
                              onTap: _pickBillDate,
                              borderRadius: BorderRadius.circular(14),
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Bill Date',
                                  isDense: true,
                                  suffixIcon: Icon(Icons.calendar_month, size: 18),
                                ),
                                child: Text(
                                  DateFormat('dd-MM-yyyy').format(_billDate),
                                  style: AppTypography.tabular(
                                    theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_entries.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _TenureSubtotalStrip(
                        entries: _entries,
                        incentiveFor: _incentiveFor,
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (_entries.isEmpty)
                      AppGlassCard(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 46,
                              color: cs.primary,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No TD Accounts for $_activeMonth yet',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tap "Add TD Account" below to record accounts opened at your BO. They auto-save locally.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ...List.generate(_entries.length, (i) {
                        final e = _entries[i];
                        final inc = _incentiveFor(e);
                        final ratePct = _rules.rateForYears(e.term.years);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppSpotlightTile(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 14,
                                  backgroundColor: cs.primaryContainer,
                                  child: Text(
                                    '${i + 1}',
                                    style: AppTypography.tabular(
                                      TextStyle(
                                        color: cs.onPrimaryContainer,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        e.depositorName,
                                        style: theme.textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'A/c: ${e.accountNo}',
                                        style: AppTypography.tabular(
                                          theme.textTheme.bodySmall?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        'PR: ${e.prNo} • ${e.formattedDate}',
                                        style: AppTypography.tabular(
                                          theme.textTheme.bodySmall?.copyWith(
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 8,
                                        children: [
                                          Text(
                                            'Dep: ₹${TdBillPdfService.formatAmount(e.depositAmount)}',
                                            style: AppTypography.tabular(
                                              theme.textTheme.bodySmall?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '${e.term.label} (${ratePct.toStringAsFixed(1)}%)',
                                            style: AppTypography.tabular(
                                              theme.textTheme.bodySmall?.copyWith(
                                                color: cs.primary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₹${TdBillPdfService.formatAmount(inc)}',
                                      style: AppTypography.tabular(
                                        theme.textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.w900,
                                          color: isDark
                                              ? AppColors.goldDark
                                              : cs.primary,
                                        ),
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          tooltip: 'Edit Entry',
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 20,
                                          ),
                                          onPressed: () =>
                                              _openEntryDialog(existing: e),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          tooltip: 'Delete Entry',
                                          icon: Icon(
                                            Icons.delete_outline,
                                            size: 20,
                                            color: cs.error,
                                          ),
                                          onPressed: () => _deleteEntry(e, i),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
              // Solid sticky commission footer with rolling MotionNumberFlow total
              DecoratedBox(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  border: Border.all(
                    color: isDark
                        ? AppColors.darkBorderStrong
                        : AppColors.lightBorder,
                    width: 1,
                  ),
                  boxShadow: isDark
                      ? null
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 12,
                            offset: const Offset(0, -4),
                          ),
                        ],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Total (${_entries.length} A/cs • Dep ₹${TdBillPdfService.formatAmount(_totalDeposit)})',
                                style: AppTypography.tabular(
                                  theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            AppCurrencyFlow(
                              value: totalIncentive,
                              formattedText: totalFormatted,
                              alignment: Alignment.centerRight,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: isDark ? AppColors.goldDark : cs.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Rupees (in words): $wordsOnly',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: AppActionButton(
                                label: 'Add TD Account',
                                minHeight: 46,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                icon: const Icon(Icons.add, size: 18),
                                onPressed: () => _openEntryDialog(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: AppActionButton(
                                label: 'Preview PDF',
                                minHeight: 46,
                                isPrimary: false,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                icon: MorphIcon(
                                  icon: _isExporting
                                      ? Icons.hourglass_top_rounded
                                      : Icons.picture_as_pdf_outlined,
                                  stateKey: _isExporting,
                                  size: 18,
                                ),
                                onPressed:
                                    _isExporting ? null : _handlePreviewPdf,
                              ),
                            ),
                            const SizedBox(width: 8),
                            AppIconButton(
                              tooltip: 'Share PDF',
                              icon: Icons.share_outlined,
                              size: 46,
                              iconSize: 19,
                              onPressed: _isExporting ? null : _handleSharePdf,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TenureSubtotalStrip extends StatelessWidget {
  const _TenureSubtotalStrip({
    required this.entries,
    required this.incentiveFor,
  });

  final List<TdCommissionEntry> entries;
  final double Function(TdCommissionEntry) incentiveFor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: TdTermOption.values.map((term) {
          final bucket = entries.where((e) => e.term == term).toList();
          final dep = bucket.fold<double>(0, (s, e) => s + e.depositAmount);
          final inc = bucket.fold<double>(0, (s, e) => s + incentiveFor(e));
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: bucket.isNotEmpty
                    ? cs.primaryContainer.withValues(alpha: 0.45)
                    : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${term.years}-Yr • ${bucket.length}',
                    style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'Dep ₹${formatIndianNumber(dep.round())} | Comm ₹${TdBillPdfService.formatAmount(inc)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _TdEntryFormSheet extends StatefulWidget {
  const _TdEntryFormSheet({
    this.existing,
    required this.rules,
    required this.currentMonthAccounts,
    required this.previousMonthAccounts,
  });

  final TdCommissionEntry? existing;
  final TdIncentiveRules rules;
  final Set<String> currentMonthAccounts;
  final Set<String> previousMonthAccounts;

  @override
  State<_TdEntryFormSheet> createState() => _TdEntryFormSheetState();
}

class _TdEntryFormSheetState extends State<_TdEntryFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _accountCtrl;
  late final TextEditingController _prCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _depositCtrl;
  late DateTime _date;
  late TdTermOption _term;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _accountCtrl = TextEditingController(text: ex?.accountNo ?? '');
    _prCtrl = TextEditingController(text: ex?.prNo ?? '');
    _nameCtrl = TextEditingController(text: ex?.depositorName ?? '');
    _depositCtrl = TextEditingController(
      text: ex != null ? formatIndianNumber(ex.depositAmount.round()) : '',
    );
    _date = ex?.date ?? DateTime.now();
    _term = ex?.term ?? TdTermOption.oneYear;
  }

  @override
  void dispose() {
    _accountCtrl.dispose();
    _prCtrl.dispose();
    _nameCtrl.dispose();
    _depositCtrl.dispose();
    super.dispose();
  }

  double get _liveIncentive {
    final amt = parseIndianAmount(_depositCtrl.text) ?? 0.0;
    final pct = widget.rules.rateForYears(_term.years);
    return ((amt * pct) / 100.0 * 100).round() / 100.0;
  }

  String? get _duplicateWarning {
    final acct = _accountCtrl.text.trim().toUpperCase();
    if (acct.isEmpty) return null;
    if (widget.currentMonthAccounts.contains(acct)) {
      return 'Warning: Account $acct is already listed in this month\'s bill.';
    }
    if (widget.previousMonthAccounts.contains(acct)) {
      return 'Notice: Account $acct was already claimed in the previous month\'s draft.';
    }
    return null;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => _date = picked);
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final deposit = parseIndianAmount(_depositCtrl.text)!;
    final entry = TdCommissionEntry(
      id: widget.existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      accountNo: _accountCtrl.text.trim(),
      prNo: _prCtrl.text.trim(),
      date: _date,
      depositorName: _nameCtrl.text.trim(),
      depositAmount: deposit,
      term: _term,
    );
    Navigator.of(context).pop(entry);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dupWarn = _duplicateWarning;
    final ratePct = widget.rules.rateForYears(_term.years);

    return SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.existing == null ? 'Add TD Account Entry' : 'Edit TD Account Entry',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _accountCtrl,
                      keyboardType: TextInputType.text,
                      decoration: const InputDecoration(
                        labelText: 'Account No.',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _prCtrl,
                      keyboardType: TextInputType.text,
                      decoration: const InputDecoration(
                        labelText: 'PR No.',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                  ),
                ],
              ),
              if (dupWarn != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 18, color: cs.onSecondaryContainer),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          dupWarn,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(8),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Date (DD-MM-YYYY)',
                    suffixIcon: Icon(Icons.calendar_today),
                    border: OutlineInputBorder(),
                  ),
                  child: Text(DateFormat('dd-MM-yyyy').format(_date)),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name of Depositor',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _depositCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        IndianCurrencyInputFormatter(allowDecimal: true),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Deposit Amount (₹)',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (v) {
                        final amt = parseIndianAmount(v ?? '');
                        if (amt == null || amt <= 0) return 'Enter amount > 0';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<TdTermOption>(
                      initialValue: _term,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Term',
                        border: OutlineInputBorder(),
                      ),
                      items: TdTermOption.values
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text('${t.label} (${widget.rules.rateForYears(t.years)}%)'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _term = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Incentive (${ratePct.toStringAsFixed(1)}%)',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '₹${TdBillPdfService.formatAmount(_liveIncentive)}',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check),
                label: Text(widget.existing == null ? 'Save Entry' : 'Update Entry'),
              ),
            ],
          ),
      ),
    );
  }
}
