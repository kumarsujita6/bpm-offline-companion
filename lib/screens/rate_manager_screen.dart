import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_info.dart';
import '../models/rates_config.dart';
import '../models/td_commission_bill.dart';
import '../services/app_preferences.dart';
import '../services/app_updater_service.dart';
import '../services/device_bridge.dart';
import '../services/local_data_repository.dart';
import '../services/rate_sync_service.dart';
import '../services/td_commission_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/motion_ui/motion_ui.dart';
import '../widgets/rates_diff_sheet.dart';

class RateManagerScreen extends StatefulWidget {
  const RateManagerScreen({
    super.key,
    required this.rateSyncService,
    required this.initialRates,
    required this.onRatesUpdated,
    this.appUpdaterService,
    this.appPreferences,
    this.repository,
    this.onUpdateAvailable,
    this.themeMode = ThemeMode.light,
    this.onThemeModeChanged,
  });

  final RateSyncService rateSyncService;
  final RatesConfig initialRates;
  final ValueChanged<RatesConfig> onRatesUpdated;
  final AppUpdaterService? appUpdaterService;
  final AppPreferences? appPreferences;
  final LocalDataRepository? repository;
  final ValueChanged<AppReleaseInfo?>? onUpdateAvailable;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  @override
  State<RateManagerScreen> createState() => _RateManagerScreenState();
}

class _RateManagerScreenState extends State<RateManagerScreen> {
  int _selectedTabIndex = 0;
  late RatesConfig _rates = widget.initialRates;
  late final TextEditingController _githubUrlController;
  late final TextEditingController _quarterController;
  late String _effectiveFrom;
  late String _effectiveTo;

  // Small Savings controllers
  late final TextEditingController _sbCtrl;
  late final TextEditingController _rdCtrl;
  late final TextEditingController _ssaCtrl;
  late final TextEditingController _td1Ctrl;
  late final TextEditingController _td2Ctrl;
  late final TextEditingController _td3Ctrl;
  late final TextEditingController _td5Ctrl;
  late final TextEditingController _misCtrl;
  late final TextEditingController _scssCtrl;
  late final TextEditingController _ppfCtrl;
  late final TextEditingController _nscCtrl;
  late final TextEditingController _kvpCtrl;
  late final TextEditingController _kvpMonthsCtrl;

  // GST controllers
  late final TextEditingController _gst1Ctrl;
  late final TextEditingController _gst2Ctrl;

  // PLI/RPLI Bonus controllers
  final Map<PolicyType, TextEditingController> _bonusCtrls = {};

  // Profile & Preferences controllers
  late final TextEditingController _bpmNameCtrl;
  late final TextEditingController _boCtrl;
  late final TextEditingController _soCtrl;
  late final TextEditingController _hoCtrl;
  late ThemeMode _selectedThemeMode = widget.themeMode;
  late bool _defaultIsOdia;
  late String _defaultCamera;

  bool _editUnlocked = false;
  bool _hasUnsavedRateEdits = false;
  bool _isSyncing = false;
  bool _isCheckingUpdates = false;
  String? _updateCheckMessage;
  bool _updateCheckIsError = false;
  AppReleaseInfo? _discoveredRelease;
  String? _statusMessage;
  bool _statusIsError = false;

  AppUpdaterService get _updater =>
      widget.appUpdaterService ??
      AppUpdaterService(prefs: widget.rateSyncService.prefs);

  AppPreferences get _appPrefs =>
      widget.appPreferences ??
      AppPreferences(prefs: widget.rateSyncService.prefs);

  TdCommissionService get _tdService => TdCommissionService(
        prefs: widget.rateSyncService.prefs,
        repository: widget.repository,
      );

