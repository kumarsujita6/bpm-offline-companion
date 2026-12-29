import 'dart:async';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/barcode_relay_item.dart';
import '../services/barcode_relay_service.dart';
import '../services/device_bridge.dart';

enum RelayBarcodeSymbology {
  code128,
  code39,
  qrCode,
}

class BarcodeDisplayScreen extends StatefulWidget {
  const BarcodeDisplayScreen({
    super.key,
    required this.relayService,
    required this.initialItems,
    this.initialIndex = 0,
    this.enableWakelock = true,
    this.enableMaxBrightness = true,
  });

  final BarcodeRelayService relayService;
  final List<BarcodeRelayItem> initialItems;
  final int initialIndex;
  final bool enableWakelock;
  final bool enableMaxBrightness;

  @override
  State<BarcodeDisplayScreen> createState() => _BarcodeDisplayScreenState();
}

class _BarcodeDisplayScreenState extends State<BarcodeDisplayScreen> {
  late List<BarcodeRelayItem> _items;
  late int _currentIndex;
  late final PageController _pageController;
  StreamSubscription<String>? _volumeSub;

  RelayBarcodeSymbology _symbology = RelayBarcodeSymbology.code128;
  int _autoPlaySeconds = 3;
  bool _isAutoPlayActive = false;
  int _countdownSeconds = 3;
  Timer? _autoPlayTimer;

  @override
  void initState() {
    super.initState();
    _items = List<BarcodeRelayItem>.from(widget.initialItems);
    _currentIndex = _items.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, _items.length - 1);
    _pageController = PageController(initialPage: _currentIndex);

