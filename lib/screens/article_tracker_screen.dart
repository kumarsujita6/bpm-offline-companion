import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/article_tracking.dart';
import '../services/article_tracking_service.dart';

/// Auto-uppercases consignment input while stripping whitespace safely.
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

class ArticleTrackerScreen extends StatefulWidget {
  const ArticleTrackerScreen({
    super.key,
    required this.trackingService,
    this.urlLauncher,
  });

  static const String officialTrackingUrl =
      'https://www.indiapost.gov.in/_layouts/15/DOP.Portal.Tracking/TrackConsignment.aspx';
  static const String fallbackHomeUrl = 'https://www.indiapost.gov.in/';

  final ArticleTrackingService trackingService;
  final Future<bool> Function(Uri uri, LaunchMode mode)? urlLauncher;

  @override
  State<ArticleTrackerScreen> createState() => _ArticleTrackerScreenState();
}

class _ArticleTrackerScreenState extends State<ArticleTrackerScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _consignmentCtrl;
  late final TextEditingController _noteCtrl;

  ArticleTrackingResult? _activeResult;
  late List<ArticleTrackingResult> _history;

  @override
  void initState() {
    super.initState();
    _consignmentCtrl = TextEditingController();
    _noteCtrl = TextEditingController();
    _history = widget.trackingService.loadHistory();
    if (_history.isNotEmpty && _hasCachedDetails(_history.first)) {
      _activeResult = _history.first;
    }
  }

  @override
  void dispose() {
    _consignmentCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  bool _hasCachedDetails(ArticleTrackingResult result) {
    final s = result.summary;
    return result.events.isNotEmpty ||
        s.bookedAt.isNotEmpty ||
        s.deliveryLocation.isNotEmpty ||
        s.currentStatus.isNotEmpty;
  }

  Future<void> _openScanner() async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const _BarcodeScannerPage(),
      ),
    );
    if (scanned == null || scanned.trim().isEmpty || !mounted) return;

    final normalized = ConsignmentValidator.normalize(scanned);
    final cached = widget.trackingService.getCachedResult(normalized);
    setState(() {
      _consignmentCtrl.text = normalized;
      _consignmentCtrl.selection = TextSelection.collapsed(offset: normalized.length);
      if (cached != null) {
        if (_noteCtrl.text.trim().isEmpty && cached.customerNote.isNotEmpty) {
          _noteCtrl.text = cached.customerNote;
        }
        if (_hasCachedDetails(cached)) {
          _activeResult = cached;
        }
      }
    });
  }

  Future<void> _handleFormTrackOnIndiaPost() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final consignmentNo = ConsignmentValidator.normalize(_consignmentCtrl.text);
    await _trackOnIndiaPost(
      consignmentNumber: consignmentNo,
      customerNote: _noteCtrl.text,
    );
  }

  Future<void> _handleSaveOffline() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final consignmentNo = ConsignmentValidator.normalize(_consignmentCtrl.text);
    final saved = await widget.trackingService.saveOfflineEntry(
      consignmentNumber: consignmentNo,
      customerNote: _noteCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _consignmentCtrl.text = consignmentNo;
      _consignmentCtrl.selection = TextSelection.collapsed(offset: consignmentNo.length);
      _history = widget.trackingService.loadHistory();
      if (_hasCachedDetails(saved)) {
        _activeResult = saved;
      }
    });

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Saved $consignmentNo offline.'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _trackOnIndiaPost({
    required String consignmentNumber,
    required String customerNote,
  }) async {
    final normalized = ConsignmentValidator.normalize(consignmentNumber);
    final saved = await widget.trackingService.saveOfflineEntry(
      consignmentNumber: normalized,
      customerNote: customerNote,
    );
    if (!mounted) return;

    setState(() {
      _consignmentCtrl.text = normalized;
      _consignmentCtrl.selection = TextSelection.collapsed(offset: normalized.length);
      if (saved.customerNote.isNotEmpty) {
        _noteCtrl.text = saved.customerNote;
      }
      _history = widget.trackingService.loadHistory();
      _activeResult = _hasCachedDetails(saved) ? saved : null;
    });

    await Clipboard.setData(ClipboardData(text: normalized));
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$normalized copied! Paste it on the India Post page.'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );

    await _launchIndiaPostUrl(Uri.parse(ArticleTrackerScreen.officialTrackingUrl));
  }

  Future<void> _launchIndiaPostUrl(Uri uri) async {
    try {
      final launcher = widget.urlLauncher ?? ((u, m) => launchUrl(u, mode: m));
      final launched = await launcher(uri, LaunchMode.inAppBrowserView);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not open browser. Consignment number is copied to clipboard.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not open browser. Consignment number is copied to clipboard.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  void _loadHistoryItem(ArticleTrackingResult item) {
    setState(() {
      _consignmentCtrl.text = item.consignmentNumber;
      _consignmentCtrl.selection = TextSelection.collapsed(
        offset: item.consignmentNumber.length,
      );
      _noteCtrl.text = item.customerNote;
      _activeResult = _hasCachedDetails(item) ? item : null;
    });
  }

  Future<void> _deleteHistoryItem(ArticleTrackingResult item) async {
    await widget.trackingService.deleteEntry(item.consignmentNumber);
    if (!mounted) return;
    setState(() {
      _history = widget.trackingService.loadHistory();
      if (_activeResult?.consignmentNumber == item.consignmentNumber) {
        _activeResult = null;
      }
    });
  }

  Future<void> _shareResult(ArticleTrackingResult result) async {
    await SharePlus.instance.share(
      ShareParams(
        text: result.buildShareText(),
        subject: 'India Post Tracking: ${result.consignmentNumber}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Article Tracker'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.local_shipping_outlined, color: cs.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Speed Post / Regd Article Lookup',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Scan or type a consignment number to copy it automatically and open the official India Post portal.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _consignmentCtrl,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 13,
                      inputFormatters: [_UpperCaseTrimFormatter()],
                      decoration: InputDecoration(
                        labelText: 'Consignment Number',
                        hintText: 'e.g. EE123456789IN',
                        border: const OutlineInputBorder(),
                        counterText: '',
                        prefixIcon: const Icon(Icons.confirmation_number_outlined),
                        suffixIcon: _consignmentCtrl.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear Consignment No.',
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  setState(() => _consignmentCtrl.clear());
                                },
                              ),
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (val) => ConsignmentValidator.validate(val ?? ''),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _noteCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Customer Name / Note (Optional)',
                        hintText: 'e.g. Ramesh - Aadhaar / PAN Card',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _openScanner,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Scan Barcode'),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _handleFormTrackOnIndiaPost,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.open_in_new),
                      label: const Text(
                        'Track on India Post',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _handleSaveOffline,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Save Offline'),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => _launchIndiaPostUrl(
                          Uri.parse(ArticleTrackerScreen.fallbackHomeUrl),
                        ),
                        icon: Icon(
                          Icons.public,
                          size: 16,
                          color: cs.onSurfaceVariant,
                        ),
                        label: Text(
                          'Direct link not loading? Open indiapost.gov.in',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_activeResult != null && _hasCachedDetails(_activeResult!)) ...[
            const SizedBox(height: 18),
            _TrackingResultSection(
              result: _activeResult!,
              onShare: () => _shareResult(_activeResult!),
            ),
          ],
          const SizedBox(height: 18),
          _OfflineHistorySection(
            history: _history,
            activeConsignment: _activeResult?.consignmentNumber,
            onSelect: _loadHistoryItem,
            onTrack: (item) => _trackOnIndiaPost(
              consignmentNumber: item.consignmentNumber,
              customerNote: item.customerNote,
            ),
            onDelete: _deleteHistoryItem,
          ),
        ],
      ),
    );
  }
}

