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
  })  : _bundle = bundle ?? rootBundle,
        _httpClient = httpClient ?? http.Client();

  static const String _ratesJsonKey = 'bpm_rates_json_v1';
  static const String _githubUrlKey = 'bpm_rates_github_url_v1';
  static const String _lastSyncedIsoKey = 'bpm_rates_last_synced_iso_v1';
  static const String _isModifiedKey = 'bpm_rates_is_modified_v1';

  static const String bundledAssetPath = 'assets/data/rates.json';
  static const String defaultGithubUrlPlaceholder =
      'https://raw.githubusercontent.com/<username>/<repo>/main/assets/data/rates.json';

  final SharedPreferences _prefs;
  final AssetBundle _bundle;
  final http.Client _httpClient;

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
    return parsed;
  }

  String getGithubUrl() {
    return _prefs.getString(_githubUrlKey) ?? '';
  }

  Future<void> setGithubUrl(String url) async {
    await _prefs.setString(_githubUrlKey, url.trim());
  }

  DateTime? getLastSyncedAt() {
    final iso = _prefs.getString(_lastSyncedIsoKey);
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso);
  }

  bool isLocallyModified() => _prefs.getBool(_isModifiedKey) ?? false;

  /// Fetches remote `rates.json`, validates schema, saves locally, and updates timestamp.
  Future<RatesConfig> syncFromGithub({String? url}) async {
    final target = (url ?? getGithubUrl()).trim();
    if (target.isEmpty || target.contains('<username>')) {
      throw const FormatException('Please enter a valid GitHub Raw rates.json URL.');
    }
    final uri = Uri.tryParse(target);
    if (uri == null || !uri.hasScheme || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const FormatException('URL must start with https:// or http://');
    }

    final response = await _httpClient.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw HttpSyncException('HTTP ${response.statusCode} while fetching rates.json');
    }

    final validated = RatesConfig.parseAndValidate(response.body);
    await _prefs.setString(_ratesJsonKey, validated.toJsonString());
    await _prefs.setString(_githubUrlKey, target);
    await _prefs.setString(_lastSyncedIsoKey, DateTime.now().toIso8601String());
    await _prefs.setBool(_isModifiedKey, false);
    return validated;
  }
}

class HttpSyncException implements Exception {
  const HttpSyncException(this.message);
  final String message;

  @override
  String toString() => message;
}
