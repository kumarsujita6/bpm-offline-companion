import 'dart:async';

import 'theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/rates_config.dart';
import 'screens/home_dashboard_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/app_preferences.dart';
import 'services/app_updater_service.dart';
import 'services/local_data_repository.dart';
import 'services/rate_sync_service.dart';
import 'services/td_commission_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );

  final prefs = await SharedPreferences.getInstance();
  final appPrefs = AppPreferences(prefs: prefs);
  await appPrefs.ensureMigrated();

  final syncService = RateSyncService(prefs: prefs);
  final initialRates = await syncService.initialize();

  LocalDataRepository? repository;
  try {
    repository = await LocalDataRepository.openDefault(prefs);
    await repository.recordRateSnapshot(initialRates);
  } catch (_) {
    // Fallback cleanly to SharedPreferences if documents directory is unavailable.
  }

  final updaterService = AppUpdaterService(prefs: prefs);

  runApp(
    BpmOfflineCompanionApp(
      rateSyncService: syncService,
      appUpdaterService: updaterService,
      appPreferences: appPrefs,
      repository: repository,
      initialRates: initialRates,
      enableOnboarding: true,
    ),
  );
}

class BpmOfflineCompanionApp extends StatefulWidget {
  const BpmOfflineCompanionApp({
    super.key,
    required this.rateSyncService,
    required this.initialRates,
    this.appUpdaterService,
    this.appPreferences,
    this.repository,
    this.enableAutoSyncOnStartup = true,
    this.enableAutoUpdateCheckOnStartup = true,
    this.enableOnboarding = false,
  });

  final RateSyncService rateSyncService;
  final RatesConfig initialRates;
  final AppUpdaterService? appUpdaterService;
  final AppPreferences? appPreferences;
  final LocalDataRepository? repository;
  final bool enableAutoSyncOnStartup;
  final bool enableAutoUpdateCheckOnStartup;
  final bool enableOnboarding;

  @override
  State<BpmOfflineCompanionApp> createState() => _BpmOfflineCompanionAppState();
}

class _BpmOfflineCompanionAppState extends State<BpmOfflineCompanionApp> {
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  late final AppPreferences _appPrefs =
      widget.appPreferences ?? AppPreferences(prefs: widget.rateSyncService.prefs);
  late final AppUpdaterService _updaterService =
      widget.appUpdaterService ?? AppUpdaterService(prefs: widget.rateSyncService.prefs);
  late RatesConfig _rates = widget.initialRates;
  AppReleaseInfo? _availableUpdate;
  late ThemeMode _themeMode = _appPrefs.themeMode;
  late bool _needsOnboarding =
      widget.enableOnboarding && !_appPrefs.isOnboardingComplete;

  @override
  void initState() {
    super.initState();
    if (widget.enableAutoSyncOnStartup) {
      unawaited(_runSilentStartupSync());
    }
    if (widget.enableAutoUpdateCheckOnStartup) {
      unawaited(_runSilentUpdateCheck());
    }
  }

  Future<void> _runSilentStartupSync() async {
    final updated = await widget.rateSyncService.tryAutoSyncOnStartup();
    if (updated == null || !mounted) return;
    if (widget.repository != null) {
      unawaited(widget.repository!.recordRateSnapshot(updated));
    }
    setState(() => _rates = updated);
    _scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text('Updated rates synced (${updated.quarterLabel})'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _runSilentUpdateCheck() async {
    final release = await _updaterService.tryCheckForUpdateOnStartup();
    if (release == null || !mounted) return;
    setState(() => _availableUpdate = release);
  }

  void _handleThemeModeChanged(ThemeMode next) {
    unawaited(_appPrefs.setThemeMode(next));
    setState(() => _themeMode = next);
  }

  void _toggleLightDark() {
    final brightness = MediaQuery.platformBrightnessOf(context);
    final isCurrentlyDark = _themeMode == ThemeMode.dark ||
        (_themeMode == ThemeMode.system && brightness == Brightness.dark);
    _handleThemeModeChanged(isCurrentlyDark ? ThemeMode.light : ThemeMode.dark);
  }

  void _handleRatesUpdated(RatesConfig next) {
    if (widget.repository != null) {
      unawaited(widget.repository!.recordRateSnapshot(next));
    }
    setState(() => _rates = next);
  }

  ThemeData _buildTheme(Brightness brightness) => AppTheme.build(brightness);

  @override
  Widget build(BuildContext context) {
    final brightness = MediaQuery.platformBrightnessOf(context);
    final isDarkActive = _themeMode == ThemeMode.dark ||
        (_themeMode == ThemeMode.system && brightness == Brightness.dark);

    return MaterialApp(
      title: 'Post Office Companion',
      scaffoldMessengerKey: _scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: _needsOnboarding
          ? OnboardingScreen(
              appPrefs: _appPrefs,
              tdService: TdCommissionService(
                prefs: widget.rateSyncService.prefs,
                repository: widget.repository,
              ),
              onCompleted: () => setState(() => _needsOnboarding = false),
            )
          : HomeDashboardScreen(
              rateSyncService: widget.rateSyncService,
              appUpdaterService: _updaterService,
              appPreferences: _appPrefs,
              repository: widget.repository,
              ratesConfig: _rates,
              availableUpdate: _availableUpdate,
              onRatesUpdated: _handleRatesUpdated,
              onUpdateAvailable: (rel) => setState(() => _availableUpdate = rel),
              themeMode: _themeMode,
              isDarkMode: isDarkActive,
              onToggleTheme: _toggleLightDark,
              onThemeModeChanged: _handleThemeModeChanged,
            ),
    );
  }
}
