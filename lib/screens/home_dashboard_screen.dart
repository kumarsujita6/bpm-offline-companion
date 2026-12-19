import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_info.dart';
import '../models/rates_config.dart';
import '../models/saved_quote.dart';
import '../services/app_preferences.dart';
import '../services/app_updater_service.dart';
import '../services/barcode_relay_service.dart';
import '../services/device_bridge.dart';
import '../services/local_data_repository.dart';
import '../services/rate_sync_service.dart';
import '../services/td_commission_service.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/rates_diff_sheet.dart';
import 'barcode_relay_screen.dart';
import 'pli_rpli_screen.dart';
import 'rate_manager_screen.dart';
import 'scheme_comparison_screen.dart';
import 'small_savings_screen.dart';
import 'td_commission_bill_screen.dart';

class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({
    super.key,
    required this.rateSyncService,
    required this.ratesConfig,
    required this.onRatesUpdated,
    required this.isDarkMode,
    required this.onToggleTheme,
    this.themeMode = ThemeMode.light,
    this.onThemeModeChanged,
    this.appPreferences,
    this.repository,
    this.appUpdaterService,
    this.availableUpdate,
    this.onUpdateAvailable,
  });

  final RateSyncService rateSyncService;
  final RatesConfig ratesConfig;
  final ValueChanged<RatesConfig> onRatesUpdated;
  final bool isDarkMode;
  final VoidCallback onToggleTheme;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;
  final AppPreferences? appPreferences;
  final LocalDataRepository? repository;
  final AppUpdaterService? appUpdaterService;
  final AppReleaseInfo? availableUpdate;
  final ValueChanged<AppReleaseInfo?>? onUpdateAvailable;

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  bool _isRefreshingRates = false;

  AppUpdaterService get _updater =>
      widget.appUpdaterService ??
      AppUpdaterService(prefs: widget.rateSyncService.prefs);

  AppPreferences get _appPrefs =>
      widget.appPreferences ??
      AppPreferences(prefs: widget.rateSyncService.prefs);

  void _pushScreen(BuildContext context, Widget page) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      CupertinoPageRoute<void>(builder: (_) => page),
    );
  }

  void _openSmallSavings(
    BuildContext context,
    SmallSavingsScheme scheme, {
    int? initialTdYears,
    String? initialAmount,
    bool? initialIsMonthly,
  }) {
    final office = TdCommissionService(prefs: widget.rateSyncService.prefs)
        .loadOfficeProfile();
    _pushScreen(
      context,
      SmallSavingsScreen(
        ratesConfig: widget.ratesConfig,
        initialScheme: scheme,
        initialTdYears: initialTdYears,
        initialAmount: initialAmount,
        initialIsMonthly: initialIsMonthly,
        initialIsOdia: _appPrefs.defaultIsOdia,
        officeFooter: AppInfo.formatSlipFooter(
          boName: office.boName,
          soName: office.soName,
        ),
        repository: widget.repository,
      ),
    );
  }

  void _openPlanFinder(BuildContext context) {
    _pushScreen(
      context,
      SchemeComparisonScreen(
        ratesConfig: widget.ratesConfig,
        initialIsOdia: _appPrefs.defaultIsOdia,
      ),
    );
  }

  void _openPliRpli(
    BuildContext context, {
    String filter = 'ALL',
    SavedQuote? savedQuote,
  }) {
    final office = TdCommissionService(prefs: widget.rateSyncService.prefs)
        .loadOfficeProfile();
    _pushScreen(
      context,
      PliRpliScreen(
        ratesConfig: widget.ratesConfig,
        initialCategoryFilter: filter,
        initialIsOdia: _appPrefs.defaultIsOdia,
        officeFooter: AppInfo.formatSlipFooter(
          boName: office.boName,
          soName: office.soName,
        ),
        repository: widget.repository,
        savedQuote: savedQuote,
      ),
    );
  }

  void _openRateManager(BuildContext context) {
    _pushScreen(
      context,
      RateManagerScreen(
        rateSyncService: widget.rateSyncService,
        appUpdaterService: _updater,
        appPreferences: _appPrefs,
        repository: widget.repository,
        initialRates: widget.ratesConfig,
        onRatesUpdated: widget.onRatesUpdated,
        onUpdateAvailable: widget.onUpdateAvailable,
        themeMode: widget.themeMode,
        onThemeModeChanged: widget.onThemeModeChanged,
      ),
    );
  }

  void _openTdCommissionBill(BuildContext context) {
    _pushScreen(
      context,
      TdCommissionBillScreen(
        service: TdCommissionService(
          prefs: widget.rateSyncService.prefs,
          repository: widget.repository,
        ),
        tdIncentiveRules: widget.ratesConfig.tdIncentiveRules,
      ),
    );
  }

  void _openBarcodeRelay(BuildContext context) {
    _pushScreen(
      context,
      BarcodeRelayScreen(
        relayService: BarcodeRelayService(
          prefs: widget.rateSyncService.prefs,
          repository: widget.repository,
        ),
        startWithFrontCamera: _appPrefs.defaultUseFrontCamera,
      ),
    );
  }

  String _compactQuarterLabel(String raw) {
    final idx = raw.indexOf('(');
    if (idx > 0) {
      return raw.substring(0, idx).trim();
    }
    return raw.trim();
  }

  Future<void> _refreshRatesNow() async {
    if (_isRefreshingRates) return;
    HapticFeedback.selectionClick();
    setState(() => _isRefreshingRates = true);
    try {
      final synced = await widget.rateSyncService.syncFromGithub();
      widget.onRatesUpdated(synced);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Rates refreshed (${synced.quarterLabel})'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Could not refresh rates: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _isRefreshingRates = false);
    }
  }

  Future<void> _importRatesFromSheet() async {
    try {
      final raw = await DeviceBridge.pickJsonFile();
      if (raw == null || raw.trim().isEmpty) return;
      final candidate = widget.rateSyncService.parseImportCandidate(raw);
      if (!mounted) return;
      final apply = await showRatesDiffPreviewSheet(
        context,
        candidateResult: candidate,
      );
      if (!apply || !mounted) return;
      final applied = await widget.rateSyncService.applyCandidate(candidate.candidate);
      widget.onRatesUpdated(applied);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Imported rates (${applied.quarterLabel})'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Import failed: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showStatusDetailsSheet(BuildContext context) {
    HapticFeedback.selectionClick();
    final isModified = widget.rateSyncService.isLocallyModified();
    final lastSynced = widget.rateSyncService.getLastSyncedAt();
    final freshness = widget.rateSyncService.evaluateFreshness();
    final dotColor = _freshnessColor(freshness);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _freshnessTitle(freshness),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _StatusInfoRow(
                  label: 'Active Quarter',
                  value: widget.ratesConfig.quarterLabel,
                ),
                const SizedBox(height: 8),
                _StatusInfoRow(
                  label: 'Effective Dates',
                  value:
                      '${widget.ratesConfig.effectiveFrom} to ${widget.ratesConfig.effectiveTo}',
                ),
                const SizedBox(height: 8),
                _StatusInfoRow(
                  label: 'Source Circular',
                  value: isModified
                      ? 'Local Circular Override Active'
                      : widget.ratesConfig.sourceCircular,
                ),
                const SizedBox(height: 8),
                _StatusInfoRow(
                  label: 'Last Checked',
                  value: lastSynced == null
                      ? 'Bundled Offline Rates (${widget.ratesConfig.lastVerifiedDate})'
                      : DateFormat('dd MMM yyyy, hh:mm a').format(lastSynced),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _refreshRatesNow();
                  },
                  icon: const Icon(Icons.sync),
                  label: const Text('Sync Latest Rates (HTTPS)'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          widget.rateSyncService.exportActiveRates();
                        },
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: const Text('Export JSON'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _importRatesFromSheet();
                        },
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text('Import JSON'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _openRateManager(context);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: cs.onSurface,
                  ),
                  child: const Text('Open Rate Manager & Settings'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSavedQuotesSheet(BuildContext context) {
    final repo = widget.repository;
    if (repo == null) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final quotes = repo.loadSavedQuotes();
            final theme = Theme.of(ctx);
            final cs = theme.colorScheme;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Saved Quotes (Zero-PII)',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Reopen saved estimates using current rates — no personal customer data stored.',
                      style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    if (quotes.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          'No saved quotes yet. Tap "Save Quote" on any Small Savings or PLI/RPLI calculator.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 320),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: quotes.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final q = quotes[idx];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                q.nickname.isNotEmpty ? q.nickname : q.title,
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                '${q.title} • ${q.payDisplay} → ${q.getDisplay}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: IconButton(
                                icon: Icon(Icons.delete_outline, color: cs.error),
                                onPressed: () async {
                                  await repo.deleteQuote(q.id);
                                  setSheetState(() {});
                                },
                              ),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                if (q.kind == 'pli_rpli') {
                                  _openPliRpli(context, savedQuote: q);
                                } else {
                                  final scheme = SmallSavingsScheme.values.firstWhere(
                                    (s) => s.name == q.schemeKey,
                                    orElse: () => SmallSavingsScheme.rd,
                                  );
                                  _openSmallSavings(
                                    context,
                                    scheme,
                                    initialTdYears: (q.params['tdYears'] as num?)?.toInt(),
                                    initialAmount: q.params['amount']?.toString(),
                                    initialIsMonthly: q.params['isMonthly'] as bool?,
                                  );
                                }
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  static Color _freshnessColor(RateFreshnessStatus status) => switch (status) {
        RateFreshnessStatus.fresh => const Color(0xFF22C55E),
        RateFreshnessStatus.expiringSoon => const Color(0xFFF59E0B),
        RateFreshnessStatus.overdue => const Color(0xFFF59E0B),
        RateFreshnessStatus.corrupt => const Color(0xFFEF4444),
      };

  static String _freshnessTitle(RateFreshnessStatus status) => switch (status) {
        RateFreshnessStatus.fresh => 'Offline Rate Status • Up to Date',
        RateFreshnessStatus.expiringSoon => 'Quarter Ending Soon • Verify Rates',
        RateFreshnessStatus.overdue => 'Rate Refresh Due • New Quarter',
        RateFreshnessStatus.corrupt => 'Rate Storage Issue • Restore Needed',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = widget.ratesConfig.smallSavings;
    final shortQuarter = _compactQuarterLabel(widget.ratesConfig.quarterLabel);
    final freshness = widget.rateSyncService.evaluateFreshness();
    final needsQuarterlyRefresh =
        widget.rateSyncService.needsQuarterlyRefresh();
    final availableUpdate = widget.availableUpdate;
    final showSettingsBadge = availableUpdate != null ||
        freshness == RateFreshnessStatus.expiringSoon ||
        freshness == RateFreshnessStatus.overdue ||
        freshness == RateFreshnessStatus.corrupt;
    final savedQuotesCount = widget.repository?.loadSavedQuotes().length ?? 0;

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverAppBar(
            pinned: true,
            toolbarHeight: 62,
            backgroundColor: theme.scaffoldBackgroundColor,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 16,
            title: Text(
              AppInfo.appName,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4,
              ),
            ),
            actions: [
              _CircleHeaderButton(
                tooltip: widget.isDarkMode
                    ? 'Switch to Light Mode'
                    : 'Switch to Dark Mode',
                icon: widget.isDarkMode
                    ? Icons.light_mode_rounded
                    : Icons.dark_mode_rounded,
                onPressed: () {
                  HapticFeedback.selectionClick();
                  widget.onToggleTheme();
                },
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: _CircleHeaderButton(
                  tooltip: 'Rate Manager & Sync',
                  icon: Icons.settings_outlined,
                  showBadge: showSettingsBadge,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    _openRateManager(context);
                  },
                ),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
            sliver: SliverList.list(
              children: [
                Row(
                  children: [
                    _CompactStatusPill(
                      label: '$shortQuarter • Offline',
                      dotColor: _freshnessColor(freshness),
                      onTap: () => _showStatusDetailsSheet(context),
                    ),
                    const Spacer(),
                    if (widget.repository != null)
                      TextButton.icon(
                        onPressed: () => _showSavedQuotesSheet(context),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.bookmark_outline, size: 17),
                        label: Text(
                          savedQuotesCount > 0 ? 'Quotes ($savedQuotesCount)' : 'Quotes',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (needsQuarterlyRefresh) ...[
                  _QuarterlyReminderBanner(
                    isRefreshing: _isRefreshingRates,
                    onRefreshNow: _refreshRatesNow,
                  ),
                  const SizedBox(height: 10),
                ],
                if (availableUpdate != null) ...[
                  _AppUpdateBanner(
                    release: availableUpdate,
                    onUpdateNow: () {
                      HapticFeedback.selectionClick();
                      AppUpdateDownloadDialog.show(
                        context,
                        updaterService: _updater,
                        release: availableUpdate,
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                // Section: Customer Tools
                const _SectionHeading(label: 'CUSTOMER TOOLS'),
                const SizedBox(height: 8),
                _DashboardTile(
                  icon: Icons.savings_outlined,
                  title: 'Small Savings Calculators',
                  subtitle:
                      'RD, SSA, TD (1/2/3/5-Yr), MIS, SCSS, PPF, NSC, KVP & SB',
                  accentColor: cs.primary,
                  onTap: () => _openSmallSavings(context, SmallSavingsScheme.rd),
                  quickChips: SmallSavingsScheme.values
                      .map(
                        (scheme) => _CompactPillChip(
                          label: scheme.shortLabel,
                          onTap: () => _openSmallSavings(context, scheme),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                _DashboardTile(
                  icon: Icons.compare_arrows_rounded,
                  title: 'Plan Finder & Compare',
                  subtitle:
                      'Budget RD vs Auto-Matched RPLI/PLI & Lump Sum Compare',
                  accentColor: const Color(0xFF0F766E),
                  onTap: () => _openPlanFinder(context),
                ),
                const SizedBox(height: 10),
                _DashboardTile(
                  icon: Icons.verified_user_outlined,
                  title: 'PLI & RPLI Insurance Calculator',
                  subtitle:
                      'Santosh, Suraksha, Sumangal, Yugal Suraksha & Gram Plans',
                  accentColor: const Color(0xFFB45309),
                  onTap: () => _openPliRpli(context),
                  quickChips: [
                    _CompactPillChip(
                      label: 'PLI Plans (Govt)',
                      onTap: () => _openPliRpli(context, filter: 'PLI'),
                    ),
                    _CompactPillChip(
                      label: 'RPLI Plans (Rural)',
                      onTap: () => _openPliRpli(context, filter: 'RPLI'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Section: Office Utilities (compact 2-column row)
                const _SectionHeading(label: 'OFFICE UTILITIES'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _CompactUtilityCard(
                        icon: Icons.receipt_long_outlined,
                        title: 'TD Commission Bill',
                        subtitle: 'Monthly Claim & PDF',
                        accentColor: const Color(0xFF1D4ED8),
                        onTap: () => _openTdCommissionBill(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _CompactUtilityCard(
                        icon: Icons.qr_code_2_rounded,
                        title: 'Barcode Relay',
                        subtitle: 'Scan & Show Batch',
                        accentColor: cs.primary,
                        onTap: () => _openBarcodeRelay(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Quick Rate Reference — balanced 4 x 3 tappable grid
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Quick Rate Reference ($shortQuarter)',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              'Tap to open',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        GridView.count(
                          crossAxisCount: 4,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1.55,
                          children: [
                            _RateGridChip(
                              label: 'SB',
                              rate: '${s.sbRate}%',
                              onTap: () => _openSmallSavings(context, SmallSavingsScheme.sb),
                            ),
                            _RateGridChip(
                              label: '5-Yr RD',
                              rate: '${s.rdRate}%',
                              onTap: () => _openSmallSavings(context, SmallSavingsScheme.rd),
                            ),
                            _RateGridChip(
                              label: 'SSA',
                              rate: '${s.ssaRate}%',
                              onTap: () => _openSmallSavings(context, SmallSavingsScheme.ssa),
                            ),
                            _RateGridChip(
                              label: 'SCSS',
                              rate: '${s.scssRate}%',
                              onTap: () => _openSmallSavings(context, SmallSavingsScheme.scss),
                            ),
                            _RateGridChip(
                              label: 'MIS',
                              rate: '${s.misRate}%',
                              onTap: () => _openSmallSavings(context, SmallSavingsScheme.mis),
                            ),
                            _RateGridChip(
                              label: 'NSC',
                              rate: '${s.nscRate}%',
                              onTap: () => _openSmallSavings(context, SmallSavingsScheme.nsc),
                            ),
                            _RateGridChip(
                              label: 'PPF',
                              rate: '${s.ppfRate}%',
                              onTap: () => _openSmallSavings(context, SmallSavingsScheme.ppf),
                            ),
                            _RateGridChip(
                              label: 'KVP',
                              rate: '${s.kvpRate}%/${s.kvpDoublingMonths}m',
                              onTap: () => _openSmallSavings(context, SmallSavingsScheme.kvp),
                            ),
                            _RateGridChip(
                              label: '1Y TD',
                              rate: '${s.td1Yr}%',
                              onTap: () => _openSmallSavings(
                                context,
                                SmallSavingsScheme.td,
                                initialTdYears: 1,
                              ),
                            ),
                            _RateGridChip(
                              label: '2Y TD',
                              rate: '${s.td2Yr}%',
                              onTap: () => _openSmallSavings(
                                context,
                                SmallSavingsScheme.td,
                                initialTdYears: 2,
                              ),
                            ),
                            _RateGridChip(
                              label: '3Y TD',
                              rate: '${s.td3Yr}%',
                              onTap: () => _openSmallSavings(
                                context,
                                SmallSavingsScheme.td,
                                initialTdYears: 3,
                              ),
                            ),
                            _RateGridChip(
                              label: '5Y TD',
                              rate: '${s.td5Yr}%',
                              onTap: () => _openSmallSavings(
                                context,
                                SmallSavingsScheme.td,
                                initialTdYears: 5,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      Text(
                        AppInfo.creditLine1,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppInfo.creditLine2,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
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

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      style: theme.textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 0.9,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _CompactUtilityCard extends StatelessWidget {
  const _CompactUtilityCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: accentColor, size: 21),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontSize: 11.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleHeaderButton extends StatelessWidget {
  const _CircleHeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.showBadge = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: cs.surface,
            shape: CircleBorder(
              side: BorderSide(color: cs.outlineVariant, width: 1),
            ),
            child: InkWell(
              onTap: onPressed,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(icon, size: 20, color: cs.onSurface),
              ),
            ),
          ),
          if (showBadge)
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B),
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.surface, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactStatusPill extends StatelessWidget {
  const _CompactStatusPill({
    required this.label,
    required this.dotColor,
    required this.onTap,
  });

  final String label;
  final Color dotColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: cs.surface,
      shape: StadiumBorder(
        side: BorderSide(color: cs.outlineVariant, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuarterlyReminderBanner extends StatelessWidget {
  const _QuarterlyReminderBanner({
    required this.isRefreshing,
    required this.onRefreshNow,
  });

  final bool isRefreshing;
  final VoidCallback onRefreshNow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF2A1D06) : const Color(0xFFFFFBEB);
    final border = isDark ? const Color(0xFF92400E) : const Color(0xFFF59E0B);
    final fg = isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: fg, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'New Quarter Started! Please refresh interest rates to avoid calculation mistakes.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: isRefreshing ? null : onRefreshNow,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD97706),
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: isRefreshing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.sync, size: 16),
                  label: Text(isRefreshing ? 'Refreshing...' : 'Refresh Now'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AppUpdateBanner extends StatelessWidget {
  const _AppUpdateBanner({
    required this.release,
    required this.onUpdateNow,
  });

  final AppReleaseInfo release;
  final VoidCallback onUpdateNow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.45), width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.system_update_rounded, color: cs.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Update Available (v${release.version})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'Tap Update Now to install directly',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: onUpdateNow,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Update Now'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusInfoRow extends StatelessWidget {
  const _StatusInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 115,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _DashboardTile extends StatelessWidget {
  const _DashboardTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.onTap,
    this.quickChips = const [],
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final VoidCallback onTap;
  final List<Widget> quickChips;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: accentColor, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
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
                  Icon(
                    Icons.chevron_right_rounded,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
              if (quickChips.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: quickChips,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactPillChip extends StatelessWidget {
  const _CompactPillChip({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
      shape: StadiumBorder(
        side: BorderSide(color: cs.outlineVariant, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _RateGridChip extends StatelessWidget {
  const _RateGridChip({
    required this.label,
    required this.rate,
    required this.onTap,
  });

  final String label;
  final String rate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cs.outlineVariant, width: 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    fontSize: 10.5,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  rate,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: cs.onSurface,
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
