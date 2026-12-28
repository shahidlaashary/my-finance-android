import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/features/settings/services/font_library_service.dart';

/// Central entry point for managing fonts used across the app.
class FontManagerScreen extends StatefulWidget {
  const FontManagerScreen({super.key});

  @override
  State<FontManagerScreen> createState() => _FontManagerScreenState();
}

class _FontManagerScreenState extends State<FontManagerScreen> {
  int _selectedIndex = 0;
  int _selectedFontTab = 0;
  String? _categoryFilter;
  bool _loading = true;
  List<_ManagedFont> _fonts = [];
  List<_ManagedFont> _deletedFonts = [];
  String? _defaultFontId;
  Map<String, List<String>> _builtInCategories = {};

  static const _categories = <_FontCategory>[
    _FontCategory('App Languages', Icons.language_rounded,
        'Fonts used for Urdu, Arabic, English and other app languages.'),
    _FontCategory('Template Editor', Icons.description_outlined,
        'Fonts available while composing agreement templates.'),
    _FontCategory('Signatures', Icons.draw_outlined,
        'Fonts used for signature styles.'),
  ];

  @override
  void initState() {
    super.initState();
    _loadFonts();
  }

  Future<Directory> get _fontDirectory async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory(p.join(root.path, 'managed_fonts'));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<void> _loadFonts() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final stored = preferences.getStringList('font_manager_entries') ?? [];
      final deletedStored = preferences.getStringList('font_manager_deleted_entries') ?? [];
      final defaultFontId = preferences.getString('font_manager_default');
      final categoryEntries = await Future.wait(
        FontLibraryService.builtInFonts.map((font) async => MapEntry(
          font.family,
          await FontLibraryService.categoriesForBuiltIn(font),
        )),
      );
      final builtInCategories = Map<String, List<String>>.fromEntries(categoryEntries);
      final directory = await _fontDirectory;
      final loaded = <_ManagedFont>[];
      final deleted = <_ManagedFont>[];
      for (final value in stored) {
        try {
          final font = _ManagedFont.fromJson(value);
          if (await File(font.path).exists()) {
            loaded.add(font);
          }
        } catch (_) {
          // Ignore a damaged metadata record and keep other fonts available.
        }
      }
      for (final value in deletedStored) {
        try {
          final font = _ManagedFont.fromJson(value);
          if (await File(font.path).exists()) deleted.add(font);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _fonts = loaded;
        _deletedFonts = deleted;
        _defaultFontId = loaded.any((font) => font.id == defaultFontId) ? defaultFontId : null;
        _builtInCategories = builtInCategories;
        _loading = false;
      });
      if (loaded.length != stored.length) await _saveFonts();
      if (deleted.length != deletedStored.length) await _saveDeletedFonts();
      // Keep the managed directory ready for future imports.
      await directory.exists();
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Unable to load fonts: $error');
    }
  }

  Future<void> _saveDeletedFonts() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList('font_manager_deleted_entries', _deletedFonts.map((font) => font.toJson()).toList());
  }

  Future<void> _saveFonts() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      'font_manager_entries',
      _fonts.map((font) => font.toJson()).toList(),
    );
  }

  Future<void> _registerFont(_ManagedFont font) async {
    try {
      final bytes = await File(font.path).readAsBytes();
      final loader = FontLoader(font.family)
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
    } catch (_) {
      // The font remains stored; preview will use the platform fallback.
    }
  }

  Future<void> _importFont() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final bytes = picked.bytes;
      if (bytes == null || bytes.isEmpty) {
        _showMessage('Could not read this font file. Please select it again.');
        return;
      }

      final extension = p.extension(picked.name).toLowerCase();
      if (extension != '.ttf' && extension != '.otf') {
        _showMessage('Only TTF and OTF font files are supported.');
        return;
      }

      final directory = await _fontDirectory;
      final id = DateTime.now().microsecondsSinceEpoch.toString();
      final safeName = p.basename(picked.name);
      final destination = File(p.join(directory.path, '$id$safeName'));
      await destination.writeAsBytes(bytes, flush: true);

      final font = _ManagedFont(
        id: id,
        name: p.basenameWithoutExtension(picked.name),
        fileName: safeName,
        path: destination.path,
        family: 'ManagedFont_$id',
        categories: const [],
        addedAt: DateTime.now(),
      );
      await _registerFont(font);
      if (!mounted) return;
      setState(() => _fonts = [..._fonts, font]);
      await _saveFonts();
      _showMessage('${font.name} added to your Font Library.');
    } catch (error) {
      _showMessage('Font import failed: $error');
    }
  }

  Future<void> _editCategories(_ManagedFont font) async {
    final selected = font.categories.toSet();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(appText(context, "Assign Categories", "زمرے مقرر کریں")),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: _categories.map((category) {
              return CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: selected.contains(category.name),
                title: Text(category.name),
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (checked) {
                  setDialogState(() {
                    if (checked == true) {
                      selected.add(category.name);
                    } else {
                      selected.remove(category.name);
                    }
                  });
                },
              );
            }).toList(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(appText(context, "Cancel", "منسوخ کریں")),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, selected.toList()),
              child: Text(appText(context, "Save", "محفوظ کریں")),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    setState(() {
      _fonts = _fonts
          .map((item) => item.id == font.id
              ? item.copyWith(categories: result)
              : item)
          .toList();
    });
    await _saveFonts();
  }

  Future<void> _editBuiltInCategories(BuiltInFontOption font) async {
    final selected = (_builtInCategories[font.family] ?? [font.category]).toSet();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${appText(context, 'Assign Categories', 'زمرے مقرر کریں')} - ${font.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: _categories.map((category) {
              return CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: selected.contains(category.name),
                title: Text(category.name),
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (checked) {
                  setDialogState(() {
                    if (checked == true) {
                      selected.add(category.name);
                    } else {
                      selected.remove(category.name);
                    }
                  });
                },
              );
            }).toList(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(appText(context, "Cancel", "منسوخ کریں")),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, selected.toList()),
              child: Text(appText(context, "Save", "محفوظ کریں")),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    await FontLibraryService.saveBuiltInCategories(font, result);
    if (!mounted) return;
    setState(() => _builtInCategories[font.family] = result);
    _showMessage('${font.name} categories updated. Original built-in font file was not changed.');
  }

  List<String> _categoriesForBuiltIn(BuiltInFontOption font) =>
      _builtInCategories[font.family] ?? [font.category];

  Future<void> _renameFont(_ManagedFont font) async {
    final controller = TextEditingController(text: font.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, "Rename Font", "فونٹ کا نام تبدیل کریں")),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Font name", "فونٹ کا نام"))),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, "Cancel", "منسوخ کریں"))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: Text(appText(context, "Save", "محفوظ کریں"))),
        ],
      ),
    );
    if (name == null || name.isEmpty || name == font.name) return;
    setState(() => _fonts = _fonts.map((item) => item.id == font.id ? item.copyWith(name: name) : item).toList());
    await _saveFonts();
  }

  Future<void> _replaceFont(_ManagedFont font) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final bytes = picked.bytes;
      final extension = p.extension(picked.name).toLowerCase();
      if (bytes == null || bytes.isEmpty || (extension != '.ttf' && extension != '.otf')) {
        _showMessage('Please choose a valid TTF or OTF font file.');
        return;
      }
      final destination = File(font.path);
      await destination.writeAsBytes(bytes, flush: true);
      final updated = font.copyWith(
        fileName: p.basename(picked.name),
        family: 'ManagedFont_${DateTime.now().microsecondsSinceEpoch}',
      );
      await _registerFont(updated);
      if (!mounted) return;
      setState(() => _fonts = _fonts.map((item) => item.id == font.id ? updated : item).toList());
      await _saveFonts();
      _showMessage('Font file replaced. Existing font assignments were preserved.');
    } catch (error) {
      _showMessage('Could not replace font: $error');
    }
  }

  Future<void> _setDefaultFont(_ManagedFont font) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('font_manager_default', font.id);
    if (!mounted) return;
    setState(() => _defaultFontId = font.id);
    _showMessage('${font.name} selected as the Font Manager default.');
  }

  Future<void> _deleteFont(_ManagedFont font) async {
    if (_defaultFontId == font.id) {
      _showMessage('Choose another default font before deleting this font.');
      return;
    }
    if (font.categories.isNotEmpty) {
      _showMessage('Remove this font from its assigned categories before deleting it.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, "Delete Font?", "فونٹ حذف کریں؟")),
        content: Text('“${font.name}” will be moved to Recently Deleted. You can restore it later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, "Cancel", "منسوخ کریں")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(appText(context, "Delete", "حذف کریں")),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!mounted) return;
    setState(() {
      _fonts.removeWhere((item) => item.id == font.id);
      _deletedFonts = [..._deletedFonts, font];
    });
    await _saveFonts();
    await _saveDeletedFonts();
    _showMessage('${font.name} ${appText(context, 'moved to Recently Deleted.', 'حال ہی میں حذف شدہ فہرست میں منتقل ہو گیا۔')}');
  }

  Future<void> _restoreFont(_ManagedFont font) async {
    await _registerFont(font);
    if (!mounted) return;
    setState(() {
      _deletedFonts.removeWhere((item) => item.id == font.id);
      _fonts = [..._fonts, font];
    });
    await _saveFonts();
    await _saveDeletedFonts();
    if (mounted) _showMessage('${font.name} restored to Library.');
  }

  Future<void> _permanentlyDeleteFont(_ManagedFont font) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, "Delete Permanently?", "مستقل طور پر حذف کریں؟")),
        content: Text('${appText(context, 'This will permanently remove', 'یہ مستقل طور پر حذف کر دے گا')} "${font.name}" ${appText(context, 'and cannot be undone.', 'اور یہ عمل واپس نہیں ہو سکتا۔')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, "Cancel", "منسوخ کریں"))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, "Delete Permanently", "مستقل طور پر حذف کریں"))),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final file = File(font.path);
      if (await file.exists()) await file.delete();
      if (!mounted) return;
      setState(() => _deletedFonts.removeWhere((item) => item.id == font.id));
      await _saveDeletedFonts();
      _showMessage('${font.name} permanently deleted.');
    } catch (error) {
      _showMessage('Could not permanently delete font: $error');
    }
  }

  Future<void> _showRecentlyDeleted() async {
    await AppBottomSheet.show<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBottomSheet.header(
              title: appText(context, "Recently Deleted", "حال ہی میں حذف شدہ"),
              onClose: () => Navigator.pop(sheetContext),
            ),
            if (_deletedFonts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppPagePadding.defaultHorizontal),
                child: Text(appText(context, "Recently Deleted is empty.", "حال ہی میں حذف شدہ فہرست خالی ہے۔")),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                  children: [
                    Text(appText(context, "Fonts stay on this device until you permanently delete them.", "فونٹس اس ڈیوائس پر رہیں گے جب تک آپ انہیں مستقل طور پر حذف نہیں کرتے۔")),
                    const SizedBox(height: AppBottomSheet.fieldVerticalGap),
                    ..._deletedFonts.map((font) => Card(
                      child: ListTile(
                        title: Text(font.name),
                        subtitle: Text(font.fileName),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            Navigator.pop(sheetContext);
                            if (value == 'restore') _restoreFont(font);
                            if (value == 'delete') _permanentlyDeleteFont(font);
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(value: 'restore', child: Text(appText(context, "Restore", "بحال کریں"))),
                            PopupMenuItem(value: 'delete', child: Text(appText(context, "Delete Permanently", "مستقل طور پر حذف کریں"))),
                          ],
                        ),
                      ),
                    )),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showBuiltInFontDetails(BuiltInFontOption font) async {
    try {
      await FontLibraryService.registerBuiltInFont(font);
      if (!mounted) return;
      await AppBottomSheet.show<void>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppBottomSheet.header(
                title: font.name,
                onClose: () => Navigator.pop(sheetContext),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(appText(context, "Included with app • ", "ایپ کے ساتھ شامل • ") + _categoriesForBuiltIn(font).join(' • ')),
                      const SizedBox(height: 14),
                      _fontPreviewSamples(font.family),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      _showMessage('Unable to preview font: $error');
    }
  }

  Future<void> _showFontDetails(_ManagedFont font) async {
    await _registerFont(font);
    if (!mounted) return;
    await AppBottomSheet.show<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBottomSheet.header(
              title: font.name,
              onClose: () => Navigator.pop(sheetContext),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('File: ${font.fileName}'),
                    Text('Format: ${p.extension(font.fileName).replaceFirst('.', '').toUpperCase()}'),
                    Text('Added: ${font.addedAt.toLocal().toString().split('.').first}'),
                    const SizedBox(height: 14),
                    _fontPreviewSamples(font.family),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _editCategories(font);
                      },
                      icon: const Icon(Icons.category_outlined),
                      label: Text(appText(context, "Manage Categories", "زمرے منظم کریں")),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: _selectedFontTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(appText(context, "Font Manager", "فونٹ مینیجر"),
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          leading: _selectedIndex == 0
              ? null
              : IconButton(
                  tooltip: appText(context, "Back to Fonts", "فونٹس پر واپس جائیں"),
                  onPressed: () => setState(() => _selectedIndex = 0),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
          actions: [
            if (_selectedIndex == 0) ...[
              IconButton(
                tooltip: appText(context, "Categories", "زمرے"),
                onPressed: () => setState(() {
                  _selectedIndex = 1;
                  _categoryFilter = null;
                }),
                icon: const Icon(Icons.category_outlined),
              ),
              IconButton(
                tooltip: appText(context, "Settings", "ترتیبات"),
                onPressed: () => setState(() {
                  _selectedIndex = 2;
                  _categoryFilter = null;
                }),
                icon: const Icon(Icons.settings_outlined),
              ),
              if (_selectedFontTab == 1)
                IconButton(
                  tooltip: appText(context, "Import Font", "فونٹ درآمد کریں"),
                  onPressed: _importFont,
                  icon: const Icon(Icons.add_rounded),
                ),
            ],
          ],
          bottom: _selectedIndex == 0
              ? TabBar(
                  onTap: (index) => setState(() => _selectedFontTab = index),
                  tabs: const [
                    Tab(text: 'Built-in Fonts'),
                    Tab(text: 'Imported Fonts'),
                  ],
                )
              : null,
        ),
        body: IndexedStack(
          index: _selectedIndex,
          children: [
            _buildLibrary(),
            _buildCategories(),
            _buildSettings(),
          ],
        ),
      ),
    );
  }

  Widget _buildLibrary() {
    final visibleFonts = _categoryFilter == null
        ? _fonts
        : _fonts
            .where((font) => font.categories.contains(_categoryFilter))
            .toList();

    final builtInFonts = _builtInsForCurrentFilter;
    final showingBuiltIn = _selectedFontTab == 0;
    final hasFonts = showingBuiltIn ? builtInFonts.isNotEmpty : visibleFonts.isNotEmpty;

    return ListView(
      padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
      children: [
        if (_loading)
          Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (!hasFonts)
          const _EmptyFontLibrary()
        else if (showingBuiltIn)
          ...builtInFonts.map((font) => Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: _buildBuiltInFontCard(font),
              ))
        else
          ...visibleFonts.map((font) => Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: _buildFontCard(font),
              )),
      ],
    );
  }

  List<BuiltInFontOption> get _builtInsForCurrentFilter => FontLibraryService.builtInFonts
      .where((font) =>
          _categoryFilter == null ||
          _categoriesForBuiltIn(font).contains(_categoryFilter))
      .toList();

  Widget _buildBuiltInFontCard(BuiltInFontOption font) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _showBuiltInFontDetails(font),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            _fontIconTile(Icons.verified_outlined),
            const SizedBox(width: 12),
            Expanded(child: _fontCardText(
              font.name,
              _categoriesForBuiltIn(font).join(' • ') + ' • Included with app',
            )),
            IconButton(
              constraints: const BoxConstraints(minWidth: 30, minHeight: 48),
              padding: EdgeInsets.zero,
              tooltip: appText(context, "Preview & Details", "پیش منظر اور تفصیلات"),
              onPressed: () => _showBuiltInFontDetails(font),
              icon: const Icon(Icons.visibility_outlined),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              iconSize: 22,
              onSelected: (value) {
                if (value == 'categories') _editBuiltInCategories(font);
              },
              itemBuilder: (context) => [
                PopupMenuItem(value: 'categories', child: Text(appText(context, "Assign Categories", "زمرے مقرر کریں"))),
              ],
            ),
          ],
        ),
      ),
    ),
  );


  Widget _fontPreviewSamples(String family, {bool compact = false}) {
    final size = compact ? 13.0 : 20.0;
    final gap = compact ? 4.0 : 10.0;
    final samples = <({String language, String sample, bool rtl})>[
      (language: 'English', sample: 'The quick brown fox jumps over the lazy dog.', rtl: false),
      (language: 'Urdu', sample: 'معاہدہ برائے خرید و فروخت', rtl: true),
      (language: 'Arabic', sample: 'هذا نموذج لمعاينة الخط باللغة العربية', rtl: true),
      (language: 'Hindi', sample: 'यह फ़ॉन्ट का एक नमूना है', rtl: false),
      (language: 'Saraiki', sample: 'ایہہ سرائیکی لکھائی دا نمونہ ہے۔ ٻ، ڄ، ݙ، ڳ، ݨ', rtl: true),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < samples.length; index++) ...[
          if (index > 0) SizedBox(height: gap),
          Directionality(
            textDirection: samples[index].rtl
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${samples[index].language}: ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: samples[index].sample),
                ],
              ),
              textAlign: samples[index].rtl ? TextAlign.right : TextAlign.left,
              style: TextStyle(fontFamily: family, fontSize: size, height: 1.35),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFontCard(_ManagedFont font) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _showFontDetails(font),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            _fontIconTile(Icons.font_download_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: _fontCardText(
                font.name,
                font.categories.isEmpty
                    ? 'No category assigned'
                    : font.categories.join(' • '),
              ),
            ),
            if (_defaultFontId == font.id)
              Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.star_rounded, color: Colors.amber, size: 20),
              ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 30, minHeight: 48),
              padding: EdgeInsets.zero,
              tooltip: appText(context, "Preview & Details", "پیش منظر اور تفصیلات"),
              onPressed: () => _showFontDetails(font),
              icon: const Icon(Icons.visibility_outlined),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              iconSize: 22,
              onSelected: (value) {
                if (value == 'details') _showFontDetails(font);
                if (value == 'categories') _editCategories(font);
                if (value == 'rename') _renameFont(font);
                if (value == 'replace') _replaceFont(font);
                if (value == 'default') _setDefaultFont(font);
                if (value == 'delete') _deleteFont(font);
              },
              itemBuilder: (context) => [
                PopupMenuItem(value: 'rename', child: Text(appText(context, "Rename Font", "فونٹ کا نام تبدیل کریں"))),
                PopupMenuItem(value: 'replace', child: Text(appText(context, "Replace Font File", "فونٹ فائل تبدیل کریں"))),
                PopupMenuItem(value: 'default', child: Text(appText(context, "Set as Default", "ڈیفالٹ مقرر کریں"))),
                PopupMenuItem(value: 'details', child: Text(appText(context, "View", "دیکھیں"))),
                PopupMenuItem(value: 'categories', child: Text(appText(context, "Assign Categories", "زمرے مقرر کریں"))),
                PopupMenuItem(value: 'delete', child: Text(appText(context, "Delete Font", "فونٹ حذف کریں"))),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _fontIconTile(IconData icon) => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: Theme.of(context).colorScheme.primary),
  );

  Widget _fontCardText(String title, String subtitle) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 2),
      Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ],
  );

  Widget _buildCategories() {
    return ListView(
      padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
      children: [
        _FontManagerHeader(
          icon: Icons.category_outlined,
          title: appText(context, "Categories", "زمرے"),
          subtitle: appText(context, "Choose a category to view its assigned fonts.", "مقرر کردہ فونٹس دیکھنے کے لیے زمرہ منتخب کریں۔"),
        ),
        const SizedBox(height: 14),
        ..._FontManagerScreenState._categories.map((category) {
          final fonts = _fonts.where((font) => font.categories.contains(category.name)).toList();
          final builtInCount = FontLibraryService.builtInFonts.where((font) => _categoriesForBuiltIn(font).contains(category.name)).length;
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                setState(() {
                  _categoryFilter = category.name;
                  _selectedIndex = 0;
                });
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  children: [
                    _fontIconTile(category.icon),
                    const SizedBox(width: 12),
                    Expanded(child: _fontCardText(
                      category.name,
                      '${fonts.length} imported • $builtInCount built-in',
                    )),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _fontInfoCard(
    IconData icon,
    String title,
    String subtitle, {
    Widget? trailing,
    VoidCallback? onTap,
  }) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            _fontIconTile(icon),
            const SizedBox(width: 12),
            Expanded(child: _fontCardText(title, subtitle)),
            if (trailing != null) trailing,
          ],
        ),
      ),
    ),
  );

  Widget _buildSettings() {
    final totalBytes = _fonts.fold<int>(0, (sum, font) {
      try {
        return sum + File(font.path).lengthSync();
      } catch (_) {
        return sum;
      }
    });
    final sizeLabel = totalBytes < 1024 * 1024
        ? '${(totalBytes / 1024).toStringAsFixed(1)} KB'
        : '${(totalBytes / (1024 * 1024)).toStringAsFixed(2)} MB';

    return ListView(
      padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
      children: [
        _FontManagerHeader(
          icon: Icons.settings_outlined,
          title: appText(context, "Settings", "ترتیبات"),
          subtitle: appText(context, "Font storage and library information.", "فونٹ اسٹوریج اور لائبریری کی معلومات۔"),
        ),
        const SizedBox(height: 14),
        _fontInfoCard(
          Icons.offline_pin_outlined,
          'Offline Font Storage',
          'Imported font files are saved locally on this device.',
          trailing: const Icon(Icons.check_circle_outline),
        ),
        const SizedBox(height: 9),
        _fontInfoCard(Icons.font_download_outlined, 'Imported Fonts', '${_fonts.length} fonts'),
        const SizedBox(height: 9),
        _fontInfoCard(
          Icons.star_outline_rounded,
          'Default Font',
          _fonts.any((font) => font.id == _defaultFontId)
              ? _fonts.firstWhere((font) => font.id == _defaultFontId).name
              : 'Not selected',
        ),
        const SizedBox(height: 9),
        _fontInfoCard(
          Icons.delete_outline_rounded,
          'Recently Deleted',
          '${_deletedFonts.length} font${_deletedFonts.length == 1 ? '' : 's'}',
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _showRecentlyDeleted,
        ),
        const SizedBox(height: 9),
        _fontInfoCard(Icons.storage_outlined, 'Font Storage Used', sizeLabel),
      ],
    );
  }
}

