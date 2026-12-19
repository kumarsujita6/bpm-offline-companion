import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/app_info.dart';
import '../models/calculation_result.dart';

/// Generates offline WhatsApp text slips, rasterized PNG-to-PDF customer pitch slips
/// (preserving HarfBuzz Odia conjunct shaping), and supplies cached TTF theme data
/// for the English-only TD Commission Bill vector PDF.
class SlipGenerator {
  static Future<pw.ThemeData>? _cachedThemeFuture;

  /// Loads bundled TTF fonts from assets for English-only vector PDFs (TD Commission Bill).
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
    String? effectiveFrom,
    String? officeFooter,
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
    buf.writeln(
      effectiveFrom != null && effectiveFrom.trim().isNotEmpty
          ? 'Rates: $quarterLabel (Effective: $effectiveFrom)'
          : 'Rates: $quarterLabel',
    );
    buf.writeln('Generated: ${DateFormat('dd-MMM-yyyy HH:mm').format(DateTime.now())}');
    buf.writeln(isOdia ? AppInfo.slipDisclaimerOr : AppInfo.slipDisclaimerEn);
    buf.writeln(officeFooter ?? AppInfo.slipFooter);
    return buf.toString().trim();
  }

  /// Wraps a HarfBuzz-shaped Flutter `RepaintBoundary` PNG snapshot inside a clean
  /// portrait A4 PDF page so Odia conjuncts/matras stay 100% accurate in print/PDF viewers.
  static Future<Uint8List> buildPdfFromImageBytes(
    Uint8List pngBytes, {
    PdfPageFormat pageFormat = PdfPageFormat.a4,
  }) async {
    final pdf = pw.Document();
    final image = pw.MemoryImage(pngBytes);

    pdf.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.all(18),
        build: (context) => pw.Container(
          color: PdfColors.white,
          alignment: pw.Alignment.topCenter,
          child: pw.Image(
            image,
            fit: pw.BoxFit.contain,
            alignment: pw.Alignment.topCenter,
          ),
        ),
      ),
    );

    return pdf.save();
  }

  static Future<void> shareTextSlip(
    CalculationSummary summary, {
    required bool isOdia,
    required String quarterLabel,
    String? effectiveFrom,
    String? officeFooter,
  }) async {
    final text = buildTextSlip(
      summary,
      isOdia: isOdia,
      quarterLabel: quarterLabel,
      effectiveFrom: effectiveFrom,
      officeFooter: officeFooter,
    );
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: isOdia ? summary.titleOr : summary.titleEn,
      ),
    );
  }

  /// Shares a captured pitch slip PNG directly (ideal for WhatsApp on rural phones).
  static Future<void> shareSlipImage(
    Uint8List pngBytes, {
    required String title,
  }) async {
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final fileName = 'PostOffice_Quote_$stamp.png';
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            pngBytes,
            mimeType: 'image/png',
            name: fileName,
          ),
        ],
        subject: title,
        text: title,
      ),
    );
  }

  /// Opens the native print/save dialog using the HarfBuzz-shaped rasterized PNG inside PDF.
  static Future<void> printOrSaveImagePdf(
    Uint8List pngBytes, {
    required String filePrefix,
  }) async {
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await Printing.layoutPdf(
      name: '${filePrefix}_$stamp.pdf',
      format: PdfPageFormat.a4,
      onLayout: (format) => buildPdfFromImageBytes(
        pngBytes,
        pageFormat: format,
      ),
    );
  }
}
