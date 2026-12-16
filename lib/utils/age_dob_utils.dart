import 'dart:math' as math;

import 'package:flutter/services.dart';

/// Result of parsing a `DD-MM-YYYY` date-of-birth string.
class DobParseResult {
  const DobParseResult({
    this.date,
    this.ageNextBirthday,
    this.error,
    this.isIncomplete = false,
  });

  final DateTime? date;
  final int? ageNextBirthday;
  final String? error;
  final bool isIncomplete;

  bool get isValid => date != null && ageNextBirthday != null && error == null;
}

/// Computes Age on Next Birthday (ANB) per India Post PLI/RPLI rules:
/// - If today is the exact birthday (`month == dob.month && day == dob.day`),
///   returns `completedYears`.
/// - Otherwise (before or after birthday in the current year, even by 1 day),
///   returns `completedYears + 1`.
int calculateAgeNextBirthday(DateTime dob, {DateTime? referenceDate}) {
  final ref = referenceDate ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final birth = DateTime(dob.year, dob.month, dob.day);
  if (birth.isAfter(today)) {
    throw ArgumentError('Date of birth cannot be in the future.');
  }

  var completedYears = today.year - birth.year;
  final beforeBirthdayThisYear =
      today.month < birth.month ||
      (today.month == birth.month && today.day < birth.day);
  if (beforeBirthdayThisYear) {
    completedYears -= 1;
  }

  final isExactBirthday = today.month == birth.month && today.day == birth.day;
  return isExactBirthday ? completedYears : completedYears + 1;
}

/// Formats a [DateTime] as `DD-MM-YYYY`.
String formatDobDdmmyyyy(DateTime date) {
  final dd = date.day.toString().padLeft(2, '0');
  final mm = date.month.toString().padLeft(2, '0');
  final yyyy = date.year.toString().padLeft(4, '0');
  return '$dd-$mm-$yyyy';
}

/// Parses and strictly validates a `DD-MM-YYYY` date string against [referenceDate].
DobParseResult parseDobDdmmyyyy(String raw, {DateTime? referenceDate}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return const DobParseResult(isIncomplete: true);
  }

  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 8) {
    return const DobParseResult(isIncomplete: true);
  }

  final match = RegExp(r'^(\d{2})-(\d{2})-(\d{4})$').firstMatch(trimmed);
  if (match == null) {
    return const DobParseResult(error: 'Use DD-MM-YYYY format.');
  }

  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = int.parse(match.group(3)!);

  if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) {
    return const DobParseResult(error: 'Enter a valid calendar date.');
  }

  final candidate = DateTime(year, month, day);
  if (candidate.year != year ||
      candidate.month != month ||
      candidate.day != day) {
    return const DobParseResult(error: 'Invalid date for that month/year.');
  }

  final ref = referenceDate ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  if (candidate.isAfter(today)) {
    return const DobParseResult(error: 'Date of birth cannot be in the future.');
  }

  final anb = calculateAgeNextBirthday(candidate, referenceDate: today);
  return DobParseResult(
    date: candidate,
    ageNextBirthday: anb,
  );
}

/// Formats numeric input automatically as `DD-MM-YYYY` with smooth backspace handling.
class DdmmyyyyInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final rawText = newValue.text;
    final rawCursor = newValue.selection.baseOffset.clamp(0, rawText.length);

    // Count how many digits appeared before the cursor in the edited text.
    var digitsBeforeCursor = 0;
    for (var i = 0; i < rawCursor; i++) {
      if (_isDigit(rawText.codeUnitAt(i))) {
        digitsBeforeCursor++;
      }
    }

    final digitsOnly = rawText.replaceAll(RegExp(r'\D'), '');
    final truncated =
        digitsOnly.length > 8 ? digitsOnly.substring(0, 8) : digitsOnly;
    digitsBeforeCursor = math.min(digitsBeforeCursor, truncated.length);

    final formatted = _insertDashes(truncated);
    final mappedCursor = _cursorOffsetForDigitCount(formatted, digitsBeforeCursor);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: mappedCursor),
    );
  }

  static bool _isDigit(int codeUnit) => codeUnit >= 48 && codeUnit <= 57;

  static String _insertDashes(String digits) {
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) buf.write('-');
      buf.write(digits[i]);
    }
    return buf.toString();
  }

  static int _cursorOffsetForDigitCount(String formatted, int targetDigits) {
    if (targetDigits <= 0) return 0;
    var seen = 0;
    for (var i = 0; i < formatted.length; i++) {
      if (_isDigit(formatted.codeUnitAt(i))) {
        seen++;
        if (seen == targetDigits) {
          return i + 1;
        }
      }
    }
    return formatted.length;
  }
}
