import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../constants/app_info.dart';
import '../models/rates_config.dart';
import '../services/app_updater_service.dart';
import '../services/device_bridge.dart';
import '../services/rate_sync_service.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/rates_diff_sheet.dart';

class RateManagerScreen extends StatefulWidget {
  const RateManagerScreen({
    super.key,
    required this.rateSyncService,
    required this.initialRates,
    required this.onRatesUpdated,
    this.appUpdaterService,
    this.onUpdateAvailable,
  });

  final RateSyncService rateSyncService;
  final RatesConfig initialRates;
  final ValueChanged<RatesConfig> onRatesUpdated;
  final AppUpdaterService? appUpdaterService;
  final ValueChanged<AppReleaseInfo?>? onUpdateAvailable;

  @override
  State<RateManagerScreen> createState() => _RateManagerScreenState();
}

class _RateManagerScreenState extends State<RateManagerScreen> {
  late RatesConfig _rates = widget.initialRates;
  late final TextEditingController _githubUrlController;
  late final TextEditingController _quarterController;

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
  }

  void _populateControllersFrom(RatesConfig cfg) {
    final s = cfg.smallSavings;
    _quarterController.text = cfg.quarterLabel;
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
      ..._bonusCtrls.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double _parseRate(TextEditingController c, String label) {
    final v = double.tryParse(c.text.trim());
    if (v == null || v <= 0 || v > 50) {
      throw FormatException('Invalid rate for $label (must be between 0.1 and 50).');
    }
    return v;
  }

  double _parseNonNeg(TextEditingController c, String label) {
    final v = double.tryParse(c.text.trim());
    if (v == null || v < 0) {
      throw FormatException('Invalid value for $label.');
    }
    return v;
  }

  Future<void> _saveManualEdits() async {
    try {
      final quarter = _quarterController.text.trim();
      if (quarter.isEmpty) {
        throw const FormatException('Quarter label cannot be empty.');
      }
      final kvpMonths = int.tryParse(_kvpMonthsCtrl.text.trim());
      if (kvpMonths == null || kvpMonths < 12) {
        throw const FormatException('KVP doubling months must be >= 12.');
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
        year1GstPercent: _parseNonNeg(_gst1Ctrl, 'GST Year 1'),
        year2PlusGstPercent: _parseNonNeg(_gst2Ctrl, 'GST Year 2+'),
      );

      final updatedBonuses = <PolicyType, double>{};
      for (final p in PolicyType.values) {
        updatedBonuses[p] = _parseNonNeg(_bonusCtrls[p]!, p.labelEn);
      }

      final nextConfig = _rates.copyWith(
        quarterLabel: quarter,
        lastVerifiedDate: DateFormat('yyyy-MM-dd').format(DateTime.now()),
        smallSavings: updatedSmallSavings,
        pliRpliRules: updatedRules,
        bonusRates: updatedBonuses,
      );

      final saved = await widget.rateSyncService.saveLocalRates(nextConfig);
      widget.onRatesUpdated(saved);
      setState(() {
        _rates = saved;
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

  Widget _rateGrid(List<(String, TextEditingController, bool)> items) {
    return Wrap(
      spacing: 10,
      runSpacing: 12,
      children: items.map((item) {
        final (label, ctrl, isInt) = item;
        return SizedBox(
          width: 155,
          child: TextField(
            controller: ctrl,
            keyboardType: TextInputType.numberWithOptions(decimal: !isInt),
            inputFormatters: isInt
                ? [FilteringTextInputFormatter.digitsOnly]
                : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final lastSynced = widget.rateSyncService.getLastSyncedAt();
    final isModified = widget.rateSyncService.isLocallyModified();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rate Manager & Settings'),
      ),
      body: ListView(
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
          Card(
            child: Padding(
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
                          'Official Rate Updates',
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
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _isSyncing ? null : _syncFromGithub,
                    icon: _isSyncing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync),
                    label: Text(_isSyncing ? 'Checking...' : 'Check for Latest Rates'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _exportRatesJson,
                          icon: const Icon(Icons.upload_file_outlined, size: 18),
                          label: const Text('Export JSON'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _importRatesJson,
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('Import JSON'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(top: 8),
                    title: Text(
                      'Advanced',
                      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      widget.rateSyncService.isUsingCustomUrl()
                          ? 'Custom sync URL active'
                          : 'Using built-in GitHub rates URL',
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
                                await widget.rateSyncService
                                    .setGithubUrl(_githubUrlController.text);
                                _githubUrlController.text =
                                    widget.rateSyncService.getGithubUrl();
                                if (mounted) {
                                  setState(() {
                                    _statusMessage = 'Saved sync URL locally.';
                                    _statusIsError = false;
                                  });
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
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.edit_note, color: cs.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Manual Offline Edit Mode',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Update rates immediately offline whenever a new Department of Posts circular arrives.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _quarterController,
                    decoration: const InputDecoration(
                      labelText: 'Active Quarter Label',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Small Savings Interest Rates (% p.a.)',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  _rateGrid([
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
                    ('KVP Months', _kvpMonthsCtrl, true),
                  ]),
                  const SizedBox(height: 18),
                  Text(
                    'PLI / RPLI Bonus Rates (₹ per ₹1,000 SA/yr)',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  _rateGrid(
                    PolicyType.values
                        .map((p) => ('${p.category} ${p.labelEn.split(' ').first}', _bonusCtrls[p]!, false))
                        .toList(),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'PLI / RPLI GST Slabs (%)',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  _rateGrid([
                    ('Year 1 GST (%)', _gst1Ctrl, false),
                    ('Year 2+ GST (%)', _gst2Ctrl, false),
                  ]),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _saveManualEdits,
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
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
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
          ),
        ],
      ),
    );
  }
}
