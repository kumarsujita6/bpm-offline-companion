import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/barcode_relay_session.dart';
import '../models/rates_config.dart';
import '../models/saved_quote.dart';
import '../models/td_commission_bill.dart';
import 'app_preferences.dart';
import 'atomic_json_store.dart';

/// Unified structured local persistence backed by crash-safe atomic versioned JSON files.
///
/// Stores:
/// - Monthly TD Commission Bill drafts (`td_drafts.json`, migrated seamlessly from v1.4.1 prefs)
/// - Zero-PII Saved Customer Quotes (`saved_quotes.json`)
/// - Barcode Relay scan session history (`barcode_sessions.json`)
/// - Cached historical rate snapshots (`rate_snapshots.json`)
///
/// Also supports 1-tap full Local JSON Backup & Restore for reinstalling/switching phones.
class LocalDataRepository {
  LocalDataRepository({
    required this.prefs,
    required Directory storageDirectory,
  }) : store = AtomicJsonStore(baseDirectory: storageDirectory);

  static const int backupSchemaVersion = 1;
  static const String _tdDraftsFile = 'td_drafts.json';
  static const String _savedQuotesFile = 'saved_quotes.json';
  static const String _barcodeSessionsFile = 'barcode_sessions.json';
  static const String _rateSnapshotsFile = 'rate_snapshots.json';
  static const String _legacyTdDraftsKey = 'bpm_td_monthly_drafts_v1';
  static const String _legacyOfficeProfileKey = 'bpm_td_office_profile_v1';

  final SharedPreferences prefs;
  final AtomicJsonStore store;

  bool _initialized = false;
  Map<String, List<TdCommissionEntry>> _tdDraftsCache = {};
  List<SavedQuote> _quotesCache = [];
  List<BarcodeRelaySession> _sessionsCache = [];
  List<Map<String, dynamic>> _rateSnapshotsCache = [];

  /// Creates a repository rooted in `<appDocuments>/poc_data`.
  static Future<LocalDataRepository> openDefault(SharedPreferences prefs) async {
    final docs = await getApplicationDocumentsDirectory();
    final repo = LocalDataRepository(
      prefs: prefs,
      storageDirectory: Directory('${docs.path}${Platform.pathSeparator}poc_data'),
    );
    await repo.initialize();
    return repo;
  }

  /// Loads structured files into memory and migrates v1.4.1 `SharedPreferences` drafts safely.
  Future<void> initialize() async {
    if (_initialized) return;

    // 1. Load or migrate TD drafts
    final existingDrafts = await store.readJsonData(_tdDraftsFile);
    if (existingDrafts is Map<String, dynamic>) {
      _tdDraftsCache = _decodeTdDrafts(existingDrafts);
    } else {
      final legacyRaw = prefs.getString(_legacyTdDraftsKey);
      if (legacyRaw != null && legacyRaw.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(legacyRaw);
          if (decoded is Map<String, dynamic>) {
            _tdDraftsCache = _decodeTdDrafts(decoded);
            await store.writeJson(_tdDraftsFile, _encodeTdDrafts(_tdDraftsCache));
          }
        } catch (_) {}
      }
    }

    // 2. Load saved zero-PII quotes
    final existingQuotes = await store.readJsonData(_savedQuotesFile);
    if (existingQuotes is List) {
      _quotesCache = existingQuotes
          .whereType<Map<String, dynamic>>()
          .map(SavedQuote.fromJson)
          .toList();
    }

    // 3. Load barcode scan session history
    final existingSessions = await store.readJsonData(_barcodeSessionsFile);
    if (existingSessions is List) {
      _sessionsCache = existingSessions
          .whereType<Map<String, dynamic>>()
          .map(BarcodeRelaySession.fromJson)
          .toList();
    }

    // 4. Load historical rate snapshots (max 12)
    final existingSnaps = await store.readJsonData(_rateSnapshotsFile);
    if (existingSnaps is List) {
      _rateSnapshotsCache = existingSnaps.whereType<Map<String, dynamic>>().toList();
    }

