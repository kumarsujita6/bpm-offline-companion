import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Metadata for an asset attached to a GitHub release (`.apk` or `.sha256` sidecar).
class ReleaseApkAsset {
  const ReleaseApkAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
  });

  final String name;
  final String downloadUrl;
  final int sizeBytes;

  factory ReleaseApkAsset.fromJson(Map<String, dynamic> json) {
    return ReleaseApkAsset(
      name: (json['name'] as String?)?.trim() ?? '',
      downloadUrl: (json['browser_download_url'] as String?)?.trim() ?? '',
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Parsed GitHub release information containing the best matching APK and optional `.sha256` sidecar.
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.releaseNotes,
    required this.htmlUrl,
    required this.apkAsset,
    this.sha256Asset,
  });

  final String tagName;
  final String version;
  final String releaseNotes;
  final String htmlUrl;
  final ReleaseApkAsset apkAsset;
  final ReleaseApkAsset? sha256Asset;
}

enum UpdateCheckStatus {
  upToDate,
  updateAvailable,
  failed,
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.release,
    this.errorMessage,
  });

  final UpdateCheckStatus status;
  final String currentVersion;
  final AppReleaseInfo? release;
  final String? errorMessage;
}

/// Checks GitHub Releases (HTTPS-only) for newer APK versions, downloads with user
/// consent and progress via [Dio], verifies the release `.sha256` sidecar checksum,
/// and triggers Android's native Package Installer via [OpenFilex].
class AppUpdaterService {
  AppUpdaterService({
    required this._prefs,
    Dio? dio,
    this._currentVersionProvider,
    Future<Directory> Function()? tempDirProvider,
    Future<OpenResult> Function(String path)? fileOpener,
    DateTime Function()? clock,
    this._is64BitOverride,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 60),
                headers: const {
                  'Accept': 'application/vnd.github+json',
                  'User-Agent': 'post-office-companion',
                },
              ),
            ),
        _tempDirProvider = tempDirProvider ?? getTemporaryDirectory,
        _fileOpener = fileOpener ?? _defaultOpenApk,
        _clock = clock ?? DateTime.now;

  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/kumarsujita6/bpm-offline-companion/releases/latest';
  static const Duration startupCheckThrottle = Duration(hours: 12);
  static const String _lastCheckIsoKey = 'bpm_app_update_last_checked_iso_v1';

  final SharedPreferences _prefs;
  final Dio _dio;
  final Future<String> Function()? _currentVersionProvider;
  final Future<Directory> Function() _tempDirProvider;
  final Future<OpenResult> Function(String path) _fileOpener;
  final DateTime Function() _clock;
  final bool? _is64BitOverride;

  static Future<OpenResult> _defaultOpenApk(String path) {
    return OpenFilex.open(
      path,
      type: 'application/vnd.android.package-archive',
    );
  }

  static bool isHttpsUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    return uri != null && uri.scheme.toLowerCase() == 'https' && uri.host.isNotEmpty;
  }

  /// Extracts a 64-character lowercase hex SHA-256 digest from sidecar text (`<hash>  <filename>`).
  static String? parseSha256Text(String raw) {
    final match = RegExp(r'\b([0-9a-fA-F]{64})\b').firstMatch(raw.trim());
    return match?.group(1)?.toLowerCase();
  }

  /// Computes SHA-256 hex digest of a file on disk.
  static Future<String> computeFileSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase();
  }

  /// Strips leading `v`/`V` and build metadata (`+...`) cleanly.
  static String normalizeVersionTag(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      trimmed = trimmed.substring(1);
    }
    final plusIndex = trimmed.indexOf('+');
    if (plusIndex != -1) {
      trimmed = trimmed.substring(0, plusIndex);
    }
    return trimmed.trim();
  }

  /// Compares two semantic version strings (`> 0` if [a] > [b], `0` if equal, `< 0` if [a] < [b]).
  static int compareSemanticVersions(String a, String b) {
    final normA = normalizeVersionTag(a);
    final normB = normalizeVersionTag(b);

    final partsA = _splitVersion(normA);
    final partsB = _splitVersion(normB);

    final maxCore = math.max(partsA.core.length, partsB.core.length);
    for (var i = 0; i < maxCore; i++) {
      final va = i < partsA.core.length ? partsA.core[i] : 0;
      final vb = i < partsB.core.length ? partsB.core[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }

    if (partsA.preRelease == null && partsB.preRelease == null) return 0;
    if (partsA.preRelease == null) return 1;
    if (partsB.preRelease == null) return -1;

    final preA = partsA.preRelease!.split('.');
    final preB = partsB.preRelease!.split('.');
    final maxPre = math.max(preA.length, preB.length);
    for (var i = 0; i < maxPre; i++) {
      if (i >= preA.length) return -1;
      if (i >= preB.length) return 1;
      final numA = int.tryParse(preA[i]);
      final numB = int.tryParse(preB[i]);
      if (numA != null && numB != null) {
        if (numA != numB) return numA.compareTo(numB);
      } else {
        final cmp = preA[i].compareTo(preB[i]);
        if (cmp != 0) return cmp;
      }
    }
    return 0;
  }

  static ({List<int> core, String? preRelease}) _splitVersion(String version) {
    final dashIndex = version.indexOf('-');
    final coreStr = dashIndex == -1 ? version : version.substring(0, dashIndex);
    final pre = dashIndex == -1 ? null : version.substring(dashIndex + 1);
    final core = coreStr
        .split('.')
        .where((s) => s.isNotEmpty)
        .map((s) => int.tryParse(s) ?? 0)
        .toList(growable: false);
    return (core: core, preRelease: pre);
  }

  /// Returns `true` when [remoteTag] is strictly newer than [currentVersion].
  static bool isVersionNewer(String remoteTag, String currentVersion) {
    return compareSemanticVersions(remoteTag, currentVersion) > 0;
  }

  /// Detects whether the current process/device ABI is 64-bit.
  static bool isDevice64Bit() {
    final abi = Abi.current();
    return abi == Abi.androidArm64 ||
        abi == Abi.androidX64 ||
        abi == Abi.windowsX64 ||
        abi == Abi.linuxX64 ||
        abi == Abi.linuxArm64 ||
        abi == Abi.macosArm64 ||
        abi == Abi.macosX64;
  }

  /// Selects the matching HTTPS APK asset (`arm64` for 64-bit, `32bit` for 32-bit, or first `.apk`).
  static ReleaseApkAsset? selectBestApkAsset(
    List<ReleaseApkAsset> assets, {
    bool? is64Bit,
  }) {
    final apkAssets = assets
        .where(
          (a) =>
              a.name.toLowerCase().endsWith('.apk') &&
              isHttpsUrl(a.downloadUrl),
        )
        .toList(growable: false);

    if (apkAssets.isEmpty) return null;

    final prefer64Bit = is64Bit ?? isDevice64Bit();
    if (prefer64Bit) {
      for (final asset in apkAssets) {
        if (asset.name.toLowerCase().contains('arm64')) return asset;
      }
    } else {
      for (final asset in apkAssets) {
        final lower = asset.name.toLowerCase();
        if (lower.contains('32bit') ||
            lower.contains('armeabi-v7a') ||
            lower.contains('armeabi')) {
          return asset;
        }
      }
    }

    return apkAssets.first;
  }

  /// Finds the matching `.sha256` sidecar asset for [apkAsset].
  static ReleaseApkAsset? selectSha256Asset(
    List<ReleaseApkAsset> assets,
    ReleaseApkAsset apkAsset,
  ) {
    final exact = '${apkAsset.name}.sha256'.toLowerCase();
    for (final asset in assets) {
      if (asset.name.toLowerCase() == exact && isHttpsUrl(asset.downloadUrl)) {
        return asset;
      }
    }
    return null;
  }

  DateTime? getLastCheckedAt() {
    final iso = _prefs.getString(_lastCheckIsoKey);
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso);
  }

  bool shouldRunStartupCheck({DateTime? now}) {
    final last = getLastCheckedAt();
    if (last == null) return true;
    final current = now ?? _clock();
    return current.difference(last) >= startupCheckThrottle;
  }

  Future<String> getCurrentVersion() async {
    if (_currentVersionProvider != null) {
      return _currentVersionProvider();
    }
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  /// Parses a GitHub Releases API JSON payload into [AppReleaseInfo] if a valid HTTPS APK exists.
  AppReleaseInfo? parseReleasePayload(Map<String, dynamic> json) {
    final tagName = (json['tag_name'] as String?)?.trim() ?? '';
    final version = normalizeVersionTag(tagName);
    if (version.isEmpty) return null;

    final rawAssets = json['assets'];
    if (rawAssets is! List) return null;
    final parsedAssets = rawAssets
        .whereType<Map<String, dynamic>>()
        .map(ReleaseApkAsset.fromJson)
        .toList(growable: false);

    final chosenApk = selectBestApkAsset(
      parsedAssets,
      is64Bit: _is64BitOverride,
    );
    if (chosenApk == null) return null;

    final sidecar = selectSha256Asset(parsedAssets, chosenApk);

    return AppReleaseInfo(
      tagName: tagName,
      version: version,
      releaseNotes: (json['body'] as String?)?.trim() ?? '',
      htmlUrl: (json['html_url'] as String?)?.trim() ?? '',
      apkAsset: chosenApk,
      sha256Asset: sidecar,
    );
  }

  /// Throttled silent startup update check (metadata only — never downloads APK silently).
  Future<AppReleaseInfo?> tryCheckForUpdateOnStartup() async {
    if (!shouldRunStartupCheck()) return null;
    try {
      final result = await checkForUpdates();
      if (result.status == UpdateCheckStatus.updateAvailable) {
        return result.release;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Queries GitHub Releases API immediately and compares against the installed app version.
  Future<AppUpdateCheckResult> checkForUpdates() async {
    final currentVersion = await getCurrentVersion();
    try {
      final response = await _dio.get<dynamic>(latestReleaseApiUrl);
      if (response.statusCode != 200 || response.data is! Map<String, dynamic>) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.failed,
          currentVersion: currentVersion,
          errorMessage: 'Unexpected GitHub response (${response.statusCode}).',
        );
      }

      await _prefs.setString(_lastCheckIsoKey, _clock().toIso8601String());

      final release = parseReleasePayload(response.data as Map<String, dynamic>);
      if (release == null) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: currentVersion,
        );
      }

      if (isVersionNewer(release.tagName, currentVersion)) {
        return AppUpdateCheckResult(
          status: UpdateCheckStatus.updateAvailable,
          currentVersion: currentVersion,
          release: release,
        );
      }

      return AppUpdateCheckResult(
        status: UpdateCheckStatus.upToDate,
        currentVersion: currentVersion,
        release: release,
      );
    } on DioException catch (e) {
      return AppUpdateCheckResult(
        status: UpdateCheckStatus.failed,
        currentVersion: currentVersion,
        errorMessage: _friendlyDioError(e),
      );
    } catch (e) {
      return AppUpdateCheckResult(
        status: UpdateCheckStatus.failed,
        currentVersion: currentVersion,
        errorMessage: 'Unable to check updates: $e',
      );
    }
  }

  /// Downloads the release APK over HTTPS, verifies its `.sha256` sidecar checksum,
  /// deletes the temp file on any mismatch/error, and returns the verified file path.
  Future<String> downloadApk(
    AppReleaseInfo release, {
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async {
    if (!isHttpsUrl(release.apkAsset.downloadUrl)) {
      throw const FormatException('Blocked non-HTTPS APK download URL.');
    }
    final sidecar = release.sha256Asset;
    if (sidecar == null || !isHttpsUrl(sidecar.downloadUrl)) {
      throw const FormatException(
        'Missing SHA-256 checksum sidecar for this release. Download aborted for safety.',
      );
    }

    // Fetch expected checksum first.
    final shaResp = await _dio.get<String>(
      sidecar.downloadUrl,
      cancelToken: cancelToken,
      options: Options(responseType: ResponseType.plain),
    );
    final expectedSha = parseSha256Text(shaResp.data ?? '');
    if (expectedSha == null) {
      throw const FormatException('Invalid .sha256 checksum file format.');
    }

    final tempDir = await _tempDirProvider();
    final safeVersion = release.version.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final filePath =
        '${tempDir.path}${Platform.pathSeparator}Post-Office-Companion-$safeVersion.apk';
    final file = File(filePath);
    try {
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}

    try {
      await _dio.download(
        release.apkAsset.downloadUrl,
        filePath,
        cancelToken: cancelToken,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          final effectiveTotal =
              total > 0 ? total : release.apkAsset.sizeBytes;
          onProgress(received, effectiveTotal);
        },
      );

      final actualSha = await computeFileSha256(file);
      if (actualSha != expectedSha) {
        if (file.existsSync()) file.deleteSync();
        throw SecurityException(
          'SHA-256 verification failed! Expected $expectedSha, got $actualSha.',
        );
      }

      return filePath;
    } catch (_) {
      try {
        if (file.existsSync()) {
          file.deleteSync();
        }
      } catch (_) {}
      rethrow;
    }
  }

  /// Launches Android's native Package Installer for the verified APK.
  Future<OpenResult> installApk(String apkFilePath) {
    return _fileOpener(apkFilePath);
  }

  static String _friendlyDioError(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return 'Connection timed out. Please check your internet and try again.';
    }
    if (e.type == DioExceptionType.connectionError || e.error is SocketException) {
      return 'You appear to be offline. Connect to the internet and retry.';
    }
    final status = e.response?.statusCode;
    if (status != null) {
      return 'Server returned HTTP $status while checking for updates.';
    }
    return e.message ?? 'Network error occurred.';
  }
}

class SecurityException implements Exception {
  const SecurityException(this.message);
  final String message;

  @override
  String toString() => message;
}
