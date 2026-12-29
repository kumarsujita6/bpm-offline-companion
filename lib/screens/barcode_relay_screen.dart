import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/barcode_relay_item.dart';
import '../services/barcode_relay_service.dart';
import '../services/device_bridge.dart';
import '../theme/app_theme.dart';
import '../utils/consignment_validator.dart';
import '../widgets/motion_ui/motion_ui.dart';
import 'barcode_display_screen.dart';

/// Auto-uppercases article input while stripping whitespace and edge Code 39 asterisks.
class _UpperCaseTrimFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cleaned = newValue.text
        .toUpperCase()
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAll(RegExp(r'^\*+|\*+$'), '');
    final clampedOffset = newValue.selection.baseOffset.clamp(0, cleaned.length);
    return TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(offset: clampedOffset),
    );
  }
}

class BarcodeRelayScreen extends StatefulWidget {
  const BarcodeRelayScreen({
    super.key,
    required this.relayService,
    this.enableScanner = true,
    this.startWithFrontCamera = false,
  });

  final BarcodeRelayService relayService;
  final bool enableScanner;
  final bool startWithFrontCamera;

  /// Explicit list of 1D India Post/postal and 2D symbologies enabled offline.
  static const List<BarcodeFormat> supportedFormats = [
    BarcodeFormat.code128,
    BarcodeFormat.code39,
    BarcodeFormat.code93,
    BarcodeFormat.itf14,
    BarcodeFormat.codabar,
    BarcodeFormat.ean13,
    BarcodeFormat.ean8,
    BarcodeFormat.upcA,
    BarcodeFormat.upcE,
    BarcodeFormat.qrCode,
    BarcodeFormat.dataMatrix,
  ];

  /// Creates a responsive, offline-ready scanner controller tuned for 1D India Post barcodes.
  static MobileScannerController createRelayScannerController({
    CameraFacing facing = CameraFacing.back,
  }) {
    return MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      detectionTimeoutMs: 250,
      cameraResolution: const Size(1280, 720),
      facing: facing,
      autoZoom: false,
      formats: supportedFormats,
    );
  }

  @override
  State<BarcodeRelayScreen> createState() => _BarcodeRelayScreenState();
}

