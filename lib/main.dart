import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/rates_config.dart';
import 'screens/home_dashboard_screen.dart';
import 'services/rate_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final syncService = RateSyncService(prefs: prefs);
  final initialRates = await syncService.initialize();

  runApp(
    BpmOfflineCompanionApp(
      rateSyncService: syncService,
      initialRates: initialRates,
    ),
  );
}

class BpmOfflineCompanionApp extends StatefulWidget {
  const BpmOfflineCompanionApp({
    super.key,
    required this.rateSyncService,
    required this.initialRates,
  });

  final RateSyncService rateSyncService;
  final RatesConfig initialRates;

  @override
  State<BpmOfflineCompanionApp> createState() => _BpmOfflineCompanionAppState();
}

class _BpmOfflineCompanionAppState extends State<BpmOfflineCompanionApp> {
  late RatesConfig _rates = widget.initialRates;
  bool _isDarkMode = false;

  ThemeData _buildTheme(Brightness brightness) {
    const indiaPostRed = Color(0xFFB71C1C);
    const indiaPostAmber = Color(0xFFFFB300);

    final baseScheme = ColorScheme.fromSeed(
      seedColor: indiaPostRed,
      secondary: indiaPostAmber,
      brightness: brightness,
    );

    final scheme = brightness == Brightness.light
        ? baseScheme.copyWith(
            primary: indiaPostRed,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFFFE4E1),
            onPrimaryContainer: const Color(0xFF410002),
            secondary: const Color(0xFFB26A00),
            secondaryContainer: const Color(0xFFFFE082),
            onSecondaryContainer: const Color(0xFF261900),
            surface: const Color(0xFFFAFAFA),
            onSurface: const Color(0xFF111111),
          )
        : baseScheme.copyWith(
            primary: const Color(0xFFFF6B6B),
            onPrimary: const Color(0xFF2B0000),
            primaryContainer: const Color(0xFF7F1D1D),
            onPrimaryContainer: const Color(0xFFFFE4E1),
            secondary: indiaPostAmber,
            secondaryContainer: const Color(0xFF4E3500),
            onSecondaryContainer: const Color(0xFFFFE082),
            surface: const Color(0xFF121212),
            onSurface: const Color(0xFFF5F5F5),
          );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
      ),
      cardTheme: const CardThemeData(
        margin: EdgeInsets.zero,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BPM Offline Companion',
      debugShowCheckedModeBanner: false,
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: HomeDashboardScreen(
        rateSyncService: widget.rateSyncService,
        ratesConfig: _rates,
        onRatesUpdated: (next) => setState(() => _rates = next),
        isDarkMode: _isDarkMode,
        onToggleTheme: () => setState(() => _isDarkMode = !_isDarkMode),
      ),
    );
  }
}
