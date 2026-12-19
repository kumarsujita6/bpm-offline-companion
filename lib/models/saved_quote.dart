/// Zero-PII saved calculation quote allowing BPMs to reopen, refresh against
/// current rates, and re-export/share estimates using only an optional nickname/tag.
///
/// Strictly NO customer names, Aadhaar/PAN, phone numbers, or account numbers.
class SavedQuote {
  const SavedQuote({
    required this.id,
    required this.nickname,
    required this.kind,
    required this.schemeKey,
    required this.title,
    required this.params,
    required this.payDisplay,
    required this.getDisplay,
    required this.quarterLabel,
    required this.effectiveFrom,
    required this.createdAt,
  });

  final String id;

  /// Optional non-PII tag such as `"Daughter SSA age 5"` or `"20Y Gram Santosh 1L"`.
  final String nickname;

  /// `'small_savings'` or `'pli_rpli'`.
  final String kind;

  /// Scheme/policy key (e.g., `'rd'`, `'ssa'`, `'gram_santosh'`).
  final String schemeKey;
  final String title;
  final Map<String, dynamic> params;
  final String payDisplay;
  final String getDisplay;
  final String quarterLabel;
  final String effectiveFrom;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'nickname': nickname,
        'kind': kind,
        'scheme_key': schemeKey,
        'title': title,
        'params': params,
        'pay_display': payDisplay,
        'get_display': getDisplay,
        'quarter_label': quarterLabel,
        'effective_from': effectiveFrom,
        'created_at': createdAt.toIso8601String(),
      };

  factory SavedQuote.fromJson(Map<String, dynamic> json) {
    return SavedQuote(
      id: (json['id'] as String?) ?? '',
      nickname: (json['nickname'] as String?) ?? '',
      kind: (json['kind'] as String?) ?? 'small_savings',
      schemeKey: (json['scheme_key'] as String?) ?? 'rd',
      title: (json['title'] as String?) ?? '',
      params: json['params'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['params'] as Map<String, dynamic>)
          : const {},
      payDisplay: (json['pay_display'] as String?) ?? '',
      getDisplay: (json['get_display'] as String?) ?? '',
      quarterLabel: (json['quarter_label'] as String?) ?? '',
      effectiveFrom: (json['effective_from'] as String?) ?? '',
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ?? DateTime.now(),
    );
  }
}
