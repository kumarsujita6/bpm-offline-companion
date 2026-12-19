import 'package:flutter/services.dart';

/// Thin wrapper around native Android capabilities implemented in `MainActivity.kt`
/// (zero third-party native plugin bloat, 100% scoped storage & 16 KB page-size safe).
class DeviceBridge {
  DeviceBridge._();

  static const MethodChannel _channel = MethodChannel('com.indiapost.bpmhelper/device');
  static const EventChannel _volumeKeyChannel =
      EventChannel('com.indiapost.bpmhelper/volume_keys');

  /// Opens Android's scoped-storage document picker (`ACTION_OPEN_DOCUMENT`)
  /// and returns UTF-8 file contents, or `null` if cancelled or unavailable.
  static Future<String?> pickJsonFile() async {
    try {
      return await _channel.invokeMethod<String>('pickJsonFile');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Temporarily sets window brightness (`0.0`..`1.0`); pass `-1.0` to restore system default.
  static Future<void> setWindowBrightness(double brightness) async {
    try {
      await _channel.invokeMethod<void>('setScreenBrightness', {'brightness': brightness});
    } on PlatformException {
      // Ignore on unsupported platforms / tests.
    } on MissingPluginException {
      // Ignore on unsupported platforms / tests.
    }
  }

  /// Plays a crisp short native feedback tone (`'ok'` for valid scan, `'dup'` for duplicate).
  static Future<void> playScanTone({required bool isDuplicate}) async {
    try {
      await _channel.invokeMethod<void>(
        'playTone',
        {'kind': isDuplicate ? 'dup' : 'ok'},
      );
    } on PlatformException {
      // Ignore in headless/test environments.
    } on MissingPluginException {
      // Ignore in headless/test environments.
    }
  }

  /// Enables/disables forwarding hardware volume up/down presses to [volumeKeyEvents].
  static Future<void> setVolumeKeyCapture(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setVolumeKeyCapture', {'enabled': enabled});
    } on PlatformException {
      // Ignore.
    } on MissingPluginException {
      // Ignore.
    }
  }

  /// Emits `'up'` or `'down'` when volume key capture is active on Android.
  static Stream<String> get volumeKeyEvents {
    return _volumeKeyChannel
        .receiveBroadcastStream()
        .map((e) => e.toString())
        .handleError((_) {});
  }
}
