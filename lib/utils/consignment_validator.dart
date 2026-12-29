/// Validates, normalizes, and classifies India Post consignment / bag / postal barcodes.
class ConsignmentValidator {
  ConsignmentValidator._();

  static final RegExp _controlCharsRegex = RegExp(r'[\x00-\x1F\x7F]');
  static final RegExp _whitespaceRegex = RegExp(r'\s+');
  static final RegExp _edgeAsterisksRegex = RegExp(r'^\*+|\*+$');
  static final RegExp _alnum13Regex = RegExp(r'^[A-Z0-9]{13}$');
  static final RegExp _upuS10Regex = RegExp(r'^[A-Z]{2}\d{9}[A-Z]{2}$');
  static final RegExp _bagLabelRegex = RegExp(r'^(LB|CB|RB|EB|TB|SB)[A-Z0-9]{11}$');
  static final RegExp _upuSearchRegex = RegExp(r'([A-Z]{2}\d{9}[A-Z]{2})');

  /// Normalizes input by stripping control chars, trimming, uppercasing,
  /// and removing leading/trailing Code 39 start/stop `*` asterisks.
  static String normalize(String input) {
    final cleaned = input
        .replaceAll(_controlCharsRegex, '')
        .trim()
        .toUpperCase()
        .replaceAll(_edgeAsterisksRegex, '')
        .trim();
    return cleaned;
  }

  /// Returns a validation error message or `null` when valid (13-char alphanumeric).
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

  /// Whether [input] matches an India Post 13-char mail bag label prefix
  /// (LB, CB, RB, EB, TB, SB).
  static bool isMailBagLabel(String input) =>
      _bagLabelRegex.hasMatch(normalize(input));

  /// Non-blocking human-readable classification tag for display badges.
  static String classifyLabel(String input) {
    if (isStandardUpuFormat(input)) return 'S10 Article';
    if (isMailBagLabel(input)) return 'Mail Bag';
    return 'Postal Code';
  }

  /// Extracts a normalized barcode value from raw 1D/2D scanner payload.
  ///
  /// Handles Code 39 `*...*` wrapping, ASCII control characters, whitespace,
  /// lowercase strings, 13-char bag IDs, and URLs/QR payloads embedding an S10 code.
  static String extractFromBarcode(String raw) {
    final compacted = raw
        .replaceAll(_controlCharsRegex, '')
        .toUpperCase()
        .replaceAll(_whitespaceRegex, '')
        .replaceAll(_edgeAsterisksRegex, '');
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
