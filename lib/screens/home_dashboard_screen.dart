import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_info.dart';
import '../models/rates_config.dart';
import '../services/app_updater_service.dart';
import '../services/barcode_relay_service.dart';
import '../services/rate_sync_service.dart';
import '../services/td_commission_service.dart';
import '../widgets/app_update_dialog.dart';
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
    this.appUpdaterService,
    this.availableUpdate,
    this.onUpdateAvailable,
  });

  final RateSyncService rateSyncService;
  final RatesConfig ratesConfig;
  final ValueChanged<RatesConfig> onRatesUpdated;
  final bool isDarkMode;
  final VoidCallback onToggleTheme;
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

  void _pushScreen(BuildContext context, Widget page) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      CupertinoPageRoute<void>(builder: (_) => page),
    );
  }

  void _openSmallSavings(BuildContext context, SmallSavingsScheme scheme) {
    _pushScreen(
      context,
      SmallSavingsScreen(
        ratesConfig: widget.ratesConfig,
        initialScheme: scheme,
      ),
    );
  }

  void _openPlanFinder(BuildContext context) {
    _pushScreen(
      context,
      SchemeComparisonScreen(ratesConfig: widget.ratesConfig),
    );
  }

  void _openPliRpli(BuildContext context, {String filter = 'ALL'}) {
    _pushScreen(
      context,
      PliRpliScreen(
        ratesConfig: widget.ratesConfig,
        initialCategoryFilter: filter,
      ),
    );
  }

  void _openRateManager(BuildContext context) {
    _pushScreen(
      context,
      RateManagerScreen(
        rateSyncService: widget.rateSyncService,
        appUpdaterService: _updater,
        initialRates: widget.ratesConfig,
        onRatesUpdated: widget.onRatesUpdated,
        onUpdateAvailable: widget.onUpdateAvailable,
      ),
    );
  }

  void _openTdCommissionBill(BuildContext context) {
    _pushScreen(
      context,
      TdCommissionBillScreen(
        service: TdCommissionService(prefs: widget.rateSyncService.prefs),
      ),
    );
  }

  void _openBarcodeRelay(BuildContext context) {
    _pushScreen(
      context,
      BarcodeRelayScreen(
        relayService: BarcodeRelayService(prefs: widget.rateSyncService.prefs),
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

  void _showStatusDetailsSheet(BuildContext context) {
    HapticFeedback.selectionClick();
    final isModified = widget.rateSyncService.isLocallyModified();
    final lastSynced = widget.rateSyncService.getLastSyncedAt();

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
                      decoration: const BoxDecoration(
                        color: Color(0xFF16A34A),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Offline Rate Status',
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
                  label: 'Last Verified',
                  value: widget.ratesConfig.lastVerifiedDate,
                ),
                const SizedBox(height: 8),
                _StatusInfoRow(
                  label: 'Source',
                  value: isModified
                      ? 'Local Circular Override Active'
                      : 'Official Stored Rates',
                ),
                const SizedBox(height: 8),
                _StatusInfoRow(
                  label: 'Last Online Check',
                  value: lastSynced == null
                      ? 'Bundled Offline Rates'
                      : DateFormat('dd MMM yyyy, hh:mm a').format(lastSynced),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _refreshRatesNow();
                  },
                  icon: const Icon(Icons.sync),
                  label: const Text('Refresh Rates'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _openRateManager(context);
                  },
                  style: OutlinedButton.styleFrom(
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = widget.ratesConfig.smallSavings;
    final shortQuarter = _compactQuarterLabel(widget.ratesConfig.quarterLabel);
    final needsQuarterlyRefresh =
        widget.rateSyncService.needsQuarterlyRefresh();
    final availableUpdate = widget.availableUpdate;

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverAppBar(
            pinned: true,
            toolbarHeight: 64,
            backgroundColor: theme.scaffoldBackgroundColor,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 16,
            title: Text(
              'BPM Companion',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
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
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    _openRateManager(context);
                  },
                ),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
            sliver: SliverList.list(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: _CompactStatusPill(
                    label: '$shortQuarter • Offline',
                    onTap: () => _showStatusDetailsSheet(context),
                  ),
                ),
                const SizedBox(height: 14),
                if (needsQuarterlyRefresh) ...[
                  _QuarterlyReminderBanner(
                    isRefreshing: _isRefreshingRates,
                    onRefreshNow: _refreshRatesNow,
                  ),
                  const SizedBox(height: 12),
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
                  const SizedBox(height: 12),
                ],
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
                const SizedBox(height: 12),
                _DashboardTile(
                  icon: Icons.compare_arrows_rounded,
                  title: 'Plan Finder & Compare',
                  subtitle:
                      'Monthly Budget RD vs Auto-Matched RPLI & Lump Sum Compare',
                  accentColor: const Color(0xFF0F766E),
                  onTap: () => _openPlanFinder(context),
                ),
                const SizedBox(height: 12),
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
                const SizedBox(height: 12),
                _DashboardTile(
                  icon: Icons.receipt_long_outlined,
                  title: 'TD Commission Bill',
                  subtitle: 'Monthly BPM Incentive Claim & PDF',
                  accentColor: const Color(0xFF1D4ED8),
                  onTap: () => _openTdCommissionBill(context),
                ),
                const SizedBox(height: 12),
                _DashboardTile(
                  icon: Icons.qr_code_2_rounded,
                  title: 'Barcode Relay',
                  subtitle:
                      'Batch Scan & Show Clear Barcodes for Office Device',
                  accentColor: cs.primary,
                  onTap: () => _openBarcodeRelay(context),
                ),
                const SizedBox(height: 12),
                _DashboardTile(
                  icon: Icons.tune_rounded,
                  title: 'Rate Manager & Settings',
                  subtitle:
                      'Edit rates offline, sync from GitHub, or check app updates',
                  accentColor: const Color(0xFF475569),
                  onTap: () => _openRateManager(context),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Quick Rate Reference ($shortQuarter)',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _RatePill('SB', '${s.sbRate}%'),
                            _RatePill('5-Yr RD', '${s.rdRate}%'),
                            _RatePill('SSA', '${s.ssaRate}%'),
                            _RatePill('SCSS', '${s.scssRate}%'),
                            _RatePill('MIS', '${s.misRate}%'),
                            _RatePill('NSC', '${s.nscRate}%'),
                            _RatePill('PPF', '${s.ppfRate}%'),
                            _RatePill(
                              'KVP',
                              '${s.kvpRate}% (${s.kvpDoublingMonths}m)',
                            ),
                            _RatePill('1Y TD', '${s.td1Yr}%'),
                            _RatePill('5Y TD', '${s.td5Yr}%'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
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

class _CircleHeaderButton extends StatelessWidget {
  const _CircleHeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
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
    );
  }
}

class _CompactStatusPill extends StatelessWidget {
  const _CompactStatusPill({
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
                decoration: const BoxDecoration(
                  color: Color(0xFF22C55E),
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
          width: 125,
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
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, color: accentColor, size: 23),
                  ),
                  const SizedBox(width: 14),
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
                const SizedBox(height: 12),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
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
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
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

class _RatePill extends StatelessWidget {
  const _RatePill(this.label, this.rate);
  final String label;
  final String rate;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant, width: 1),
      ),
      child: Text(
        '$label: $rate',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
