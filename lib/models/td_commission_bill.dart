import 'package:intl/intl.dart';

/// Term options and commission rates for India Post TD Commission Bill.
enum TdTermOption {
  oneYear(1, '1 Year', 0.5),
  twoYear(2, '2 Year', 1.0),
  threeYear(3, '3 Year', 1.0),
  fiveYear(5, '5 Year', 2.0);

  const TdTermOption(this.years, this.label, this.ratePercent);

  final int years;
  final String label;
  final double ratePercent;

  static TdTermOption fromYears(int years) {
    return TdTermOption.values.firstWhere(
      (t) => t.years == years,
      orElse: () => TdTermOption.oneYear,
    );
  }
}

/// Persistent Branch Office, Sub Office, and Head Office details.
class OfficeProfile {
  const OfficeProfile({
    this.boName = '',
    this.soName = '',
    this.hoName = '',
  });

  final String boName;
  final String soName;
  final String hoName;

  bool get isComplete =>
      boName.trim().isNotEmpty &&
      soName.trim().isNotEmpty &&
      hoName.trim().isNotEmpty;

  String get formattedBo => _formatOffice(boName, 'B.O.');
  String get formattedSo => _formatOffice(soName, 'S.O.');
  String get formattedHo => _formatOffice(hoName, 'H.O.');

  String get bannerLine => '$formattedBo | $formattedSo | $formattedHo';

  static String _formatOffice(String raw, String suffix) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '__________ $suffix';
    final cleaned = trimmed
        .replaceAll(RegExp(r'\s*(?:B\.?O\.?|S\.?O\.?|H\.?O\.?)$', caseSensitive: false), '')
        .trim();
    return cleaned.isEmpty ? '__________ $suffix' : '$cleaned $suffix';
  }

  OfficeProfile copyWith({
    String? boName,
    String? soName,
    String? hoName,
  }) {
    return OfficeProfile(
      boName: boName ?? this.boName,
      soName: soName ?? this.soName,
      hoName: hoName ?? this.hoName,
    );
  }

  Map<String, dynamic> toJson() => {
        'bo_name': boName,
        'so_name': soName,
        'ho_name': hoName,
      };

  factory OfficeProfile.fromJson(Map<String, dynamic> json) {
    return OfficeProfile(
      boName: (json['bo_name'] as String?) ?? '',
      soName: (json['so_name'] as String?) ?? '',
      hoName: (json['ho_name'] as String?) ?? '',
    );
  }
}

/// Single TD account entry inside a monthly BPM incentive bill draft.
class TdCommissionEntry {
  const TdCommissionEntry({
    required this.id,
    required this.accountNo,
    required this.prNo,
    required this.date,
    required this.depositorName,
    required this.depositAmount,
    required this.term,
  });

  final String id;
  final String accountNo;
  final String prNo;
  final DateTime date;
  final String depositorName;
  final double depositAmount;
  final TdTermOption term;

  double get ratePercent => term.ratePercent;

  /// Incentive rounded accurately to 2 decimal places.
  double get incentiveAmount =>
      ((depositAmount * ratePercent) / 100.0 * 100).round() / 100.0;

  String get formattedDate => DateFormat('dd-MM-yyyy').format(date);

  TdCommissionEntry copyWith({
    String? id,
    String? accountNo,
    String? prNo,
    DateTime? date,
    String? depositorName,
    double? depositAmount,
    TdTermOption? term,
  }) {
    return TdCommissionEntry(
      id: id ?? this.id,
      accountNo: accountNo ?? this.accountNo,
      prNo: prNo ?? this.prNo,
      date: date ?? this.date,
      depositorName: depositorName ?? this.depositorName,
      depositAmount: depositAmount ?? this.depositAmount,
      term: term ?? this.term,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'account_no': accountNo,
        'pr_no': prNo,
        'date_iso': date.toIso8601String(),
        'depositor_name': depositorName,
        'deposit_amount': depositAmount,
        'term_years': term.years,
      };

  factory TdCommissionEntry.fromJson(Map<String, dynamic> json) {
    final parsedDate = DateTime.tryParse((json['date_iso'] as String?) ?? '') ??
        DateTime.now();
    return TdCommissionEntry(
      id: (json['id'] as String?) ?? '',
      accountNo: (json['account_no'] as String?) ?? '',
      prNo: (json['pr_no'] as String?) ?? '',
      date: parsedDate,
      depositorName: (json['depositor_name'] as String?) ?? '',
      depositAmount: (json['deposit_amount'] as num?)?.toDouble() ?? 0.0,
      term: TdTermOption.fromYears((json['term_years'] as num?)?.toInt() ?? 1),
    );
  }
}

/// Converts an amount into Indian English Rupees words (Crore / Lakh / Thousand / Hundred).
String indianRupeesToWords(double amount) {
  if (amount.isNaN || amount.isInfinite || amount <= 0) {
    return 'Zero';
  }
  final totalPaise = (amount * 100).round();
  final rupees = totalPaise ~/ 100;
  final paise = totalPaise % 100;

  final rupeeWords = rupees == 0 ? 'Zero' : _convertIndianWholeNumber(rupees);
  if (paise == 0) {
    return rupeeWords;
  }
  final paiseWords = _convertBelowThousand(paise);
  return '$rupeeWords and $paiseWords Paise';
}

String _convertIndianWholeNumber(int number) {
  if (number == 0) return '';
  final parts = <String>[];

  final crore = number ~/ 10000000;
  final remAfterCrore = number % 10000000;
  if (crore > 0) {
    final croreWords =
        crore >= 1000 ? _convertIndianWholeNumber(crore) : _convertBelowThousand(crore);
    parts.add('$croreWords Crore');
  }

  final lakh = remAfterCrore ~/ 100000;
  final remAfterLakh = remAfterCrore % 100000;
  if (lakh > 0) {
    parts.add('${_convertBelowThousand(lakh)} Lakh');
  }

  final thousand = remAfterLakh ~/ 1000;
  final belowThousand = remAfterLakh % 1000;
  if (thousand > 0) {
    parts.add('${_convertBelowThousand(thousand)} Thousand');
  }

  if (belowThousand > 0) {
    parts.add(_convertBelowThousand(belowThousand));
  }

  return parts.join(' ');
}

const List<String> _ones = [
  '',
  'One',
  'Two',
  'Three',
  'Four',
  'Five',
  'Six',
  'Seven',
  'Eight',
  'Nine',
  'Ten',
  'Eleven',
  'Twelve',
  'Thirteen',
  'Fourteen',
  'Fifteen',
  'Sixteen',
  'Seventeen',
  'Eighteen',
  'Nineteen',
];

const List<String> _tens = [
  '',
  '',
  'Twenty',
  'Thirty',
  'Forty',
  'Fifty',
  'Sixty',
  'Seventy',
  'Eighty',
  'Ninety',
];

String _convertBelowThousand(int n) {
  final parts = <String>[];
  final hundreds = n ~/ 100;
  final rem = n % 100;
  if (hundreds > 0) {
    parts.add('${_ones[hundreds]} Hundred');
  }
  if (rem > 0) {
    if (rem < 20) {
      parts.add(_ones[rem]);
    } else {
      final t = _tens[rem ~/ 10];
      final o = _ones[rem % 10];
      parts.add(o.isEmpty ? t : '$t $o');
    }
  }
  return parts.join(' ');
}
