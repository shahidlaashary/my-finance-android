import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/preferences/language_settings_service.dart';

/// App ki supported languages mein se active language select karne ki screen.
class LanguageSettingsScreen extends StatelessWidget {
  const LanguageSettingsScreen({super.key});

  static const _languages = <_LanguageOption>[
    _LanguageOption('en', 'English', 'English', '🇬🇧', false),
    _LanguageOption('ur', 'اردو', 'Urdu', '🇵🇰', true),
    _LanguageOption('ar', 'العربية', 'Arabic', '🇸🇦', true),
    _LanguageOption('hi', 'हिन्दी', 'Hindi', '🇮🇳', false),
    _LanguageOption('pa', 'پنجابی', 'Punjabi (Shahmukhi)', '🇵🇰', true),
    _LanguageOption('skr', 'سرائیکی', 'Saraiki', '🇵🇰', true),
    _LanguageOption('sd', 'سنڌي', 'Sindhi', '🇵🇰', true),
    _LanguageOption('bal', 'بلوچی', 'Balochi', '🇵🇰', true),
    _LanguageOption('ps', 'پښتو', 'Pashto', '🇵🇰', true),
  ];

  Future<void> _select(BuildContext context, String code) async {
    try {
      await LanguageSettingsService.instance.setLanguage(code);
      if (!context.mounted) return;
      final selected = _languages.firstWhere((item) => item.code == code);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_successMessage(code, selected.nativeName)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to save language: $error')),
      );
    }
  }

  String _successMessage(String code, String name) {
    switch (code) {
      case 'ur': return 'زبان اردو میں تبدیل کر دی گئی';
      case 'ar': return 'تم تغيير اللغة إلى العربية';
      case 'hi': return 'भाषा हिंदी में बदल दी गई है';
      case 'pa': return 'زبان پنجابی وچ تبدیل کر دتی گئی اے';
      case 'skr': return 'ٻولی سرائیکی وچ تبدیل تھی ڳئی اے';
      case 'sd': return 'ٻولي سنڌي ۾ تبديل ڪئي وئي';
      case 'bal': return 'زبان بلوچیءَ میں تبدیل کرتگ بوت';
      case 'ps': return 'ژبه پښتو ته بدله شوه';
      default: return 'Language changed to $name';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: LanguageSettingsService.instance.locale,
      builder: (context, selectedLocale, _) {
        final isUrdu = selectedLocale.languageCode == 'ur';
        final isRtl = const {'ur', 'ar', 'pa', 'skr', 'sd', 'bal', 'ps'}
            .contains(selectedLocale.languageCode);
        return Scaffold(
          appBar: AppBar(
            title: Text(appText(context, 'Languages', 'زبانیں')),
          ),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 5),
              children: [
                for (final language in _languages)
                  Card(
                    margin: const EdgeInsets.only(bottom: 9),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _select(context, language.code),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        child: Directionality(
                          // Keep the language option layout consistent in LTR
                          // and RTL app languages.
                          textDirection: TextDirection.ltr,
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  language.flag,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    height: 1,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      language.nativeName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textDirection: language.rtl
                                          ? TextDirection.rtl
                                          : TextDirection.ltr,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      language.englishName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 40,
                                height: 40,
                                child: Radio<String>(
                                  value: language.code,
                                  groupValue: selectedLocale.languageCode,
                                  onChanged: (_) =>
                                      _select(context, language.code),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                SizedBox(
                  height: 31,
                  child: Align(
                    alignment: isRtl
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Text(
                      isUrdu
                          ? 'زبان تبدیل کرنے سے ایپ کی سمت بھی تبدیل ہو جائے گی۔'
                          : selectedLocale.languageCode == 'bal'
                              ? 'زبان بدلگ ءَ ایپ ءِ لکھت ءِ سمت ھم بدل بیت۔'
                              : selectedLocale.languageCode == 'ps'
                                  ? 'د ژبې په بدلولو سره د اپ د متن لوری هم بدلېږي.'
                                  : 'Changing the language also changes the app text direction.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: isRtl ? TextAlign.right : TextAlign.left,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LanguageOption {
  const _LanguageOption(
    this.code,
    this.nativeName,
    this.englishName,
    this.flag,
    this.rtl,
  );

  final String code;
  final String nativeName;
  final String englishName;
  final String flag;
  final bool rtl;
}
