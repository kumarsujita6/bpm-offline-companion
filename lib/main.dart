import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/rates_config.dart';
import 'screens/home_dashboard_screen.dart';
import 'services/app_updater_service.dart';
import 'services/rate_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final syncService = RateSyncService(prefs: prefs);
  final initialRates = await syncService.initialize();
  final updaterService = AppUpdaterService(prefs: prefs);

  runApp(
    BpmOfflineCompanionApp(
      rateSyncService: syncService,
      appUpdaterService: updaterService,
      initialRates: initialRates,
    ),
  );
}

class BpmOfflineCompanionApp extends StatefulWidget {
  const BpmOfflineCompanionApp({
    super.key,
    required this.rateSyncService,
    required this.initialRates,
    this.appUpdaterService,
    this.enableAutoSyncOnStartup = true,
    this.enableAutoUpdateCheckOnStartup = true,
  });

  final RateSyncService rateSyncService;
  final RatesConfig initialRates;
  final AppUpdaterService? appUpdaterService;
  final bool enableAutoSyncOnStartup;
  final bool enableAutoUpdateCheckOnStartup;

  @override
  State<BpmOfflineCompanionApp> createState() => _BpmOfflineCompanionAppState();
}

class _BpmOfflineCompanionAppState extends State<BpmOfflineCompanionApp> {
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  late final AppUpdaterService _updaterService =
      widget.appUpdaterService ?? AppUpdaterService(prefs: widget.rateSyncService.prefs);
  late RatesConfig _rates = widget.initialRates;
  AppReleaseInfo? _availableUpdate;
  bool _isDarkMode = false;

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

  ThemeData _buildTheme(Brightness brightness) {
    const indiaPostCrimson = Color(0xFFC62828);
    const darkCrimson = Color(0xFFE53935);
    const indiaPostAmber = Color(0xFFD97706);

    final isLight = brightness == Brightness.light;
    final scaffoldBg =
        isLight ? const Color(0xFFF5F6F8) : const Color(0xFF000000);
    final cardBg =
        isLight ? const Color(0xFFFFFFFF) : const Color(0xFF141416);
    final borderCol =
        isLight ? const Color(0xFFE8EAED) : const Color(0xFF262629);
    final onSurface =
        isLight ? const Color(0xFF111315) : const Color(0xFFF5F5F7);
    final onSurfaceVariant =
        isLight ? const Color(0xFF5F6368) : const Color(0xFF9E9EA8);

    final baseScheme = ColorScheme.fromSeed(
      seedColor: indiaPostCrimson,
      secondary: indiaPostAmber,
      brightness: brightness,
    );

    final scheme = isLight
        ? baseScheme.copyWith(
            primary: indiaPostCrimson,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFFFEBEE),
            onPrimaryContainer: const Color(0xFF7F1D1D),
            secondary: const Color(0xFFB45309),
            secondaryContainer: const Color(0xFFFEF3C7),
            onSecondaryContainer: const Color(0xFF451A03),
            surface: cardBg,
            surfaceContainerLow: cardBg,
            surfaceContainer: const Color(0xFFF5F6F8),
            surfaceContainerHigh: const Color(0xFFEEEFF2),
            surfaceContainerHighest: const Color(0xFFE8EAED),
            outlineVariant: borderCol,
            onSurface: onSurface,
            onSurfaceVariant: onSurfaceVariant,
          )
        : baseScheme.copyWith(
            primary: darkCrimson,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFF3F1214),
            onPrimaryContainer: const Color(0xFFFFCDD2),
            secondary: const Color(0xFFF59E0B),
            secondaryContainer: const Color(0xFF3B2506),
            onSecondaryContainer: const Color(0xFFFDE68A),
            surface: cardBg,
            surfaceContainerLow: cardBg,
            surfaceContainer: const Color(0xFF1A1A1E),
            surfaceContainerHigh: const Color(0xFF1F1F24),
            surfaceContainerHighest: const Color(0xFF262629),
            outlineVariant: borderCol,
            onSurface: onSurface,
            onSurfaceVariant: onSurfaceVariant,
          );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: borderCol, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: borderCol, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dividerTheme: DividerThemeData(color: borderCol, thickness: 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BPM Offline Companion',
      scaffoldMessengerKey: _scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: HomeDashboardScreen(
        rateSyncService: widget.rateSyncService,
        appUpdaterService: _updaterService,
        ratesConfig: _rates,
        availableUpdate: _availableUpdate,
        onRatesUpdated: (next) => setState(() => _rates = next),
        onUpdateAvailable: (rel) => setState(() => _availableUpdate = rel),
        isDarkMode: _isDarkMode,
        onToggleTheme: () => setState(() => _isDarkMode = !_isDarkMode),
      ),
    );
  }
}
