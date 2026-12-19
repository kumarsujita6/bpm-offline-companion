import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/barcode_relay_item.dart';
import '../services/barcode_relay_service.dart';
import '../services/device_bridge.dart';
import '../utils/consignment_validator.dart';
import 'barcode_display_screen.dart';

/// Auto-uppercases article input while stripping whitespace safely.
class _UpperCaseTrimFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cleaned = newValue.text.toUpperCase().replaceAll(RegExp(r'\s+'), '');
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

  /// Creates an energy-efficient scanner controller tuned to prevent overheating.
  static MobileScannerController createRelayScannerController({
    CameraFacing facing = CameraFacing.back,
  }) {
    return MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      detectionTimeoutMs: 750,
      cameraResolution: const Size(1280, 720),
      facing: facing,
      formats: const [
        BarcodeFormat.code128,
        BarcodeFormat.qrCode,
      ],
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

  String? _lastDuplicateCode;
  DateTime? _lastDuplicateToastAt;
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

  void _showDuplicateToast(String articleNumber) {
    HapticFeedback.heavyImpact();
    unawaited(DeviceBridge.playScanTone(isDuplicate: true));
    final now = DateTime.now();
    if (_lastDuplicateCode == articleNumber &&
        _lastDuplicateToastAt != null &&
        now.difference(_lastDuplicateToastAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastDuplicateCode = articleNumber;
    _lastDuplicateToastAt = now;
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

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessingScan || !_shouldScannerRun) return;
    _isProcessingScan = true;
    try {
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
            continue;
        }
      }
    } finally {
      _isProcessingScan = false;
    }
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
        _showDuplicateToast(result.articleNumber);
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
      CupertinoPageRoute<void>(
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
          // Visible session counter chip (dark/light high-contrast!)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: _duplicatesBlocked > 0
                      ? cs.secondaryContainer
                      : cs.primaryContainer.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  countLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: _duplicatesBlocked > 0
                        ? cs.onSecondaryContainer
                        : cs.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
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
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: controller,
                  onDetect: _onDetect,
                  errorBuilder: (context, error) {
                    return ColoredBox(
                      color: Colors.black87,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            error.errorDetails?.message ??
                                'Camera unavailable or permission denied. Use Manual Rescue Entry below.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    );
                  },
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
                      child: Container(
                        width: 240,
                        height: 110,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: _showScanFlash
                                ? const Color(0xFF00E676)
                                : Colors.amberAccent,
                            width: _showScanFlash ? 3.5 : 2.5,
                          ),
                          borderRadius: BorderRadius.circular(12),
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
                child: Row(
                  children: [
                    Expanded(
                      child: _isCameraPaused
                          ? FilledButton.icon(
                              onPressed: _toggleCameraPause,
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text(
                                'Resume Camera',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            )
                          : FilledButton.tonalIcon(
                              onPressed: _toggleCameraPause,
                              icon: const Icon(Icons.pause_rounded),
                              label: const Text(
                                'Pause Camera',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: _isCameraPaused ? null : _switchCamera,
                      icon: const Icon(Icons.cameraswitch),
                      label: Text(
                        isFrontCamera ? 'Front' : 'Rear',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (!isFrontCamera) ...[
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: torchOn
                            ? 'Turn Off Flashlight'
                            : 'Turn On Flashlight',
                        onPressed:
                            torchAvailable ? () => controller.toggleTorch() : null,
                        icon: Icon(torchOn ? Icons.flash_on : Icons.flash_off),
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
                  FilledButton.icon(
                    onPressed: _handleManualAdd,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Add'),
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
                      '${_items[i].isDone ? 'Scanned in Relay • ' : ''}Added ${DateFormat('hh:mm a').format(_items[i].scannedAt)}',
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
