import 'package:intl/intl.dart';

import '../constants/app_info.dart';

/// Visual semantic tone derived from India Post tracking status text.
enum TrackingStatusTone {
  delivered,
  outForDelivery,
  exception,
  inTransit,
}

/// Validates and normalizes India Post 13-character consignment numbers.
class ConsignmentValidator {
  ConsignmentValidator._();

  static final RegExp _alnum13Regex = RegExp(r'^[A-Z0-9]{13}$');
  static final RegExp _upuS10Regex = RegExp(r'^[A-Z]{2}\d{9}[A-Z]{2}$');
  static final RegExp _upuSearchRegex = RegExp(r'([A-Z]{2}\d{9}[A-Z]{2})');

  static String normalize(String input) => input.trim().toUpperCase();

  /// Returns a validation error message or `null` when valid.
  static String? validate(String input) {
    final normalized = normalize(input);
    if (normalized.isEmpty) {
      return 'Enter a 13-character consignment number';
    }
    if (normalized.length != 13) {
      return 'Consignment number must be exactly 13 characters';
    }
    if (!_alnum13Regex.hasMatch(normalized)) {
      return 'Use only letters and digits (e.g., EE123456789IN)';
    }
    return null;
  }

  /// Whether [input] strictly matches the standard UPU S10 pattern (AA123456789BB).
  static bool isStandardUpuFormat(String input) =>
      _upuS10Regex.hasMatch(normalize(input));

  /// Extracts a consignment number from raw scanner payload (1D barcode or QR text).
  static String extractFromBarcode(String raw) {
    final compacted = raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (validate(compacted) == null) {
      return compacted;
    }
    final match = _upuSearchRegex.firstMatch(raw.toUpperCase());
    if (match != null) {
      return match.group(1)!;
    }
    return compacted;
  }
}

/// Classifies tracking event / status text for color-coded UI indicators.
TrackingStatusTone classifyTrackingStatus(String statusText) {
  final lower = statusText.toLowerCase();
  if (lower.contains('item delivered') ||
      lower.contains('delivered(addressee)') ||
      RegExp(r'\bdelivered\b').hasMatch(lower) && !lower.contains('not delivered') && !lower.contains('out for')) {
    return TrackingStatusTone.delivered;
  }
  if (lower.contains('out for delivery')) {
    return TrackingStatusTone.outForDelivery;
  }
  if (lower.contains('not delivered') ||
      lower.contains('insufficient address') ||
      lower.contains('refused') ||
      lower.contains('door locked') ||
      lower.contains('returned to sender') ||
      lower.contains('missent') ||
      lower.contains('unclaimed')) {
    return TrackingStatusTone.exception;
  }
  return TrackingStatusTone.inTransit;
}

class TrackingEvent {
  const TrackingEvent({
    required this.date,
    required this.time,
    required this.office,
    required this.event,
  });

  final String date;
  final String time;
  final String office;
  final String event;

  String get formattedDateTime {
    if (date.isEmpty) return time;
    if (time.isEmpty) return date;
    return '$date • $time';
  }

  Map<String, dynamic> toJson() => {
        'date': date,
        'time': time,
        'office': office,
        'event': event,
      };

  factory TrackingEvent.fromJson(Map<String, dynamic> json) {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
      return '';
    }

    return TrackingEvent(
      date: pick(['date', 'Date', 'eventDate', 'event_date']),
      time: pick(['time', 'Time', 'eventTime', 'event_time']),
      office: pick(['office', 'Office', 'location', 'Location']),
      event: pick(['event', 'Event', 'eventDetails', 'event_details', 'status']),
    );
  }
}

class TrackingSummary {
  const TrackingSummary({
    this.bookedAt = '',
    this.bookedOn = '',
    this.destinationPincode = '',
    this.tariff = '',
    this.articleType = '',
    this.deliveryLocation = '',
    this.currentStatus = '',
  });

  final String bookedAt;
  final String bookedOn;
  final String destinationPincode;
  final String tariff;
  final String articleType;
  final String deliveryLocation;
  final String currentStatus;

