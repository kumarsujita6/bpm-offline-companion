import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/article_tracking.dart';
import '../models/barcode_relay_item.dart';
import '../services/barcode_relay_service.dart';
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
  });

  final BarcodeRelayService relayService;
  final bool enableScanner;

  @override
  State<BarcodeRelayScreen> createState() => _BarcodeRelayScreenState();
}

class _BarcodeRelayScreenState extends State<BarcodeRelayScreen> {
  final _manualFormKey = GlobalKey<FormState>();
  late final TextEditingController _manualCtrl;
  MobileScannerController? _scannerController;

  late List<BarcodeRelayItem> _items;
  bool _isProcessingScan = false;
  bool _showScanFlash = false;
  String? _scanFlashCode;
  Timer? _scanFlashTimer;

  String? _lastDuplicateCode;
  DateTime? _lastDuplicateToastAt;
  bool _scannerPausedForRelay = false;

  @override
  void initState() {
    super.initState();
    _manualCtrl = TextEditingController();
    _items = widget.relayService.loadBatch();

    if (widget.enableScanner) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        detectionTimeoutMs: 450,
        facing: CameraFacing.back,
        formats: const [
          BarcodeFormat.code128,
          BarcodeFormat.code39,
          BarcodeFormat.code93,
          BarcodeFormat.codabar,
          BarcodeFormat.ean13,
          BarcodeFormat.qrCode,
          BarcodeFormat.dataMatrix,
        ],
      );
    }
  }

  @override
  void dispose() {
    _scanFlashTimer?.cancel();
    _manualCtrl.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  void _triggerScanSuccessFeedback(String articleNumber) {
    HapticFeedback.mediumImpact();
    _scanFlashTimer?.cancel();
    setState(() {
      _showScanFlash = true;
      _scanFlashCode = articleNumber;
    });
    _scanFlashTimer = Timer(const Duration(milliseconds: 550), () {
      if (!mounted) return;
      setState(() {
        _showScanFlash = false;
      });
    });
  }

  void _showDuplicateToast(String articleNumber) {
    final now = DateTime.now();
    if (_lastDuplicateCode == articleNumber &&
        _lastDuplicateToastAt != null &&
        now.difference(_lastDuplicateToastAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastDuplicateCode = articleNumber;
    _lastDuplicateToastAt = now;
    if (!mounted) return;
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
    if (_isProcessingScan || _scannerPausedForRelay) return;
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
    if (controller == null) return;
    try {
      await controller.switchCamera();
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
    setState(() => _items = cleared);
  }

  Future<void> _openOfficeScanRelay({int initialIndex = 0}) async {
    if (_items.isEmpty) return;
    final controller = _scannerController;
    final resumeDirection =
        controller?.value.cameraDirection == CameraFacing.front
            ? CameraFacing.front
            : CameraFacing.back;

    _scannerPausedForRelay = true;
    if (controller != null) {
      try {
        await controller.stop();
      } catch (_) {}
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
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

    if (controller != null) {
      try {
        await controller.start(cameraDirection: resumeDirection);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final countLabel =
        '${_items.length} ${_items.length == 1 ? 'article' : 'articles'} scanned';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Batch Barcode Relay'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: cs.onPrimary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  countLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: cs.onPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (widget.enableScanner && _scannerController != null)
            _buildScannerCard(theme, cs, countLabel),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                _buildManualEntryCard(theme),
                const SizedBox(height: 14),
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
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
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
            height: 210,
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
              final isFrontCamera = state.cameraDirection == CameraFacing.front;
              final torchAvailable = state.torchState != TorchState.unavailable;
              final torchOn = state.torchState == TorchState.on;

              return Container(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _switchCamera,
                        icon: const Icon(Icons.cameraswitch),
                        label: Text(
                          isFrontCamera
                              ? 'Front Cam (Tabletop)'
                              : 'Switch Camera (Rear)',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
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
