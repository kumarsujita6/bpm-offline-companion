import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/app_info.dart';
import '../models/calculation_result.dart';

/// Generates offline text slips and PDF customer quotes in English or Odia.
class SlipGenerator {
  static Future<pw.ThemeData>? _cachedThemeFuture;

  /// Loads bundled TTF fonts from assets so PDF export works 100% offline.
  static Future<pw.ThemeData> loadOfflinePdfTheme() {
    return _cachedThemeFuture ??= () async {
      final latinReg = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
      );
      final latinBold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
      );
      final oriyaReg = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSansOriya-Regular.ttf'),
      );
      final oriyaBold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSansOriya-Bold.ttf'),
      );

      return pw.ThemeData.withFont(
        base: latinReg,
        bold: latinBold,
        fontFallback: [oriyaReg, oriyaBold],
      );
    }();
  }

  /// Builds a concise, WhatsApp/SMS-friendly text slip for customers.
  static String buildTextSlip(
    CalculationSummary summary, {
    required bool isOdia,
    required String quarterLabel,
  }) {
    final buf = StringBuffer();
    final header = isOdia
        ? 'INDIA POST • ଡାକ ବିଭାଗ (ଅନୁମାନିତ ହିସାବ)'
        : 'INDIA POST • ${AppInfo.appName}';
    buf.writeln(header);
    buf.writeln(isOdia ? summary.titleOr : summary.titleEn);
    buf.writeln(isOdia ? summary.subtitleOr : summary.subtitleEn);
    buf.writeln('--------------------------------');
    buf.writeln(
      '${isOdia ? summary.youPayLabelOr : summary.youPayLabelEn}: ${summary.youPayDisplay}',
    );
    buf.writeln(
      '${isOdia ? summary.youGetLabelOr : summary.youGetLabelEn}: ${summary.youGetDisplay}',
    );
    buf.writeln(
      '${isOdia ? summary.gainLabelOr : summary.gainLabelEn}: ${summary.gainDisplay}',
    );
    buf.writeln(
      '${isOdia ? 'ଅବଧି' : 'Tenure'}: ${isOdia ? summary.tenureDisplayOr : summary.tenureDisplayEn}',
    );
    buf.writeln('--------------------------------');
    for (final row in summary.breakdownRows) {
      buf.writeln('${isOdia ? row.labelOr : row.labelEn}: ${row.value}');
    }
    if (summary.scheduleRows.isNotEmpty) {
      buf.writeln('--------------------------------');
      final headers = isOdia ? summary.scheduleHeadersOr : summary.scheduleHeadersEn;
      buf.writeln(headers.join(' | '));
      for (final row in summary.scheduleRows.take(10)) {
        buf.writeln(row.join(' | '));
      }
      if (summary.scheduleRows.length > 10) {
        buf.writeln('... (${summary.scheduleRows.length} rows total)');
      }
    }
    final notes = isOdia ? summary.notesOr : summary.notesEn;
    if (notes.isNotEmpty) {
      buf.writeln('--------------------------------');
      for (final n in notes) {
        buf.writeln('* $n');
      }
    }
    buf.writeln('Rates: $quarterLabel');
    buf.writeln('Generated: ${DateFormat('dd-MMM-yyyy HH:mm').format(DateTime.now())}');
    buf.writeln(isOdia ? AppInfo.slipDisclaimerOr : AppInfo.slipDisclaimerEn);
    buf.writeln(AppInfo.slipFooter);
    return buf.toString().trim();
  }

  /// Generates offline PDF bytes with bundled NotoSans + NotoSansOriya fonts.
  static Future<Uint8List> buildPdfBytes(
    CalculationSummary summary, {
    required bool isOdia,
    required String quarterLabel,
  }) async {
    final theme = await loadOfflinePdfTheme();
    final pdf = pw.Document(theme: theme);

    final primaryRed = PdfColor.fromHex('#B71C1C');
    final accentAmberBg = PdfColor.fromHex('#FFF8E1');
    final borderGrey = PdfColor.fromHex('#E0E0E0');

    final title = isOdia ? summary.titleOr : summary.titleEn;
    final subtitle = isOdia ? summary.subtitleOr : summary.subtitleEn;
    final youPayLabel = isOdia ? summary.youPayLabelOr : summary.youPayLabelEn;
    final youGetLabel = isOdia ? summary.youGetLabelOr : summary.youGetLabelEn;
    final gainLabel = isOdia ? summary.gainLabelOr : summary.gainLabelEn;
    final tenure = isOdia ? summary.tenureDisplayOr : summary.tenureDisplayEn;
    final notes = isOdia ? summary.notesOr : summary.notesEn;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: primaryRed,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        isOdia
                            ? 'INDIA POST • ଡାକ ବିଭାଗ ଗ୍ରାହକ ସୂଚନା ପତ୍ର'
                            : 'INDIA POST • Customer Estimate Slip',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        title,
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        subtitle,
                        style: const pw.TextStyle(color: PdfColors.white, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.amber200,
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Text(
                    summary.rateBadge,
                    style: pw.TextStyle(
                      color: PdfColors.black,
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: accentAmberBg,
              border: pw.Border.all(color: primaryRed, width: 1.2),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(youPayLabel, style: const pw.TextStyle(fontSize: 10)),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        summary.youPayDisplay,
                        style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8),
                  child: pw.Text(
                    '->',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: primaryRed,
                    ),
                  ),
                ),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(youGetLabel, style: const pw.TextStyle(fontSize: 10)),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        summary.youGetDisplay,
                        style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: primaryRed,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('$gainLabel: ${summary.gainDisplay}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
              pw.Text('${isOdia ? 'ଅବଧି' : 'Tenure'}: $tenure', style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: borderGrey, width: 0.6),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight},
            headers: [isOdia ? 'ବିବରଣୀ' : 'Particulars', isOdia ? 'ରାଶି' : 'Amount'],
            data: summary.breakdownRows
                .map((r) => [isOdia ? r.labelOr : r.labelEn, r.value])
                .toList(),
          ),
          if (summary.scheduleRows.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              isOdia ? 'ବାର୍ଷିକ / ପର୍ଯ୍ୟାୟ ବିବରଣୀ' : 'Schedule Breakdown',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: borderGrey, width: 0.5),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
              cellStyle: const pw.TextStyle(fontSize: 9),
              headers: isOdia ? summary.scheduleHeadersOr : summary.scheduleHeadersEn,
              data: summary.scheduleRows,
            ),
          ],
          if (notes.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            ...notes.map(
              (n) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 2),
                child: pw.Text('• $n', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
              ),
            ),
          ],
          pw.SizedBox(height: 14),
          pw.Divider(color: borderGrey),
          pw.Text(
            'Rate Reference: $quarterLabel | Generated: ${DateFormat('dd-MMM-yyyy HH:mm').format(DateTime.now())} | Indicative estimate for GDS BPM counter guidance.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            isOdia ? AppInfo.slipDisclaimerOr : AppInfo.slipDisclaimerEn,
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            AppInfo.slipFooter,
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey800,
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<void> shareTextSlip(
    CalculationSummary summary, {
    required bool isOdia,
    required String quarterLabel,
  }) async {
    final text = buildTextSlip(summary, isOdia: isOdia, quarterLabel: quarterLabel);
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: isOdia ? summary.titleOr : summary.titleEn,
      ),
    );
  }

  static Future<void> printOrSavePdf(
    CalculationSummary summary, {
    required bool isOdia,
    required String quarterLabel,
  }) async {
    await Printing.layoutPdf(
      name: 'IndiaPost_BPM_Slip_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf',
      onLayout: (_) => buildPdfBytes(
        summary,
        isOdia: isOdia,
        quarterLabel: quarterLabel,
      ),
    );
  }
}
