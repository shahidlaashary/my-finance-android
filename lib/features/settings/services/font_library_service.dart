import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  static Future<List<ManagedFontOption>> loadForCategory(String category) async {
    final preferences = await SharedPreferences.getInstance();
    final records = preferences.getStringList('font_manager_entries') ?? const [];
    final options = <ManagedFontOption>[];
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
