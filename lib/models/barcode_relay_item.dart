/// Represents a single physical postal article queued in a Barcode Relay batch.
class BarcodeRelayItem {
  const BarcodeRelayItem({
    required this.articleNumber,
    required this.scannedAt,
    this.isDone = false,
  });

  final String articleNumber;
  final DateTime scannedAt;
  final bool isDone;

  BarcodeRelayItem copyWith({
    String? articleNumber,
    DateTime? scannedAt,
    bool? isDone,
  }) {
    return BarcodeRelayItem(
      articleNumber: articleNumber ?? this.articleNumber,
      scannedAt: scannedAt ?? this.scannedAt,
      isDone: isDone ?? this.isDone,
    );
  }

  Map<String, dynamic> toJson() => {
        'articleNumber': articleNumber,
        'scannedAt': scannedAt.toIso8601String(),
        'isDone': isDone,
      };

  factory BarcodeRelayItem.fromJson(Map<String, dynamic> json) {
    return BarcodeRelayItem(
      articleNumber: (json['articleNumber'] ?? '').toString().trim().toUpperCase(),
      scannedAt: DateTime.tryParse((json['scannedAt'] ?? '').toString()) ?? DateTime.now(),
      isDone: json['isDone'] == true,
    );
  }
}