class _TrackingResultSection extends StatelessWidget {
  const _TrackingResultSection({
    required this.result,
    required this.onShare,
  });

  final ArticleTrackingResult result;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final status = result.effectiveStatus;
    final tone = classifyTrackingStatus(status);
    final badgeStyle = _statusColors(tone, theme.brightness);
    final savedTimeStr = DateFormat('dd MMM yyyy, hh:mm a').format(result.fetchedAt);
    final s = result.summary;

    final routeOrigin = s.bookedAt.isNotEmpty ? s.bookedAt : 'Booked Office N/A';
    final destParts = <String>[
      if (s.deliveryLocation.isNotEmpty) s.deliveryLocation,
      if (s.destinationPincode.isNotEmpty) 'PIN ${s.destinationPincode}',
    ];
    final routeDest = destParts.isNotEmpty ? destParts.join(' • ') : 'Destination N/A';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: cs.secondaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.offline_pin,
                            size: 14,
                            color: cs.onSecondaryContainer,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Offline Cache • $savedTimeStr',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: cs.onSecondaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Share Status',
                      icon: const Icon(Icons.share),
                      onPressed: onShare,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(
                  result.consignmentNumber,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
                if (result.customerNote.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Note: ${result.customerNote}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: badgeStyle.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: badgeStyle.dotColor.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(badgeStyle.icon, size: 16, color: badgeStyle.foreground),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              status,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: badgeStyle.foreground,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (s.articleType.isNotEmpty)
                      Chip(
                        avatar: const Icon(Icons.mail_outline, size: 16),
                        label: Text(s.articleType),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ORIGIN',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              routeOrigin,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Icon(Icons.arrow_forward, color: cs.primary),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'DESTINATION',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              routeDest,
                              textAlign: TextAlign.end,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    if (s.bookedOn.isNotEmpty)
                      _MetaItem(label: 'Booked On', value: s.bookedOn),
                    if (s.tariff.isNotEmpty)
                      _MetaItem(label: 'Tariff', value: s.tariff),
                    if (s.destinationPincode.isNotEmpty)
                      _MetaItem(label: 'Dest. PIN', value: s.destinationPincode),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: onShare,
                  icon: const Icon(Icons.share),
                  label: const Text('Share Status (WhatsApp / Text)'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.timeline, color: cs.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Delivery Timeline',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    Text(
                      '${result.events.length} event(s)',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (result.events.isEmpty)
                  Text(
                    'No transit events returned yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  )
                else
                  for (var i = 0; i < result.events.length; i++)
                    _TimelineEventRow(
                      event: result.events[i],
                      isFirst: i == 0,
                      isLast: i == result.events.length - 1,
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TimelineEventRow extends StatelessWidget {
  const _TimelineEventRow({
    required this.event,
    required this.isFirst,
    required this.isLast,
  });

  final TrackingEvent event;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tone = classifyTrackingStatus(event.event);
    final colors = _statusColors(tone, theme.brightness);
    final dotColor = isFirst ? colors.dotColor : colors.dotColor.withValues(alpha: 0.72);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  width: isFirst ? 16 : 12,
                  height: isFirst ? 16 : 12,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: isFirst
                        ? Border.all(
                            color: dotColor.withValues(alpha: 0.35),
                            width: 4,
                            strokeAlign: BorderSide.strokeAlignOutside,
                          )
                        : null,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: cs.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isFirst
                      ? colors.background.withValues(alpha: 0.55)
                      : cs.surfaceContainerHighest.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isFirst
                        ? dotColor.withValues(alpha: 0.45)
                        : cs.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.formattedDateTime,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      event.event,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: isFirst ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    if (event.office.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              event.office,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OfflineHistorySection extends StatelessWidget {
  const _OfflineHistorySection({
    required this.history,
    required this.activeConsignment,
    required this.onSelect,
    required this.onTrack,
    required this.onDelete,
  });

  final List<ArticleTrackingResult> history;
  final String? activeConsignment;
  final ValueChanged<ArticleTrackingResult> onSelect;
  final ValueChanged<ArticleTrackingResult> onTrack;
  final ValueChanged<ArticleTrackingResult> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.history, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Saved Offline History',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  '${history.length} saved',
                  style: theme.textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (history.isEmpty)
              Text(
                'Tracked or saved consignments appear here offline so you can copy & track them on India Post anytime.',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              )
            else
              for (final item in history) ...[
                _HistoryRowTile(
                  item: item,
                  selected: item.consignmentNumber == activeConsignment,
                  onTap: () => onSelect(item),
                  onTrack: () => onTrack(item),
                  onDelete: () => onDelete(item),
                ),
                if (item != history.last) const Divider(height: 12),
              ],
          ],
        ),
      ),
    );
  }
}

class _HistoryRowTile extends StatelessWidget {
  const _HistoryRowTile({
    required this.item,
    required this.selected,
    required this.onTap,
    required this.onTrack,
    required this.onDelete,
  });

  final ArticleTrackingResult item;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onTrack;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tone = classifyTrackingStatus(item.effectiveStatus);
    final colors = _statusColors(tone, theme.brightness);
    final dateLabel = DateFormat('dd MMM').format(item.fetchedAt);

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? cs.primaryContainer.withValues(alpha: 0.35) : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: colors.dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        item.consignmentNumber,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (item.customerNote.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '• ${item.customerNote}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.effectiveStatus} • Saved $dateLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Tooltip(
              message: 'Track on India Post',
              child: TextButton.icon(
                onPressed: onTrack,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Track'),
              ),
            ),
            IconButton(
              tooltip: 'Remove from history',
              icon: Icon(Icons.delete_outline, color: cs.onSurfaceVariant, size: 20),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return RichText(
      text: TextSpan(
        style: theme.textTheme.bodySmall,
        children: [
          TextSpan(
            text: '$label: ',
            style: TextStyle(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
          ),
          TextSpan(
            text: value,
            style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

({Color background, Color foreground, Color dotColor, IconData icon}) _statusColors(
  TrackingStatusTone tone,
  Brightness brightness,
) {
  final isDark = brightness == Brightness.dark;
  switch (tone) {
    case TrackingStatusTone.delivered:
      return (
        background: isDark ? const Color(0xFF1B5E20).withValues(alpha: 0.45) : const Color(0xFFE8F5E9),
        foreground: isDark ? const Color(0xFFA5D6A7) : const Color(0xFF1B5E20),
        dotColor: isDark ? const Color(0xFF66BB6A) : const Color(0xFF2E7D32),
        icon: Icons.check_circle,
      );
    case TrackingStatusTone.outForDelivery:
      return (
        background: isDark ? const Color(0xFFE65100).withValues(alpha: 0.4) : const Color(0xFFFFF3E0),
        foreground: isDark ? const Color(0xFFFFCC80) : const Color(0xFFE65100),
        dotColor: isDark ? const Color(0xFFFFB74D) : const Color(0xFFEF6C00),
        icon: Icons.delivery_dining,
      );
    case TrackingStatusTone.exception:
      return (
        background: isDark ? const Color(0xFF7F1D1D).withValues(alpha: 0.55) : const Color(0xFFFFEBEE),
        foreground: isDark ? const Color(0xFFFFCDD2) : const Color(0xFFB71C1C),
        dotColor: isDark ? const Color(0xFFEF5350) : const Color(0xFFC62828),
        icon: Icons.warning_amber_rounded,
      );
    case TrackingStatusTone.inTransit:
      return (
        background: isDark ? const Color(0xFF0D47A1).withValues(alpha: 0.45) : const Color(0xFFE3F2FD),
        foreground: isDark ? const Color(0xFF90CAF9) : const Color(0xFF0D47A1),
        dotColor: isDark ? const Color(0xFF42A5F5) : const Color(0xFF1565C0),
        icon: Icons.local_shipping,
      );
  }
}

class _BarcodeScannerPage extends StatefulWidget {
  const _BarcodeScannerPage();

  @override
  State<_BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<_BarcodeScannerPage> {
  late final MobileScannerController _controller;
  bool _hasPopped = false;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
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

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasPopped) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue ?? barcode.displayValue ?? '';
      if (raw.trim().isEmpty) continue;
      final extracted = ConsignmentValidator.extractFromBarcode(raw);
      if (extracted.isNotEmpty) {
        _hasPopped = true;
        Navigator.of(context).pop(extracted);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Scan Consignment Barcode'),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (context, state, _) {
              final torchAvailable = state.torchState != TorchState.unavailable;
              final torchOn = state.torchState == TorchState.on;
              return IconButton(
                tooltip: torchOn ? 'Turn Off Flashlight' : 'Turn On Flashlight',
                icon: Icon(torchOn ? Icons.flash_on : Icons.flash_off),
                onPressed: torchAvailable ? () => _controller.toggleTorch() : null,
              );
            },
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.no_photography, size: 48, color: Colors.white70),
                      const SizedBox(height: 12),
                      Text(
                        error.errorDetails?.message ??
                            'Camera unavailable or permission denied. Enter the consignment number manually.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 280,
                height: 140,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.amberAccent, width: 3),
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Align Speed Post / Registered Post barcode inside the frame',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
