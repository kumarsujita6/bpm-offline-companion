import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_info.dart';
import '../models/calculation_result.dart';
import '../services/slip_generator.dart';
import '../theme/app_theme.dart';
import '../widgets/motion_ui/motion_ui.dart';

/// Real, visible preview screen rendering the Customer Pitch Slip via Flutter's
/// HarfBuzz text shaping engine (`NotoSans` + `NotoSansOriya`) inside a solid white
/// `RepaintBoundary`. Captures high-res PNG for WhatsApp sharing and embeds it cleanly
/// inside PDFs so Odia vowel signs and conjuncts never break.
class SlipPreviewScreen extends StatefulWidget {
  const SlipPreviewScreen({
    super.key,
    required this.summary,
    required this.quarterLabel,
    this.effectiveFrom,
    this.officeFooter,
    this.initialIsOdia = false,
  });

  final CalculationSummary summary;
  final String quarterLabel;
  final String? effectiveFrom;
  final String? officeFooter;
  final bool initialIsOdia;

  @override
  State<SlipPreviewScreen> createState() => _SlipPreviewScreenState();
}

class _SlipPreviewScreenState extends State<SlipPreviewScreen> {
  static const int _maxComfortablePngBytes = 2500000; // ~2.5 MB guard for 3–4 GB RAM phones
  final GlobalKey _boundaryKey = GlobalKey();
  late bool _isOdia = widget.initialIsOdia;
  bool _isBusy = false;