  @override
  void initState() {
    super.initState();
    _githubUrlController = TextEditingController(
      text: widget.rateSyncService.getGithubUrl(),
    );
    _quarterController = TextEditingController();
    _sbCtrl = TextEditingController();
    _rdCtrl = TextEditingController();
    _ssaCtrl = TextEditingController();
    _td1Ctrl = TextEditingController();
    _td2Ctrl = TextEditingController();
    _td3Ctrl = TextEditingController();
    _td5Ctrl = TextEditingController();
    _misCtrl = TextEditingController();
    _scssCtrl = TextEditingController();
    _ppfCtrl = TextEditingController();
    _nscCtrl = TextEditingController();
    _kvpCtrl = TextEditingController();
    _kvpMonthsCtrl = TextEditingController();
    _gst1Ctrl = TextEditingController();
    _gst2Ctrl = TextEditingController();
    for (final p in PolicyType.values) {
      _bonusCtrls[p] = TextEditingController();
    }
    _populateControllersFrom(_rates);

    final office = _tdService.loadOfficeProfile();
    _bpmNameCtrl = TextEditingController(text: _appPrefs.bpmName);
    _boCtrl = TextEditingController(text: office.boName);
    _soCtrl = TextEditingController(text: office.soName);
    _hoCtrl = TextEditingController(text: office.hoName);
    _defaultIsOdia = _appPrefs.defaultIsOdia;
    _defaultCamera = _appPrefs.defaultCamera;
  }

  void _populateControllersFrom(RatesConfig cfg) {
    final s = cfg.smallSavings;
    _quarterController.text = cfg.quarterLabel;
    _effectiveFrom = cfg.effectiveFrom;
    _effectiveTo = cfg.effectiveTo;
    _sbCtrl.text = s.sbRate.toString();
    _rdCtrl.text = s.rdRate.toString();
    _ssaCtrl.text = s.ssaRate.toString();
    _td1Ctrl.text = s.td1Yr.toString();
    _td2Ctrl.text = s.td2Yr.toString();
    _td3Ctrl.text = s.td3Yr.toString();
    _td5Ctrl.text = s.td5Yr.toString();
    _misCtrl.text = s.misRate.toString();
    _scssCtrl.text = s.scssRate.toString();
    _ppfCtrl.text = s.ppfRate.toString();
    _nscCtrl.text = s.nscRate.toString();
    _kvpCtrl.text = s.kvpRate.toString();
    _kvpMonthsCtrl.text = s.kvpDoublingMonths.toString();
    _gst1Ctrl.text = cfg.pliRpliRules.year1GstPercent.toString();
    _gst2Ctrl.text = cfg.pliRpliRules.year2PlusGstPercent.toString();
    for (final p in PolicyType.values) {
      _bonusCtrls[p]!.text = (cfg.bonusRates[p] ?? 0).toString();
    }
    _hasUnsavedRateEdits = false;
  }

