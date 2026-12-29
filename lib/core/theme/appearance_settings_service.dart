import 'package:flutter/material.dart';

/// App mein available theme presets ki list.
enum AppThemePreset {
  deepTeal,
  lightMode,
  darkMode,
}

/// Selected theme preset load, apply aur persist karta hai.
class AppearanceSettingsService {
  AppearanceSettingsService._();

  static final AppearanceSettingsService instance =
      AppearanceSettingsService._();

  Future<String?> Function(String key)? _readSetting;
  Future<void> Function(String key, String value)? _writeSetting;

  final ValueNotifier<AppThemePreset> themePreset =
      ValueNotifier<AppThemePreset>(AppThemePreset.deepTeal);

  static const List<Color> availableAccentColors = [
    Color(0xFF174253), // Deep Teal
    Color(0xFF3568A8), // Blue
    Color(0xFF7355A5), // Purple
    Color(0xFF36856B), // Green
    Color(0xFFC16D3A), // Orange
    Color(0xFFB64F67), // Rose
    Color(0xFF526579), // Slate
  ];

  final ValueNotifier<Color> accentColor =
      ValueNotifier<Color>(const Color(0xFF174253));

  /// Theme service ko settings read aur write callbacks ke sath connect karta hai.
  void configure({
    required Future<String?> Function(String key) readSetting,
    required Future<void> Function(String key, String value) writeSetting,
  }) {
    _readSetting = readSetting;
    _writeSetting = writeSetting;
  }

  /// Saved theme preset load karta hai aur purani light/dark setting ko samajhta hai.
  Future<void> load() async {
    final read = _readSetting;
    if (read == null) return;

    final savedAccent = await read('app_accent_color');
    if (savedAccent != null && savedAccent.isNotEmpty) {
      try {
        accentColor.value = Color(int.parse(savedAccent, radix: 16));
      } catch (_) {
        accentColor.value = availableAccentColors.first;
      }
    }

    final savedPreset = await read('app_theme_preset');
    if (savedPreset != null) {
      themePreset.value = switch (savedPreset) {
        'lightMode' => AppThemePreset.lightMode,
        'darkMode' => AppThemePreset.darkMode,
        'emeraldGreen' => AppThemePreset.deepTeal,
        _ => AppThemePreset.deepTeal,
      };
      return;
    }

    // Upgrade ke baad user ki pehle se saved Light/Dark preference barqarar rakhta hai.
    final oldMode = await read('theme_mode');
    themePreset.value = switch (oldMode) {
      'light' => AppThemePreset.lightMode,
      'dark' => AppThemePreset.darkMode,
      _ => AppThemePreset.deepTeal,
    };
  }

  /// Selected primary/accent color foran apply karta hai aur save karta hai.
  Future<void> setAccentColor(Color color) async {
    final previous = accentColor.value;
    accentColor.value = color;
    final write = _writeSetting;
    if (write == null) return;

    try {
      await write(
        'app_accent_color',
        color.toARGB32().toRadixString(16).padLeft(8, '0'),
      );
    } catch (_) {
      accentColor.value = previous;
      rethrow;
    }
  }

  /// Naya theme foran apply karta hai aur configured storage mein save karta hai.
  Future<void> setThemePreset(AppThemePreset preset) async {
    final previous = themePreset.value;
    themePreset.value = preset;

    final write = _writeSetting;
    if (write == null) return;

    try {
      await write('app_theme_preset', preset.name);
    } catch (_) {
      themePreset.value = previous;
      rethrow;
    }
  }
}
