import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';

import '../services/app_updater_service.dart';

/// User-initiated Material 3 update dialog that shows version, changelog, and APK size
/// **before** downloading over mobile data, then verifies SHA-256 before installing.
class AppUpdateDownloadDialog extends StatefulWidget {
  const AppUpdateDownloadDialog({
    super.key,
    required this.updaterService,
    required this.release,
  });

  final AppUpdaterService updaterService;
  final AppReleaseInfo release;

  static Future<void> show(
    BuildContext context, {
    required AppUpdaterService updaterService,
    required AppReleaseInfo release,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AppUpdateDownloadDialog(
        updaterService: updaterService,
        release: release,
      ),
    );
  }

  @override
  State<AppUpdateDownloadDialog> createState() =>
      _AppUpdateDownloadDialogState();
}

class _AppUpdateDownloadDialogState extends State<AppUpdateDownloadDialog> {
  CancelToken? _cancelToken;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  bool _confirmedDownload = false;
  bool _isInstalling = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _totalBytes = widget.release.apkAsset.sizeBytes;
  }

  @override
  void dispose() {
    _cancelToken?.cancel('Dialog disposed');
    super.dispose();
  }

  Future<void> _startDownloadAndInstall() async {
    _cancelToken?.cancel();
    final token = CancelToken();
    _cancelToken = token;

    if (!mounted) return;
    setState(() {
      _confirmedDownload = true;
      _receivedBytes = 0;
      _totalBytes = widget.release.apkAsset.sizeBytes;
      _isInstalling = false;
      _errorMessage = null;
    });

    try {
      final apkPath = await widget.updaterService.downloadApk(
        widget.release,
        cancelToken: token,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            if (total > 0) _totalBytes = total;
          });
        },
      );

      if (!mounted) return;
      setState(() => _isInstalling = true);

      final result = await widget.updaterService.installApk(apkPath);
      if (!mounted) return;

      if (result.type == ResultType.done) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _isInstalling = false;
          _errorMessage = result.message.isNotEmpty
              ? 'Could not launch installer: ${result.message}'
              : 'Could not launch Android Package Installer.';
        });
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e) || !mounted) return;
      setState(() {
        _isInstalling = false;
        _errorMessage = e.type == DioExceptionType.connectionError
            ? 'No internet connection. Please connect and tap Retry.'
            : 'Download failed (${e.message ?? 'network error'}). Please try again.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isInstalling = false;
        _errorMessage = 'Update failed: $e';
      });
    }
  }

  static String _formatMb(int bytes) {
    return (bytes / (1024 * 1024)).toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasTotal = _totalBytes > 0;
    final progress =
        hasTotal ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0) : null;
    final percent = progress != null ? (progress * 100).round() : 0;

    final String progressLabel;
    if (_isInstalling) {
      progressLabel = 'SHA-256 verified • Launching installer...';
    } else if (hasTotal) {
      progressLabel =
          'Downloading... $percent% • ${_formatMb(_receivedBytes)} / ${_formatMb(_totalBytes)} MB';
    } else {
      progressLabel = 'Downloading... ${_formatMb(_receivedBytes)} MB';
    }

    final canPopNow = !_confirmedDownload || _errorMessage != null;

    return PopScope(
      canPop: canPopNow,
      child: AlertDialog(
        title: Row(
          children: [
            Icon(
              _errorMessage != null
                  ? Icons.error_outline
                  : Icons.system_update_outlined,
              color: _errorMessage != null ? cs.error : cs.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _errorMessage != null
                    ? 'Update Interrupted'
                    : (!_confirmedDownload
                        ? 'Update Ready (v${widget.release.version})'
                        : 'Updating to v${widget.release.version}'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorMessage != null) ...[
              Text(
                _errorMessage!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurface,
                ),
              ),
            ] else if (!_confirmedDownload) ...[
              Text(
                '${widget.release.apkAsset.name} (${_formatMb(widget.release.apkAsset.sizeBytes)} MB)',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.release.sha256Asset != null
                    ? 'SHA-256 checksum verification enabled • Your drafts stay intact.'
                    : 'Warning: No SHA-256 sidecar found on this release.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: widget.release.sha256Asset != null
                      ? cs.onSurfaceVariant
                      : cs.error,
                ),
              ),
              if (widget.release.releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 140),
                  child: SingleChildScrollView(
                    child: Text(
                      widget.release.releaseNotes,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ] else ...[
              Text(
                widget.release.apkAsset.name,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _isInstalling ? null : progress,
                  minHeight: 8,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                progressLabel,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
        actions: !_confirmedDownload
            ? [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Later'),
                ),
                FilledButton.icon(
                  onPressed: _startDownloadAndInstall,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Download & Install'),
                ),
              ]
            : (_errorMessage != null
                ? [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    FilledButton.icon(
                      onPressed: _startDownloadAndInstall,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ]
                : null),
      ),
    );
  }
}
