import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/rates_config.dart';
import '../models/td_commission_bill.dart';
import 'slip_generator.dart';

/// Generates, previews/prints, and shares the official A4 TD Commission BPM Incentive Bill PDF.
/// English-only pure Dart `pdf` vector table for crisp multi-page pagination.
class TdBillPdfService {
  static final NumberFormat _amountFormat = NumberFormat('#,##,##0.00', 'en_IN');

  /// Formats `TD_Incentive_Bill_<Month>_<Year>.pdf` cleanly from `monthYear` (e.g. `December 2026`).
  static String buildFileName(String monthYear) {
    final sanitized = monthYear
        .trim()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    return 'TD_Incentive_Bill_${sanitized.isEmpty ? 'Draft' : sanitized}.pdf';
  }

  static String formatAmount(double value) => _amountFormat.format(value);

  /// Generates A4 portrait PDF matching the Department of Posts TD Commission Bill layout.
  /// Signature blocks and circular BO Date Stamp stay grouped together atomically so they
  /// never split across page breaks even on 40+ account bills.
  static Future<Uint8List> buildPdfBytes({
    required OfficeProfile office,
    required String monthYear,
    required DateTime billDate,
    required List<TdCommissionEntry> entries,
    TdIncentiveRules? incentiveRules,
  }) async {
    final theme = await SlipGenerator.loadOfflinePdfTheme();
    final pdf = pw.Document(theme: theme);
    final rules = incentiveRules ?? const TdIncentiveRules();

    double incentiveFor(TdCommissionEntry e) {
      final pct = rules.rateForYears(e.term.years);
      return ((e.depositAmount * pct) / 100.0 * 100).round() / 100.0;
    }

    final totalDeposit = entries.fold<double>(0.0, (sum, e) => sum + e.depositAmount);
    final totalIncentiveRaw = entries.fold<double>(0.0, (sum, e) => sum + incentiveFor(e));
    final totalIncentive = (totalIncentiveRaw * 100).round() / 100.0;

    final totalIncentiveStr = formatAmount(totalIncentive);
    final totalDepositStr = formatAmount(totalDeposit);
    final wordsOnly = '${indianRupeesToWords(totalIncentive)} Only';
    final datedStr = DateFormat('dd-MM-yyyy').format(billDate);

    final bold9 = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);
    final reg9 = const pw.TextStyle(fontSize: 9);
    final bold8 = pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold);
    final headerStyle = pw.TextStyle(fontSize: 7.2, fontWeight: pw.FontWeight.bold);
    final reg8 = const pw.TextStyle(fontSize: 8);

    const columnWidths = <int, pw.TableColumnWidth>{
      0: pw.FixedColumnWidth(26), // SR NO.
      1: pw.FlexColumnWidth(1.5), // ACCOUNT NO.
      2: pw.FlexColumnWidth(1.1), // PR NO.
      3: pw.FixedColumnWidth(54), // DATE
      4: pw.FlexColumnWidth(2.0), // NAME OF DEPOSITOR
      5: pw.FlexColumnWidth(1.3), // DEPOSIT AMOUNT
      6: pw.FixedColumnWidth(46), // TERM OF DEPOSIT
      7: pw.FixedColumnWidth(50), // RATE OF INCENTIVE
      8: pw.FlexColumnWidth(1.3), // INCENTIVE AMOUNT
    };

    pw.Widget cell(
      String text, {
      pw.TextStyle? style,
      pw.Alignment align = pw.Alignment.centerLeft,
      pw.EdgeInsets padding = const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
    }) {
      return pw.Container(
        alignment: align,
        padding: padding,
        child: pw.Text(text, style: style ?? reg8, softWrap: true),
      );
    }

    const headerPadding = pw.EdgeInsets.symmetric(horizontal: 3, vertical: 4);

    final headerRow = pw.TableRow(
      repeat: true,
      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
      children: [
        cell('SR NO.', style: headerStyle, align: pw.Alignment.center, padding: headerPadding),
        cell('ACCOUNT NO.', style: headerStyle, align: pw.Alignment.center, padding: headerPadding),
        cell('PR NO.', style: headerStyle, align: pw.Alignment.center, padding: headerPadding),
        cell('DATE', style: headerStyle, align: pw.Alignment.center, padding: headerPadding),
        cell('NAME OF DEPOSITOR', style: headerStyle, align: pw.Alignment.centerLeft, padding: headerPadding),
        cell('DEPOSIT AMOUNT', style: headerStyle, align: pw.Alignment.centerRight, padding: headerPadding),
        cell('TERM', style: headerStyle, align: pw.Alignment.center, padding: headerPadding),
        cell('RATE', style: headerStyle, align: pw.Alignment.center, padding: headerPadding),
        cell('INCENTIVE AMOUNT', style: headerStyle, align: pw.Alignment.centerRight, padding: headerPadding),
      ],
    );

    final dataRows = <pw.TableRow>[
      for (int i = 0; i < entries.length; i++)
        pw.TableRow(
          children: [
            cell('${i + 1}', align: pw.Alignment.center),
            cell(entries[i].accountNo),
            cell(entries[i].prNo),
            cell(entries[i].formattedDate, align: pw.Alignment.center),
            cell(entries[i].depositorName),
            cell(formatAmount(entries[i].depositAmount), align: pw.Alignment.centerRight),
            cell(entries[i].term.label, align: pw.Alignment.center),
            cell('${rules.rateForYears(entries[i].term.years).toStringAsFixed(1)}%', align: pw.Alignment.center),
            cell(formatAmount(incentiveFor(entries[i])), align: pw.Alignment.centerRight),
          ],
        ),
    ];

    final totalRow = pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.grey100),
      children: [
        cell('', style: bold8),
        cell('TOTAL', style: bold8, align: pw.Alignment.center),
        cell('', style: bold8),
        cell('', style: bold8),
        cell('${entries.length} Account(s)', style: bold8),
        cell(totalDepositStr, style: bold8, align: pw.Alignment.centerRight),
        cell('', style: bold8),
        cell('', style: bold8),
        cell(totalIncentiveStr, style: bold8, align: pw.Alignment.centerRight),
      ],
    );

    // Atomic certification + 3-step signature sequence + circular BO Date Stamp
    // (1: BPM acceptance -> 2: SPM approval -> 3: BPM receipt).
    final footerSignatureBlock = pw.Container(
      margin: const pw.EdgeInsets.only(top: 14),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            '1. Certified that all the above mentioned accounts are opened at Branch Office and not through any SAS agents.',
            style: reg9,
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            '2. Certified that incentive for above mentioned accounts are not taken earlier.',
            style: reg9,
          ),
          pw.SizedBox(height: 14),
          // Step 1: BPM Acceptance Request
          pw.Text(
            'Please give the acceptance of incentive amount Rs. $totalIncentiveStr',
            style: reg9,
          ),
          pw.SizedBox(height: 2),
          pw.Text('Rupees $wordsOnly', style: bold9),
          pw.SizedBox(height: 18),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text('Signature of BPM ${office.formattedBo}', style: bold9),
          ),
          pw.SizedBox(height: 10),
          pw.Divider(thickness: 0.5, color: PdfColors.grey600),
          pw.SizedBox(height: 10),
          // Step 2: SPM Acceptance Granted (amount & words in RED)
          pw.RichText(
            text: pw.TextSpan(
              style: reg9,
              children: [
                const pw.TextSpan(text: 'Acceptance granted for the amount of '),
                pw.TextSpan(
                  text: 'Rs. $totalIncentiveStr',
                  style: pw.TextStyle(
                    color: PdfColors.red700,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 2),
          pw.RichText(
            text: pw.TextSpan(
              style: reg9,
              children: [
                const pw.TextSpan(text: 'Rupees '),
                pw.TextSpan(
                  text: wordsOnly,
                  style: pw.TextStyle(
                    color: PdfColors.red700,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text('Signature of SPM ${office.formattedSo}', style: bold9),
          ),
          pw.SizedBox(height: 10),
          pw.Divider(thickness: 0.5, color: PdfColors.grey600),
          pw.SizedBox(height: 10),
          // Step 3: Final BPM Receipt + Circular BO Date Stamp placeholder (24mm diameter)
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Container(
                width: 24 * PdfPageFormat.mm,
                height: 24 * PdfPageFormat.mm,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  shape: pw.BoxShape.circle,
                  border: pw.Border.all(color: PdfColors.grey800, width: 0.8),
                ),
                child: pw.Text(
                  'BO Date Stamp',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey800),
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    pw.Text(
                      'Received incentive amount of Rs. $totalIncentiveStr',
                      style: reg9,
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text('Rupees $wordsOnly', style: bold9),
                    pw.SizedBox(height: 22),
                    pw.Align(
                      alignment: pw.Alignment.centerRight,
                      child: pw.Text('Signature of BPM ${office.formattedBo}', style: bold9),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(26, 26, 26, 28),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
          ),
        ),
        build: (context) => [
          // Official centered bold header with wrapping for long BO/SO/HO names
          pw.Center(
            child: pw.Column(
              children: [
                pw.Text(
                  'DEPARTMENT OF POST, INDIA',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'TD COMMISSION BPM INCENTIVE BILL',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  office.bannerLine,
                  textAlign: pw.TextAlign.center,
                  softWrap: true,
                  style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Divider(thickness: 1, color: PdfColors.black),
          pw.SizedBox(height: 4),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'FOR THE MONTH OF: ${monthYear.toUpperCase()}',
                style: bold9,
              ),
              pw.Text(
                'DATED: $datedStr',
                style: bold9,
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.6),
            columnWidths: columnWidths,
            children: [
              headerRow,
              ...dataRows,
              totalRow,
            ],
          ),
          // Kept as a single atomic child so MultiPage never splits signatures/stamp across pages.
          footerSignatureBlock,
        ],
      ),
    );

    return pdf.save();
  }

  static Future<void> previewOrPrintPdf({
    required OfficeProfile office,
    required String monthYear,
    required DateTime billDate,
    required List<TdCommissionEntry> entries,
    TdIncentiveRules? incentiveRules,
  }) async {
    final fileName = buildFileName(monthYear);
    await Printing.layoutPdf(
      name: fileName,
      format: PdfPageFormat.a4,
      onLayout: (_) => buildPdfBytes(
        office: office,
        monthYear: monthYear,
        billDate: billDate,
        entries: entries,
        incentiveRules: incentiveRules,
      ),
    );
  }

  static Future<void> sharePdf({
    required OfficeProfile office,
    required String monthYear,
    required DateTime billDate,
    required List<TdCommissionEntry> entries,
    TdIncentiveRules? incentiveRules,
  }) async {
    final fileName = buildFileName(monthYear);
    final bytes = await buildPdfBytes(
      office: office,
      monthYear: monthYear,
      billDate: billDate,
      entries: entries,
      incentiveRules: incentiveRules,
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'application/pdf',
            name: fileName,
          ),
        ],
        subject: fileName,
        text: 'TD Commission BPM Incentive Bill ($monthYear) - ${office.formattedBo}',
      ),
    );
  }
}