    _initialized = true;
  }

  // ---- TD Commission Drafts ----

  Map<String, List<TdCommissionEntry>> loadAllTdDrafts() {
    return {
      for (final e in _tdDraftsCache.entries) e.key: List<TdCommissionEntry>.from(e.value),
    };
  }

  Future<void> saveAllTdDrafts(Map<String, List<TdCommissionEntry>> drafts) async {
    _tdDraftsCache = {
      for (final e in drafts.entries) e.key: List<TdCommissionEntry>.from(e.value),
    };
    final encoded = _encodeTdDrafts(_tdDraftsCache);
    await store.writeJson(_tdDraftsFile, encoded);
    // Keep legacy SharedPreferences key mirrored for seamless downgrade/upgrade safety.
    await prefs.setString(_legacyTdDraftsKey, jsonEncode(encoded));
  }

  // ---- Zero-PII Saved Quotes ----

  List<SavedQuote> loadSavedQuotes() => List<SavedQuote>.unmodifiable(_quotesCache);

  Future<void> saveQuote(SavedQuote quote) async {
    final next = List<SavedQuote>.from(_quotesCache);
    final idx = next.indexWhere((q) => q.id == quote.id);
    if (idx != -1) {
      next[idx] = quote;
    } else {
      next.insert(0, quote);
    }
    _quotesCache = next;
    await store.writeJson(
      _savedQuotesFile,
      _quotesCache.map((q) => q.toJson()).toList(),
    );
  }

  Future<void> deleteQuote(String quoteId) async {
    _quotesCache = _quotesCache.where((q) => q.id != quoteId).toList();
    await store.writeJson(
      _savedQuotesFile,
      _quotesCache.map((q) => q.toJson()).toList(),
    );
  }

  // ---- Barcode Relay Scan Session History ----

  List<BarcodeRelaySession> loadBarcodeSessions() =>
      List<BarcodeRelaySession>.unmodifiable(_sessionsCache);

  Future<void> saveBarcodeSession(BarcodeRelaySession session) async {
    final next = List<BarcodeRelaySession>.from(_sessionsCache);
    final idx = next.indexWhere((s) => s.id == session.id);
    if (idx != -1) {
      next[idx] = session;
    } else {
      next.insert(0, session);
    }
    if (next.length > 50) {
      next.removeRange(50, next.length);
    }
    _sessionsCache = next;
    await store.writeJson(
      _barcodeSessionsFile,
      _sessionsCache.map((s) => s.toJson()).toList(),
    );
  }

  Future<void> deleteBarcodeSession(String sessionId) async {
    _sessionsCache = _sessionsCache.where((s) => s.id != sessionId).toList();
    await store.writeJson(
      _barcodeSessionsFile,
      _sessionsCache.map((s) => s.toJson()).toList(),
    );
  }

  // ---- Cached Historical Rate Snapshots ----

  List<Map<String, dynamic>> loadRateSnapshots() =>
      List<Map<String, dynamic>>.unmodifiable(_rateSnapshotsCache);

  Future<void> recordRateSnapshot(RatesConfig config) async {
    final key = '${config.effectiveFrom}|${config.quarterLabel}';
    final summary = <String, dynamic>{
      'snapshot_key': key,
      'captured_at': DateTime.now().toIso8601String(),
      'quarter_label': config.quarterLabel,
      'effective_from': config.effectiveFrom,
      'effective_to': config.effectiveTo,
      'last_verified_date': config.lastVerifiedDate,
      'small_savings': {
        'sb': config.smallSavings.sbRate,
        'rd': config.smallSavings.rdRate,
        'ssa': config.smallSavings.ssaRate,
        'td_1yr': config.smallSavings.td1Yr,
        'td_2yr': config.smallSavings.td2Yr,
        'td_3yr': config.smallSavings.td3Yr,
        'td_5yr': config.smallSavings.td5Yr,
        'mis': config.smallSavings.misRate,
        'scss': config.smallSavings.scssRate,
        'ppf': config.smallSavings.ppfRate,
        'nsc': config.smallSavings.nscRate,
        'kvp': config.smallSavings.kvpRate,
        'kvp_doubling_months': config.smallSavings.kvpDoublingMonths,
      },
      'bonus_rates': {
        for (final e in config.bonusRates.entries) e.key.jsonKey: e.value,
      },
      'gst': {
        'year_1_percent': config.pliRpliRules.year1GstPercent,
        'year_2_plus_percent': config.pliRpliRules.year2PlusGstPercent,
      },
    };
    final next = _rateSnapshotsCache.where((s) => s['snapshot_key'] != key).toList();
    next.insert(0, summary);
    if (next.length > 12) {
      next.removeRange(12, next.length);
    }
    _rateSnapshotsCache = next;
    await store.writeJson(_rateSnapshotsFile, _rateSnapshotsCache);
  }

  // ---- 1-Tap Local JSON Backup & Restore ----

  String buildFullBackupJson() {
    final appPrefs = AppPreferences(prefs: prefs);
    final officeRaw = prefs.getString(_legacyOfficeProfileKey);
    Map<String, dynamic>? officeMap;
    if (officeRaw != null && officeRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(officeRaw);
        if (decoded is Map<String, dynamic>) officeMap = decoded;
      } catch (_) {}
    }

    final payload = {
      'app': 'Post Office Companion',
      'backup_schema_version': backupSchemaVersion,
      'created_at': DateTime.now().toIso8601String(),
      'preferences': appPrefs.toBackupMap(),
      'office_profile': officeMap ?? const OfficeProfile().toJson(),
      'td_drafts': _encodeTdDrafts(_tdDraftsCache),
      'saved_quotes': _quotesCache.map((q) => q.toJson()).toList(),
      'barcode_sessions': _sessionsCache.map((s) => s.toJson()).toList(),
      'rate_snapshots': _rateSnapshotsCache,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> exportBackup() async {
    final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
    final fileName = 'PostOfficeCompanion_Backup_$stamp.json';
    final bytes = utf8.encode(buildFullBackupJson());
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'application/json',
            name: fileName,
          ),
        ],
        subject: fileName,
        text: 'Local backup of drafts, saved quotes, scan history, and office profile.',
      ),
    );
  }

  /// Validates and restores a local JSON backup string cleanly.
  Future<({int tdMonths, int quotes, int sessions})> restoreFullBackupJson(
    String rawJson,
  ) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup file must be a JSON object.');
    }
    final version = decoded['backup_schema_version'];
    if (version is! num || version.toInt() != backupSchemaVersion) {
      throw FormatException('Unsupported backup schema version: $version');
    }

    if (decoded['preferences'] is Map<String, dynamic>) {
      await AppPreferences(prefs: prefs)
          .applyBackupMap(decoded['preferences'] as Map<String, dynamic>);
    }

    if (decoded['office_profile'] is Map<String, dynamic>) {
      final profile = OfficeProfile.fromJson(decoded['office_profile'] as Map<String, dynamic>);
      await prefs.setString(_legacyOfficeProfileKey, jsonEncode(profile.toJson()));
    }

    if (decoded['td_drafts'] is Map<String, dynamic>) {
      await saveAllTdDrafts(_decodeTdDrafts(decoded['td_drafts'] as Map<String, dynamic>));
    }

    if (decoded['saved_quotes'] is List) {
      _quotesCache = (decoded['saved_quotes'] as List)
          .whereType<Map<String, dynamic>>()
          .map(SavedQuote.fromJson)
          .toList();
      await store.writeJson(
        _savedQuotesFile,
        _quotesCache.map((q) => q.toJson()).toList(),
      );
    }

    if (decoded['barcode_sessions'] is List) {
      _sessionsCache = (decoded['barcode_sessions'] as List)
          .whereType<Map<String, dynamic>>()
          .map(BarcodeRelaySession.fromJson)
          .toList();
      await store.writeJson(
        _barcodeSessionsFile,
        _sessionsCache.map((s) => s.toJson()).toList(),
      );
    }

    if (decoded['rate_snapshots'] is List) {
      _rateSnapshotsCache =
          (decoded['rate_snapshots'] as List).whereType<Map<String, dynamic>>().toList();
      await store.writeJson(_rateSnapshotsFile, _rateSnapshotsCache);
    }

    return (
      tdMonths: _tdDraftsCache.length,
      quotes: _quotesCache.length,
      sessions: _sessionsCache.length,
    );
  }

  static Map<String, List<TdCommissionEntry>> _decodeTdDrafts(Map<String, dynamic> raw) {
    final result = <String, List<TdCommissionEntry>>{};
    for (final entry in raw.entries) {
      if (entry.value is List) {
        result[entry.key] = (entry.value as List)
            .whereType<Map<String, dynamic>>()
            .map(TdCommissionEntry.fromJson)
            .toList();
      }
    }
    return result;
  }

  static Map<String, dynamic> _encodeTdDrafts(Map<String, List<TdCommissionEntry>> drafts) {
    return {
      for (final e in drafts.entries) e.key: e.value.map((item) => item.toJson()).toList(),
    };
  }
}
