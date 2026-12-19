import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/td_commission_bill.dart';
import 'local_data_repository.dart';

/// Offline storage for TD Commission office profile (SharedPreferences) and monthly
/// drafts (atomic versioned JSON file via [LocalDataRepository], falling back seamlessly
/// to SharedPreferences when used standalone in tests).
class TdCommissionService {
  TdCommissionService({
    required this._prefs,
    this.repository,
  });

  static const String _profileKey = 'bpm_td_office_profile_v1';
  static const String _draftsKey = 'bpm_td_monthly_drafts_v1';
  static const String _activeMonthKey = 'bpm_td_active_month_v1';

  final SharedPreferences _prefs;
  final LocalDataRepository? repository;

  static String formatMonthKey(DateTime date) => DateFormat('MMMM yyyy').format(date);

  static DateTime? parseMonthKey(String key) {
    try {
      return DateFormat('MMMM yyyy').parseStrict(key);
    } catch (_) {
      return null;
    }
  }

  OfficeProfile loadOfficeProfile() {
    final raw = _prefs.getString(_profileKey);
    if (raw == null || raw.trim().isEmpty) {
      return const OfficeProfile();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return OfficeProfile.fromJson(decoded);
      }
    } catch (_) {
      // Fallback safely to empty profile if corrupted.
    }
    return const OfficeProfile();
  }

  Future<void> saveOfficeProfile(OfficeProfile profile) async {
    await _prefs.setString(_profileKey, jsonEncode(profile.toJson()));
  }

  String getActiveMonth({DateTime? now}) {
    final stored = (_prefs.getString(_activeMonthKey) ?? '').trim();
    if (stored.isNotEmpty) return stored;
    return formatMonthKey(now ?? DateTime.now());
  }

  Future<void> setActiveMonth(String monthKey) async {
    await _prefs.setString(_activeMonthKey, monthKey);
  }

  Map<String, List<TdCommissionEntry>> loadAllMonthlyDrafts() {
    if (repository != null) {
      return repository!.loadAllTdDrafts();
    }
    final raw = _prefs.getString(_draftsKey);
    if (raw == null || raw.trim().isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};
      final result = <String, List<TdCommissionEntry>>{};
      for (final entry in decoded.entries) {
        if (entry.value is List) {
          result[entry.key] = (entry.value as List)
              .whereType<Map<String, dynamic>>()
              .map(TdCommissionEntry.fromJson)
              .toList();
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveAllDrafts(Map<String, List<TdCommissionEntry>> drafts) async {
    if (repository != null) {
      await repository!.saveAllTdDrafts(drafts);
      return;
    }
    final encodedMap = <String, dynamic>{};
    for (final e in drafts.entries) {
      encodedMap[e.key] = e.value.map((item) => item.toJson()).toList();
    }
    await _prefs.setString(_draftsKey, jsonEncode(encodedMap));
  }

  /// Returns account numbers present in the month immediately preceding [monthKey].
  Set<String> previousMonthAccountNumbers(String monthKey) {
    final dt = parseMonthKey(monthKey);
    if (dt == null) return const {};
    final prev = DateTime(dt.year, dt.month - 1, 1);
    final prevKey = formatMonthKey(prev);
    return loadEntriesForMonth(prevKey)
        .map((e) => e.accountNo.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toSet();
  }

  /// Restores a deleted entry at [index] (used by Undo snackbar).
  Future<List<TdCommissionEntry>> restoreEntry(
    String monthKey,
    TdCommissionEntry entry, {
    int? atIndex,
  }) async {
    final drafts = loadAllMonthlyDrafts();
    final current = List<TdCommissionEntry>.from(drafts[monthKey] ?? const []);
    final clamped = (atIndex ?? current.length).clamp(0, current.length);
    current.insert(clamped, entry);
    drafts[monthKey] = current;
    await _saveAllDrafts(drafts);
    return current;
  }

  List<String> getAvailableMonths({DateTime? now}) {
    final drafts = loadAllMonthlyDrafts();
    final set = <String>{
      ...drafts.keys,
      formatMonthKey(now ?? DateTime.now()),
      getActiveMonth(now: now),
    };
    final list = set.toList();
    list.sort((a, b) {
      final da = parseMonthKey(a);
      final db = parseMonthKey(b);
      if (da != null && db != null) return db.compareTo(da);
      if (da != null) return -1;
      if (db != null) return 1;
      return b.compareTo(a);
    });
    return list;
  }

  List<TdCommissionEntry> loadEntriesForMonth(String monthKey) {
    return loadAllMonthlyDrafts()[monthKey] ?? const [];
  }

  Future<List<TdCommissionEntry>> addEntry(
    String monthKey,
    TdCommissionEntry entry,
  ) async {
    final drafts = loadAllMonthlyDrafts();
    final current = List<TdCommissionEntry>.from(drafts[monthKey] ?? const []);
    current.add(entry);
    drafts[monthKey] = current;
    await _saveAllDrafts(drafts);
    return current;
  }

  Future<List<TdCommissionEntry>> updateEntry(
    String monthKey,
    TdCommissionEntry updated,
  ) async {
    final drafts = loadAllMonthlyDrafts();
    final current = List<TdCommissionEntry>.from(drafts[monthKey] ?? const []);
    final idx = current.indexWhere((e) => e.id == updated.id);
    if (idx != -1) {
      current[idx] = updated;
      drafts[monthKey] = current;
      await _saveAllDrafts(drafts);
    }
    return current;
  }

  Future<List<TdCommissionEntry>> deleteEntry(
    String monthKey,
    String entryId,
  ) async {
    final drafts = loadAllMonthlyDrafts();
    final current = List<TdCommissionEntry>.from(drafts[monthKey] ?? const []);
    current.removeWhere((e) => e.id == entryId);
    drafts[monthKey] = current;
    await _saveAllDrafts(drafts);
    return current;
  }

  Future<List<TdCommissionEntry>> clearMonth(String monthKey) async {
    final drafts = loadAllMonthlyDrafts();
    drafts[monthKey] = <TdCommissionEntry>[];
    await _saveAllDrafts(drafts);
    return const [];
  }
}
