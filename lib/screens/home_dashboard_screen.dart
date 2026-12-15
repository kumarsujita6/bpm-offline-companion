import 'package:material_ui/material_ui.dart';

import '../constants/app_info.dart';
import '../models/rates_config.dart';
import '../services/article_tracking_service.dart';
import '../services/barcode_relay_service.dart';
import '../services/rate_sync_service.dart';
import '../services/td_commission_service.dart';
import 'article_tracker_screen.dart';
import 'barcode_relay_screen.dart';
import 'pli_rpli_screen.dart';
import 'rate_manager_screen.dart';
import 'small_savings_screen.dart';
import 'td_commission_bill_screen.dart';

class HomeDashboardScreen extends StatelessWidget {
  const HomeDashboardScreen({
    super.key,
    required this.rateSyncService,
    required this.ratesConfig,
    required this.onRatesUpdated,
    required this.isDarkMode,
    required this.onToggleTheme,
  });

  final RateSyncService rateSyncService;
  final RatesConfig ratesConfig;
  final ValueChanged<RatesConfig> onRatesUpdated;
  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  void _openSmallSavings(BuildContext context, SmallSavingsScheme scheme) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SmallSavingsScreen(
          ratesConfig: ratesConfig,
          initialScheme: scheme,
        ),
      ),
    );
  }

  void _openPliRpli(BuildContext context, {String filter = 'ALL'}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PliRpliScreen(
          ratesConfig: ratesConfig,
          initialCategoryFilter: filter,
        ),
      ),
    );
  }

  void _openRateManager(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RateManagerScreen(
          rateSyncService: rateSyncService,
          initialRates: ratesConfig,
          onRatesUpdated: onRatesUpdated,
        ),
      ),
    );
  }

  void _openTdCommissionBill(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TdCommissionBillScreen(
          service: TdCommissionService(prefs: rateSyncService.prefs),
        ),
      ),
    );
  }

  void _openArticleTracker(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArticleTrackerScreen(
          trackingService: ArticleTrackingService(prefs: rateSyncService.prefs),
        ),
      ),
    );
  }

  void _openBarcodeRelay(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BarcodeRelayScreen(
          relayService: BarcodeRelayService(prefs: rateSyncService.prefs),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = ratesConfig.smallSavings;
    final isModified = rateSyncService.isLocallyModified();

    return Scaffold(
      appBar: AppBar(
        title: const Text('BPM Offline Companion'),
        actions: [
          IconButton(
            tooltip: isDarkMode ? 'Switch to High-Contrast Light' : 'Switch to Dark Mode',
            icon: Icon(isDarkMode ? Icons.light_mode : Icons.dark_mode),
            onPressed: onToggleTheme,
          ),
          IconButton(
            tooltip: 'Rate Manager & Sync',
            icon: const Icon(Icons.tune),
            onPressed: () => _openRateManager(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [cs.primary, cs.primary.withValues(alpha: 0.82)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.offline_pin, color: cs.onPrimary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '100% OFFLINE • INDIA POST GDS BPM',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: cs.onPrimary,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  ratesConfig.quarterLabel,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: cs.onPrimary,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Verified: ${ratesConfig.lastVerifiedDate} • ${isModified ? 'Local Circular Override Active' : 'Official Stored Rates'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onPrimary.withValues(alpha: 0.92),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _DashboardTile(
            icon: Icons.savings_outlined,
            title: 'Small Savings Calculators',
            subtitle: 'RD, SSA, TD (1/2/3/5-Yr), MIS, SCSS, PPF, NSC, KVP & SB',
            accentColor: cs.primary,
            onTap: () => _openSmallSavings(context, SmallSavingsScheme.rd),
            quickChips: SmallSavingsScheme.values
                .map(
                  (scheme) => ActionChip(
                    label: Text(scheme.shortLabel),
                    onPressed: () => _openSmallSavings(context, scheme),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          _DashboardTile(
            icon: Icons.verified_user_outlined,
            title: 'PLI & RPLI Insurance Calculator',
            subtitle: 'Santosh, Suraksha, Sumangal, Yugal Suraksha & Gram Plans',
            accentColor: Colors.amber.shade800,
            onTap: () => _openPliRpli(context),
            quickChips: [
              ActionChip(
                label: const Text('PLI Plans (Govt)'),
                onPressed: () => _openPliRpli(context, filter: 'PLI'),
              ),
              ActionChip(
                label: const Text('RPLI Plans (Rural)'),
                onPressed: () => _openPliRpli(context, filter: 'RPLI'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _DashboardTile(
            icon: Icons.receipt_long,
            title: 'TD Commission Bill',
            subtitle: 'Monthly BPM Incentive Claim & PDF',
            accentColor: Colors.teal.shade700,
            onTap: () => _openTdCommissionBill(context),
          ),
          const SizedBox(height: 14),
          _DashboardTile(
            icon: Icons.qr_code_scanner,
            title: 'Article Tracker',
            subtitle: 'Scan Barcode & Track Speed/Regd Post',
            accentColor: Colors.indigo.shade700,
            onTap: () => _openArticleTracker(context),
          ),
          const SizedBox(height: 14),
          _DashboardTile(
            icon: Icons.qr_code_2,
            title: 'Barcode Relay',
            subtitle: 'Batch Scan & Show Clear Barcodes for Office Device',
            accentColor: Colors.deepOrange.shade700,
            onTap: () => _openBarcodeRelay(context),
          ),
          const SizedBox(height: 14),
          _DashboardTile(
            icon: Icons.tune,
            title: 'Rate Manager & GitHub Sync',
            subtitle: 'Edit rates offline on new circulars, sync from GitHub, or reset defaults',
            accentColor: cs.secondary,
            onTap: () => _openRateManager(context),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quick Rate Reference (${ratesConfig.quarterLabel})',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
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
                      _RatePill('KVP', '${s.kvpRate}% (${s.kvpDoublingMonths}m)'),
                      _RatePill('1Y TD', '${s.td1Yr}%'),
                      _RatePill('5Y TD', '${s.td5Yr}%'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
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
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: accentColor.withValues(alpha: 0.14),
                    child: Icon(icon, color: accentColor, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(subtitle, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              if (quickChips.isNotEmpty) ...[
                const SizedBox(height: 12),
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
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $rate',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}