  @override
  void dispose() {
    for (final c in [
      _githubUrlController,
      _quarterController,
      _sbCtrl,
      _rdCtrl,
      _ssaCtrl,
      _td1Ctrl,
      _td2Ctrl,
      _td3Ctrl,
      _td5Ctrl,
      _misCtrl,
      _scssCtrl,
      _ppfCtrl,
      _nscCtrl,
      _kvpCtrl,
      _kvpMonthsCtrl,
      _gst1Ctrl,
      _gst2Ctrl,
      _bpmNameCtrl,
      _boCtrl,
      _soCtrl,
      _hoCtrl,
      ..._bonusCtrls.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _markDirty() {
    if (!_hasUnsavedRateEdits) {
      setState(() => _hasUnsavedRateEdits = true);
    }
  }

  Future<bool> _confirmDiscardIfDirty() async {
    if (!_hasUnsavedRateEdits) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard Unsaved Rate Edits?'),
        content: const Text(
          'You have unsaved changes in Manual Offline Edit Mode. Leave without saving?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  double _parseRate(TextEditingController c, String label) {
    final v = double.tryParse(c.text.trim());
    if (v == null || v < 0.5 || v > 25) {
      throw FormatException('Invalid rate for $label (must be between 0.5% and 25%).');
    }
    return v;
  }

  double _parseNonNeg(TextEditingController c, String label, {double max = 250}) {
    final v = double.tryParse(c.text.trim());
    if (v == null || v < 0 || v > max) {
      throw FormatException('Invalid value for $label (0–$max).');
    }
    return v;
  }

  Future<void> _pickEffectiveDate({required bool isStart}) async {
    if (!_editUnlocked) return;
    final initial = DateTime.tryParse(isStart ? _effectiveFrom : _effectiveTo) ??
        DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked == null || !mounted) return;
    final iso = DateFormat('yyyy-MM-dd').format(picked);
    setState(() {
      if (isStart) {
        _effectiveFrom = iso;
      } else {
        _effectiveTo = iso;
      }
      _hasUnsavedRateEdits = true;
    });
  }

  Future<void> _saveManualEdits() async {
    try {
      final quarter = _quarterController.text.trim();
      if (quarter.isEmpty) {
        throw const FormatException('Quarter name cannot be empty.');
      }
      final fromDt = DateTime.parse(_effectiveFrom);
      final toDt = DateTime.parse(_effectiveTo);
      if (toDt.isBefore(fromDt)) {
        throw const FormatException('End date cannot be earlier than Start date.');
      }
      final kvpMonths = int.tryParse(_kvpMonthsCtrl.text.trim());
      if (kvpMonths == null || kvpMonths < 24 || kvpMonths > 240) {
        throw const FormatException('KVP doubling months must be between 24 and 240.');
      }

      final updatedSmallSavings = _rates.smallSavings.copyWith(
        sbRate: _parseRate(_sbCtrl, 'SB'),
        rdRate: _parseRate(_rdCtrl, '5-Yr RD'),
        ssaRate: _parseRate(_ssaCtrl, 'SSA'),
        td1Yr: _parseRate(_td1Ctrl, '1-Yr TD'),
        td2Yr: _parseRate(_td2Ctrl, '2-Yr TD'),
        td3Yr: _parseRate(_td3Ctrl, '3-Yr TD'),
        td5Yr: _parseRate(_td5Ctrl, '5-Yr TD'),
        misRate: _parseRate(_misCtrl, 'MIS'),
        scssRate: _parseRate(_scssCtrl, 'SCSS'),
        ppfRate: _parseRate(_ppfCtrl, 'PPF'),
        nscRate: _parseRate(_nscCtrl, 'NSC'),
        kvpRate: _parseRate(_kvpCtrl, 'KVP'),
        kvpDoublingMonths: kvpMonths,
      );

      final updatedRules = _rates.pliRpliRules.copyWith(
        year1GstPercent: _parseNonNeg(_gst1Ctrl, 'GST Year 1', max: 30),
        year2PlusGstPercent: _parseNonNeg(_gst2Ctrl, 'GST Year 2+', max: 30),
      );

      final updatedBonuses = <PolicyType, double>{};
      for (final p in PolicyType.values) {
        updatedBonuses[p] = _parseNonNeg(_bonusCtrls[p]!, p.shortName, max: 250);
      }

      final nextConfig = _rates.copyWith(
        quarterLabel: quarter,
        effectiveFrom: _effectiveFrom,
        effectiveTo: _effectiveTo,
        lastVerifiedDate: DateFormat('yyyy-MM-dd').format(DateTime.now()),
        smallSavings: updatedSmallSavings,
        pliRpliRules: updatedRules,
        bonusRates: updatedBonuses,
      );

      final saved = await widget.rateSyncService.saveLocalRates(nextConfig);
      widget.onRatesUpdated(saved);
      setState(() {
        _rates = saved;
        _hasUnsavedRateEdits = false;
        _editUnlocked = false;
        _statusMessage = 'Saved edits offline to device storage.';
        _statusIsError = false;
      });
    } on FormatException catch (e) {
      setState(() {
        _statusMessage = e.message;
        _statusIsError = true;
      });
    }
  }

  Future<void> _syncFromGithub() async {
    setState(() {
      _isSyncing = true;
      _statusMessage = null;
    });
    try {
      final url = _githubUrlController.text.trim();
      final candidate = await widget.rateSyncService.fetchRemoteCandidate(url: url);
      if (!mounted) return;
      final apply = await showRatesDiffPreviewSheet(context, candidateResult: candidate);
      if (!apply || !mounted) {
        setState(() {
          _statusMessage = 'Sync cancelled — local rates unchanged.';
          _statusIsError = false;
        });
        return;
      }
      final synced = await widget.rateSyncService.applyCandidate(
        candidate.candidate,
        saveUrl: url,
      );
      _githubUrlController.text = widget.rateSyncService.getGithubUrl();
      _populateControllersFrom(synced);
      widget.onRatesUpdated(synced);
      setState(() {
        _rates = synced;
        _statusMessage = 'Rates checked & synced (${synced.quarterLabel})!';
        _statusIsError = false;
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'Sync failed: $e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _exportRatesJson() async {
    try {
      await widget.rateSyncService.exportActiveRates();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Export failed: $e';
        _statusIsError = true;
      });
    }
  }

  Future<void> _importRatesJson() async {
    try {
      final picked = await DeviceBridge.pickJsonFile();
      if (picked == null || picked.trim().isEmpty) return;
      final candidate = widget.rateSyncService.parseImportCandidate(
        picked,
        sourceLabel: 'Imported rates.json',
      );
      if (!mounted) return;
      final apply = await showRatesDiffPreviewSheet(context, candidateResult: candidate);
      if (!apply || !mounted) return;
      final applied = await widget.rateSyncService.applyCandidate(candidate.candidate);
      _populateControllersFrom(applied);
      widget.onRatesUpdated(applied);
      setState(() {
        _rates = applied;
        _statusMessage = 'Imported rates applied (${applied.quarterLabel}).';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Import rejected: $e';
        _statusIsError = true;
      });
    }
  }

  Future<void> _saveOfficePreferences() async {
    await _appPrefs.setBpmName(_bpmNameCtrl.text);
    await _tdService.saveOfficeProfile(
      OfficeProfile(
        boName: _boCtrl.text.trim(),
        soName: _soCtrl.text.trim(),
        hoName: _hoCtrl.text.trim(),
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Office profile saved offline.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _exportBackup() async {
    final repo = widget.repository;
    if (repo == null) return;
    try {
      await repo.exportBackup();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backup export failed: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _restoreBackup() async {
    final repo = widget.repository;
    if (repo == null) return;
    try {
      final raw = await DeviceBridge.pickJsonFile();
      if (raw == null || raw.trim().isEmpty) return;
      final result = await repo.restoreFullBackupJson(raw);
      final office = _tdService.loadOfficeProfile();
      if (!mounted) return;
      setState(() {
        _bpmNameCtrl.text = _appPrefs.bpmName;
        _boCtrl.text = office.boName;
        _soCtrl.text = office.soName;
        _hoCtrl.text = office.hoName;
        _selectedThemeMode = _appPrefs.themeMode;
        _defaultIsOdia = _appPrefs.defaultIsOdia;
        _defaultCamera = _appPrefs.defaultCamera;
      });
      widget.onThemeModeChanged?.call(_selectedThemeMode);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restored ${result.tdMonths} bill month(s), ${result.quotes} quote(s), ${result.sessions} scan session(s).',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Restore failed: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _confirmAndResetDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset to Bundled Defaults?'),
        content: const Text(
          'This replaces any manual offline rate changes or synced rates with the bundled India Post defaults.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final restored = await widget.rateSyncService.resetToBundledDefaults();
    _populateControllersFrom(restored);
    widget.onRatesUpdated(restored);
    setState(() {
      _rates = restored;
      _editUnlocked = false;
      _statusMessage = 'Restored bundled India Post default rates.';
      _statusIsError = false;
    });
  }

  Future<void> _checkForAppUpdates() async {
    HapticFeedback.selectionClick();
    setState(() {
      _isCheckingUpdates = true;
      _updateCheckMessage = null;
      _updateCheckIsError = false;
    });

    final result = await _updater.checkForUpdates();
    if (!mounted) return;

    setState(() {
      _isCheckingUpdates = false;
      switch (result.status) {
        case UpdateCheckStatus.updateAvailable:
          _discoveredRelease = result.release;
          _updateCheckMessage =
              'New version v${result.release!.version} is ready to install.';
          _updateCheckIsError = false;
          widget.onUpdateAvailable?.call(result.release);
        case UpdateCheckStatus.upToDate:
          _discoveredRelease = null;
          _updateCheckMessage =
              'You are on the latest version (v${result.currentVersion}).';
          _updateCheckIsError = false;
          widget.onUpdateAvailable?.call(null);
        case UpdateCheckStatus.failed:
          _updateCheckMessage =
              result.errorMessage ?? 'Could not check for updates.';
          _updateCheckIsError = true;
      }
    });
  }

  /// Renders a clean 2-column grid with explicit labels placed above each field
  /// so plan names like `Gram Santosh` / `Gram Suraksha` / `Gram Sumangal` / `Gram Priya` NEVER clip.
  Widget _labeledInputGrid(List<(String, TextEditingController, bool)> items) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      final left = items[i];
      final right = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _singleLabeledField(theme, cs, left)),
              const SizedBox(width: 10),
              Expanded(
                child: right != null
                    ? _singleLabeledField(theme, cs, right)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _singleLabeledField(
    ThemeData theme,
    ColorScheme cs,
    (String, TextEditingController, bool) item,
  ) {
    final (label, ctrl, isInt) = item;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: cs.onSurfaceVariant,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        TextField(
          controller: ctrl,
          enabled: _editUnlocked,
          keyboardType: TextInputType.numberWithOptions(decimal: !isInt),
          inputFormatters: isInt
              ? [FilteringTextInputFormatter.digitsOnly]
              : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (_) => _markDirty(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_hasUnsavedRateEdits,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await _confirmDiscardIfDirty();
        if (ok && context.mounted) {
          setState(() => _hasUnsavedRateEdits = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rate Manager & Settings'),
        ),
        body: AppAmbientBackdrop(
          child: BackdropGroup(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: AppSlidingPill(
                    labels: const ['Rates', 'Settings & About'],
                    isPrimary: true,
                    selectedIndex: _selectedTabIndex,
                    onChanged: (idx) => setState(() => _selectedTabIndex = idx),
                  ),
                ),
                Expanded(
                  child: IndexedStack(
                    index: _selectedTabIndex,
                    children: [
                      _buildRatesTab(context),
                      _buildSettingsTab(context),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRatesTab(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final lastSynced = widget.rateSyncService.getLastSyncedAt();
    final isModified = widget.rateSyncService.isLocallyModified();

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.all(16),
      children: [
        if (_statusMessage != null) ...[
          Card(
            color: _statusIsError ? cs.errorContainer : cs.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    _statusIsError ? Icons.error_outline : Icons.check_circle_outline,
                    color: _statusIsError ? cs.onErrorContainer : cs.onSecondaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _statusIsError
                            ? cs.onErrorContainer
                            : cs.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        AppGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.cloud_sync_outlined, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Quarterly Rate Sync',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                lastSynced == null
                    ? 'Not yet synced online (using ${isModified ? 'manual offline edits' : 'bundled offline rates'})'
                    : 'Last checked: ${DateFormat('dd MMM yyyy, HH:mm').format(lastSynced)}',
                style: AppTypography.tabular(theme.textTheme.bodySmall),
              ),
              const SizedBox(height: 12),
              AppActionButton(
                label: _isSyncing ? 'Checking...' : 'Check for Latest Rates',
                icon: _isSyncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.sync),
                onPressed: _isSyncing ? null : _syncFromGithub,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AppActionButton(
                      label: 'Export JSON',
                      isPrimary: false,
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      onPressed: _exportRatesJson,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppActionButton(
                      label: 'Import JSON',
                      isPrimary: false,
                      icon: const Icon(Icons.download_outlined, size: 18),
                      onPressed: _importRatesJson,
                    ),
                  ),
                ],
              ),
                const SizedBox(height: 6),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 8),
                  title: Text(
                    'Advanced',
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    widget.rateSyncService.isUsingCustomUrl()
                        ? 'Custom HTTPS sync URL active'
                        : 'Using built-in GitHub Raw HTTPS URL',
                    style: theme.textTheme.bodySmall,
                  ),
                  children: [
                    TextField(
                      controller: _githubUrlController,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Custom GitHub Raw rates.json URL',
                        hintText: RateSyncService.defaultGithubUrl,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              try {
                                await widget.rateSyncService
                                    .setGithubUrl(_githubUrlController.text);
                                _githubUrlController.text =
                                    widget.rateSyncService.getGithubUrl();
                                if (mounted) {
                                  setState(() {
                                    _statusMessage = 'Saved HTTPS sync URL locally.';
                                    _statusIsError = false;
                                  });
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(() {
                                    _statusMessage = '$e';
                                    _statusIsError = true;
                                  });
                                }
                              }
                            },
                            child: const Text('Save URL'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          onPressed: () async {
                            await widget.rateSyncService.setGithubUrl('');
                            _githubUrlController.text =
                                widget.rateSyncService.getGithubUrl();
                            if (mounted) {
                              setState(() {
                                _statusMessage = 'Restored built-in default URL.';
                                _statusIsError = false;
                              });
                            }
                          },
                          child: const Text('Use Default URL'),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
        ),
        const SizedBox(height: 14),
        AppGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  MorphIcon(
                    icon: _editUnlocked
                        ? Icons.lock_open_rounded
                        : Icons.lock_outline_rounded,
                    stateKey: _editUnlocked,
                    size: 22,
                    color: cs.primary,
                  ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Manual Offline Edit Mode',
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            _editUnlocked
                                ? 'Editing enabled — tap Save when finished'
                                : 'Read-only to prevent accidental changes',
                            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _editUnlocked,
                      onChanged: (v) async {
                        if (!v && _hasUnsavedRateEdits) {
                          final ok = await _confirmDiscardIfDirty();
                          if (!ok) return;
                          _populateControllersFrom(_rates);
                        }
                        if (mounted) setState(() => _editUnlocked = v);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _quarterController,
                  enabled: _editUnlocked,
                  maxLines: 2,
                  minLines: 1,
                  decoration: const InputDecoration(
                    labelText: 'Quarter Name',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => _markDirty(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _pickEffectiveDate(isStart: true),
                        borderRadius: BorderRadius.circular(8),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Start Date',
                            border: const OutlineInputBorder(),
                            isDense: true,
                            enabled: _editUnlocked,
                            suffixIcon: const Icon(Icons.date_range, size: 18),
                          ),
                          child: Text(_effectiveFrom, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () => _pickEffectiveDate(isStart: false),
                        borderRadius: BorderRadius.circular(8),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'End Date',
                            border: const OutlineInputBorder(),
                            isDense: true,
                            enabled: _editUnlocked,
                            suffixIcon: const Icon(Icons.date_range, size: 18),
                          ),
                          child: Text(_effectiveTo, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Small Savings Interest Rates (% p.a.)',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                _labeledInputGrid([
                  ('SB (%)', _sbCtrl, false),
                  ('5-Yr RD (%)', _rdCtrl, false),
                  ('SSA (%)', _ssaCtrl, false),
                  ('1-Yr TD (%)', _td1Ctrl, false),
                  ('2-Yr TD (%)', _td2Ctrl, false),
                  ('3-Yr TD (%)', _td3Ctrl, false),
                  ('5-Yr TD (%)', _td5Ctrl, false),
                  ('MIS (%)', _misCtrl, false),
                  ('SCSS (%)', _scssCtrl, false),
                  ('PPF (%)', _ppfCtrl, false),
                  ('NSC (%)', _nscCtrl, false),
                  ('KVP (%)', _kvpCtrl, false),
                ]),
                // Keep KVP (%) & KVP Months paired side-by-side clearly!
                Row(
                  children: [
                    Expanded(
                      child: _singleLabeledField(
                        theme,
                        cs,
                        ('KVP Doubling Months', _kvpMonthsCtrl, true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Text(
                          'Synced with KVP (%) above',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'PLI / RPLI Bonus Rates (₹ per ₹1,000 SA/yr)',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                _labeledInputGrid(
                  PolicyType.values
                      .map((p) => (p.shortName, _bonusCtrls[p]!, false))
                      .toList(),
                ),
                const SizedBox(height: 8),
                Text(
                  'PLI / RPLI GST Slabs (%)',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  _rates.gstCircularNote,
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                _labeledInputGrid([
                  ('Year 1 GST (%)', _gst1Ctrl, false),
                  ('Year 2+ GST (%)', _gst2Ctrl, false),
                ]),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _editUnlocked ? _saveManualEdits : null,
                  icon: const Icon(Icons.save),
                  label: const Text('Save Changes Offline'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _confirmAndResetDefaults,
                  icon: const Icon(Icons.restore),
                  label: const Text('Reset to Bundled Defaults'),
                ),
              ],
            ),
        ),
      ],
    );
  }

  Widget _buildSettingsTab(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.all(16),
      children: [
        // Appearance, Language, Default Camera
        AppGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'App Preferences',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                'Theme',
                style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              AppSlidingPill(
                labels: const ['System', 'Light', 'Dark'],
                selectedIndex: switch (_selectedThemeMode) {
                  ThemeMode.system => 0,
                  ThemeMode.light => 1,
                  ThemeMode.dark => 2,
                },
                onChanged: (idx) async {
                  final mode = const [
                    ThemeMode.system,
                    ThemeMode.light,
                    ThemeMode.dark,
                  ][idx];
                  setState(() => _selectedThemeMode = mode);
                  await _appPrefs.setThemeMode(mode);
                  widget.onThemeModeChanged?.call(mode);
                },
              ),
              const SizedBox(height: 14),
              Text(
                'Default Language (Customer Slips)',
                style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              AppSlidingPill(
                labels: const ['English', 'ଓଡ଼ିଆ'],
                selectedIndex: _defaultIsOdia ? 1 : 0,
                onChanged: (idx) async {
                  final next = idx == 1;
                  setState(() => _defaultIsOdia = next);
                  await _appPrefs.setDefaultIsOdia(next);
                },
              ),
              const SizedBox(height: 14),
              Text(
                'Default Barcode Scanner Camera',
                style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              AppSlidingPill(
                labels: const ['Rear', 'Front'],
                selectedIndex: _defaultCamera == 'front' ? 1 : 0,
                onChanged: (idx) async {
                  final next = idx == 1 ? 'front' : 'rear';
                  setState(() => _defaultCamera = next);
                  await _appPrefs.setDefaultCamera(next);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Office Profile Editor
        AppGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Office Profile',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _bpmNameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'BPM Name',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _boCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'BO Name',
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
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AppActionButton(
                  label: 'Save Office Profile',
                  icon: const Icon(Icons.save_outlined),
                  onPressed: _saveOfficePreferences,
                ),
              ],
            ),
        ),
        const SizedBox(height: 14),
        // Offline Rates & Local Backup
        AppGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Offline Backup & Peer Sharing',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Share rates.json with colleagues offline or back up your TD bill drafts, saved quotes, and scan history before switching phones.',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppActionButton(
                      label: 'Export rates.json',
                      isPrimary: false,
                      minHeight: 44,
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      onPressed: _exportRatesJson,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppActionButton(
                      label: 'Import rates.json',
                      isPrimary: false,
                      minHeight: 44,
                      icon: const Icon(Icons.download_outlined, size: 18),
                      onPressed: _importRatesJson,
                    ),
                  ),
                ],
              ),
              if (widget.repository != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppActionButton(
                        label: 'Backup Data',
                        isPrimary: false,
                        minHeight: 44,
                        icon: const Icon(Icons.backup_outlined, size: 18),
                        onPressed: _exportBackup,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppActionButton(
                        label: 'Restore Data',
                        isPrimary: false,
                        minHeight: 44,
                        icon: const Icon(Icons.restore_page_outlined, size: 18),
                        onPressed: _restoreBackup,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        // About & App Updates
        AppGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'About & App Updates',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Chip(
                      label: const Text('v${AppInfo.appVersion}'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  AppInfo.appName,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  AppInfo.creditLine1,
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  AppInfo.creditLine2,
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Text(
                    AppInfo.disclaimerEn,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (_updateCheckMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _updateCheckIsError
                          ? cs.errorContainer
                          : cs.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _updateCheckMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: _updateCheckIsError
                            ? cs.onErrorContainer
                            : cs.onSecondaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_discoveredRelease != null) ...[
                  FilledButton.icon(
                    onPressed: () => AppUpdateDownloadDialog.show(
                      context,
                      updaterService: _updater,
                      release: _discoveredRelease!,
                    ),
                    icon: const Icon(Icons.download_rounded),
                    label: Text('Update Now (v${_discoveredRelease!.version})'),
                  ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton.icon(
                  onPressed: _isCheckingUpdates ? null : _checkForAppUpdates,
                  icon: _isCheckingUpdates
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.system_update_outlined),
                  label: Text(
                    _isCheckingUpdates ? 'Checking GitHub...' : 'Check for Updates',
                  ),
                ),
              ],
            ),
        ),
      ],
    );
  }
}
