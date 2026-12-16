/// Validates and normalizes India Post 13-character consignment / article numbers.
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
