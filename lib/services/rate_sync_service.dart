import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/rates_config.dart';

/// Freshness state used by the Home Dashboard quarter status pill.
enum RateFreshnessStatus {
  fresh,
  expiringSoon,
  overdue,
  corrupt,
}

/// Result of validating a fetched or imported candidate `rates.json` payload.
class RateCandidateResult {
  const RateCandidateResult({
    required this.candidate,
    required this.diffs,
    required this.sourceLabel,
  });

  final RatesConfig candidate;
  final List<RateDiffEntry> diffs;
  final String sourceLabel;

  bool get hasChanges => diffs.isNotEmpty;
}

/// Offline-first storage, schema v2 validator, P2P export/import, and HTTPS GitHub Raw sync.
///
/// All calculators read exclusively from [SharedPreferences] populated on first
/// launch from `assets/data/rates.json` (backward-compatible with cached v1 JSON).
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
  static const String _ratesBackupJsonKey = 'bpm_rates_backup_json_v1';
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

  /// Ensures local storage has a valid rates payload on first launch (migrates v1 safely).
  Future<RatesConfig> initialize() async {
    final existing = _prefs.getString(_ratesJsonKey);
    if (existing != null) {
      try {
        return RatesConfig.parseAndValidate(existing);
      } on FormatException {
        // Attempt backup recovery before falling back to bundled asset defaults.
        final backup = _prefs.getString(_ratesBackupJsonKey);
        if (backup != null) {
          try {
            final recovered = RatesConfig.parseAndValidate(backup);
            await _prefs.setString(_ratesJsonKey, backup);
            return recovered;
          } on FormatException {
            // Fall through to bundled defaults.
          }
        }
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

  /// Backs up the previously working payload before replacing active JSON.
  Future<void> _atomicReplaceRates(
    String encodedJson, {
    required bool markModified,
    String? syncedQuarter,
    DateTime? syncedAt,
  }) async {
    final previous = _prefs.getString(_ratesJsonKey);
    if (previous != null && previous.trim().isNotEmpty) {
      try {
        // Only overwrite the backup with a valid payload.
        RatesConfig.parseAndValidate(previous);
        await _prefs.setString(_ratesBackupJsonKey, previous);
      } catch (_) {}
    }

    await _prefs.setString(_ratesJsonKey, encodedJson);
    await _prefs.setBool(_isModifiedKey, markModified);
    if (syncedAt != null) {
      await _prefs.setString(_lastSyncedIsoKey, syncedAt.toIso8601String());
    }
    if (syncedQuarter != null) {
      await _prefs.setString(_lastSyncedQuarterKey, syncedQuarter);
    }
  }

  /// Restores the backed-up JSON payload if available.
  Future<RatesConfig?> restoreBackup() async {
    final backup = _prefs.getString(_ratesBackupJsonKey);
    if (backup == null || backup.trim().isEmpty) return null;
    final parsed = RatesConfig.parseAndValidate(backup);
    await _prefs.setString(_ratesJsonKey, backup);
    return parsed;
  }

  /// Persists manually edited rates locally to [SharedPreferences].
  Future<RatesConfig> saveLocalRates(RatesConfig config, {bool markModified = true}) async {
    final encoded = config.toJsonString();
    final validated = RatesConfig.parseAndValidate(encoded);
    await _atomicReplaceRates(encoded, markModified: markModified);
    return validated;
  }

  /// Restores the bundled `assets/data/rates.json` defaults into local storage.
  Future<RatesConfig> resetToBundledDefaults() async {
    final raw = await _bundle.loadString(bundledAssetPath);
    final parsed = RatesConfig.parseAndValidate(raw);
    await _atomicReplaceRates(raw, markModified: false);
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
      return;
    }
    _validateHttpsUrl(trimmed);
    await _prefs.setString(_githubUrlKey, trimmed);
  }

  static Uri _validateHttpsUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      throw const FormatException('Only HTTPS URLs (https://...) are allowed for rate sync.');
    }
    return uri;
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

  /// Returns the effective calendar quarter of active rates.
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

  /// Evaluates freshness for the Dynamic Quarter Status Pill on Home Dashboard.
  RateFreshnessStatus evaluateFreshness({DateTime? now}) {
    final current = now ?? _clock();
    final today = DateTime(current.year, current.month, current.day);
    final RatesConfig local;
    try {
      local = loadLocalRates();
    } catch (_) {
      return RateFreshnessStatus.corrupt;
    }

    if (needsQuarterlyRefresh(now: current)) {
      return RateFreshnessStatus.overdue;
    }

    final effTo = DateTime.tryParse(local.effectiveTo);
    if (effTo != null) {
      final daysLeft = effTo.difference(today).inDays;
      if (daysLeft < 0) {
        return RateFreshnessStatus.overdue;
      }
      if (daysLeft <= 14) {
        return RateFreshnessStatus.expiringSoon;
      }
    }

    final verified = DateTime.tryParse(local.lastVerifiedDate);
    if (verified != null && today.difference(verified).inDays >= 85) {
      return RateFreshnessStatus.expiringSoon;
    }

    return RateFreshnessStatus.fresh;
  }

  /// True when the current calendar quarter differs from the last synced quarter.
  bool needsQuarterlyRefresh({DateTime? now}) {
    final currentQuarter = calendarQuarterFor(now ?? _clock());
    final effectiveQuarter = effectiveRatesQuarter();
    if (effectiveQuarter == null) return true;
    return effectiveQuarter != currentQuarter;
  }

  bool isLocallyModified() => _prefs.getBool(_isModifiedKey) ?? false;

  /// Throws [StaleRatesException] if [candidate] has an older `effective_from` date than [local].
  static void rejectIfOlderEffectiveDate(RatesConfig candidate, RatesConfig local) {
    final candFrom = DateTime.tryParse(candidate.effectiveFrom);
    final localFrom = DateTime.tryParse(local.effectiveFrom);
    if (candFrom != null && localFrom != null && candFrom.isBefore(localFrom)) {
      throw StaleRatesException(
        'Rejected older rates (effective ${candidate.effectiveFrom}) vs active local rates (${local.effectiveFrom}).',
      );
    }
  }

  /// Returns true when [remote] carries a newer `effective_from`, `last_verified_date`, or `quarter_label`.
  static bool isRemoteNewer(RatesConfig remote, RatesConfig local) {
    final remoteEff = DateTime.tryParse(remote.effectiveFrom);
    final localEff = DateTime.tryParse(local.effectiveFrom);
    if (remoteEff != null && localEff != null) {
      if (remoteEff.isAfter(localEff)) return true;
      if (remoteEff.isBefore(localEff)) return false;
    }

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
    final uri = _validateHttpsUrl(targetUrl);
    final response = await _httpClient.get(uri).timeout(timeout);
    if (response.statusCode != 200) {
      throw HttpSyncException('HTTP ${response.statusCode} while fetching rates.json');
    }
    return RatesConfig.parseAndValidate(utf8.decode(response.bodyBytes));
  }

  /// Fetches and validates a remote candidate WITHOUT overwriting local storage (for diff preview).
  Future<RateCandidateResult> fetchRemoteCandidate({
    String? url,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final rawTarget = (url ?? '').trim();
    final target = rawTarget.isEmpty ? getGithubUrl() : rawTarget;
    final remote = await _fetchAndValidate(target, timeout: timeout);
    final local = loadLocalRates();
    rejectIfOlderEffectiveDate(remote, local);
    return RateCandidateResult(
      candidate: remote,
      diffs: remote.diffFrom(local),
      sourceLabel: 'HTTPS Sync ($target)',
    );
  }

  /// Parses and validates an offline P2P imported JSON string WITHOUT overwriting local storage.
  RateCandidateResult parseImportCandidate(
    String rawJson, {
    String sourceLabel = 'Imported rates.json',
  }) {
    final candidate = RatesConfig.parseAndValidate(rawJson);
    final local = loadLocalRates();
    rejectIfOlderEffectiveDate(candidate, local);
    return RateCandidateResult(
      candidate: candidate,
      diffs: candidate.diffFrom(local),
      sourceLabel: sourceLabel,
    );
  }

  /// Commits a previously validated synced or imported candidate atomically with backup.
  Future<RatesConfig> applyCandidate(
    RatesConfig candidate, {
    String? saveUrl,
    bool markModified = false,
    DateTime? now,
  }) async {
    final local = loadLocalRates();
    rejectIfOlderEffectiveDate(candidate, local);
    final syncTime = now ?? _clock();
    await _atomicReplaceRates(
      candidate.toJsonString(),
      markModified: markModified,
      syncedAt: syncTime,
      syncedQuarter: calendarQuarterFor(syncTime),
    );
    if (saveUrl != null) {
      await setGithubUrl(saveUrl);
    }
    return candidate;
  }

  /// Fetches remote `rates.json`, validates schema & effective date, backs up old JSON, and saves.
  Future<RatesConfig> syncFromGithub({
    String? url,
    Duration timeout = const Duration(seconds: 15),
    DateTime? now,
  }) async {
    final rawTarget = (url ?? '').trim();
    final target = rawTarget.isEmpty ? getGithubUrl() : rawTarget;
    final validated = await _fetchAndValidate(target, timeout: timeout);
    final local = loadLocalRates();
    rejectIfOlderEffectiveDate(validated, local);
    final syncTime = now ?? _clock();
    await _atomicReplaceRates(
      validated.toJsonString(),
      markModified: false,
      syncedAt: syncTime,
      syncedQuarter: calendarQuarterFor(syncTime),
    );
    await setGithubUrl(target);
    return validated;
  }

  /// Exports the active `rates.json` file via OS share sheet for offline P2P colleague sharing.
  Future<void> exportActiveRates() async {
    final active = loadLocalRates();
    final slug = active.quarterLabel
        .split('(')
        .first
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    final fileName = 'rates-$slug.json';
    final bytes = utf8.encode(active.toJsonString(pretty: true));
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'application/json',
            name: fileName,
          ),
        ],
        subject: 'Post Office Companion Rates ($fileName)',
        text: 'Offline rates.json (${active.quarterLabel}, effective ${active.effectiveFrom}). '
            'Import via Rate Manager -> Import rates.json.',
      ),
    );
  }

  /// Silent background startup check (4s timeout); saves and returns config only if strictly newer.
  Future<RatesConfig?> tryAutoSyncOnStartup({
    Duration timeout = const Duration(seconds: 4),
    DateTime? now,
  }) async {
    try {
      final local = loadLocalRates();
      final remote = await _fetchAndValidate(getGithubUrl(), timeout: timeout);
      rejectIfOlderEffectiveDate(remote, local);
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
      await _atomicReplaceRates(
        remote.toJsonString(),
        markModified: false,
        syncedAt: syncTime,
        syncedQuarter: currentQuarter,
      );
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

class StaleRatesException implements Exception {
  const StaleRatesException(this.message);
  final String message;

  @override
  String toString() => message;
}
