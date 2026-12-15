import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BuiltInFontOption {
  const BuiltInFontOption({required this.name, required this.family, required this.category, required this.assetPath, this.jsonKey});
  final String name;
  final String family;
  final String category;
  final String assetPath;
  final String? jsonKey;
}

class ManagedFontOption {
  const ManagedFontOption({
    required this.name,
    required this.family,
    required this.path,
  });

  final String name;
  final String family;
  final String path;
}

/// Shared access to fonts imported through Font Manager.
class FontLibraryService {
  FontLibraryService._();

  static const List<BuiltInFontOption> builtInFonts = [
    BuiltInFontOption(name: 'Jameel Noori Nastaleeq', family: 'JameelNooriNastaleeq', category: 'App Languages', assetPath: 'assets/fonts/languages/urdu/Jameel Noori Nastaleeq.ttf'),
    BuiltInFontOption(name: 'Nafees', family: 'Nafees', category: 'App Languages', assetPath: 'assets/fonts/shared/Nafees Regular.ttf'),
    BuiltInFontOption(name: 'Kaneez', family: 'Kaneez', category: 'App Languages', assetPath: 'assets/fonts/shared/Kaneez.ttf'),
    BuiltInFontOption(name: 'Saraiki', family: 'SaraikiNotoNastaliq', category: 'App Languages', assetPath: 'assets/fonts/languages/saraiki/Saraiki.ttf'),
    BuiltInFontOption(name: 'Saraiki (Mehr Nastaliq)', family: 'SaraikiMehrNastaliq', category: 'App Languages', assetPath: 'assets/fonts/languages/saraiki/Saraiki (Mehr Nastaliq).ttf'),
    BuiltInFontOption(name: 'Lateef', family: 'LateefSindhi', category: 'App Languages', assetPath: 'assets/fonts/languages/sindhi/Lateef-Regular.ttf'),
    BuiltInFontOption(name: 'Scheherazade New', family: 'ScheherazadeNewPashto', category: 'App Languages', assetPath: 'assets/fonts/languages/pashto/ScheherazadeNew-Regular.ttf'),
    BuiltInFontOption(name: 'Nafees Pakistani Naskh', family: 'NafeesPakistaniNaskhBalochi', category: 'App Languages', assetPath: 'assets/fonts/languages/balochi/NafeesPakistaniWebNaskh.ttf'),
    BuiltInFontOption(name: 'Noto Naskh Arabic', family: 'NotoNaskhArabic', category: 'App Languages', assetPath: 'assets/fonts/languages/arabic/NotoNaskhArabic.ttf'),
    BuiltInFontOption(name: 'Noto Sans Devanagari', family: 'NotoSansDevanagari', category: 'App Languages', assetPath: 'assets/fonts/languages/hindi/NotoSansDevanagari.ttf'),
    BuiltInFontOption(name: 'Noto Nastaliq Urdu', family: 'NotoNastaliqPunjabi', category: 'App Languages', assetPath: 'assets/fonts/languages/punjabi/NotoNastaliqUrdu.ttf'),
    BuiltInFontOption(name: 'Allura', family: 'AgreementSignatureFont0', category: 'Signatures', assetPath: 'assets/fonts/signatures/allura.json', jsonKey: 'allura'),
    BuiltInFontOption(name: 'Alex Brush', family: 'AgreementSignatureFont1', category: 'Signatures', assetPath: 'assets/fonts/signatures/alexbrush.json', jsonKey: 'alexbrush'),
    BuiltInFontOption(name: 'Caveat', family: 'AgreementSignatureFont2', category: 'Signatures', assetPath: 'assets/fonts/signatures/caveat.json', jsonKey: 'caveat'),
    BuiltInFontOption(name: 'Cedarville Cursive', family: 'AgreementSignatureFont3', category: 'Signatures', assetPath: 'assets/fonts/signatures/cedarvillecursive.json', jsonKey: 'cedarvillecursive'),
    BuiltInFontOption(name: 'Cookie', family: 'AgreementSignatureFont4', category: 'Signatures', assetPath: 'assets/fonts/signatures/cookie.json', jsonKey: 'cookie'),
    BuiltInFontOption(name: 'Courgette', family: 'AgreementSignatureFont5', category: 'Signatures', assetPath: 'assets/fonts/signatures/courgette.json', jsonKey: 'courgette'),
    BuiltInFontOption(name: 'Dancing Script', family: 'AgreementSignatureFont6', category: 'Signatures', assetPath: 'assets/fonts/signatures/dancingscript.json', jsonKey: 'dancingscript'),
    BuiltInFontOption(name: 'Great Vibes', family: 'AgreementSignatureFont7', category: 'Signatures', assetPath: 'assets/fonts/signatures/greatvibes.json', jsonKey: 'greatvibes'),
    BuiltInFontOption(name: 'Kaushan Script', family: 'AgreementSignatureFont8', category: 'Signatures', assetPath: 'assets/fonts/signatures/kaushanscript.json', jsonKey: 'kaushanscript'),
    BuiltInFontOption(name: 'Marck Script', family: 'AgreementSignatureFont9', category: 'Signatures', assetPath: 'assets/fonts/signatures/marckscript.json', jsonKey: 'marckscript'),
    BuiltInFontOption(name: 'Monsieur La Doulaise', family: 'AgreementSignatureFont10', category: 'Signatures', assetPath: 'assets/fonts/signatures/monsieurladoulaise.json', jsonKey: 'monsieurladoulaise'),
    BuiltInFontOption(name: 'Mr Dafoe', family: 'AgreementSignatureFont11', category: 'Signatures', assetPath: 'assets/fonts/signatures/mrdafoe.json', jsonKey: 'mrdafoe'),
    BuiltInFontOption(name: 'Pacifico', family: 'AgreementSignatureFont12', category: 'Signatures', assetPath: 'assets/fonts/signatures/pacifico.json', jsonKey: 'pacifico'),
    BuiltInFontOption(name: 'Parisienne', family: 'AgreementSignatureFont13', category: 'Signatures', assetPath: 'assets/fonts/signatures/parisienne.json', jsonKey: 'parisienne'),
    BuiltInFontOption(name: 'Petit Formal Script', family: 'AgreementSignatureFont14', category: 'Signatures', assetPath: 'assets/fonts/signatures/petitformalscript.json', jsonKey: 'petitformalscript'),
    BuiltInFontOption(name: 'Pinyon Script', family: 'AgreementSignatureFont15', category: 'Signatures', assetPath: 'assets/fonts/signatures/pinyonscript.json', jsonKey: 'pinyonscript'),
    BuiltInFontOption(name: 'Qwitcher Grypen', family: 'AgreementSignatureFont16', category: 'Signatures', assetPath: 'assets/fonts/signatures/qwitchergrypen.json', jsonKey: 'qwitchergrypen'),
    BuiltInFontOption(name: 'Rouge Script', family: 'AgreementSignatureFont17', category: 'Signatures', assetPath: 'assets/fonts/signatures/rougescript.json', jsonKey: 'rougescript'),
    BuiltInFontOption(name: 'Sacramento', family: 'AgreementSignatureFont18', category: 'Signatures', assetPath: 'assets/fonts/signatures/sacramento.json', jsonKey: 'sacramento'),
    BuiltInFontOption(name: 'Satisfy', family: 'AgreementSignatureFont19', category: 'Signatures', assetPath: 'assets/fonts/signatures/satisfy.json', jsonKey: 'satisfy'),
    BuiltInFontOption(name: 'Tangerine', family: 'AgreementSignatureFont20', category: 'Signatures', assetPath: 'assets/fonts/signatures/tangerine.json', jsonKey: 'tangerine'),
    BuiltInFontOption(name: 'Yellowtail', family: 'AgreementSignatureFont21', category: 'Signatures', assetPath: 'assets/fonts/signatures/yellowtail.json', jsonKey: 'yellowtail'),
    BuiltInFontOption(name: 'Style Script', family: 'AgreementSignatureFont22', category: 'Signatures', assetPath: 'assets/fonts/signatures/stylescript.json', jsonKey: 'stylescript'),
    BuiltInFontOption(name: 'Momo Signature', family: 'AgreementSignatureFont23', category: 'Signatures', assetPath: 'assets/fonts/signatures/momosignature.json', jsonKey: 'momosignature'),
  ];

