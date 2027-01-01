import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/theme/appearance_settings_service.dart';
import 'package:my_finance/features/backup_restore/screens/backup_restore_screen.dart';
import 'package:my_finance/features/security/screens/app_lock_screen.dart';
import 'package:my_finance/features/settings/screens/general_app_preferences_screen.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/features/settings/screens/base_currency_screen.dart';
import 'package:my_finance/features/settings/screens/language_settings_screen.dart';
import 'package:my_finance/features/settings/screens/font_manager_screen.dart';
import 'package:my_finance/features/recycle_bin/screens/recycle_bin_screen.dart';
import 'package:my_finance/features/notifications/screens/reminders_screen.dart';
import 'package:my_finance/modules/finance/screens/whatsapp_message_settings_screen.dart';
import 'package:my_finance/modules/finance/screens/finance_import_export_screen.dart';
import 'package:my_finance/modules/finance/screens/import_from_other_apps_screen.dart';
import 'package:my_finance/modules/finance/screens/finance_data_tools_screen.dart';
import 'package:my_finance/app/screens/about_hub_screen.dart';

/// App appearance, security aur general settings tak rasai dene wali screen.
/// Entry point for app-wide preferences, security, appearance and data tools.
class AppSettingsScreen extends StatelessWidget {
  const AppSettingsScreen({super.key});

