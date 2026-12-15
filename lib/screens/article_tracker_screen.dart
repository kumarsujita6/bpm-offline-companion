import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/article_tracking.dart';
import '../services/article_tracking_service.dart';
import '../services/india_post_tracker_bridge.dart';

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
    this.enableWebView = true,
  });

  final ArticleTrackingService trackingService;
  final bool enableWebView;

  @override
  State<ArticleTrackerScreen> createState() => _ArticleTrackerScreenState();
}

class _ArticleTrackerScreenState extends State<ArticleTrackerScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _consignmentCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _captchaCtrl;

  WebViewController? _webController;
  bool _webViewSupported = false;
  bool _isPageLoading = false;
  bool _isSubmitting = false;
  bool _showOfficialPage = false;

  CaptchaPrompt _captchaPrompt = const CaptchaPrompt(
    mode: 'none',
    promptText: 'Loading India Post tracking session...',
    isReady: false,
  );
  String? _portalError;
  String? _loadWarning;
  String? _serverUnavailableMessage;
  Timer? _portalLoadTimeout;
  DateTime? _lastHttpServerErrorAt;

  ArticleTrackingResult? _activeResult;
  bool _showingFromCache = false;
  late List<ArticleTrackingResult> _history;

  @override
  void initState() {
    super.initState();
    _consignmentCtrl = TextEditingController();
    _noteCtrl = TextEditingController();
    _captchaCtrl = TextEditingController();
    _history = widget.trackingService.loadHistory();
    if (_history.isNotEmpty) {
      _activeResult = _history.first;
      _showingFromCache = true;
    }

    _initHiddenWebViewIfSupported();
  }

  void _initHiddenWebViewIfSupported() {
    if (!widget.enableWebView || WebViewPlatform.instance == null) {
      _webViewSupported = false;
      _captchaPrompt = const CaptchaPrompt(
        mode: 'none',
        promptText: 'Portal WebView unavailable in this environment. Saved offline records remain accessible.',
        isReady: false,
      );
      return;
    }

    _webViewSupported = true;
    _startPortalLoadTimeout();
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(IndiaPostTrackerBridge.androidChromeUserAgent)
      ..addJavaScriptChannel(
        IndiaPostTrackerBridge.jsChannelName,
        onMessageReceived: (message) => _handleBridgeMessage(message.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            final isRecentHttpError = _lastHttpServerErrorAt != null &&
                DateTime.now().difference(_lastHttpServerErrorAt!) < const Duration(seconds: 2);
            if (!isRecentHttpError) {
              _startPortalLoadTimeout();
            }
            setState(() {
              _isPageLoading = !isRecentHttpError;
              _loadWarning = null;
              if (!isRecentHttpError) {
                _serverUnavailableMessage = null;
              }
            });
          },
          onPageFinished: (_) async {
            if (!mounted) return;
            if (_serverUnavailableMessage != null) {
              setState(() {
                _isPageLoading = false;
                _isSubmitting = false;
              });
              return;
            }
            setState(() => _isPageLoading = false);

            try {
              final rawBody = await _webController?.runJavaScriptReturningResult(
                IndiaPostTrackerBridge.readPageTextScript,
              );
              if (!mounted) return;
              if (rawBody != null &&
                  IndiaPostTrackerBridge.containsServerUnavailableError(rawBody.toString())) {
                _markServerUnavailable();
                return;
              }
            } catch (_) {
              // Fall back to bridge extraction if body text inspection is unavailable.
            }

            await _webController?.runJavaScript(IndiaPostTrackerBridge.extractCaptchaScript);
            if (_isSubmitting) {
              await _webController?.runJavaScript(
                IndiaPostTrackerBridge.inspectPostSubmitDomScript,
              );
            }
          },
          onHttpError: (error) {
            if (!mounted) return;
            final path = error.request?.uri.path.toLowerCase() ?? '';
            if (path.endsWith('/favicon.ico')) return;
            if (IndiaPostTrackerBridge.isServerErrorStatusCode(error.response?.statusCode)) {
              _lastHttpServerErrorAt = DateTime.now();
              _markServerUnavailable();
            }
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame != true) return;
            _portalLoadTimeout?.cancel();
            final isServerDownOrTimeout = error.errorType == WebResourceErrorType.timeout ||
                error.errorType == WebResourceErrorType.connect ||
                IndiaPostTrackerBridge.containsServerUnavailableError(error.description);
            if (isServerDownOrTimeout) {
              _markServerUnavailable();
              return;
            }
            setState(() {
              _isPageLoading = false;
              _isSubmitting = false;
              _serverUnavailableMessage = null;
              _loadWarning =
                  'Could not reach India Post portal (${error.description}). You can still view offline saved articles below or retry.';
              if (!_captchaPrompt.isReady) {
                _captchaPrompt = const CaptchaPrompt(
                  mode: 'none',
                  promptText: 'India Post portal unreachable offline. Tap Retry when connected.',
                  isReady: false,
                );
              }
            });
          },
        ),
      )
      ..loadRequest(Uri.parse(IndiaPostTrackerBridge.officialTrackingUrl));

    _webController = controller;
  }

  void _startPortalLoadTimeout() {
    _portalLoadTimeout?.cancel();
    _portalLoadTimeout = Timer(const Duration(seconds: 15), () {
      if (!mounted) return;
      if (!_captchaPrompt.isReady || _isPageLoading || _captchaPrompt.mode == 'none') {
        _markServerUnavailable();
      }
    });
  }

  void _markServerUnavailable([String? message]) {
    _portalLoadTimeout?.cancel();
    if (!mounted) return;
    setState(() {
      _isPageLoading = false;
      _isSubmitting = false;
      _loadWarning = null;
      _serverUnavailableMessage = (message != null && message.trim().isNotEmpty)
          ? message.trim()
          : IndiaPostTrackerBridge.serverUnavailableMessage;
    });
  }

  @override
  void dispose() {
    _portalLoadTimeout?.cancel();
    _consignmentCtrl.dispose();
    _noteCtrl.dispose();
    _captchaCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleBridgeMessage(String rawJson) async {
    final parsed = TrackingJsonParser.parseBridgePayload(
      rawJson,
      fallbackConsignment: _consignmentCtrl.text,
      customerNote: _noteCtrl.text,
    );
    if (parsed == null || !mounted) return;

    switch (parsed) {
      case BridgeCaptchaMessage(:final prompt):
        if (_serverUnavailableMessage != null && (!prompt.isReady || prompt.mode == 'none')) {
          return;
        }
        if (prompt.isReady && prompt.mode != 'none') {
          _portalLoadTimeout?.cancel();
          _lastHttpServerErrorAt = null;
        }
        setState(() {
          if (prompt.isReady && prompt.mode != 'none') {
            _serverUnavailableMessage = null;
            _loadWarning = null;
          }
          _captchaPrompt = prompt;
        });

      case BridgeResultMessage(:final result):
        _portalLoadTimeout?.cancel();
        _lastHttpServerErrorAt = null;
        await widget.trackingService.saveResult(result);
        if (!mounted) return;
        final saved = widget.trackingService.getCachedResult(result.consignmentNumber) ?? result;
        setState(() {
          _isSubmitting = false;
          _portalError = null;
          _loadWarning = null;
          _serverUnavailableMessage = null;
          _activeResult = saved;
          _showingFromCache = false;
          _history = widget.trackingService.loadHistory();
          _captchaCtrl.clear();
        });
        await _webController?.runJavaScript(IndiaPostTrackerBridge.extractCaptchaScript);

      case BridgeErrorMessage(:final message, :final shouldRefreshCaptcha):
        setState(() {
          _isSubmitting = false;
          _portalError = message;
        });
        if (shouldRefreshCaptcha) {
          _captchaCtrl.clear();
          await _refreshCaptcha();
        }

      case BridgeStatusMessage(:final state, :final message):
        if (state == 'server_unavailable') {
          _markServerUnavailable(message);
        } else if (message.isNotEmpty) {
          setState(() => _loadWarning = message);
        }
    }
  }

  Future<void> _reloadPortal() async {
    if (_webController == null) return;
    _lastHttpServerErrorAt = null;
    _startPortalLoadTimeout();
    setState(() {
      _portalError = null;
      _loadWarning = null;
      _serverUnavailableMessage = null;
      _isPageLoading = true;
      _isSubmitting = false;
      _captchaPrompt = const CaptchaPrompt(
        mode: 'none',
        promptText: 'Loading India Post tracking session...',
        isReady: false,
      );
    });
    await _webController!.loadRequest(Uri.parse(IndiaPostTrackerBridge.officialTrackingUrl));
  }

  Future<void> _refreshCaptcha() async {
    if (_webController == null) return;
    if (_serverUnavailableMessage != null || !_captchaPrompt.isReady) {
      await _reloadPortal();
      return;
    }
    setState(() {
      _captchaCtrl.clear();
    });
    await _webController!.runJavaScript(IndiaPostTrackerBridge.refreshCaptchaScript);
  }

  Future<void> _openScanner() async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const _BarcodeScannerPage(),
      ),
    );
    if (scanned == null || scanned.trim().isEmpty || !mounted) return;

    final normalized = ConsignmentValidator.normalize(scanned);
    setState(() {
      _consignmentCtrl.text = normalized;
      _consignmentCtrl.selection = TextSelection.collapsed(offset: normalized.length);
      _portalError = null;
    });

    final cached = widget.trackingService.getCachedResult(normalized);
    if (cached != null) {
      setState(() {
        _activeResult = cached;
        _showingFromCache = true;
        if (_noteCtrl.text.trim().isEmpty && cached.customerNote.isNotEmpty) {
          _noteCtrl.text = cached.customerNote;
        }
      });
    }
  }

  Future<void> _handleTrackArticle() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final consignmentNo = ConsignmentValidator.normalize(_consignmentCtrl.text);
    _consignmentCtrl.text = consignmentNo;

    if (_serverUnavailableMessage != null) {
      setState(() => _portalError = _serverUnavailableMessage);
      return;
    }

    final captchaVal = _captchaCtrl.text.trim();
    if (captchaVal.isEmpty) {
      setState(() => _portalError = 'Enter the CAPTCHA shown above before tracking.');
      return;
    }

    if (_webController == null) {
      setState(() => _portalError = 'Live tracking portal is not active.');
      return;
    }

    setState(() {
      _portalError = null;
      _loadWarning = null;
      _isSubmitting = true;
    });

    final script = IndiaPostTrackerBridge.buildSubmitScript(
      consignmentNumber: consignmentNo,
      captchaValue: captchaVal,
    );
    await _webController!.runJavaScript(script);
  }

  void _loadHistoryItem(ArticleTrackingResult item) {
    setState(() {
      _consignmentCtrl.text = item.consignmentNumber;
      _noteCtrl.text = item.customerNote;
      _activeResult = item;
      _showingFromCache = true;
      _portalError = null;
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
        actions: [
          if (_webViewSupported) ...[
            Tooltip(
              message: _showOfficialPage ? 'Return to Native View' : 'View Official Page',
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: cs.onPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () {
                  setState(() => _showOfficialPage = !_showOfficialPage);
                },
                icon: Icon(
                  _showOfficialPage ? Icons.smartphone : Icons.open_in_browser,
                  size: 18,
                ),
                label: Text(
                  _showOfficialPage ? 'Native View' : 'View Official Page',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
      body: Stack(
        children: [
          _buildNativeBody(theme, cs),
          if (_webViewSupported && _webController != null)
            Positioned(
              left: 0,
              top: 0,
              right: _showOfficialPage ? 0 : null,
              bottom: _showOfficialPage ? 0 : null,
              width: _showOfficialPage ? null : 1,
              height: _showOfficialPage ? null : 1,
              child: IgnorePointer(
                ignoring: !_showOfficialPage,
                child: Opacity(
                  opacity: _showOfficialPage ? 1.0 : 0.01,
                  child: Material(
                    color: cs.surface,
                    child: Column(
                      children: [
                        if (_showOfficialPage)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            color: cs.secondaryContainer,
                            child: Row(
                              children: [
                                Icon(Icons.public, size: 18, color: cs.onSecondaryContainer),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Official India Post Portal • Track directly or switch back to Native View',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onSecondaryContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Reload Official Page',
                                  icon: Icon(Icons.refresh, color: cs.onSecondaryContainer),
                                  onPressed: _reloadPortal,
                                ),
                              ],
                            ),
                          ),
                        Expanded(
                          child: WebViewWidget(controller: _webController!),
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
  }

  Widget _buildNativeBody(ThemeData theme, ColorScheme cs) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_loadWarning != null) ...[
          _AlertBanner(
            icon: Icons.wifi_off,
            message: _loadWarning!,
            backgroundColor: cs.secondaryContainer,
            foregroundColor: cs.onSecondaryContainer,
            actionLabel: _webViewSupported ? 'Retry' : null,
            onAction: _webViewSupported ? _reloadPortal : null,
          ),
          const SizedBox(height: 12),
        ],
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
                                setState(() {
                                  _consignmentCtrl.clear();
                                  _portalError = null;
                                });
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
                  const SizedBox(height: 16),
                  _buildCaptchaCard(theme, cs),
                  if (_portalError != null) ...[
                    const SizedBox(height: 12),
                    _AlertBanner(
                      icon: Icons.error_outline,
                      message: _portalError!,
                      backgroundColor: cs.errorContainer,
                      foregroundColor: cs.onErrorContainer,
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _isSubmitting ? null : _handleTrackArticle,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : const Icon(Icons.search),
                    label: Text(_isSubmitting ? 'Fetching Tracking Status...' : 'Track Article'),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_activeResult != null) ...[
          const SizedBox(height: 18),
          _TrackingResultSection(
            result: _activeResult!,
            isOfflineCache: _showingFromCache,
            onShare: () => _shareResult(_activeResult!),
          ),
        ],
        const SizedBox(height: 18),
        _OfflineHistorySection(
          history: _history,
          activeConsignment: _activeResult?.consignmentNumber,
          onSelect: _loadHistoryItem,
          onDelete: _deleteHistoryItem,
        ),
      ],
    );
  }

  Widget _buildCaptchaCard(ThemeData theme, ColorScheme cs) {
    final captchaBytes = _captchaPrompt.decodeImageBytes();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.verified_user_outlined, size: 18, color: cs.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'India Post Security CAPTCHA',
                  style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (_isPageLoading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              IconButton(
                tooltip: 'Refresh CAPTCHA',
                icon: const Icon(Icons.refresh),
                onPressed: _webViewSupported ? _refreshCaptcha : null,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_serverUnavailableMessage != null)
            _AlertBanner(
              icon: Icons.cloud_off_outlined,
              message: _serverUnavailableMessage!,
              backgroundColor: cs.errorContainer,
              foregroundColor: cs.onErrorContainer,
              actionLabel: _webViewSupported ? 'Retry' : null,
              onAction: _webViewSupported ? _reloadPortal : null,
            )
          else if (captchaBytes != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cs.outlineVariant),
              ),
              alignment: Alignment.center,
              child: Image.memory(
                captchaBytes,
                height: 52,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Text(
                  'Unable to render CAPTCHA image. Tap Refresh CAPTCHA or View Official Page.',
                  style: theme.textTheme.bodySmall?.copyWith(color: Colors.black87),
                ),
              ),
            )
          else if (_captchaPrompt.promptText.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Text(
                _captchaPrompt.promptText,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: _captchaCtrl,
            enabled: _serverUnavailableMessage == null,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!_isSubmitting) _handleTrackArticle();
            },
            decoration: const InputDecoration(
              labelText: 'Enter CAPTCHA',
              hintText: 'Type the characters or answer above',
              border: OutlineInputBorder(),
              isDense: true,
              prefixIcon: Icon(Icons.password_outlined),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackingResultSection extends StatelessWidget {
  const _TrackingResultSection({
    required this.result,
    required this.isOfflineCache,
    required this.onShare,
  });

  final ArticleTrackingResult result;
  final bool isOfflineCache;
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
                        color: isOfflineCache ? cs.secondaryContainer : cs.primaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isOfflineCache ? Icons.offline_pin : Icons.cloud_done_outlined,
                            size: 14,
                            color: isOfflineCache
                                ? cs.onSecondaryContainer
                                : cs.onPrimaryContainer,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isOfflineCache
                                ? 'Offline Cache • $savedTimeStr'
                                : 'Live Result • $savedTimeStr',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isOfflineCache
                                  ? cs.onSecondaryContainer
                                  : cs.onPrimaryContainer,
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
    required this.onDelete,
  });

  final List<ArticleTrackingResult> history;
  final String? activeConsignment;
  final ValueChanged<ArticleTrackingResult> onSelect;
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
                'Tracked articles are automatically saved here so you can check delivery history even when offline.',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              )
            else
              for (final item in history) ...[
                _HistoryRowTile(
                  item: item,
                  selected: item.consignmentNumber == activeConsignment,
                  onTap: () => onSelect(item),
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
    required this.onDelete,
  });

  final ArticleTrackingResult item;
  final bool selected;
  final VoidCallback onTap;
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

class _AlertBanner extends StatelessWidget {
  const _AlertBanner({
    required this.icon,
    required this.message,
    required this.backgroundColor,
    required this.foregroundColor,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final Color backgroundColor;
  final Color foregroundColor;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: foregroundColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: foregroundColor,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: TextStyle(color: foregroundColor, fontWeight: FontWeight.w800),
              ),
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
