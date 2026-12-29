import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/barcode_relay_item.dart';
import '../models/barcode_relay_session.dart';
import '../utils/consignment_validator.dart';
import 'local_data_repository.dart';
import 'slip_generator.dart';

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

/// Per-code debounce helper for batch scanning feedback so repeated detections
/// of the same barcode stay quiet during [cooldown], while new codes pass immediately.
class ScanCooldownTracker {
  ScanCooldownTracker({this.cooldown = const Duration(seconds: 2)});

  final Duration cooldown;
  final Map<String, DateTime> _lastSeen = {};

  /// Returns `true` if [code] is allowed to trigger feedback/processing at [now].
  bool shouldEmit(String code, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    _lastSeen.removeWhere((_, last) => ts.difference(last) >= cooldown);
    final previous = _lastSeen[code];
    if (previous != null && ts.difference(previous) < cooldown) {
      return false;
    }
    _lastSeen[code] = ts;
    return true;
  }

  void clear() => _lastSeen.clear();
}

/// Offline local batch queue and persistence for Batch Barcode Relay.
class BarcodeRelayService {
  BarcodeRelayService({
    required this.prefs,
    this.repository,
  });

  static const String _batchStorageKey = 'bpm_barcode_relay_batch_v1';
  static final RegExp _scanPayloadRegex = RegExp(r'^[A-Z0-9\-_/.:]{4,40}$');

  final SharedPreferences prefs;
  final LocalDataRepository? repository;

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

  /// Reorders the queued batch using the already-adjusted index from [SortableList].
  Future<List<BarcodeRelayItem>> reorderBatch(int oldIndex, int newIndex) async {
    final current = loadBatch().toList();
    if (oldIndex < 0 || oldIndex >= current.length) return current;
    final clampedNew = newIndex.clamp(0, current.length - 1);
    final moved = current.removeAt(oldIndex);
    current.insert(clampedNew, moved);
    await _saveBatch(current);
    return List<BarcodeRelayItem>.unmodifiable(current);
  }

  /// Archives the current batch into structured session history if [repository] is attached.
  Future<BarcodeRelaySession?> archiveCurrentBatch({
    String? title,
    int duplicatesBlocked = 0,
  }) async {
    final items = loadBatch();
    if (items.isEmpty || repository == null) return null;
    final now = DateTime.now();
    final session = BarcodeRelaySession(
      id: now.microsecondsSinceEpoch.toString(),
      title: (title ?? 'Batch ${DateFormat('dd MMM, hh:mm a').format(now)}').trim(),
      createdAt: now,
      items: List<BarcodeRelayItem>.from(items),
      duplicatesBlocked: duplicatesBlocked,
    );
    await repository!.saveBarcodeSession(session);
    return session;
  }

  /// Exports [items] as a clean CSV manifest suitable for Excel/Google Sheets/WhatsApp.
  static String buildManifestCsv(List<BarcodeRelayItem> items) {
    final buf = StringBuffer('Sr No,Article Number,Scanned At,Relay Done\n');
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final ts = DateFormat('yyyy-MM-dd HH:mm:ss').format(item.scannedAt);
      buf.writeln('${i + 1},${item.articleNumber},$ts,${item.isDone ? 'YES' : 'NO'}');
    }
    return buf.toString();
  }

  /// Generates a printable A4 Dispatch / Barcode Manifest PDF (English-only vector table).
  static Future<Uint8List> buildManifestPdfBytes(
    List<BarcodeRelayItem> items, {
    String title = 'Barcode Relay Dispatch Manifest',
    int duplicatesBlocked = 0,
  }) async {
    final theme = await SlipGenerator.loadOfflinePdfTheme();
    final pdf = pw.Document(theme: theme);
    final generated = DateFormat('dd-MM-yyyy hh:mm a').format(DateTime.now());
    final doneCount = items.where((e) => e.isDone).length;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(26),
        build: (_) => [
          pw.Text(
            title.toUpperCase(),
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Generated: $generated  |  Articles: ${items.length}  |  Relayed: $doneCount  |  Duplicates Blocked: $duplicatesBlocked',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headers: const ['Sr No.', 'Article Number', 'Scanned Time', 'Relayed'],
            data: [
              for (var i = 0; i < items.length; i++)
                [
                  '${i + 1}',
                  items[i].articleNumber,
                  DateFormat('dd-MM-yyyy hh:mm a').format(items[i].scannedAt),
                  items[i].isDone ? 'Yes' : 'Pending',
                ],
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }
}
