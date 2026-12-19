import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/td_commission_bill.dart';
import '../services/td_bill_pdf_service.dart';
import '../services/td_commission_service.dart';

class TdCommissionBillScreen extends StatefulWidget {
  const TdCommissionBillScreen({
    super.key,
    required this.service,
  });

  final TdCommissionService service;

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

  double get _totalDeposit =>
      _entries.fold<double>(0.0, (sum, e) => sum + e.depositAmount);

  double get _totalIncentive {
    final raw = _entries.fold<double>(0.0, (sum, e) => sum + e.incentiveAmount);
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
                items: List.generate(
                  6,
                  (i) => now.year - 1 + i,
                )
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
    final saved = await showModalBottomSheet<TdCommissionEntry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _TdEntryFormSheet(existing: existing),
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

  Future<void> _deleteEntry(TdCommissionEntry entry) async {
    final updated = await widget.service.deleteEntry(_activeMonth, entry.id);
    if (mounted) setState(() => _entries = updated);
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('TD Commission Bill'),
        actions: [
          if (_entries.isNotEmpty)
            IconButton(
              tooltip: 'Clear Current Month',
              icon: const Icon(Icons.cleaning_services_outlined),
              onPressed: _confirmStartFreshMonth,
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEntryDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Add TD Account'),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                // Office Profile Card
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(Icons.account_balance, color: cs.primary),
                        title: Text(
                          _officeProfile.isComplete
                              ? _officeProfile.bannerLine
                              : 'Set Office Profile (BO / SO / HO)',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          _officeProfile.isComplete
                              ? 'Saved offline for future monthly bills'
                              : 'Enter once — auto-filled in all bills',
                        ),
                        trailing: IconButton(
                          icon: Icon(_officeExpanded ? Icons.expand_less : Icons.edit_outlined),
                          onPressed: () => setState(() => _officeExpanded = !_officeExpanded),
                        ),
                      ),
                      if (_officeExpanded)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: _boCtrl,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'BO Name',
                                  hintText: 'e.g. Your Branch Office',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _soCtrl,
                                      textCapitalization: TextCapitalization.words,
                                      decoration: const InputDecoration(
                                        labelText: 'SO Name',
                                        hintText: 'e.g. Your Sub Office',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _hoCtrl,
                                      textCapitalization: TextCapitalization.words,
                                      decoration: const InputDecoration(
                                        labelText: 'HO Name',
                                        hintText: 'e.g. Your Head Office',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                onPressed: _saveOfficeProfile,
                                icon: const Icon(Icons.save),
                                label: const Text('Save Office Details'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Month & Bill Date Row
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            initialValue: _months.contains(_activeMonth) ? _activeMonth : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Bill Month',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: _months
                                .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) _switchMonth(v);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          tooltip: 'Other Month / Year',
                          icon: const Icon(Icons.calendar_month),
                          onPressed: _pickCustomMonth,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: InkWell(
                            onTap: _pickBillDate,
                            borderRadius: BorderRadius.circular(8),
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                labelText: 'Bill Date',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              child: Text(
                                DateFormat('dd-MM-yyyy').format(_billDate),
                                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Entries List
                if (_entries.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(Icons.receipt_long_outlined, size: 48, color: cs.primary),
                          const SizedBox(height: 10),
                          Text(
                            'No TD Accounts for $_activeMonth yet',
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap "+ Add TD Account" to record accounts opened at your BO. They auto-save locally.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...List.generate(_entries.length, (i) {
                    final e = _entries[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 15,
                                backgroundColor: cs.primaryContainer,
                                child: Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    color: cs.onPrimaryContainer,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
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
                                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'A/c: ${e.accountNo} • PR: ${e.prNo} • ${e.formattedDate}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        Text(
                                          'Deposit: ₹${TdBillPdfService.formatAmount(e.depositAmount)}',
                                          style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                                        ),
                                        Text(
                                          '${e.term.label} (${e.ratePercent.toStringAsFixed(1)}%)',
                                          style: theme.textTheme.bodySmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w700),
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
                                    '₹${TdBillPdfService.formatAmount(e.incentiveAmount)}',
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      color: cs.primary,
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'Edit Entry',
                                        icon: const Icon(Icons.edit_outlined, size: 20),
                                        onPressed: () => _openEntryDialog(existing: e),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'Delete Entry',
                                        icon: Icon(Icons.delete_outline, size: 20, color: cs.error),
                                        onPressed: () => _deleteEntry(e),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
          // Live Bottom Total Incentive & PDF Actions Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              border: Border(top: BorderSide(color: cs.outlineVariant)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total (${_entries.length} A/cs • Dep ₹${TdBillPdfService.formatAmount(_totalDeposit)})',
                        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '₹${TdBillPdfService.formatAmount(totalIncentive)}',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Rupees (in words): $wordsOnly',
                    style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _isExporting ? null : _handlePreviewPdf,
                          icon: const Icon(Icons.picture_as_pdf),
                          label: const Text('Preview / Print PDF'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _isExporting ? null : _handleSharePdf,
                          icon: const Icon(Icons.share),
                          label: const Text('Share PDF'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TdEntryFormSheet extends StatefulWidget {
  const _TdEntryFormSheet({this.existing});

  final TdCommissionEntry? existing;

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
      text: ex != null ? ex.depositAmount.toStringAsFixed(0) : '',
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
    final amt = double.tryParse(_depositCtrl.text.trim()) ?? 0.0;
    return ((amt * _term.ratePercent) / 100.0 * 100).round() / 100.0;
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
    final deposit = double.parse(_depositCtrl.text.trim());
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.existing == null ? 'Add TD Account Entry' : 'Edit TD Account Entry',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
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
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Deposit Amount (₹)',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (v) {
                        final amt = double.tryParse((v ?? '').trim());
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
                              child: Text('${t.label} (${t.ratePercent}%)'),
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
                      'Incentive (${_term.ratePercent.toStringAsFixed(1)}%)',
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
      ),
    );
  }
}