  static const String _builtInCategoryPrefix = 'font_manager_builtin_categories_';

  /// Returns saved categories for a built-in font, retaining its original
  /// category when no custom assignment has been saved yet.
  static Future<List<String>> categoriesForBuiltIn(BuiltInFontOption font) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getStringList('$_builtInCategoryPrefix${font.family}');
    if (saved == null) {
      if (const ['JameelNooriNastaleeq', 'Nafees', 'Kaneez'].contains(font.family)) {
        return [font.category, 'Template Editor'];
      }
      return [font.category];
    }
    return saved;
  }

  static Future<void> saveBuiltInCategories(
    BuiltInFontOption font,
    List<String> categories,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      '$_builtInCategoryPrefix${font.family}',
      categories,
    );
  }

  /// Keeps app UI language fonts independent from Font Manager category defaults:
  /// English uses the platform font, Urdu uses Jameel, and other RTL languages
  /// use their dedicated bundled fonts when available. Balochi stays on the
  /// platform fallback until a separately licensed, verified font is bundled.
  static Future<String?> loadAppLanguageFont(String languageCode) async {
    if (languageCode == 'en') return null;

    final preferredFamily =
        languageCode == 'ur'
            ? 'JameelNooriNastaleeq'
            : languageCode == 'skr'
                ? 'SaraikiNotoNastaliq'
                : languageCode == 'sd'
                    ? 'LateefSindhi'
                    : languageCode == 'ps'
                        ? 'ScheherazadeNewPashto'
                        : languageCode == 'bal'
                            ? 'NafeesPakistaniNaskhBalochi'
                            : languageCode == 'ar'
                                ? 'NotoNaskhArabic'
                                : languageCode == 'hi'
                                    ? 'NotoSansDevanagari'
                                    : languageCode == 'pa'
                                        ? 'NotoNastaliqPunjabi'
                                        : 'Nafees';
    final font = builtInFonts.firstWhere(
      (item) => item.family == preferredFamily,
    );
    await registerBuiltInFont(font);
    return font.family;
  }

  static Future<void> registerBuiltInFont(BuiltInFontOption font) async {
    if (font.assetPath.isEmpty) return;
    try {
      Uint8List bytes;
      if (font.jsonKey != null) {
        final decoded = jsonDecode(await rootBundle.loadString(font.assetPath)) as Map;
        final encoded = decoded[font.jsonKey];
        if (encoded is! String) return;
        bytes = base64Decode(encoded.replaceAll(RegExp(r'\s'), ''));
      } else {
        final data = await rootBundle.load(font.assetPath);
        bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      }
      final loader = FontLoader(font.family)..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
    } catch (_) {
      // A missing bundled font must not disable the library.
    }
  }

  static Future<List<ManagedFontOption>> loadForCategory(String category) async {
    final preferences = await SharedPreferences.getInstance();
    final records = preferences.getStringList('font_manager_entries') ?? const [];
    final options = <ManagedFontOption>[];
    for (final font in builtInFonts) {
      final assignedCategories = await categoriesForBuiltIn(font);
      if (!assignedCategories.contains(category)) continue;
      await registerBuiltInFont(font);
      options.add(ManagedFontOption(name: font.name, family: font.family, path: font.assetPath));
    }
    for (final record in records) {
      try {
        final parts = Uri.decodeComponent(record).split('\n');
        if (parts.length != 7) continue;
        final categories = parts[5].isEmpty ? <String>[] : parts[5].split('|');
        if (!categories.contains(category)) continue;
        final file = File(parts[3]);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        final family = parts[4];
        try {
          final loader = FontLoader(family)
            ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
          await loader.load();
        } catch (_) {
          // A font already loaded in this app session can still be selected.
        }
        options.add(ManagedFontOption(
          name: parts[1],
          family: family,
          path: file.path,
        ));
      } catch (_) {
        // Ignore invalid entries and keep other fonts available.
      }
    }
    return options;
  }

  static final Map<String, Future<String?>> _defaultFontLoads = {};

  static Future<String?> loadDefaultForCategory(String category) =>
      _defaultFontLoads.putIfAbsent(category, () => _loadDefaultForCategory(category));

  static Future<String?> _loadDefaultForCategory(String category) async {
    final preferences = await SharedPreferences.getInstance();
    final defaultId = preferences.getString('font_manager_default');
    if (defaultId == null) return null;
    final records = preferences.getStringList('font_manager_entries') ?? const [];
    for (final record in records) {
      try {
        final parts = Uri.decodeComponent(record).split('\n');
        if (parts.length != 7 || parts[0] != defaultId) continue;
        if (!(parts[5].isNotEmpty && parts[5].split('|').contains(category))) return null;
        final file = File(parts[3]);
        if (!await file.exists()) return null;
        final bytes = await file.readAsBytes();
        final family = parts[4];
        try {
          final loader = FontLoader(family)
            ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
          await loader.load();
        } catch (_) {}
        return family;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static Future<int> importedFontCount() async {
    final preferences = await SharedPreferences.getInstance();
    return (preferences.getStringList('font_manager_entries') ?? const []).length;
  }
}
