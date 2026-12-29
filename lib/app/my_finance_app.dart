import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:my_finance/core/preferences/language_settings_service.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';

import 'package:my_finance/app/theme/app_theme.dart';
import 'package:my_finance/core/security/widgets/app_lock_gate.dart';
import 'package:my_finance/core/theme/appearance_settings_service.dart';
import 'package:my_finance/features/settings/services/font_library_service.dart';

/// App ka root Material configuration, localization aur theme setup.
class MyFinanceApp extends StatelessWidget {
  const MyFinanceApp({
    super.key,
    required this.home,
    required this.routes,
  });

  final Widget home;
  final Map<String, WidgetBuilder> routes;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: LanguageSettingsService.instance.locale,
      builder: (context, locale, _) => ValueListenableBuilder<AppThemePreset>(
        valueListenable: AppearanceSettingsService.instance.themePreset,
        builder: (context, preset, _) => ValueListenableBuilder<Color>(
          valueListenable: AppearanceSettingsService.instance.accentColor,
          builder: (context, accentColor, _) {
          return FutureBuilder<String?>(
            future: FontLibraryService.loadAppLanguageFont(locale.languageCode),
            builder: (context, fontSnapshot) {
              final managedLanguageFont = fontSnapshot.data;
              return MaterialApp(
            title: 'My Finance',
            locale: locale,
            supportedLocales: const [
              Locale('en'),
              Locale('ur'),
              Locale('ar'),
              Locale('hi'),
              Locale('skr'),
            ],
            localizationsDelegates: [
              ...GlobalMaterialLocalizations.delegates,
              // Saraiki is app-supported but is not included in Flutter's
              // built-in Material, Widgets, or Cupertino locale tables.
              // Preserve skr for app translations and use Urdu framework RTL
              // strings for standard controls, dialogs, and pickers.
              _SaraikiFrameworkFallbackDelegate<MaterialLocalizations>(
                loader: (locale) =>
                    GlobalMaterialLocalizations.delegate.load(locale),
              ),
              _SaraikiFrameworkFallbackDelegate<WidgetsLocalizations>(
                loader: (locale) =>
                    GlobalWidgetsLocalizations.delegate.load(locale),
              ),
              _SaraikiFrameworkFallbackDelegate<CupertinoLocalizations>(
                loader: (locale) =>
                    GlobalCupertinoLocalizations.delegate.load(locale),
              ),
              quill.FlutterQuillLocalizations.delegate,
            ],
            debugShowCheckedModeBanner: false,
            theme: AppTheme.forPreset(
              AppThemePreset.deepTeal,
              accentColor: accentColor,
              fontFamily: managedLanguageFont,
            ),
            darkTheme: AppTheme.forPreset(
              AppThemePreset.darkMode,
              accentColor: accentColor,
              fontFamily: managedLanguageFont,
            ),
            themeMode: preset == AppThemePreset.darkMode
                ? ThemeMode.dark
                : ThemeMode.light,
            routes: routes,
            builder: (context, child) => Directionality(
              textDirection: const {'ur', 'ar', 'skr'}
                      .contains(locale.languageCode)
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: AppLockGate(
                child: BottomSheetKeyboardScope(
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
            home: home,
          );
            },
          );
          },
        ),
      ),
    );
  }
}

/// Supplies framework UI strings for Saraiki while preserving the skr locale
/// so the app's own Saraiki translation tables remain active.
class _SaraikiFrameworkFallbackDelegate<T>
    extends LocalizationsDelegate<T> {
  const _SaraikiFrameworkFallbackDelegate({required this.loader});

  final Future<T> Function(Locale locale) loader;

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'skr';

  @override
  Future<T> load(Locale locale) => loader(const Locale('ur'));

  @override
  bool shouldReload(_SaraikiFrameworkFallbackDelegate<T> old) => false;
}
