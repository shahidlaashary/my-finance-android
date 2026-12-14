import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:my_finance/core/preferences/language_settings_service.dart';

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
        builder: (context, preset, _) {
          final isUrduScript = const {'ur', 'pa', 'skr', 'sd', 'bal', 'ps'}
              .contains(locale.languageCode);
          return FutureBuilder<String?>(
            future: FontLibraryService.loadDefaultForCategory('App Languages'),
            builder: (context, fontSnapshot) {
              final managedLanguageFont = fontSnapshot.data;
              return MaterialApp(
            title: 'My Finance',
            locale: locale.languageCode == 'pa'
                ? const Locale.fromSubtags(languageCode: 'pa', scriptCode: 'Arab')
                : locale,
            supportedLocales: const [
              Locale('en'),
              Locale('ur'),
              Locale('ar'),
              Locale('hi'),
              Locale.fromSubtags(languageCode: 'pa', scriptCode: 'Arab'),
              Locale('skr'),
              Locale('sd'),
              Locale('bal'),
              Locale('ps'),
            ],
            localizationsDelegates: [
              ...GlobalMaterialLocalizations.delegates,
              quill.FlutterQuillLocalizations.delegate,
            ],
            debugShowCheckedModeBanner: false,
            theme: AppTheme.forPreset(
              preset,
              fontFamily: managedLanguageFont ?? (isUrduScript ? 'JameelNooriNastaleeq' : null),
            ),
            themeMode: ThemeMode.light,
            routes: routes,
            builder: (context, child) => Directionality(
              textDirection: const {'ur', 'ar', 'pa', 'skr', 'sd', 'bal', 'ps'}
                      .contains(locale.languageCode)
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: AppLockGate(child: child ?? const SizedBox.shrink()),
            ),
            home: home,
          );
            },
          );
        },
      ),
    );
  }
}
