import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/features/backup_restore/services/backup_restore_service.dart';
import 'package:my_finance/features/backup_restore/services/automatic_backup_service.dart';

class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  bool _isProcessing = false;
  bool _automaticEnabled = false;
  DateTime? _lastAutomaticBackup;
  String? _automaticStatus;

  @override
  void initState() {
    super.initState();
    _loadAutomaticBackupState();
  }

  Future<void> _loadAutomaticBackupState() async {
    final enabled = await AutomaticBackupService.isEnabled();
    final last = await AutomaticBackupService.lastSuccessfulBackup();
    final status = await AutomaticBackupService.lastStatus();
    if (!mounted) return;
    setState(() {
      _automaticEnabled = enabled;
      _lastAutomaticBackup = last;
      _automaticStatus = status;
    });
  }

  Future<void> _toggleAutomaticBackup(bool enabled) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    try {
      await AutomaticBackupService.setEnabled(enabled);
      await _loadAutomaticBackupState();
      if (mounted) {
        _showMessage(enabled
            ? appText(context, 'Automatic backup enabled. First backup created.', 'خودکار بیک اپ فعال ہو گیا ہے اور پہلا بیک اپ بنا دیا گیا ہے۔')
            : appText(context, 'Automatic backup disabled.', 'خودکار بیک اپ بند کر دیا گیا ہے۔'));
      }
    } catch (error) {
      if (mounted) _showMessage('${appText(context, 'Automatic backup failed:', 'خودکار بیک اپ ناکام:')} $error', isError: true);
      await _loadAutomaticBackupState();
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _createAutomaticBackupNow() async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    try {
      await AutomaticBackupService.createBackupNow();
      await _loadAutomaticBackupState();
      if (mounted) {
        _showMessage(appText(context, 'Automatic backup successfully created.', 'خودکار بیک اپ کامیابی سے بنا دیا گیا ہے۔'));
      }
    } catch (error) {
      if (mounted) _showMessage('${appText(context, 'Automatic backup failed:', 'خودکار بیک اپ ناکام:')} $error', isError: true);
      await _loadAutomaticBackupState();
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _createBackup() async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    try {
      final savedPath = await BackupRestoreService.instance.exportBackup();
      if (!mounted) return;
      _showMessage(savedPath == null
          ? appText(context, 'Backup save cancelled.', 'بیک اپ محفوظ کرنا منسوخ کر دیا گیا۔')
          : appText(context, 'Backup created successfully.', 'بیک اپ کامیابی سے بنا دیا گیا ہے۔'));
    } catch (error) {
      if (mounted) _showMessage('${appText(context, 'Backup failed:', 'بیک اپ ناکام:')} $error', isError: true);
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _selectAndRestoreBackup() async {
    if (_isProcessing) return;
    final confirmed = await _confirmRestore();
    if (!mounted || confirmed != true) return;
    setState(() => _isProcessing = true);
    try {
      final restored = await BackupRestoreService.instance.restoreFromPicker();
      if (mounted && restored) {
        _showMessage(appText(context, 'Backup restored successfully.', 'بیک اپ کامیابی سے بحال ہو گیا ہے۔'));
      }
    } catch (error) {
      if (mounted) _showMessage('${appText(context, 'Restore failed:', 'بحالی ناکام:')} $error', isError: true);
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<bool?> _confirmRestore() {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Restore Backup?', 'بیک اپ بحال کریں؟')),
        content: Text(appText(
          context,
          'Restoring replaces current Finance, My Space, AI Music data and managed files with the selected backup. Create a backup of current data first if you need to keep it.',
          'بحالی سے موجودہ Finance، My Space، AI Music ڈیٹا اور فائلیں منتخب بیک اپ سے تبدیل ہو جائیں گی۔ اگر موجودہ ڈیٹا محفوظ رکھنا ہے تو پہلے اس کا بیک اپ بنائیں۔',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: Text(appText(context, 'Restore', 'بحال کریں')),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colors.primary,
            Color.lerp(colors.primary, colors.surface, 0.25)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, color: colors.onPrimary, size: 34),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appText(context, 'Protect Your Finance Data', 'اپنے Finance ڈیٹا کو محفوظ رکھیں'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  appText(context, 'Keep your app records safe with regular backups.', 'باقاعدہ بیک اپ کے ذریعے اپنا ڈیٹا محفوظ رکھیں۔'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onPrimary.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIconTile(IconData icon, Color color) {
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 23),
    );
  }

  Widget _buildAutomaticBackupCard(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final lastBackupText = _lastAutomaticBackup == null
        ? appText(context, 'Last backup: Not yet', 'آخری بیک اپ: ابھی نہیں')
        : appText(
            context,
            'Last backup: ${DateFormat('d MMM, h:mm a').format(_lastAutomaticBackup!)}',
            'آخری بیک اپ: ${DateFormat('d MMM, h:mm a').format(_lastAutomaticBackup!)}',
          );

    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _buildIconTile(Icons.autorenew_rounded, colors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        appText(context, 'Automatic Local Backup', 'خودکار لوکل بیک اپ'),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        appText(context, 'Daily backup on this device', 'روزانہ اسی ڈیوائس پر بیک اپ'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: _automaticEnabled,
                  onChanged: _isProcessing ? null : _toggleAutomaticBackup,
                ),
              ],
            ),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    lastBackupText,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton.icon(
                  onPressed: _isProcessing ? null : _createAutomaticBackupNow,
                  icon: const Icon(Icons.backup_rounded, size: 18),
                  label: Text(appText(context, 'Back Up Now', 'ابھی بیک اپ لیں')),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ],
            ),
            if (_automaticStatus == 'failed') ...[
              const SizedBox(height: 5),
              Text(
                appText(context, 'Last backup failed. Try again.', 'آخری بیک اپ ناکام ہوا۔ دوبارہ کوشش کریں۔'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.error,
                ),
              ),
            ],
            const SizedBox(height: 5),
            Text(
              appText(
                context,
                'Keeps the 7 newest backups. A due backup runs when the app starts.',
                'تازہ ترین 7 بیک اپ محفوظ رکھتا ہے۔ مقررہ بیک اپ ایپ شروع ہونے پر چلتا ہے۔',
              ),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required String title,
    required String description,
    required String buttonText,
    required Color color,
    required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      elevation: 1,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildIconTile(icon, color),
            const SizedBox(height: 11),
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Text(
                description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _isProcessing ? null : onPressed,
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                ),
                child: Text(buttonText, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImportantNote(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colors.secondaryContainer.withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, color: colors.onSecondaryContainer, size: 20),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                appText(
                  context,
                  'Restoring replaces current Finance, My Space, AI Music data and managed files with the selected backup.',
                  'بحالی سے موجودہ Finance، My Space، AI Music ڈیٹا اور متعلقہ فائلیں منتخب بیک اپ سے تبدیل ہو جائیں گی۔',
                ),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          appText(context, 'Backup & Restore', 'بیک اپ اور بحالی'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildHeader(context),
              const SizedBox(height: 16),
              _buildAutomaticBackupCard(context),
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 218,
                      child: _buildActionCard(
                        icon: Icons.cloud_upload_rounded,
                        title: appText(context, 'Create Backup', 'بیک اپ بنائیں'),
                        description: appText(
                          context,
                          'Save all app databases and managed files as a ZIP file.',
                          'ایپ کے تمام ڈیٹا بیس اور متعلقہ فائلیں ZIP فائل میں محفوظ کریں۔',
                        ),
                        buttonText: appText(context, 'Create Backup', 'بیک اپ بنائیں'),
                        color: colorsPrimary(context),
                        onPressed: _createBackup,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 218,
                      child: _buildActionCard(
                        icon: Icons.settings_backup_restore_rounded,
                        title: appText(context, 'Restore Backup', 'بیک اپ بحال کریں'),
                        description: appText(
                          context,
                          'Restore your app data from an existing full backup ZIP file.',
                          'موجودہ مکمل بیک اپ ZIP فائل سے ایپ کا ڈیٹا بحال کریں۔',
                        ),
                        buttonText: appText(context, 'Select ZIP File', 'ZIP فائل منتخب کریں'),
                        color: Colors.teal,
                        onPressed: _selectAndRestoreBackup,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              _buildImportantNote(context),
            ],
          ),
          if (_isProcessing)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.30),
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 14),
                          Text(appText(context, 'Please wait...', 'براہ کرم انتظار کریں...')),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Color colorsPrimary(BuildContext context) => Theme.of(context).colorScheme.primary;
}
