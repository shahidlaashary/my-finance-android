import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Selected app language save karta hai aur localization aur voice settings
/// ke liye mushtarka language catalog provide karta hai.
class LanguageSettingsService {
  LanguageSettingsService._();
  static final LanguageSettingsService instance = LanguageSettingsService._();

  static const languageNames = <String, String>{
    'en': 'English',
    'ur': 'اردو',
    'ar': 'العربية',
    'hi': 'हिन्दी',
    'skr': 'سرائیکی',
    'sd': 'سنڌي',
  };

  static final supportedLanguageCodes = languageNames.keys.toSet();

  static const _key = 'app_language_code';

  final ValueNotifier<Locale> locale = ValueNotifier<Locale>(const Locale('en'));

  bool get isRightToLeft => const {'ur', 'ar', 'skr', 'sd'}
      .contains(locale.value.languageCode);

  /// Saved language code load karke active locale set karta hai.
  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final code = preferences.getString(_key) ?? 'en';
    final supportedCode = supportedLanguageCodes.contains(code) ? code : 'en';
    locale.value = Locale(supportedCode);
    if (code != supportedCode) {
      await preferences.setString(_key, supportedCode);
    }
  }

  /// Supported language set karta hai; save fail ho to pehli locale restore karta hai.
  Future<void> setLanguage(String languageCode) async {
    if (!supportedLanguageCodes.contains(languageCode)) return;
    final previous = locale.value;
    locale.value = Locale(languageCode);
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_key, languageCode);
    } catch (_) {
      locale.value = previous;
      rethrow;
    }
  }
}