    if (widget.enableWakelock) {
      unawaited(_setWakelock(true));
    }
    if (widget.enableMaxBrightness) {
      unawaited(DeviceBridge.setWindowBrightness(1.0));
    }
    // Optional hardware volume-button stepping (Vol+ = Next, Vol- = Prev).
    unawaited(DeviceBridge.setVolumeKeyCapture(true));
    _volumeSub = DeviceBridge.volumeKeyEvents.listen((dir) {
      if (!mounted) return;
      if (dir == 'up') {
        _goToPage(_currentIndex + 1);
      } else if (dir == 'down') {
        _goToPage(_currentIndex - 1);
      }
    });
  }

  Future<void> _setWakelock(bool enable) async {
    try {
      await WakelockPlus.toggle(enable: enable);
    } catch (_) {
      // Ignore platform channel errors in headless/test environments.
    }
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    _volumeSub?.cancel();
    unawaited(DeviceBridge.setVolumeKeyCapture(false));
    if (widget.enableMaxBrightness) {
      unawaited(DeviceBridge.setWindowBrightness(-1.0));
    }
    _pageController.dispose();
    if (widget.enableWakelock) {
      unawaited(_setWakelock(false));
    }
    super.dispose();
  }

  void _goToPage(int index) {
    if (_items.isEmpty) return;
    final clamped = index.clamp(0, _items.length - 1);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        clamped,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } else {
      setState(() => _currentIndex = clamped);
    }
  }

  void _toggleAutoPlay() {
    if (_items.length <= 1) return;
    if (_isAutoPlayActive) {
      _pauseAutoPlay();
    } else {
      if (_currentIndex >= _items.length - 1) {
        _goToPage(0);
      }
      _startAutoPlayTimer();
    }
  }

  void _setAutoPlayInterval(int seconds) {
    setState(() {
      _autoPlaySeconds = seconds;
      _countdownSeconds = seconds;
    });
    if (_isAutoPlayActive) {
      _startAutoPlayTimer();
    }
  }

  void _startAutoPlayTimer() {
    _autoPlayTimer?.cancel();
    setState(() {
      _isAutoPlayActive = true;
      _countdownSeconds = _autoPlaySeconds;
    });

    _autoPlayTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_currentIndex >= _items.length - 1) {
        _pauseAutoPlay();
        return;
      }
      if (_countdownSeconds > 1) {
        setState(() => _countdownSeconds -= 1);
      } else {
        final nextIndex = _currentIndex + 1;
        setState(() => _countdownSeconds = _autoPlaySeconds);
        _goToPage(nextIndex);
        if (nextIndex >= _items.length - 1) {
          _pauseAutoPlay();
        }
      }
    });
  }

  void _pauseAutoPlay() {
    _autoPlayTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _isAutoPlayActive = false;
      _countdownSeconds = _autoPlaySeconds;
    });
  }

  Future<void> _toggleCurrentDone() async {
    if (_items.isEmpty) return;
    final current = _items[_currentIndex];
    final nextDone = !current.isDone;
    final updated = await widget.relayService.setArticleDone(
      current.articleNumber,
      isDone: nextDone,
    );
    if (!mounted) return;
    setState(() {
      _items = updated.isNotEmpty
          ? List<BarcodeRelayItem>.from(updated)
          : _items
              .map(
                (e) => e.articleNumber == current.articleNumber
                    ? e.copyWith(isDone: nextDone)
                    : e,
              )
              .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (_items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Office Scan Relay')),
        body: const Center(
          child: Text('No articles queued in the current batch.'),
        ),
      );
    }

    final currentItem = _items[_currentIndex];
    final doneCount = _items.where((e) => e.isDone).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Office Scan Relay'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.light_mode, size: 14, color: cs.onSecondaryContainer),
                    const SizedBox(width: 4),
                    Text(
                      'Max • Awake',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSecondaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Article ${_currentIndex + 1} of ${_items.length}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: doneCount == _items.length
                          ? const Color(0xFFE8F5E9)
                          : cs.secondaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '$doneCount/${_items.length} scanned',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: doneCount == _items.length
                            ? const Color(0xFF1B5E20)
                            : cs.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (_currentIndex + 1) / _items.length,
                  minHeight: 7,
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<RelayBarcodeSymbology>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: RelayBarcodeSymbology.code128,
                    icon: Icon(Icons.view_week, size: 18),
                    label: Text('Code 128', maxLines: 1, softWrap: false),
                  ),
                  ButtonSegment(
                    value: RelayBarcodeSymbology.code39,
                    icon: Icon(Icons.barcode_reader, size: 18),
                    label: Text('Code 39', maxLines: 1, softWrap: false),
                  ),
                  ButtonSegment(
                    value: RelayBarcodeSymbology.qrCode,
                    icon: Icon(Icons.qr_code_2, size: 18),
                    label: Text('QR Code', maxLines: 1, softWrap: false),
                  ),
                ],
                selected: {_symbology},
                onSelectionChanged: (selection) {
                  setState(() => _symbology = selection.first);
                },
              ),
              const SizedBox(height: 12),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _items.length,
                  onPageChanged: (index) {
                    setState(() {
                      _currentIndex = index;
                      if (_isAutoPlayActive) {
                        _countdownSeconds = _autoPlaySeconds;
                      }
                    });
                  },
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    return Center(
                      child: SingleChildScrollView(
                        child: _WhiteBarcodeCard(
                          item: item,
                          symbology: _symbology,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: _toggleCurrentDone,
                style: FilledButton.styleFrom(
                  backgroundColor: currentItem.isDone
                      ? const Color(0xFF2E7D32)
                      : null,
                  foregroundColor: currentItem.isDone ? Colors.white : null,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: Icon(
                  currentItem.isDone
                      ? Icons.check_circle
                      : Icons.check_circle_outline,
                ),
                label: Text(
                  currentItem.isDone ? 'Scanned ✓' : 'Mark Scanned',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.timer_outlined, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _isAutoPlayActive
                              ? 'Auto-Play: next in ${_countdownSeconds}s'
                              : 'Auto-Play (Vol ± steps)',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('3s'),
                        selected: _autoPlaySeconds == 3,
                        onSelected: (_) => _setAutoPlayInterval(3),
                        visualDensity: VisualDensity.compact,
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('5s'),
                        selected: _autoPlaySeconds == 5,
                        onSelected: (_) => _setAutoPlayInterval(5),
                        visualDensity: VisualDensity.compact,
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _items.length <= 1 ? null : _toggleAutoPlay,
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: Icon(
                          _isAutoPlayActive ? Icons.pause : Icons.play_arrow,
                          size: 18,
                        ),
                        label: Text(_isAutoPlayActive ? 'Pause' : 'Auto'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        onPressed: _currentIndex > 0
                            ? () => _goToPage(_currentIndex - 1)
                            : null,
                        icon: const Icon(Icons.arrow_back),
                        label: const Text(
                          'Previous',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: _currentIndex < _items.length - 1
                            ? () => _goToPage(_currentIndex + 1)
                            : null,
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text(
                          'Next',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pure white (`#FFFFFF`) high-contrast card with wide quiet-zone border for
/// reliable reading by handheld/tabletop laser & optical office scanners.
class _WhiteBarcodeCard extends StatelessWidget {
  const _WhiteBarcodeCard({
    required this.item,
    required this.symbology,
  });

  final BarcodeRelayItem item;
  final RelayBarcodeSymbology symbology;

  @override
  Widget build(BuildContext context) {
    final isQr = symbology == RelayBarcodeSymbology.qrCode;
    final barcodeType = switch (symbology) {
      RelayBarcodeSymbology.code128 => Barcode.code128(),
      RelayBarcodeSymbology.code39 => Barcode.code39(),
      RelayBarcodeSymbology.qrCode => Barcode.qrCode(),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: item.isDone
              ? const Color(0xFF2E7D32)
              : const Color(0xFFD6D6D6),
          width: item.isDone ? 2.5 : 1.5,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (item.isDone) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle, size: 15, color: Color(0xFF1B5E20)),
                  SizedBox(width: 5),
                  Text(
                    'Done / Scanned',
                    style: TextStyle(
                      color: Color(0xFF1B5E20),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          Container(
            color: const Color(0xFFFFFFFF),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            alignment: Alignment.center,
            child: BarcodeWidget(
              barcode: barcodeType,
              data: item.articleNumber,
              color: const Color(0xFF000000),
              backgroundColor: const Color(0xFFFFFFFF),
              drawText: false,
              width: isQr ? 210 : double.infinity,
              height: isQr ? 210 : 150,
              errorBuilder: (_, error) => Text(
                'Unable to encode barcode: $error',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFB71C1C),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          SelectableText(
            item.articleNumber,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF000000),
              fontSize: 25,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
