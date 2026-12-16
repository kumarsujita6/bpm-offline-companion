import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/rates_config.dart';

/// Offline-first storage and GitHub Raw JSON sync service for India Post rates.
///
/// All calculators read exclusively from [SharedPreferences] populated on first
/// launch from `assets/data/rates.json` (or updated offline/via GitHub Sync).
class RateSyncService {
  RateSyncService({
    required this._prefs,
    AssetBundle? bundle,
    http.Client? httpClient,
    DateTime Function()? clock,
  })  : _bundle = bundle ?? rootBundle,
        _httpClient = httpClient ?? http.Client(),
        _clock = clock ?? DateTime.now;

  static const String _ratesJsonKey = 'bpm_rates_json_v1';
  static const String _githubUrlKey = 'bpm_rates_github_url_v1';
  static const String _lastSyncedIsoKey = 'bpm_rates_last_synced_iso_v1';
  static const String _lastSyncedQuarterKey = 'bpm_rates_last_synced_quarter_v1';
  static const String _isModifiedKey = 'bpm_rates_is_modified_v1';

  static const String bundledAssetPath = 'assets/data/rates.json';
  static const String defaultGithubUrl =
      'https://raw.githubusercontent.com/kumarsujita6/bpm-offline-companion/main/assets/data/rates.json';

  final SharedPreferences _prefs;
  final AssetBundle _bundle;
  final http.Client _httpClient;
  final DateTime Function() _clock;

  SharedPreferences get prefs => _prefs;

  /// Returns the calendar quarter string (`YYYY-Q1`..`YYYY-Q4`) for [date]:
  /// Q1: Jan–Mar, Q2: Apr–Jun, Q3: Jul–Sep, Q4: Oct–Dec.
  static String calendarQuarterFor(DateTime date) {
    final quarter = ((date.month - 1) ~/ 3) + 1;
    return '${date.year}-Q$quarter';
  }

  /// Ensures local storage has a valid rates payload on first launch.
  Future<RatesConfig> initialize() async {
    final existing = _prefs.getString(_ratesJsonKey);
    if (existing != null) {
      try {
        return RatesConfig.parseAndValidate(existing);
      } on FormatException {
        // Recover from corrupted local state by reloading bundled defaults.
      }
    }
    return resetToBundledDefaults();
  }

  /// Reads the active rates strictly from local storage (zero network calls).
  RatesConfig loadLocalRates() {
    final stored = _prefs.getString(_ratesJsonKey);
    if (stored == null) {
      throw StateError('Rates not initialized in local storage. Call initialize() first.');
    }
    return RatesConfig.parseAndValidate(stored);
  }

  /// Persists manually edited rates locally to [SharedPreferences].
  Future<RatesConfig> saveLocalRates(RatesConfig config, {bool markModified = true}) async {
    final encoded = config.toJsonString();
    final validated = RatesConfig.parseAndValidate(encoded);
    await _prefs.setString(_ratesJsonKey, encoded);
    await _prefs.setBool(_isModifiedKey, markModified);
    return validated;
  }

  /// Restores the bundled `assets/data/rates.json` defaults into local storage.
  Future<RatesConfig> resetToBundledDefaults() async {
    final raw = await _bundle.loadString(bundledAssetPath);
    final parsed = RatesConfig.parseAndValidate(raw);
    await _prefs.setString(_ratesJsonKey, raw);
    await _prefs.setBool(_isModifiedKey, false);
    await _prefs.remove(_lastSyncedQuarterKey);
    return parsed;
  }

  /// Returns the active sync URL (custom override if saved, else built-in default).
  String getGithubUrl() {
    final stored = (_prefs.getString(_githubUrlKey) ?? '').trim();
    return stored.isEmpty ? defaultGithubUrl : stored;
  }

  bool isUsingCustomUrl() {
    final stored = (_prefs.getString(_githubUrlKey) ?? '').trim();
    return stored.isNotEmpty && stored != defaultGithubUrl;
  }