  Future<Uint8List> _captureSlipPng() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) {
      throw StateError('Slip preview was closed before capture.');
    }
    final ctx = _boundaryKey.currentContext;
    if (ctx == null || !ctx.mounted) {
      throw StateError('Slip preview is not ready to capture yet.');
    }
    final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      throw StateError('RepaintBoundary not found.');
    }

    Future<Uint8List> encodeAt(double ratio) async {
      final image = await boundary.toImage(pixelRatio: ratio);
      try {
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData == null) {
          throw StateError('PNG encoding returned empty data.');
        }
        return byteData.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    }

    try {
      final bytes = await encodeAt(3.0);
      if (bytes.length > _maxComfortablePngBytes) {
        return await encodeAt(2.5);
      }
      return bytes;
    } catch (_) {
      return await encodeAt(2.5);
    }
  }

  Future<void> _handleShareImage() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final png = await _captureSlipPng();
      await SlipGenerator.shareSlipImage(
        png,
        title: _isOdia ? widget.summary.titleOr : widget.summary.titleEn,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not export slip image: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handlePrintPdf() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final png = await _captureSlipPng();
      await SlipGenerator.printOrSaveImagePdf(
        png,
        filePrefix: 'IndiaPost_Quote',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not generate PDF: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleShareText() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await SlipGenerator.shareTextSlip(
        widget.summary,
        isOdia: _isOdia,
        quarterLabel: widget.quarterLabel,
        effectiveFrom: widget.effectiveFrom,
        officeFooter: widget.officeFooter,
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isOdia ? 'ସ୍ଲିପ ପ୍ରିଭ୍ୟୁ' : 'Slip Preview'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: SizedBox(
              width: 112,
              child: AppSlidingPill(
                labels: const ['EN', 'ଓଡ଼ିଆ'],
                selectedIndex: _isOdia ? 1 : 0,
                height: 36,
                onChanged: (idx) => setState(() => _isOdia = idx == 1),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: AppIconButton(
              tooltip: _isOdia ? 'ଟେକ୍ସଟ ସେୟାର' : 'Share Text',
              icon: Icons.text_snippet_outlined,
              size: 38,
              iconSize: 18,
              onPressed: _isBusy ? null : _handleShareText,
            ),
          ),
        ],
      ),
      body: AppAmbientBackdrop(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: RepaintBoundary(
                key: _boundaryKey,
                child: Material(
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(14),
                  elevation: 0,
                  child: _PrintableSlipContent(
                    summary: widget.summary,
                    isOdia: _isOdia,
                    quarterLabel: widget.quarterLabel,
                    effectiveFrom: widget.effectiveFrom,
                    officeFooter: widget.officeFooter ?? AppInfo.slipFooter,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          border: Border.all(
            color: isDark ? AppColors.darkBorderStrong : AppColors.lightBorder,
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                Expanded(
                  child: AppActionButton(
                    label: _isOdia ? 'ଇମେଜ ସେୟାର' : 'Share Image',
                    icon: _isBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.share, size: 18),
                    onPressed: _isBusy ? null : _handleShareImage,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppActionButton(
                    label: _isOdia ? 'PDF / ପ୍ରିଣ୍ଟ' : 'Save / Print PDF',
                    isPrimary: false,
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    onPressed: _isBusy ? null : _handlePrintPdf,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PrintableSlipContent extends StatelessWidget {
  const _PrintableSlipContent({
    required this.summary,
    required this.isOdia,
    required this.quarterLabel,
    required this.effectiveFrom,
    required this.officeFooter,
  });

  final CalculationSummary summary;
  final bool isOdia;
  final String quarterLabel;
  final String? effectiveFrom;
  final String officeFooter;

  static const _fontFallback = <String>['NotoSansOriya'];
  static const _primaryRed = Color(0xFFB71C1C);
  static const _amberBg = Color(0xFFFFF8E1);
  static const _amberBadge = Color(0xFFFFE082);
  static const _borderGrey = Color(0xFFDADCE0);
  static const _darkText = Color(0xFF14161A);
  static const _mutedText = Color(0xFF4A4F57);

  TextStyle _ts({
    double size = 12,
    FontWeight weight = FontWeight.w400,
    Color color = _darkText,
    double height = 1.32,
  }) {
    return TextStyle(
      fontFamily: 'NotoSans',
      fontFamilyFallback: _fontFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = isOdia ? summary.titleOr : summary.titleEn;
    final subtitle = isOdia ? summary.subtitleOr : summary.subtitleEn;
    final youPayLabel = isOdia ? summary.youPayLabelOr : summary.youPayLabelEn;
    final youGetLabel = isOdia ? summary.youGetLabelOr : summary.youGetLabelEn;
    final gainLabel = isOdia ? summary.gainLabelOr : summary.gainLabelEn;
    final tenure = isOdia ? summary.tenureDisplayOr : summary.tenureDisplayEn;
    final notes = isOdia ? summary.notesOr : summary.notesEn;
    final generatedStr = DateFormat('dd-MM-yyyy HH:mm').format(DateTime.now());
    final effectiveLabel = (effectiveFrom != null && effectiveFrom!.trim().isNotEmpty)
        ? 'Effective: $effectiveFrom'
        : quarterLabel;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderGrey, width: 1),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header banner
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _primaryRed,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isOdia
                            ? 'INDIA POST • ଡାକ ବିଭାଗ ଗ୍ରାହକ ସୂଚନା ପତ୍ର'
                            : 'INDIA POST • Customer Estimate Slip',
                        style: _ts(size: 10, weight: FontWeight.w700, color: const Color(0xFFFFFFFF)),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        title,
                        style: _ts(size: 15, weight: FontWeight.w700, color: const Color(0xFFFFFFFF)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: _ts(size: 11, color: const Color(0xFFFFEBEE)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _amberBadge,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    summary.rateBadge,
                    style: _ts(size: 10, weight: FontWeight.w700, color: _darkText),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Pay -> Get highlight box
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _amberBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _primaryRed, width: 1.2),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(youPayLabel, style: _ts(size: 10.5, weight: FontWeight.w700, color: _mutedText)),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          summary.youPayDisplay,
                          style: _ts(size: 18, weight: FontWeight.w700, color: _darkText),
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 22,
                    color: _primaryRed,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        youGetLabel,
                        textAlign: TextAlign.end,
                        style: _ts(size: 10.5, weight: FontWeight.w700, color: _mutedText),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          summary.youGetDisplay,
                          style: _ts(size: 18, weight: FontWeight.w700, color: _primaryRed),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Bonus/gain reconciliation & tenure bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6F8),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _borderGrey, width: 0.7),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 10,
              runSpacing: 4,
              children: [
                Text(
                  '$gainLabel: ${summary.gainDisplay}',
                  style: _ts(size: 11, weight: FontWeight.w700, color: _primaryRed),
                ),
                Text(
                  '${isOdia ? 'ଅବଧି' : 'Tenure'}: $tenure',
                  style: _ts(size: 11, weight: FontWeight.w700, color: _darkText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Breakdown Table
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _borderGrey, width: 0.8),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Container(
                  color: const Color(0xFFECEFF1),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isOdia ? 'ବିବରଣୀ' : 'Particulars',
                          style: _ts(size: 11, weight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        isOdia ? 'ରାଶି' : 'Amount',
                        style: _ts(size: 11, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                for (var i = 0; i < summary.breakdownRows.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: summary.breakdownRows[i].isHighlighted
                          ? const Color(0xFFFFF3E0)
                          : (i.isEven ? const Color(0xFFFFFFFF) : const Color(0xFFFAFAFA)),
                      border: const Border(top: BorderSide(color: _borderGrey, width: 0.6)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            isOdia ? summary.breakdownRows[i].labelOr : summary.breakdownRows[i].labelEn,
                            style: _ts(
                              size: 11,
                              weight: summary.breakdownRows[i].isHighlighted
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          summary.breakdownRows[i].value,
                          textAlign: TextAlign.end,
                          style: _ts(
                            size: 11,
                            weight: FontWeight.w700,
                            color: summary.breakdownRows[i].isHighlighted ? _primaryRed : _darkText,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          // Schedule Table (if present, e.g., SSA / PPF / NSC / Sumangal survival payouts)
          if (summary.scheduleRows.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              isOdia ? 'ବାର୍ଷିକ / ପର୍ଯ୍ୟାୟ ବିବରଣୀ' : 'Schedule Breakdown',
              style: _ts(size: 11.5, weight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _borderGrey, width: 0.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Container(
                    color: const Color(0xFFECEFF1),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    child: Row(
                      children: (isOdia ? summary.scheduleHeadersOr : summary.scheduleHeadersEn)
                          .map(
                            (h) => Expanded(
                              child: Text(
                                h,
                                style: _ts(size: 9.5, weight: FontWeight.w700),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  for (var i = 0; i < summary.scheduleRows.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: i.isEven ? const Color(0xFFFFFFFF) : const Color(0xFFFAFAFA),
                        border: const Border(top: BorderSide(color: _borderGrey, width: 0.5)),
                      ),
                      child: Row(
                        children: summary.scheduleRows[i]
                            .map(
                              (cell) => Expanded(
                                child: Text(cell, style: _ts(size: 9.5)),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F6F8),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: notes
                    .map(
                      (n) => Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text('• $n', style: _ts(size: 9.5, color: _mutedText)),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1, color: _borderGrey),
          const SizedBox(height: 6),
          Text(
            '$quarterLabel • $effectiveLabel • Generated: $generatedStr',
            style: _ts(size: 9, color: _mutedText),
          ),
          const SizedBox(height: 2),
          Text(
            isOdia ? AppInfo.slipDisclaimerOr : AppInfo.slipDisclaimerEn,
            style: _ts(size: 9, color: _mutedText),
          ),
          const SizedBox(height: 3),
          Text(
            officeFooter,
            style: _ts(size: 9.5, weight: FontWeight.w700, color: _darkText),
          ),
        ],
      ),
    );
  }
}
