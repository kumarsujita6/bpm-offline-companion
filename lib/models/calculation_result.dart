/// A key-value row displayed in the calculator breakdown and printed/shared slip.
class BreakdownRow {
  const BreakdownRow({
    required this.labelEn,
    required this.labelOr,
    required this.value,
    this.isHighlighted = false,
  });

  final String labelEn;
  final String labelOr;
  final String value;
  final bool isHighlighted;
}

/// Unified calculation output consumed by Customer Summary Card, PDF generator, and text share.
class CalculationSummary {
  const CalculationSummary({
    required this.titleEn,
    required this.titleOr,
    required this.subtitleEn,
    required this.subtitleOr,
    required this.rateBadge,
    required this.youPayLabelEn,
    required this.youPayLabelOr,
    required this.youPayDisplay,
    required this.youGetLabelEn,
    required this.youGetLabelOr,
    required this.youGetDisplay,
    required this.gainLabelEn,
    required this.gainLabelOr,
    required this.gainDisplay,
    required this.tenureDisplayEn,
    required this.tenureDisplayOr,
    required this.breakdownRows,
    this.scheduleHeadersEn = const [],
    this.scheduleHeadersOr = const [],
    this.scheduleRows = const [],
    this.notesEn = const [],
    this.notesOr = const [],
  });

  final String titleEn;
  final String titleOr;
  final String subtitleEn;
  final String subtitleOr;
  final String rateBadge;
  final String youPayLabelEn;
  final String youPayLabelOr;
  final String youPayDisplay;
  final String youGetLabelEn;
  final String youGetLabelOr;
  final String youGetDisplay;
  final String gainLabelEn;
  final String gainLabelOr;
  final String gainDisplay;
  final String tenureDisplayEn;
  final String tenureDisplayOr;
  final List<BreakdownRow> breakdownRows;
  final List<String> scheduleHeadersEn;
  final List<String> scheduleHeadersOr;
  final List<List<String>> scheduleRows;
  final List<String> notesEn;
  final List<String> notesOr;
}