  TrackingSummary copyWith({
    String? bookedAt,
    String? bookedOn,
    String? destinationPincode,
    String? tariff,
    String? articleType,
    String? deliveryLocation,
    String? currentStatus,
  }) {
    return TrackingSummary(
      bookedAt: bookedAt ?? this.bookedAt,
      bookedOn: bookedOn ?? this.bookedOn,
      destinationPincode: destinationPincode ?? this.destinationPincode,
      tariff: tariff ?? this.tariff,
      articleType: articleType ?? this.articleType,
      deliveryLocation: deliveryLocation ?? this.deliveryLocation,
      currentStatus: currentStatus ?? this.currentStatus,
    );
  }

  Map<String, dynamic> toJson() => {
        'bookedAt': bookedAt,
        'bookedOn': bookedOn,
        'destinationPincode': destinationPincode,
        'tariff': tariff,
        'articleType': articleType,
        'deliveryLocation': deliveryLocation,
        'currentStatus': currentStatus,
      };

  factory TrackingSummary.fromJson(Map<String, dynamic> json) {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
      return '';
    }

    return TrackingSummary(
      bookedAt: pick(['bookedAt', 'booked_at', 'Booked At']),
      bookedOn: pick(['bookedOn', 'booked_on', 'Booked On']),
      destinationPincode: pick([
        'destinationPincode',
        'destination_pincode',
        'Destination Pincode',
        'Destination PIN',
      ]),
      tariff: pick(['tariff', 'Tariff']),
      articleType: pick(['articleType', 'article_type', 'Article Type']),
      deliveryLocation: pick([
        'deliveryLocation',
        'delivery_location',
        'Delivery Location',
      ]),
      currentStatus: pick([
        'currentStatus',
        'current_status',
        'Current Status',
        'status',
      ]),
    );
  }
}

class ArticleTrackingResult {
  const ArticleTrackingResult({
    required this.consignmentNumber,
    this.customerNote = '',
    required this.summary,
    required this.events,
    required this.fetchedAt,
  });

  final String consignmentNumber;
  final String customerNote;
  final TrackingSummary summary;
  final List<TrackingEvent> events;
  final DateTime fetchedAt;

  String get effectiveStatus {
    if (summary.currentStatus.trim().isNotEmpty) {
      return summary.currentStatus.trim();
    }
    if (events.isNotEmpty) {
      return events.first.event;
    }
    return 'Saved Offline';
  }