class _ManagedFont {
  final String id;
  final String name;
  final String fileName;
  final String path;
  final String family;
  final List<String> categories;
  final DateTime addedAt;

  const _ManagedFont({
    required this.id,
    required this.name,
    required this.fileName,
    required this.path,
    required this.family,
    required this.categories,
    required this.addedAt,
  });

  _ManagedFont copyWith({List<String>? categories, String? name, String? fileName, String? family}) => _ManagedFont(
        id: id,
        name: name ?? this.name,
        fileName: fileName ?? this.fileName,
        path: path,
        family: family ?? this.family,
        categories: categories ?? this.categories,
        addedAt: addedAt,
      );

  String toJson() => Uri.encodeComponent([
        id,
        name,
        fileName,
        path,
        family,
        categories.join('|'),
        addedAt.toIso8601String(),
      ].join('\n'));

  factory _ManagedFont.fromJson(String value) {
    final parts = Uri.decodeComponent(value).split('\n');
    if (parts.length != 7) throw const FormatException('Invalid font record');
    return _ManagedFont(
      id: parts[0],
      name: parts[1],
      fileName: parts[2],
      path: parts[3],
      family: parts[4],
      categories: parts[5].isEmpty ? [] : parts[5].split('|'),
      addedAt: DateTime.parse(parts[6]),
    );
  }
}

class _FontCategory {
  final String name;
  final IconData icon;
  final String description;

  const _FontCategory(this.name, this.icon, this.description);
}

class _EmptyFontLibrary extends StatelessWidget {
  const _EmptyFontLibrary();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Icon(Icons.library_books_outlined,
                size: 42, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: AppBottomSheet.fieldVerticalGap),
            Text(appText(context, "Your Font Library is Empty", "آپ کی فونٹ لائبریری خالی ہے"),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(appText(context, "Import TTF or OTF files to preview and organize your fonts.", "اپنے فونٹس کا پیش منظر دیکھنے اور انہیں منظم کرنے کے لیے TTF یا OTF فائلیں درآمد کریں۔"),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _FontManagerHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _FontManagerHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colorScheme.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      )),
              const SizedBox(height: 4),
              Text(subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).hintColor,
                      )),
            ],
          ),
        ),
      ],
    );
  }
}
