import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/barcode_relay_item.dart';
import '../utils/consignment_validator.dart';

enum BatchAddStatus {
  added,
  duplicate,
  invalid,
}

class BatchAddResult {
  const BatchAddResult({
    required this.status,
    required this.articleNumber,
    required this.items,
    this.errorMessage,
  });

  final BatchAddStatus status;
  final String articleNumber;
  final List<BarcodeRelayItem> items;
  final String? errorMessage;
}

/// Offline local batch queue and persistence for Batch Barcode Relay.
class BarcodeRelayService {
  BarcodeRelayService({required this.prefs});

  static const String _batchStorageKey = 'bpm_barcode_relay_batch_v1';
  static final RegExp _scanPayloadRegex = RegExp(r'^[A-Z0-9\-_/]{6,32}$');

  final SharedPreferences prefs;

  List<BarcodeRelayItem> loadBatch() {
    final raw = prefs.getString(_batchStorageKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final seen = <String>{};
      final items = <BarcodeRelayItem>[];
      for (final entry in decoded.whereType<Map<String, dynamic>>()) {
        final item = BarcodeRelayItem.fromJson(entry);
        if (item.articleNumber.isEmpty || seen.contains(item.articleNumber)) {
          continue;
        }
        seen.add(item.articleNumber);
        items.add(item);
      }
      return List<BarcodeRelayItem>.unmodifiable(items);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveBatch(List<BarcodeRelayItem> items) async {
    await prefs.setString(
      _batchStorageKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  /// Normalizes and appends an article if valid and not already in the batch.
  Future<BatchAddResult> addArticle(
    String rawInput, {
    bool strictThirteenChar = false,
    DateTime? now,
  }) async {
    final candidate = strictThirteenChar
        ? ConsignmentValidator.normalize(rawInput)
        : ConsignmentValidator.extractFromBarcode(rawInput);

    if (strictThirteenChar) {
      final validationError = ConsignmentValidator.validate(candidate);
      if (validationError != null) {
        return BatchAddResult(
          status: BatchAddStatus.invalid,
          articleNumber: candidate,
          items: loadBatch(),
          errorMessage: validationError,
        );
      }
    } else if (!_scanPayloadRegex.hasMatch(candidate)) {
      return BatchAddResult(
        status: BatchAddStatus.invalid,
        articleNumber: candidate,
        items: loadBatch(),
        errorMessage: 'Unrecognized barcode format',
      );
    }

    final current = loadBatch().toList();
    final alreadyExists = current.any((item) => item.articleNumber == candidate);
    if (alreadyExists) {
      return BatchAddResult(
        status: BatchAddStatus.duplicate,
        articleNumber: candidate,
        items: List<BarcodeRelayItem>.unmodifiable(current),
      );
    }

    current.add(
      BarcodeRelayItem(
        articleNumber: candidate,
        scannedAt: now ?? DateTime.now(),
      ),
    );
    await _saveBatch(current);

    return BatchAddResult(
      status: BatchAddStatus.added,
      articleNumber: candidate,
      items: List<BarcodeRelayItem>.unmodifiable(current),
    );
  }

  Future<List<BarcodeRelayItem>> removeArticle(String articleNumber) async {
    final normalized = ConsignmentValidator.normalize(articleNumber);
    final updated = loadBatch()
        .where((item) => item.articleNumber != normalized)
        .toList(growable: false);
    await _saveBatch(updated);
    return updated;
  }

  Future<List<BarcodeRelayItem>> setArticleDone(
    String articleNumber, {
    required bool isDone,
  }) async {
    final normalized = ConsignmentValidator.normalize(articleNumber);
    final updated = loadBatch()
        .map(
          (item) => item.articleNumber == normalized
              ? item.copyWith(isDone: isDone)
              : item,
        )
        .toList(growable: false);
    await _saveBatch(updated);
    return updated;
  }

  Future<List<BarcodeRelayItem>> clearBatch() async {
    await prefs.remove(_batchStorageKey);
    return const [];
  }
}
