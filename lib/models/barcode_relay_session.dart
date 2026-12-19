import 'barcode_relay_item.dart';

/// Persisted Barcode Relay scan session snapshot (for audit history & manifest export).
class BarcodeRelaySession {
  const BarcodeRelaySession({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.items,
    this.duplicatesBlocked = 0,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final List<BarcodeRelayItem> items;
  final int duplicatesBlocked;

  int get scannedCount => items.length;
  int get doneCount => items.where((e) => e.isDone).length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'created_at': createdAt.toIso8601String(),
        'duplicates_blocked': duplicatesBlocked,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory BarcodeRelaySession.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
            .whereType<Map<String, dynamic>>()
            .map(BarcodeRelayItem.fromJson)
            .toList()
        : <BarcodeRelayItem>[];
    return BarcodeRelaySession(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Scan Session',
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ?? DateTime.now(),
      items: items,
      duplicatesBlocked: (json['duplicates_blocked'] as num?)?.toInt() ?? 0,
    );
  }
}
