import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Formats an integer or decimal rupee amount using Indian digit grouping (`1,00,000`).
String formatIndianNumber(num value, {int decimals = 0}) {
  final pattern = decimals > 0 ? '#,##,##0.${'0' * decimals}' : '#,##,##0';
  return NumberFormat(pattern, 'en_IN').format(value);
}

/// Safely parses an Indian-formatted numeric string (strips commas, `₹`, and whitespace).
double? parseIndianAmount(String raw) {
  final cleaned = raw.replaceAll('₹', '').replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  final val = double.tryParse(cleaned);
  if (val == null || !val.isFinite) return null;
  return val;
}

/// Live `TextInputFormatter` that applies Indian numbering commas (`1,00,000`)
/// while typing or pasting, preserving cursor position smoothly.
class IndianCurrencyInputFormatter extends TextInputFormatter {
  IndianCurrencyInputFormatter({
    this.allowDecimal = false,
    this.maxDigits = 9,
  });

  final bool allowDecimal;
  final int maxDigits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    final rawCursor = newValue.selection.baseOffset.clamp(0, raw.length);

    // Count significant numeric characters before cursor.
    var significantBefore = 0;
    for (var i = 0; i < rawCursor; i++) {
      final ch = raw[i];
      if (_isDigit(ch) || (allowDecimal && ch == '.')) {
        significantBefore++;
      }
    }

    final filteredBuf = StringBuffer();
    var seenDot = false;
    var intDigits = 0;
    var decDigits = 0;

    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (_isDigit(ch)) {
        if (!seenDot) {
          if (intDigits < maxDigits) {
            filteredBuf.write(ch);
            intDigits++;
          }
        } else if (decDigits < 2) {
          filteredBuf.write(ch);
          decDigits++;
        }
      } else if (allowDecimal && ch == '.' && !seenDot) {
        seenDot = true;
        filteredBuf.write('.');
      }
    }

    final clean = filteredBuf.toString();
    if (clean.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final dotIdx = clean.indexOf('.');
    final intPartRaw = dotIdx == -1 ? clean : clean.substring(0, dotIdx);
    final decPart = dotIdx == -1 ? '' : clean.substring(dotIdx);

    // Strip leading zeros except when single zero.
    final intPartStripped = intPartRaw.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final formattedInt = _formatIndianIntString(intPartStripped);
    final formatted = '$formattedInt$decPart';

    final mappedCursor = _offsetForSignificantCount(formatted, significantBefore);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: mappedCursor),
    );
  }

  static bool _isDigit(String ch) {
    final c = ch.codeUnitAt(0);
    return c >= 48 && c <= 57;
  }

  /// Applies Indian grouping (`12,34,56,789`) directly on a digit-only string.
  static String _formatIndianIntString(String digits) {
    if (digits.length <= 3) return digits;
    final lastThree = digits.substring(digits.length - 3);
    final rest = digits.substring(0, digits.length - 3);
    final groups = <String>[];
    var end = rest.length;
    while (end > 0) {
      final start = end - 2 < 0 ? 0 : end - 2;
      groups.add(rest.substring(start, end));
      end = start;
    }
    return '${groups.reversed.join(',')},$lastThree';
  }

  int _offsetForSignificantCount(String formatted, int target) {
    if (target <= 0) return 0;
    var count = 0;
    for (var i = 0; i < formatted.length; i++) {
      final ch = formatted[i];
      if (_isDigit(ch) || (allowDecimal && ch == '.')) {
        count++;
        if (count == target) return i + 1;
      }
    }
    return formatted.length;
  }
}
