import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/td_commission_bill.dart';

/// Lightweight user preferences stored in [SharedPreferences].
/// Structured collections (drafts, quotes, sessions, rate snapshots) live in
/// [LocalDataRepository] as atomic versioned JSON files.
class AppPreferences {
  AppPreferences({required this.prefs});

  static const String _bpmNameKey = 'bpm_profile_name_v1';
  static const String _officeProfileKey = 'bpm_td_office_profile_v1';
  static const String _tdDraftsLegacyKey = 'bpm_td_monthly_drafts_v1';
  static const String _themeModeKey = 'bpm_theme_mode_v1'; // system | light | dark
  static const String _defaultOdiaKey = 'bpm_default_odia_v1';
  static const String _defaultCameraKey = 'bpm_default_camera_v1'; // rear | front
  static const String _onboardingDoneKey = 'bpm_onboarding_done_v1';
  static const String _lastThemeDarkLegacyKey = 'bpm_dark_mode_v1';

  final SharedPreferences prefs;

  /// Migrates existing v1.4.1 users smoothly so they keep their profile and skip onboarding.
  Future<void> ensureMigrated() async {
    if (!prefs.containsKey(_onboardingDoneKey)) {
      final hasExistingOffice = (prefs.getString(_officeProfileKey) ?? '').trim().isNotEmpty;
      final hasExistingDrafts = (prefs.getString(_tdDraftsLegacyKey) ?? '').trim().isNotEmpty;
      if (hasExistingOffice || hasExistingDrafts) {
        await prefs.setBool(_onboardingDoneKey, true);
      }
    }
    if (!prefs.containsKey(_themeModeKey) && prefs.containsKey(_lastThemeDarkLegacyKey)) {
      final dark = prefs.getBool(_lastThemeDarkLegacyKey) ?? false;
      await prefs.setString(_themeModeKey, dark ? 'dark' : 'light');
    }
  }

  String get bpmName => (prefs.getString(_bpmNameKey) ?? '').trim();
  Future<void> setBpmName(String name) => prefs.setString(_bpmNameKey, name.trim());

  ThemeMode get themeMode {
    final raw = (prefs.getString(_themeModeKey) ?? 'system').trim().toLowerCase();
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  String get themeModeKey => switch (themeMode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };

  Future<void> setThemeMode(ThemeMode mode) {
    final key = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    return prefs.setString(_themeModeKey, key);
  }

  bool get defaultIsOdia => prefs.getBool(_defaultOdiaKey) ?? false;
  Future<void> setDefaultIsOdia(bool isOdia) => prefs.setBool(_defaultOdiaKey, isOdia);

  /// Returns `'rear'` or `'front'`.
  String get defaultCamera => (prefs.getString(_defaultCameraKey) ?? 'rear') == 'front'
      ? 'front'
      : 'rear';

  bool get defaultUseFrontCamera => defaultCamera == 'front';
  Future<void> setDefaultCamera(String facing) =>
      prefs.setString(_defaultCameraKey, facing == 'front' ? 'front' : 'rear');

  bool get isOnboardingComplete => prefs.getBool(_onboardingDoneKey) ?? false;
  Future<void> setOnboardingComplete(bool done) => prefs.setBool(_onboardingDoneKey, done);

  Map<String, dynamic> toBackupMap() => {
        'bpm_name': bpmName,
        'theme_mode': themeModeKey,
        'default_is_odia': defaultIsOdia,
        'default_camera': defaultCamera,
        'onboarding_complete': isOnboardingComplete,
      };

  Future<void> applyBackupMap(Map<String, dynamic> map) async {
    if (map['bpm_name'] is String) {
      await setBpmName(map['bpm_name'] as String);
    }
    if (map['theme_mode'] is String) {
      final mode = switch (map['theme_mode']) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      await setThemeMode(mode);
    }
    if (map['default_is_odia'] is bool) {
      await setDefaultIsOdia(map['default_is_odia'] as bool);
    }
    if (map['default_camera'] is String) {
      await setDefaultCamera(map['default_camera'] as String);
    }
    if (map['onboarding_complete'] is bool) {
      await setOnboardingComplete(map['onboarding_complete'] as bool);
    }
  }

  /// Convenience helper checking whether the office profile has all three names set.
  OfficeProfile loadOfficeProfileFromPrefs() {
    final raw = prefs.getString(_officeProfileKey);
    if (raw == null || raw.trim().isEmpty) return const OfficeProfile();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return OfficeProfile.fromJson(decoded);
      }
    } catch (_) {}
    return const OfficeProfile();
  }
}