  void _openScreen(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          appText(context, 'Settings', 'ترتیبات'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
        children: [
          const _ProfileSettingsTile(),
          _SettingsInfoTile(
            icon: Icons.tune_rounded,
            title: appText(context, 'App Settings', 'ایپ کی ترتیبات'),
            subtitle: appText(context, 'Manage your My Finance preferences.', 'My Finance کی ترجیحات منظم کریں۔'),
            onTap: () => _openScreen(
              context,
              const GeneralAppPreferencesScreen(),
            ),
          ),
          _SettingsInfoTile(
            icon: Icons.palette_outlined,
            title: appText(context, 'Appearance', 'ظاہری شکل'),
            subtitle: appText(context, 'Customize theme mode and app colors', 'تھیم موڈ اور ایپ کے رنگ تبدیل کریں'),
            onTap: () => _openScreen(
              context,
              const AppearanceScreen(),
            ),
          ),
          _SettingsInfoTile(
            icon: Icons.backup_rounded,
            title: appText(context, 'Backup & Restore', 'بیک اپ اور بحالی'),
            subtitle: appText(context, 'Create a manual backup or restore your finance data', 'دستی بیک اپ بنائیں یا اپنا مالیاتی ڈیٹا بحال کریں'),
            onTap: () => _openScreen(
              context,
              const BackupRestoreScreen(),
            ),
          ),
          _SettingsInfoTile(
            icon: Icons.security_rounded,
            title: appText(context, 'App Lock & Security', 'ایپ لاک اور سکیورٹی'),
            subtitle: appText(context, 'Protect with PIN, Face Unlock or Fingerprint', 'پن، فیس ان لاک یا فنگر پرنٹ سے حفاظت کریں'),
            onTap: () => _openScreen(
              context,
              const AppLockScreen(),
            ),
          ),
          _SettingsInfoTile(
            icon: Icons.currency_exchange_rounded,
            title: appText(context, 'Base Currency', 'بنیادی کرنسی'),
            subtitle: appText(context, 'Choose the currency for consolidated totals', 'مجموعی حساب کے لیے کرنسی منتخب کریں'),
            onTap: () => _openScreen(context, const BaseCurrencyScreen()),
          ),
          _SettingsInfoTile(
            icon: Icons.qr_code_2_rounded,
            title: appText(context, 'Bank & QR Setup', 'بینک اور کیو آر سیٹ اپ'),
            subtitle: appText(context, 'Manage payment account details and QR codes', 'ادائیگی کے اکاؤنٹ کی تفصیلات اور کیو آر کوڈز منظم کریں'),
            onTap: () => _openScreen(context, const WhatsAppMessageSettingsScreen()),
          ),
          _SettingsInfoTile(
            icon: Icons.notifications_active_outlined,
            title: appText(context, 'Notifications & Reminders', 'اطلاعات اور یاددہانیاں'),
            subtitle: appText(context, 'Schedule bill, loan and personal finance reminders', 'بل، قرض اور ذاتی مالی امور کی یاددہانیاں مقرر کریں'),
            onTap: () => _openScreen(context, const RemindersScreen()),
          ),
          _SettingsInfoTile(
            icon: Icons.font_download_outlined,
            title: appText(context, 'Font Manager', 'فونٹ مینیجر'),
            subtitle: appText(context, 'Manage fonts used across the app', 'ایپ میں استعمال ہونے والے فونٹس منظم کریں'),
            onTap: () => _openScreen(
              context,
              const FontManagerScreen(),
            ),
          ),
          _SettingsInfoTile(
            icon: Icons.delete_outline_rounded,
            title: appText(context, 'Recycle Bin', 'ری سائیکل بن'),
            subtitle: appText(context, 'Restore deleted records or permanently remove them', 'حذف شدہ ریکارڈ بحال کریں یا مستقل طور پر مٹائیں'),
            onTap: () => _openScreen(context, const RecycleBinScreen()),
          ),
          _SettingsInfoTile(
            icon: Icons.language_rounded,
            title: appText(context, 'Languages', 'زبانیں'),
            subtitle: appText(context, 'Choose your preferred language from the available options', 'دستیاب زبانوں میں سے اپنی پسند کی زبان منتخب کریں'),
            onTap: () => _openScreen(context, const LanguageSettingsScreen()),
          ),
          _SettingsInfoTile(
            icon: Icons.import_export_rounded,
            title: appText(context, 'My Finance Import & Export', 'My Finance درآمد اور برآمد'),
            subtitle: appText(context, 'Transfer your My Finance records between devices', 'اپنے My Finance ریکارڈز ایک ڈیوائس سے دوسری ڈیوائس پر منتقل کریں'),
            onTap: () => _openScreen(context, const FinanceDataToolsScreen()),
          ),
          _SettingsInfoTile(
            icon: Icons.move_to_inbox_outlined,
            title: appText(context, 'Import from Other Apps', 'دوسری ایپس سے درآمد'),
            subtitle: appText(context, 'Import data from Money Manager and other finance apps', 'Money Manager اور دوسری فنانس ایپس سے ڈیٹا درآمد کریں'),
            onTap: () => _openScreen(context, const ImportFromOtherAppsScreen()),
          ),
          _SettingsInfoTile(
            icon: Icons.info_outline_rounded,
            title: appText(context, 'About', 'تعارف'),
            subtitle: appText(context, 'App information, version and developer details', 'ایپ کی معلومات، ورژن اور ڈویلپر کی تفصیلات'),
            onTap: () => _openScreen(context, const AboutHubScreen()),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// App ki zahiri soorat ka safha
// =====================================================

class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({super.key});

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  final AppearanceSettingsService _settings =
      AppearanceSettingsService.instance;

  Future<void> _changeAccentColor(Color color) async {
    try {
      await _settings.setAccentColor(color);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Unable to save color', 'رنگ محفوظ نہیں ہو سکا')}: $e')),
      );
    }
  }

  Future<void> _changeMode(AppThemePreset mode) async {
    try {
      await _settings.setThemePreset(mode);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Unable to save appearance mode', 'موڈ محفوظ نہیں ہو سکا')}: $e')),
      );
    }
  }

  Widget _buildModeOptions() {
    return ValueListenableBuilder<AppThemePreset>(
      valueListenable: _settings.themePreset,
      builder: (context, selectedMode, _) {
        final isDark = selectedMode == AppThemePreset.darkMode;
        return Row(
          children: [
            Expanded(
              child: _buildModeOption(
                context: context,
                title: appText(context, 'Light', 'لائٹ'),
                icon: Icons.light_mode_rounded,
                selected: !isDark,
                onTap: () => _changeMode(AppThemePreset.lightMode),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildModeOption(
                context: context,
                title: appText(context, 'Dark', 'ڈارک'),
                icon: Icons.dark_mode_rounded,
                selected: isDark,
                onTap: () => _changeMode(AppThemePreset.darkMode),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildModeOption({
    required BuildContext context,
    required String title,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outline.withOpacity(.5),
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19,
                color: selected ? scheme.primary : scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(title, style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
              )),
              if (selected) ...[
                const SizedBox(width: 6),
                Icon(Icons.check_circle_rounded, size: 17, color: scheme.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            primary,
            Color.lerp(primary, Theme.of(context).colorScheme.surface, 0.25)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.palette_rounded,
            color: Theme.of(context).colorScheme.onPrimary,
            size: 34,
          ),
          SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appText(context, 'Personalize Your App', 'اپنی ایپ کو اپنی پسند کے مطابق بنائیں'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  appText(context, 'Customize the look and feel of My Finance.', 'My Finance ایپ کی شکل و صورت تبدیل کریں۔'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .78),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveSection({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String description,
    required List<Widget> children,
  }) {
    final primary = Theme.of(context).colorScheme.primary;

    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: primary.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: primary, size: 23),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        description,
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).hintColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.check_circle, color: Theme.of(context).colorScheme.secondary, size: 19),
              ],
            ),
            SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildThemeOptions() {
    return ValueListenableBuilder<Color>(
      valueListenable: _settings.accentColor,
      builder: (context, selectedColor, _) {
        return Row(
          children: List.generate(
            AppearanceSettingsService.availableAccentColors.length,
            (index) {
              final color = AppearanceSettingsService.availableAccentColors[index];
              final selected = selectedColor.toARGB32() == color.toARGB32();
              return Expanded(
                child: Center(
                  child: InkWell(
                    onTap: () => _changeAccentColor(color),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? Theme.of(context).colorScheme.onSurface
                              : Theme.of(context).colorScheme.outline.withOpacity(.45),
                          width: selected ? 2.5 : 1,
                        ),
                      ),
                      child: selected
                          ? const Icon(Icons.check_rounded, color: Colors.white, size: 22)
                          : null,
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          appText(context, 'Appearance', 'ظاہری شکل'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
        children: [
          _buildHeader(context),
          SizedBox(height: 20),
          _buildActiveSection(
            context: context,
            icon: Icons.contrast_rounded,
            title: appText(context, 'Display Mode', 'ڈسپلے موڈ'),
            description: appText(context, 'Choose light or dark appearance', 'لائٹ یا ڈارک موڈ منتخب کریں'),
            children: [_buildModeOptions()],
          ),
          _buildActiveSection(
            context: context,
            icon: Icons.palette_rounded,
            title: appText(context, 'App Color', 'ایپ کا رنگ'),
            description: appText(context, 'Choose the primary color used across the app', 'پوری ایپ کے لیے بنیادی رنگ منتخب کریں'),
            children: [_buildThemeOptions()],
          ),
          SizedBox(height: 8),
        ],
      ),
    );
  }
}

// =====================================================
// Settings ka option
// =====================================================

class _SettingsInfoTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _SettingsInfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 22, color: colors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      appText(context, title, title),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      appText(context, subtitle, subtitle),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded),
              ],
            ],
          ),
        ),
      ),
    );
  }
}


class _ProfileSettingsTile extends StatelessWidget {
  const _ProfileSettingsTile();

  @override
  Widget build(BuildContext context) {
    final preferences = GeneralPreferences.instance;
    return ValueListenableBuilder<int>(
      valueListenable: preferences.revision,
      builder: (context, _, __) => FutureBuilder<String>(
        future: preferences.profileName,
        builder: (context, nameSnapshot) => FutureBuilder<String>(
          future: preferences.profilePhotoPath,
          builder: (context, photoSnapshot) {
            final name = nameSnapshot.data?.trim() ?? '';
            final photoPath = photoSnapshot.data ?? '';
            final hasPhoto = photoPath.isNotEmpty && File(photoPath).existsSync();
            final colors = Theme.of(context).colorScheme;
            return Card(
              margin: const EdgeInsets.only(bottom: 9),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const _ProfileSettingsScreen()),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(12)),
                        clipBehavior: Clip.antiAlias,
                        child: hasPhoto
                            ? Image.file(File(photoPath), fit: BoxFit.cover, width: 42, height: 42)
                            : Icon(Icons.person_rounded, size: 22, color: colors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(appText(context, 'Profile', 'پروفائل'), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(
                              name.isEmpty ? appText(context, 'Name not set', 'نام درج نہیں کیا گیا') : name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ProfileSettingsScreen extends StatefulWidget {
  const _ProfileSettingsScreen();

  @override
  State<_ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<_ProfileSettingsScreen> {
  final _preferences = GeneralPreferences.instance;
  final _picker = ImagePicker();

  Future<void> _changeName() async {
    final controller = TextEditingController(text: await _preferences.profileName);
    if (!mounted) {
      controller.dispose();
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Edit Profile Name', 'پروفائل کا نام تبدیل کریں')),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: appText(context, 'Profile Name', 'پروفائل کا نام'),
            hintText: appText(context, 'Enter your name', 'اپنا نام درج کریں'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(appText(context, 'Save', 'محفوظ کریں')),
          ),
        ],
      ),
    );
    if (saved == true) await _preferences.setProfileName(controller.text);
    controller.dispose();
  }

  Future<void> _choosePhoto(ImageSource source) async {
    try {
      final selected = await _picker.pickImage(imageQuality: 85, maxWidth: 1000, source: source);
      if (selected == null) return;
      final docs = await getApplicationDocumentsDirectory();
      final folder = Directory(p.join(docs.path, 'profile'));
      if (!await folder.exists()) await folder.create(recursive: true);
      final extension = p.extension(selected.path);
      final fileName = 'profile_photo_' + DateTime.now().microsecondsSinceEpoch.toString() + (extension.isEmpty ? '.jpg' : extension);
      final savedFile = await File(selected.path).copy(p.join(folder.path, fileName));
      await _preferences.setProfilePhotoPath(savedFile.path);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, 'Unable to update profile photo', 'پروفائل تصویر تبدیل نہیں ہو سکی') + ': ' + error.toString())),
      );
    }
  }

  Future<void> _removePhoto() async {
    await _preferences.setProfilePhotoPath('');
  }

  Future<void> _showPhotoOptions(bool hasPhoto) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(appText(context, 'Choose from Gallery', 'گیلری سے منتخب کریں')),
              onTap: () {
                Navigator.pop(sheetContext);
                _choosePhoto(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: Text(appText(context, 'Take Photo', 'تصویر لیں')),
              onTap: () {
                Navigator.pop(sheetContext);
                _choosePhoto(ImageSource.camera);
              },
            ),
            if (hasPhoto)
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: Theme.of(context).colorScheme.error),
                title: Text(appText(context, 'Remove Photo', 'تصویر ہٹائیں')),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _removePhoto();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(appText(context, 'Profile', 'پروفائل'), style: const TextStyle(fontWeight: FontWeight.bold)),
    ),
    body: ListView(
      padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
      children: [
        ValueListenableBuilder<int>(
          valueListenable: _preferences.revision,
          builder: (context, _, __) => FutureBuilder<String>(
            future: _preferences.profileName,
            builder: (context, nameSnapshot) => FutureBuilder<String>(
              future: _preferences.profilePhotoPath,
              builder: (context, photoSnapshot) {
                final name = nameSnapshot.data?.trim() ?? '';
                final photoPath = photoSnapshot.data ?? '';
                final hasPhoto = photoPath.isNotEmpty && File(photoPath).existsSync();
                final colors = Theme.of(context).colorScheme;
                return Card(
                  margin: const EdgeInsets.only(bottom: 9),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _changeName,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                      child: Row(
                        children: [
                          InkWell(
                            onTap: () => _showPhotoOptions(hasPhoto),
                            customBorder: const CircleBorder(),
                            child: Stack(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(12)),
                                  clipBehavior: Clip.antiAlias,
                                  child: hasPhoto
                                      ? Image.file(File(photoPath), fit: BoxFit.cover, width: 42, height: 42)
                                      : Icon(Icons.person_rounded, size: 22, color: colors.primary),
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: colors.primary,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: colors.surface, width: 1.5),
                                    ),
                                    child: Icon(Icons.camera_alt_rounded, size: 10, color: colors.onPrimary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(appText(context, 'Profile Name', 'پروفائل کا نام'), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text(
                                  name.isEmpty ? appText(context, 'Name not set', 'نام درج نہیں کیا گیا') : name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.edit_outlined, size: 19),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        ValueListenableBuilder<int>(
          valueListenable: _preferences.revision,
          builder: (context, _, __) => FutureBuilder<bool>(
            future: _preferences.profileVerifiedBadge,
            builder: (context, badgeSnapshot) {
              final colors = Theme.of(context).colorScheme;
              return Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Row(
                    children: [
                      Icon(Icons.verified_rounded, size: 19, color: colors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          appText(context, 'Show verified badge', 'ویریفائیڈ بیج دکھائیں'),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Transform.scale(
                        scaleY: 0.8,
                        alignment: Alignment.centerRight,
                        child: Switch.adaptive(
                          value: badgeSnapshot.data ?? true,
                          onChanged: _preferences.setProfileVerifiedBadge,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
