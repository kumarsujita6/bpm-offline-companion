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
import '../theme/app_theme.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/motion_ui/motion_ui.dart';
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
      AppPageRoute<void>(builder: (_) => page),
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

    showAppGlassSheet<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        return Column(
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
            const SizedBox(height: 18),
            AppActionButton(
              label: 'Sync Latest Rates (HTTPS)',
              icon: const Icon(Icons.sync),
              onPressed: () {
                Navigator.of(ctx).pop();
                _refreshRatesNow();
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: AppActionButton(
                    label: 'Export JSON',
                    isPrimary: false,
                    icon: const Icon(Icons.upload_file_outlined),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      widget.rateSyncService.exportActiveRates();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppActionButton(
                    label: 'Import JSON',
                    isPrimary: false,
                    icon: const Icon(Icons.download_outlined),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _importRatesFromSheet();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _openRateManager(context);
              },
              style: TextButton.styleFrom(foregroundColor: cs.onSurface),
              child: const Text('Open Rate Manager & Settings'),
            ),
          ],
        );
      },
    );
  }

  void _showSavedQuotesSheet(BuildContext context) {
    final repo = widget.repository;
    if (repo == null) return;
    showAppGlassSheet<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final quotes = repo.loadSavedQuotes();
            final theme = Theme.of(ctx);
            final cs = theme.colorScheme;
            return Column(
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
                            style: AppTypography.tabular(theme.textTheme.bodySmall),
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
    final office = TdCommissionService(prefs: widget.rateSyncService.prefs)
        .loadOfficeProfile();
    final officeTag = [office.boName.trim(), office.soName.trim()]
        .where((e) => e.isNotEmpty)
        .join(' • ');
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkScaffold : AppColors.lightScaffold,
      body: AppAmbientBackdrop(
        child: BackdropGroup(
          child: SafeArea(
            bottom: false,
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
                  sliver: SliverList.list(
                    children: [
                      // Crisp Solid Identity Header Banner (never truncates title on 360dp)
                      MotionEnter(
                        offsetY: 10,
                        scaleFrom: 0.985,
                        child: AppGlassCard(
                          borderRadius: AppRadii.heroBorder,
                          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                          tintColor: isDark
                              ? AppColors.darkSurfaceCard
                              : AppColors.lightSurface,
                          borderColor: isDark
                              ? AppColors.darkBorder
                              : AppColors.lightBorder,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          isDark
                                              ? AppColors.crimsonPill
                                              : cs.primary,
                                          const Color(0xFF8E1616),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.markunread_mailbox_rounded,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        AppInfo.appName,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontSize: 18.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.35,
                                          height: 1.15,
                                        ),
                                        maxLines: 1,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  AppIconButton(
                                    tooltip: widget.isDarkMode
                                        ? 'Switch to Light Mode'
                                        : 'Switch to Dark Mode',
                                    icon: widget.isDarkMode
                                        ? Icons.light_mode_rounded
                                        : Icons.dark_mode_rounded,
                                    stateKey: widget.isDarkMode,
                                    size: 38,
                                    iconSize: 18,
                                    onPressed: widget.onToggleTheme,
                                  ),
                                  const SizedBox(width: 6),
                                  AppIconButton(
                                    tooltip: 'Rate Manager & Sync',
                                    icon: Icons.settings_outlined,
                                    showBadge: showSettingsBadge,
                                    size: 38,
                                    iconSize: 18,
                                    onPressed: () => _openRateManager(context),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                officeTag.isNotEmpty
                                    ? officeTag
                                    : 'Offline Postal Counter Utility',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: _CompactStatusPill(
                                      label: '$shortQuarter • Offline',
                                      dotColor: _freshnessColor(freshness),
                                      onTap: () => _showStatusDetailsSheet(context),
                                    ),
                                  ),
                                  if (widget.repository != null) ...[
                                    const SizedBox(width: 8),
                                    SpringPress(
                                      onTap: () => _showSavedQuotesSheet(context),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? AppColors.darkSurfaceElevated
                                              : AppColors.lightSurfaceElevated,
                                          borderRadius:
                                              BorderRadius.circular(AppRadii.pill),
                                          border: Border.all(
                                            color: isDark
                                                ? AppColors.darkChipBorder
                                                : AppColors.lightChipBorder,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.bookmark_outline,
                                              size: 15,
                                              color: isDark
                                                  ? AppColors.goldDark
                                                  : cs.primary,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              savedQuotesCount > 0
                                                  ? 'Quotes ($savedQuotesCount)'
                                                  : 'Quotes',
                                              style: AppTypography.tabular(
                                                theme.textTheme.labelMedium
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  color: isDark
                                                      ? AppColors.darkChipText
                                                      : AppColors.lightText,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (needsQuarterlyRefresh) ...[
                        MotionEnter(
                          delay: const Duration(milliseconds: 25),
                          offsetY: 10,
                          child: _QuarterlyReminderBanner(
                            isRefreshing: _isRefreshingRates,
                            onRefreshNow: _refreshRatesNow,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (availableUpdate != null) ...[
                        MotionEnter(
                          delay: const Duration(milliseconds: 30),
                          offsetY: 10,
                          child: _AppUpdateBanner(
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
                        ),
                        const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 4),
                      const AppSectionLabel('Customer Tools'),
                      const SizedBox(height: 8),
                      MotionEnter(
                        delay: const Duration(milliseconds: 35),
                        offsetY: 12,
                        child: _DashboardTile(
                          icon: Icons.savings_outlined,
                          title: 'Small Savings Calculators',
                          subtitle: 'Instant maturity & interest calculators',
                          accentColor: cs.primary,
                          onTap: () =>
                              _openSmallSavings(context, SmallSavingsScheme.rd),
                          quickChips: SmallSavingsScheme.values
                              .map(
                                (scheme) => AppChipPill(
                                  label: scheme.shortLabel,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 5,
                                  ),
                                  onTap: () => _openSmallSavings(context, scheme),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      MotionEnter(
                        delay: const Duration(milliseconds: 65),
                        offsetY: 12,
                        child: _DashboardTile(
                          icon: Icons.compare_arrows_rounded,
                          title: 'Plan Finder & Compare',
                          subtitle:
                              'Budget RD vs Auto-Matched RPLI/PLI & Lump Sum Compare',
                          accentColor:
                              isDark ? AppColors.tealBright : AppColors.teal,
                          onTap: () => _openPlanFinder(context),
                        ),
                      ),
                      const SizedBox(height: 10),
                      MotionEnter(
                        delay: const Duration(milliseconds: 95),
                        offsetY: 12,
                        child: _DashboardTile(
                          icon: Icons.verified_user_outlined,
                          title: 'PLI & RPLI Insurance Calculator',
                          subtitle:
                              'Santosh, Suraksha, Sumangal, Yugal Suraksha & Gram Plans',
                          accentColor: isDark
                              ? AppColors.goldDark
                              : AppColors.amberLight,
                          onTap: () => _openPliRpli(context),
                          quickChips: [
                            AppChipPill(
                              label: 'PLI Plans (Govt)',
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              onTap: () => _openPliRpli(context, filter: 'PLI'),
                            ),
                            AppChipPill(
                              label: 'RPLI Plans (Rural)',
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              onTap: () => _openPliRpli(context, filter: 'RPLI'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const AppSectionLabel('Office Utilities'),
                      const SizedBox(height: 8),
                      MotionEnter(
                        delay: const Duration(milliseconds: 125),
                        offsetY: 12,
                        child: Row(
                          children: [
                            Expanded(
                              child: _CompactUtilityCard(
                                icon: Icons.receipt_long_outlined,
                                title: 'TD Commission Bill',
                                subtitle: 'Monthly Claim & PDF',
                                accentColor: isDark
                                    ? AppColors.royalBlueBright
                                    : AppColors.royalBlue,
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
                      ),
                      const SizedBox(height: 16),
                      MotionEnter(
                        delay: const Duration(milliseconds: 155),
                        offsetY: 12,
                        child: AppGlassCard(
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
                                childAspectRatio: 1.52,
                                children: [
                                  _RateGridChip(
                                    label: 'SB',
                                    rate: '${s.sbRate}%',
                                    onTap: () => _openSmallSavings(
                                        context, SmallSavingsScheme.sb),
                                  ),
                                  _RateGridChip(
                                    label: '5-Yr RD',
                                    rate: '${s.rdRate}%',
                                    onTap: () => _openSmallSavings(
                                        context, SmallSavingsScheme.rd),
                                  ),
                                  _RateGridChip(
                                    label: 'SSA',
                                    rate: '${s.ssaRate}%',
                                    onTap: () => _openSmallSavings(
                                        context, SmallSavingsScheme.ssa),
                                  ),
                                  _RateGridChip(
                                    label: 'SCSS',
                                    rate: '${s.scssRate}%',
                                    onTap: () => _openSmallSavings(
                                        context, SmallSavingsScheme.scss),
                                  ),
                                  _RateGridChip(
                                    label: 'MIS',
                                    rate: '${s.misRate}%',
                                    onTap: () => _openSmallSavings(
                                        context, SmallSavingsScheme.mis),
                                  ),
                                  _RateGridChip(
                                    label: 'NSC',
                                    rate: '${s.nscRate}%',
                                    onTap: () => _openSmallSavings(
                                        context, SmallSavingsScheme.nsc),
                                  ),
                                  _RateGridChip(
                                    label: 'PPF',
                                    rate: '${s.ppfRate}%',
                                    onTap: () => _openSmallSavings(
                                        context, SmallSavingsScheme.ppf),
                                  ),
                                  _RateGridChip(
                                    label: 'KVP',
                                    rate: '${s.kvpRate}%/${s.kvpDoublingMonths}m',
                                    onTap: () => _openSmallSavings(
                                        context, SmallSavingsScheme.kvp),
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
                      const SizedBox(height: 18),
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
          ),
        ),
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
    return AppSpotlightTile(
      onTap: onTap,
      spotlightColor: accentColor,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accentColor.withValues(alpha: 0.25),
              ),
            ),
            child: Icon(icon, color: accentColor, size: 21),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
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
    final isDark = theme.brightness == Brightness.dark;
    return SpringPress(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.darkSurfaceElevated
              : AppColors.lightSurfaceElevated,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(
            color: isDark ? AppColors.darkChipBorder : AppColors.lightChipBorder,
          ),
        ),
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
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.tabular(
                  theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.darkChipText : AppColors.lightText,
                  ),
                ),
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
    final fg = isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);

    return AppGlassCard(
      padding: const EdgeInsets.all(14),
      tintColor: isDark ? const Color(0xFF231807) : const Color(0xFFFFFBEB),
      borderColor: AppColors.amberAccent.withValues(alpha: 0.55),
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
                AppActionButton(
                  label: isRefreshing ? 'Refreshing...' : 'Refresh Now',
                  minHeight: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  backgroundColor: const Color(0xFFD97706),
                  foregroundColor: Colors.white,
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
                  onPressed: isRefreshing ? null : onRefreshNow,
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

    return AppGlassCard(
      padding: const EdgeInsets.all(14),
      borderColor: cs.primary.withValues(alpha: 0.5),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.14),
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
          AppActionButton(
            label: 'Update Now',
            minHeight: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onPressed: onUpdateNow,
          ),
        ],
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
            style: AppTypography.tabular(
              theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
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

    return AppSpotlightTile(
      onTap: onTap,
      spotlightColor: accentColor,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.28),
                  ),
                ),
                child: Icon(icon, color: accentColor, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
    final isDark = theme.brightness == Brightness.dark;
    return SpringPress(
      onTap: onTap,
      pressedScale: 0.93,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.darkSurfaceElevated
              : AppColors.lightSurfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? AppColors.darkChipBorder : AppColors.lightChipBorder,
            width: 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isDark ? AppColors.darkPillInactiveText : cs.onSurfaceVariant,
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
                style: AppTypography.tabular(
                  theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