  ArticleTrackingResult copyWith({
    String? consignmentNumber,
    String? customerNote,
    TrackingSummary? summary,
    List<TrackingEvent>? events,
    DateTime? fetchedAt,
  }) {
    return ArticleTrackingResult(
      consignmentNumber: consignmentNumber ?? this.consignmentNumber,
      customerNote: customerNote ?? this.customerNote,
      summary: summary ?? this.summary,
      events: events ?? this.events,
      fetchedAt: fetchedAt ?? this.fetchedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'consignmentNumber': consignmentNumber,
        'customerNote': customerNote,
        'summary': summary.toJson(),
        'events': events.map((e) => e.toJson()).toList(),
        'fetchedAt': fetchedAt.toIso8601String(),
      };

  factory ArticleTrackingResult.fromJson(Map<String, dynamic> json) {
    final rawEvents = json['events'];
    final parsedEvents = rawEvents is List
        ? rawEvents
            .whereType<Map<String, dynamic>>()
            .map(TrackingEvent.fromJson)
            .where((e) =>
                e.date.isNotEmpty ||
                e.time.isNotEmpty ||
                e.office.isNotEmpty ||
                e.event.isNotEmpty)
            .toList()
        : <TrackingEvent>[];

    final summaryMap = json['summary'] is Map<String, dynamic>
        ? json['summary'] as Map<String, dynamic>
        : <String, dynamic>{};

    return ArticleTrackingResult(
      consignmentNumber: ConsignmentValidator.normalize(
        (json['consignmentNumber'] ?? json['consignment_number'] ?? '').toString(),
      ),
      customerNote: (json['customerNote'] ?? json['customer_note'] ?? '').toString().trim(),
      summary: TrackingSummary.fromJson(summaryMap),
      events: sortEventsNewestFirst(parsedEvents),
      fetchedAt: DateTime.tryParse((json['fetchedAt'] ?? '').toString()) ?? DateTime.now(),
    );
  }

  /// Clean WhatsApp-ready tracking summary text for customers.
  String buildShareText() {
    final sb = StringBuffer()
      ..writeln('India Post Tracking Update')
      ..writeln('Consignment No.: $consignmentNumber');
    if (customerNote.isNotEmpty) {
      sb.writeln('Customer / Note: $customerNote');
    }
    if (summary.articleType.isNotEmpty) {
      sb.writeln('Article Type: ${summary.articleType}');
    }
    sb.writeln('Current Status: $effectiveStatus');

    final origin = summary.bookedAt.isNotEmpty ? summary.bookedAt : 'Origin P.O.';
    final destParts = <String>[
      if (summary.deliveryLocation.isNotEmpty) summary.deliveryLocation,
      if (summary.destinationPincode.isNotEmpty) 'PIN ${summary.destinationPincode}',
    ];
    if (summary.bookedAt.isNotEmpty || destParts.isNotEmpty) {
      final dest = destParts.isNotEmpty ? destParts.join(' - ') : 'Destination';
      sb.writeln('Route: $origin -> $dest');
    }
    if (summary.bookedOn.isNotEmpty) {
      sb.writeln('Booked On: ${summary.bookedOn}');
    }
    if (summary.tariff.isNotEmpty) {
      sb.writeln('Tariff: ${summary.tariff}');
    }
    if (events.isNotEmpty) {
      sb.writeln();
      sb.writeln('Latest Updates:');
      for (final ev in events.take(5)) {
        final officePart = ev.office.isNotEmpty ? ' | ${ev.office}' : '';
        sb.writeln('- ${ev.formattedDateTime}$officePart: ${ev.event}');
      }
    }
    sb.writeln();
    sb.write(AppInfo.slipFooter);
    return sb.toString();
  }
}

/// Orders tracking events with the newest event on top when timestamps parse reliably.
List<TrackingEvent> sortEventsNewestFirst(List<TrackingEvent> events) {
  if (events.length <= 1) return List<TrackingEvent>.unmodifiable(events);

  final indexed = <({TrackingEvent event, DateTime? timestamp, int index})>[
    for (var i = 0; i < events.length; i++)
      (
        event: events[i],
        timestamp: _parseEventDateTime(events[i].date, events[i].time),
        index: i,
      ),
  ];

  final allParsed = indexed.every((item) => item.timestamp != null);
  if (allParsed) {
    indexed.sort((a, b) {
      final cmp = b.timestamp!.compareTo(a.timestamp!);
      if (cmp != 0) return cmp;
      // Preserve reverse-chronological DOM order on equal timestamps:
      // if DOM was ascending, later index is newer.
      return b.index.compareTo(a.index);
    });
    return indexed.map((item) => item.event).toList(growable: false);
  }

  final firstTs = indexed.first.timestamp;
  final lastTs = indexed.last.timestamp;
  if (firstTs != null && lastTs != null && firstTs.isBefore(lastTs)) {
    return events.reversed.toList(growable: false);
  }

  return List<TrackingEvent>.unmodifiable(events);
}

DateTime? _parseEventDateTime(String dateStr, String timeStr) {
  final cleanDate = dateStr.trim();
  if (cleanDate.isEmpty) return null;

  final cleanTime = timeStr.trim();
  final combined = cleanTime.isEmpty ? cleanDate : '$cleanDate $cleanTime';

  const dateTimePatterns = [
    'dd/MM/yyyy HH:mm:ss',
    'dd-MM-yyyy HH:mm:ss',
    'yyyy-MM-dd HH:mm:ss',
    'dd/MM/yyyy HH:mm',
    'dd-MM-yyyy HH:mm',
    'dd/MM/yyyy hh:mm:ss a',
    'dd-MM-yyyy hh:mm:ss a',
    'dd/MM/yyyy hh:mm a',
    'dd-MM-yyyy hh:mm a',
    'dd MMM yyyy HH:mm:ss',
    'dd MMM yyyy HH:mm',
  ];

  for (final pattern in dateTimePatterns) {
    try {
      return DateFormat(pattern, 'en_US').parseStrict(combined);
    } catch (_) {
      // Try next format.
    }
  }

  const dateOnlyPatterns = [
    'dd/MM/yyyy',
    'dd-MM-yyyy',
    'yyyy-MM-dd',
    'dd MMM yyyy',
  ];

  for (final pattern in dateOnlyPatterns) {
    try {
      return DateFormat(pattern, 'en_US').parseStrict(cleanDate);
    } catch (_) {
      // Try next format.
    }
  }

  return DateTime.tryParse(cleanDate);
}
