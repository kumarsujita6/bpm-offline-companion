import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/article_tracking.dart';

/// Offline cache and search history for tracked India Post consignments.
class ArticleTrackingService {
  ArticleTrackingService({required this._prefs});

  static const String _historyKey = 'bpm_article_tracking_history_v1';
  static const int _maxCachedEntries = 100;

  final SharedPreferences _prefs;

  List<ArticleTrackingResult> loadHistory() {
    final raw = _prefs.getString(_historyKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ArticleTrackingResult.fromJson)
          .where((item) => item.consignmentNumber.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  ArticleTrackingResult? getCachedResult(String consignmentNumber) {
    final normalized = ConsignmentValidator.normalize(consignmentNumber);
    for (final item in loadHistory()) {
      if (item.consignmentNumber == normalized) {
        return item;
      }
    }
    return null;
  }

  Future<void> saveResult(ArticleTrackingResult result) async {
    final normalizedNo = ConsignmentValidator.normalize(result.consignmentNumber);
    if (normalizedNo.isEmpty) return;

    final existing = loadHistory().toList();
    final previousNote = existing
        .where((e) => e.consignmentNumber == normalizedNo)
        .map((e) => e.customerNote)
        .firstWhere((n) => n.isNotEmpty, orElse: () => '');

    final effectiveNote =
        result.customerNote.trim().isNotEmpty ? result.customerNote.trim() : previousNote;

    final entry = result.copyWith(
      consignmentNumber: normalizedNo,
      customerNote: effectiveNote,
    );

    existing.removeWhere((e) => e.consignmentNumber == normalizedNo);
    existing.insert(0, entry);
    if (existing.length > _maxCachedEntries) {
      existing.removeRange(_maxCachedEntries, existing.length);
    }

    await _prefs.setString(
      _historyKey,
      jsonEncode(existing.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> updateNote(String consignmentNumber, String note) async {
    final normalized = ConsignmentValidator.normalize(consignmentNumber);
    final history = loadHistory().toList();
    final idx = history.indexWhere((e) => e.consignmentNumber == normalized);
    if (idx == -1) return;
    history[idx] = history[idx].copyWith(customerNote: note.trim());
    await _prefs.setString(
      _historyKey,
      jsonEncode(history.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> deleteEntry(String consignmentNumber) async {
    final normalized = ConsignmentValidator.normalize(consignmentNumber);
    final history = loadHistory()
        .where((e) => e.consignmentNumber != normalized)
        .toList();
    await _prefs.setString(
      _historyKey,
      jsonEncode(history.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clearHistory() async {
    await _prefs.remove(_historyKey);
  }
}