  Future<void> setGithubUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty || trimmed == defaultGithubUrl) {
      await _prefs.remove(_githubUrlKey);
    } else {
      await _prefs.setString(_githubUrlKey, trimmed);
    }
  }

  DateTime? getLastSyncedAt() {
    final iso = _prefs.getString(_lastSyncedIsoKey);
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso);
  }

  /// Returns the explicitly recorded calendar quarter of the last sync, if any.
  String? getLastSyncedQuarter() {
    final q = (_prefs.getString(_lastSyncedQuarterKey) ?? '').trim();
    return q.isEmpty ? null : q;
  }

  /// Returns the effective calendar quarter of active rates (last synced quarter,
  /// or inferred from local `last_verified_date` before the first online sync).
  String? effectiveRatesQuarter() {
    final syncedQuarter = getLastSyncedQuarter();
    if (syncedQuarter != null) return syncedQuarter;
    try {
      final local = loadLocalRates();
      final verified = DateTime.tryParse(local.lastVerifiedDate);
      if (verified != null) {
        return calendarQuarterFor(verified);
      }
    } catch (_) {}
    return null;
  }

  /// True when the current calendar quarter differs from the last synced quarter.
  bool needsQuarterlyRefresh({DateTime? now}) {
    final currentQuarter = calendarQuarterFor(now ?? _clock());
    final effectiveQuarter = effectiveRatesQuarter();
    if (effectiveQuarter == null) return true;
    return effectiveQuarter != currentQuarter;
  }

  bool isLocallyModified() => _prefs.getBool(_isModifiedKey) ?? false;

  /// Returns true when [remote] carries a newer `last_verified_date` or updated `quarter_label`.
  static bool isRemoteNewer(RatesConfig remote, RatesConfig local) {
    final remoteDate = DateTime.tryParse(remote.lastVerifiedDate);
    final localDate = DateTime.tryParse(local.lastVerifiedDate);
    if (remoteDate != null && localDate != null) {
      if (remoteDate.isAfter(localDate)) return true;
      if (remoteDate.isBefore(localDate)) return false;
      return remote.quarterLabel != local.quarterLabel;
    }
    return remote.lastVerifiedDate != local.lastVerifiedDate ||
        remote.quarterLabel != local.quarterLabel;
  }

  Future<RatesConfig> _fetchAndValidate(
    String targetUrl, {
    required Duration timeout,
  }) async {
    final uri = Uri.tryParse(targetUrl);
    if (uri == null || !uri.hasScheme || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const FormatException('URL must start with https:// or http://');
    }
    final response = await _httpClient.get(uri).timeout(timeout);
    if (response.statusCode != 200) {
      throw HttpSyncException('HTTP ${response.statusCode} while fetching rates.json');
    }
    return RatesConfig.parseAndValidate(response.body);
  }

  /// Fetches remote `rates.json`, validates schema, saves locally, and updates timestamp & quarter.
  Future<RatesConfig> syncFromGithub({
    String? url,
    Duration timeout = const Duration(seconds: 15),
    DateTime? now,
  }) async {
    final rawTarget = (url ?? '').trim();
    final target = rawTarget.isEmpty ? getGithubUrl() : rawTarget;
    final validated = await _fetchAndValidate(target, timeout: timeout);
    final syncTime = now ?? _clock();
    await _prefs.setString(_ratesJsonKey, validated.toJsonString());
    await setGithubUrl(target);
    await _prefs.setString(_lastSyncedIsoKey, syncTime.toIso8601String());
    await _prefs.setString(_lastSyncedQuarterKey, calendarQuarterFor(syncTime));
    await _prefs.setBool(_isModifiedKey, false);
    return validated;
  }

  /// Silent background startup check (4s timeout); saves and returns config only if newer.
  Future<RatesConfig?> tryAutoSyncOnStartup({
    Duration timeout = const Duration(seconds: 4),
    DateTime? now,
  }) async {
    try {
      final local = loadLocalRates();
      final remote = await _fetchAndValidate(getGithubUrl(), timeout: timeout);
      final syncTime = now ?? _clock();
      final currentQuarter = calendarQuarterFor(syncTime);
      await _prefs.setString(_lastSyncedIsoKey, syncTime.toIso8601String());

      final newer = isRemoteNewer(remote, local);
      final remoteVerified = DateTime.tryParse(remote.lastVerifiedDate);
      final remoteInCurrentQuarter =
          remoteVerified != null && calendarQuarterFor(remoteVerified) == currentQuarter;

      if (newer || remoteInCurrentQuarter) {
        await _prefs.setString(_lastSyncedQuarterKey, currentQuarter);
      }
      if (!newer) {
        return null;
      }
      await _prefs.setString(_ratesJsonKey, remote.toJsonString());
      await _prefs.setBool(_isModifiedKey, false);
      return remote;
    } catch (_) {
      return null;
    }
  }
}

class HttpSyncException implements Exception {
  const HttpSyncException(this.message);
  final String message;

  @override
  String toString() => message;
}