class _BarcodeRelayScreenState extends State<BarcodeRelayScreen>
    with WidgetsBindingObserver {
  final _manualFormKey = GlobalKey<FormState>();
  late final TextEditingController _manualCtrl;
  MobileScannerController? _scannerController;

  late List<BarcodeRelayItem> _items;
  int _duplicatesBlocked = 0;
  bool _isProcessingScan = false;
  bool _showScanFlash = false;
  String? _scanFlashCode;
  Timer? _scanFlashTimer;

  final ScanCooldownTracker _duplicateCooldown = ScanCooldownTracker(
    cooldown: const Duration(seconds: 2),
  );
  final ScanCooldownTracker _invalidCooldown = ScanCooldownTracker(
    cooldown: const Duration(seconds: 2),
  );
  double _zoomScale = 0.0;
  Offset? _focusTapPoint;
  Timer? _focusIndicatorTimer;
  bool _isCameraPaused = false;
  bool _scannerPausedForRelay = false;
  bool _isAppInBackground = false;
  late CameraFacing _preferredFacing =
      widget.startWithFrontCamera ? CameraFacing.front : CameraFacing.back;

  bool get _shouldScannerRun =>
      !_isCameraPaused && !_scannerPausedForRelay && !_isAppInBackground;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _manualCtrl = TextEditingController();
    _items = widget.relayService.loadBatch();

    if (widget.enableScanner) {
      _scannerController = BarcodeRelayScreen.createRelayScannerController(
        facing: _preferredFacing,
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scanFlashTimer?.cancel();
    _focusIndicatorTimer?.cancel();
    _manualCtrl.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _scannerController;
    if (controller == null) return;

    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _isAppInBackground = true;
        if (controller.value.hasCameraPermission) {
          unawaited(_stopScannerSafely());
        }
      case AppLifecycleState.resumed:
        _isAppInBackground = false;
        if (controller.value.hasCameraPermission) {
          unawaited(_startScannerIfAllowed());
        }
    }
  }

  Future<void> _stopScannerSafely() async {
    final controller = _scannerController;
    if (controller == null) return;
    final dir = controller.value.cameraDirection;
    if (dir == CameraFacing.front || dir == CameraFacing.back) {
      _preferredFacing = dir;
    }
    try {
      await controller.stop();
    } catch (_) {}
    if (mounted && _zoomScale != 0.0) {
      setState(() => _zoomScale = 0.0);
    }
  }

  Future<void> _startScannerIfAllowed() async {
    final controller = _scannerController;
    if (controller == null || !_shouldScannerRun || !mounted) return;
    if (controller.value.isRunning || controller.value.isStarting) return;
    try {
      await controller.start(cameraDirection: _preferredFacing);
    } catch (_) {}
  }

  Future<void> _toggleCameraPause() async {
    HapticFeedback.selectionClick();
    final nextPaused = !_isCameraPaused;
    setState(() => _isCameraPaused = nextPaused);
    if (nextPaused) {
      await _stopScannerSafely();
    } else {
      await _startScannerIfAllowed();
    }
  }

  void _triggerScanSuccessFeedback(String articleNumber) {
    HapticFeedback.mediumImpact();
    unawaited(DeviceBridge.playScanTone(isDuplicate: false));
    _scanFlashTimer?.cancel();
    setState(() {
      _showScanFlash = true;
      _scanFlashCode = articleNumber;
    });
    _scanFlashTimer = Timer(const Duration(milliseconds: 550), () {
      if (!mounted) return;
      setState(() => _showScanFlash = false);
    });
  }

  void _showDuplicateToast(String articleNumber, {bool enforceCooldown = true}) {
    if (enforceCooldown && !_duplicateCooldown.shouldEmit(articleNumber)) {
      return;
    }
    HapticFeedback.heavyImpact();
    unawaited(DeviceBridge.playScanTone(isDuplicate: true));
    if (!mounted) return;
    setState(() => _duplicatesBlocked++);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Already scanned: $articleNumber'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1500),
        ),
      );
  }

  void _showInvalidToast(String rawCandidate) {
    final key = rawCandidate.isEmpty ? '_empty_' : rawCandidate;
    if (!_invalidCooldown.shouldEmit(key)) return;
    final preview = rawCandidate.length > 24
        ? '${rawCandidate.substring(0, 24)}…'
        : rawCandidate;
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            preview.isEmpty
                ? 'Ignored unreadable barcode'
                : 'Ignored invalid code: $preview',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1500),
        ),
      );
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessingScan || !_shouldScannerRun) return;
    _isProcessingScan = true;
    try {
      String? firstInvalid;
      for (final barcode in capture.barcodes) {
        final raw = barcode.rawValue ?? barcode.displayValue ?? '';
        if (raw.trim().isEmpty) continue;

        final result = await widget.relayService.addArticle(raw);
        if (!mounted) return;

        switch (result.status) {
          case BatchAddStatus.added:
            setState(() => _items = result.items);
            _triggerScanSuccessFeedback(result.articleNumber);
            return;
          case BatchAddStatus.duplicate:
            _showDuplicateToast(result.articleNumber);
            return;
          case BatchAddStatus.invalid:
            firstInvalid ??= result.articleNumber;
            continue;
        }
      }
      if (firstInvalid != null) {
        _showInvalidToast(firstInvalid);
      }
    } finally {
      _isProcessingScan = false;
    }
  }

  Future<void> _setZoomScale(double value) async {
    final controller = _scannerController;
    final clamped = value.clamp(0.0, 1.0);
    setState(() => _zoomScale = clamped);
    if (controller == null || _isCameraPaused) return;
    try {
      await controller.setZoomScale(clamped);
    } catch (_) {}
  }

  Future<void> _handleTapToFocus(TapUpDetails details, BoxConstraints constraints) async {
    final controller = _scannerController;
    if (controller == null || _isCameraPaused) return;
    final width = constraints.maxWidth;
    final height = constraints.maxHeight;
    if (width <= 0 || height <= 0) return;

    final dx = (details.localPosition.dx / width).clamp(0.0, 1.0);
    final dy = (details.localPosition.dy / height).clamp(0.0, 1.0);

    _focusIndicatorTimer?.cancel();
    setState(() => _focusTapPoint = details.localPosition);
    _focusIndicatorTimer = Timer(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      setState(() => _focusTapPoint = null);
    });

    try {
      await controller.setFocusPoint(Offset(dx, dy));
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    final controller = _scannerController;
    if (controller == null || _isCameraPaused) return;
    try {
      await controller.switchCamera();
      final dir = controller.value.cameraDirection;
      if (dir == CameraFacing.front || dir == CameraFacing.back) {
        _preferredFacing = dir;
      }
      if (mounted && _zoomScale != 0.0) {
        setState(() => _zoomScale = 0.0);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Unable to switch camera on this device.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _handleManualAdd() async {
    FocusScope.of(context).unfocus();
    if (!_manualFormKey.currentState!.validate()) return;

    final result = await widget.relayService.addArticle(
      _manualCtrl.text,
      strictThirteenChar: true,
    );
    if (!mounted) return;

    switch (result.status) {
      case BatchAddStatus.added:
        _manualCtrl.clear();
        setState(() => _items = result.items);
        _triggerScanSuccessFeedback(result.articleNumber);
      case BatchAddStatus.duplicate:
        _showDuplicateToast(result.articleNumber, enforceCooldown: false);
      case BatchAddStatus.invalid:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(result.errorMessage ?? 'Invalid article number'),
              behavior: SnackBarBehavior.floating,
            ),
          );
    }
  }

  Future<void> _removeItem(BarcodeRelayItem item) async {
    final updated = await widget.relayService.removeArticle(item.articleNumber);
    if (!mounted) return;
    setState(() => _items = updated);
  }

  Future<void> _confirmAndClearBatch() async {
    if (_items.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Current Batch?'),
        content: Text(
          'Remove all ${_items.length} scanned article(s) from the relay queue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Batch'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final cleared = await widget.relayService.clearBatch();
    if (!mounted) return;
    setState(() {
      _items = cleared;
      _duplicatesBlocked = 0;
    });
  }

  Future<void> _exportCsv() async {
    if (_items.isEmpty) return;
    final csv = BarcodeRelayService.buildManifestCsv(_items);
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(csv),
            mimeType: 'text/csv',
            name: 'Barcode_Manifest_$stamp.csv',
          ),
        ],
        subject: 'Barcode Relay CSV Manifest ($stamp)',
      ),
    );
  }

  Future<void> _exportManifestPdf() async {
    if (_items.isEmpty) return;
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await Printing.layoutPdf(
      name: 'Barcode_Manifest_$stamp.pdf',
      onLayout: (_) => BarcodeRelayService.buildManifestPdfBytes(
        _items,
        duplicatesBlocked: _duplicatesBlocked,
      ),
    );
  }

  Future<void> _saveSessionSnapshot() async {
    final session = await widget.relayService.archiveCurrentBatch(
      duplicatesBlocked: _duplicatesBlocked,
    );
    if (!mounted || session == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved session "${session.title}" (${session.scannedCount} articles).'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _openOfficeScanRelay({int initialIndex = 0}) async {
    if (_items.isEmpty) return;

    _scannerPausedForRelay = true;
    await _stopScannerSafely();

    if (!mounted) return;
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => BarcodeDisplayScreen(
          relayService: widget.relayService,
          initialItems: _items,
          initialIndex: initialIndex,
        ),
      ),
    );

    if (!mounted) return;
    setState(() {
      _items = widget.relayService.loadBatch();
      _scannerPausedForRelay = false;
    });

    await _startScannerIfAllowed();
  }

  Future<void> _openReorderSheet() async {
    if (_items.length < 2) return;
    await showAppGlassSheet<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.65,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Reorder Relay Queue',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Drag handles to set the order for Office Scan Relay.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SortableList<BarcodeRelayItem>(
                      items: _items,
                      shrinkWrap: true,
                      accentBorderColor: AppColors.beamAccent(ctx),
                      itemKey: (item) => ValueKey('sort-${item.articleNumber}'),
                      onReorder: (oldIndex, newIndex) async {
                        final updated = await widget.relayService.reorderBatch(
                          oldIndex,
                          newIndex,
                        );
                        if (!mounted) return;
                        setState(() => _items = updated);
                        setSheetState(() {});
                      },
                      itemBuilder: (_, item, index) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: theme.brightness == Brightness.dark
                                ? Colors.white.withValues(alpha: 0.06)
                                : Colors.black.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border(ctx)),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: cs.primaryContainer,
                                child: Text(
                                  '${index + 1}',
                                  style: AppTypography.tabular(
                                    TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: cs.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.articleNumber,
                                  style: AppTypography.tabular(
                                    theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ),
                              ReorderableDragStartListener(
                                index: index,
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.drag_handle_rounded,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String get _sessionCounterLabel {
    final base = '${_items.length} scanned';
    if (_duplicatesBlocked > 0) {
      return '$base • $_duplicatesBlocked dup blocked';
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final countLabel = _duplicatesBlocked > 0
        ? _sessionCounterLabel
        : '${_items.length} ${_items.length == 1 ? 'article' : 'articles'} scanned';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Batch Barcode Relay'),
        actions: [
          if (_items.isNotEmpty)
            PopupMenuButton<String>(
              tooltip: 'Export / Session Options',
              icon: const Icon(Icons.more_vert),
              onSelected: (v) {
                switch (v) {
                  case 'csv':
                    _exportCsv();
                  case 'pdf':
                    _exportManifestPdf();
                  case 'save':
                    _saveSessionSnapshot();
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'csv',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.table_view_outlined),
                    title: Text('Share CSV Manifest'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'pdf',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.picture_as_pdf_outlined),
                    title: Text('Printable Manifest PDF'),
                  ),
                ),
                if (widget.relayService.repository != null)
                  const PopupMenuItem(
                    value: 'save',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.history),
                      title: Text('Save Session to History'),
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          // Visible session counter chip with rolling MotionNumberFlow badge
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _duplicatesBlocked > 0
                        ? cs.secondaryContainer
                        : cs.primaryContainer.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: cs.primary,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),
                        child: MotionNumberFlow(
                          value: _items.length,
                          formattedText: '${_items.length}',
                          enableFadeMask: false,
                          duration: const Duration(milliseconds: 280),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        countLabel,
                        style: AppTypography.tabular(
                          theme.textTheme.labelMedium?.copyWith(
                            color: _duplicatesBlocked > 0
                                ? cs.onSecondaryContainer
                                : cs.onPrimaryContainer,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (_items.length >= 2)
                  SpringPress(
                    onTap: _openReorderSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        border: Border.all(color: AppColors.border(context)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.swap_vert_rounded,
                            size: 16,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Reorder',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (widget.enableScanner && _scannerController != null)
            _buildScannerCard(theme, cs, countLabel),
          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              children: [
                if (_scanFlashCode != null && _items.isNotEmpty) ...[
                  BorderBeam(
                    borderRadius: AppRadii.cardBorder,
                    beamColor: const Color(0xFF22C55E),
                    triggerKey: '${_items.length}_$_scanFlashCode',
                    loop: false,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E).withValues(alpha: 0.12),
                        borderRadius: AppRadii.cardBorder,
                        border: Border.all(
                          color: const Color(0xFF22C55E).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFF22C55E),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Last scanned: $_scanFlashCode',
                              style: AppTypography.tabular(
                                theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                _buildManualEntryCard(theme),
                const SizedBox(height: 12),
                _buildBatchListCard(theme, cs),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: FilledButton.icon(
          onPressed: _items.isEmpty ? null : () => _openOfficeScanRelay(),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 15),
          ),
          icon: const Icon(Icons.qr_code_2),
          label: Text(
            _items.isEmpty
                ? 'Scan or Add Articles to Start Relay'
                : 'Start Office Scan Relay (${_items.length})',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
        ),
      ),
    );
  }

  Widget _buildScannerCard(ThemeData theme, ColorScheme cs, String countLabel) {
    final controller = _scannerController!;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _showScanFlash ? const Color(0xFF00E676) : cs.outlineVariant,
          width: _showScanFlash ? 4 : 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 205,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) => _handleTapToFocus(details, constraints),
                    child: MobileScanner(
                      controller: controller,
                      onDetect: _onDetect,
                      errorBuilder: (context, error) {
                        return ColoredBox(
                          color: Colors.black87,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    error.errorDetails?.message ??
                                        'Camera unavailable or permission denied. Use Manual Rescue Entry below.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    onPressed: _startScannerIfAllowed,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      side: const BorderSide(color: Colors.white54),
                                    ),
                                    icon: const Icon(Icons.refresh, size: 18),
                                    label: const Text('Retry Camera'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (_isCameraPaused)
                    const ColoredBox(
                      color: Color(0xE6111315),
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.pause_circle_outline,
                                color: Colors.white70,
                                size: 40,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Camera Paused',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Tap Resume Camera below to continue scanning',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    IgnorePointer(
                      child: Center(
                        child: FractionallySizedBox(
                          widthFactor: 0.88,
                          child: Container(
                            height: 104,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: _showScanFlash
                                    ? const Color(0xFF00E676)
                                    : Colors.amberAccent,
                                width: _showScanFlash ? 3.5 : 2.2,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_focusTapPoint != null && !_isCameraPaused)
                    Positioned(
                      left: (_focusTapPoint!.dx - 22).clamp(0, constraints.maxWidth - 44),
                      top: (_focusTapPoint!.dy - 22).clamp(0, constraints.maxHeight - 44),
                      child: IgnorePointer(
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white, width: 2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  if (_showScanFlash)
                    IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _showScanFlash ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 120),
                        child: Container(
                          color: const Color(0xFF00C853).withValues(alpha: 0.28),
                          alignment: Alignment.center,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B5E20),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.check_circle,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Added ${_scanFlashCode ?? ''}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          countLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: controller,
            builder: (context, state, _) {
              final effectiveDirection =
                  state.cameraDirection == CameraFacing.front ||
                          state.cameraDirection == CameraFacing.back
                      ? state.cameraDirection
                      : _preferredFacing;
              final isFrontCamera = effectiveDirection == CameraFacing.front;
              final torchAvailable =
                  !_isCameraPaused && state.torchState != TorchState.unavailable;
              final torchOn = state.torchState == TorchState.on;

              return Container(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: AppActionButton(
                            label: _isCameraPaused
                                ? 'Resume Camera'
                                : 'Pause Camera',
                            minHeight: 42,
                            isPrimary: _isCameraPaused,
                            icon: MorphIcon(
                              icon: _isCameraPaused
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                              stateKey: _isCameraPaused,
                              size: 19,
                              color: _isCameraPaused ? cs.onPrimary : cs.onSurface,
                            ),
                            onPressed: _toggleCameraPause,
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppActionButton(
                          label: isFrontCamera ? 'Front' : 'Rear',
                          minHeight: 42,
                          isPrimary: false,
                          icon: MorphIcon(
                            icon: isFrontCamera
                                ? Icons.camera_front_rounded
                                : Icons.camera_rear_rounded,
                            stateKey: isFrontCamera,
                            size: 18,
                          ),
                          onPressed: _isCameraPaused ? null : _switchCamera,
                        ),
                        if (!isFrontCamera) ...[
                          const SizedBox(width: 8),
                          AppIconButton(
                            tooltip: torchOn
                                ? 'Turn Off Flashlight'
                                : 'Turn On Flashlight',
                            icon: torchOn ? Icons.flash_on : Icons.flash_off,
                            stateKey: torchOn,
                            size: 42,
                            iconSize: 19,
                            color: torchOn ? AppColors.amberAccent : cs.onSurface,
                            onPressed: torchAvailable
                                ? () => controller.toggleTorch()
                                : null,
                          ),
                        ],
                      ],
                    ),
                    if (!_isCameraPaused) ...[
                      const SizedBox(height: 2),
                      SizedBox(
                        height: 28,
                        child: Row(
                          children: [
                            Icon(
                              Icons.zoom_in,
                              size: 16,
                              color: cs.onSurfaceVariant,
                            ),
                            Expanded(
                              child: Slider(
                                value: _zoomScale,
                                onChanged: state.isRunning ? _setZoomScale : null,
                              ),
                            ),
                            SizedBox(
                              width: 36,
                              child: Text(
                                '${(_zoomScale * 100).round()}%',
                                textAlign: TextAlign.end,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildManualEntryCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Form(
          key: _manualFormKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Manual Rescue Entry (Torn / Unreadable Label)',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _manualCtrl,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 13,
                      inputFormatters: [_UpperCaseTrimFormatter()],
                      decoration: const InputDecoration(
                        labelText: '13-Char Article No.',
                        hintText: 'e.g. EE123456789IN',
                        border: OutlineInputBorder(),
                        isDense: true,
                        counterText: '',
                        prefixIcon: Icon(Icons.edit_outlined),
                      ),
                      validator: (val) => ConsignmentValidator.validate(val ?? ''),
                      onFieldSubmitted: (_) => _handleManualAdd(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  AppActionButton(
                    label: 'Add',
                    minHeight: 48,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    icon: const Icon(Icons.add, size: 18),
                    onPressed: _handleManualAdd,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBatchListCard(ThemeData theme, ColorScheme cs) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.playlist_add_check, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Queued Batch (${_items.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_items.isNotEmpty)
                  TextButton.icon(
                    onPressed: _confirmAndClearBatch,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('Clear Batch'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Point the camera at Speed Post / Regd Post barcodes to scan back-to-back, or use Manual Rescue Entry above.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (var i = 0; i < _items.length; i++) ...[
                Dismissible(
                  key: ValueKey('relay-${_items[i].articleNumber}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 16),
                    decoration: BoxDecoration(
                      color: cs.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.delete, color: cs.onErrorContainer),
                  ),
                  onDismissed: (_) => _removeItem(_items[i]),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    onTap: () => _openOfficeScanRelay(initialIndex: i),
                    leading: CircleAvatar(
                      radius: 16,
                      backgroundColor: _items[i].isDone
                          ? const Color(0xFF2E7D32)
                          : cs.primaryContainer,
                      child: _items[i].isDone
                          ? const Icon(Icons.check, size: 16, color: Colors.white)
                          : Text(
                              '${i + 1}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                    ),
                    title: Text(
                      _items[i].articleNumber,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                    subtitle: Text(
                      '${ConsignmentValidator.classifyLabel(_items[i].articleNumber)} • ${_items[i].isDone ? 'Scanned in Relay • ' : ''}Added ${DateFormat('hh:mm a').format(_items[i].scannedAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove article',
                      icon: Icon(
                        Icons.close,
                        size: 20,
                        color: cs.onSurfaceVariant,
                      ),
                      onPressed: () => _removeItem(_items[i]),
                    ),
                  ),
                ),
                if (i < _items.length - 1) const Divider(height: 4),
              ],
          ],
        ),
      ),
    );
  }
}
