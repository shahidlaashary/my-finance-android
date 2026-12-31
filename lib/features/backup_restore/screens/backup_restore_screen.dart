import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/features/backup_restore/services/backup_restore_service.dart';
import 'package:my_finance/features/backup_restore/services/automatic_backup_service.dart';

/// Presents manual backup/restore actions and the automatic local-backup setting.
/// Archive creation and database replacement are delegated to BackupRestoreService.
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
        _showMessage(appText(context, 'Backup restored and verified successfully.', 'بیک اپ کامیابی سے بحال اور تصدیق ہو گیا ہے۔'));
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
          'Restoring replaces current Finance, Workspace, AI Music data and managed files with the selected backup. Create a backup of current data first if you need to keep it.',
          'بحالی سے موجودہ Finance، Workspace، AI Music ڈیٹا اور فائلیں منتخب بیک اپ سے تبدیل ہو جائیں گی۔ اگر موجودہ ڈیٹا محفوظ رکھنا ہے تو پہلے اس کا بیک اپ بنائیں۔',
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.primary.withValues(alpha: 0.13), colors.primary.withValues(alpha: 0.04)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 48, height: 48, alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(Icons.shield_outlined, color: colors.primary, size: 27),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(appText(context, 'Protect Your Finance Data', 'اپنے Finance ڈیٹا کو محفوظ رکھیں'),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 3),
                Text(appText(context, 'Keep your records safe with regular backups.', 'باقاعدہ بیک اپ کے ذریعے اپنا ڈیٹا محفوظ رکھیں۔'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIconTile(IconData icon, Color color) {
    return Container(
      width: 38, height: 38, alignment: Alignment.center,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(11)),
      child: Icon(icon, color: color, size: 21),
    );
  }

  Widget _buildAutomaticBackupCard(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final lastBackupText = _lastAutomaticBackup == null
        ? appText(context, 'Last backup: Not yet', 'آخری بیک اپ: ابھی نہیں')
        : '${appText(context, 'Last backup:', 'آخری بیک اپ:')} ${DateFormat('d MMM, h:mm a').format(_lastAutomaticBackup!)}';
    return Card(
      elevation: 1, margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            _buildIconTile(Icons.autorenew_rounded, colors.primary),
            const SizedBox(width: 9),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(appText(context, 'Automatic Local Backup', 'خودکار لوکل بیک اپ'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 1),
              Text(appText(context, 'Daily backup on this device', 'روزانہ اسی ڈیوائس پر بیک اپ'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, fontSize: 11)),
            ])),
            Switch.adaptive(value: _automaticEnabled,
              onChanged: _isProcessing ? null : _toggleAutomaticBackup,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
          ]),
          const Divider(height: 13),
          Row(children: [
            Expanded(child: Text(lastBackupText, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11))),
            TextButton.icon(
              onPressed: _isProcessing ? null : _createAutomaticBackupNow,
              icon: const Icon(Icons.backup_rounded, size: 16),
              label: Text(appText(context, 'Back Up Now', 'ابھی بیک اپ لیں')),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6), textStyle: const TextStyle(fontSize: 11)),
            ),
          ]),
          if (_automaticStatus == 'failed') ...[
            const SizedBox(height: 3),
            Text(appText(context, 'Last backup failed. Try again.', 'آخری بیک اپ ناکام ہوا۔ دوبارہ کوشش کریں۔'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.error, fontSize: 10.5)),
          ],
          const SizedBox(height: 3),
          Text(appText(context, 'Keeps 7 newest backups. A due backup runs when the app starts.',
            'تازہ ترین 7 بیک اپ محفوظ رکھتا ہے۔ مقررہ بیک اپ ایپ شروع ہونے پر چلتا ہے۔'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, fontSize: 10.5)),
        ]),
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon, required String title, required String description,
    required String buttonText, required Color color, required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      elevation: 1, margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
          _buildIconTile(icon, color),
          const SizedBox(height: 7),
          Text(title, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 12.5)),
          const SizedBox(height: 3),
          Expanded(child: Center(child: Text(description, textAlign: TextAlign.center, maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, fontSize: 9.5)))),
          const SizedBox(height: 6),
          SizedBox(width: double.infinity, height: 32,
            child: FilledButton(
              onPressed: _isProcessing ? null : onPressed,
              style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 5), minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
              child: Text(buttonText, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildImportantNote(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: colors.tertiary.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded, color: colors.tertiary, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(appText(context,
          'Restoring replaces current Finance, Workspace, AI Music data and managed files with the selected backup.',
          'بحالی سے موجودہ Finance، Workspace، AI Music ڈیٹا اور متعلقہ فائلیں منتخب بیک اپ سے تبدیل ہو جائیں گی۔'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurface, fontSize: 10.5))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(appText(context, 'Backup & Restore', 'بیک اپ اور بحالی'),
        style: const TextStyle(fontWeight: FontWeight.bold))),
      body: Stack(children: [
        SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 10),
          child: Column(children: [
            _buildHeader(context),
            const SizedBox(height: 9),
            _buildAutomaticBackupCard(context),
            const SizedBox(height: 9),
            SizedBox(height: 184, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _buildActionCard(
                icon: Icons.cloud_upload_rounded,
                title: appText(context, 'Create Backup', 'بیک اپ بنائیں'),
                description: appText(context, 'Save all app databases and managed files as a ZIP file.',
                  'ایپ کے تمام ڈیٹا بیس اور متعلقہ فائلیں ZIP فائل میں محفوظ کریں۔'),
                buttonText: appText(context, 'Create Backup', 'بیک اپ بنائیں'),
                color: colorsPrimary(context), onPressed: _createBackup,
              )),
              const SizedBox(width: 9),
              Expanded(child: _buildActionCard(
                icon: Icons.settings_backup_restore_rounded,
                title: appText(context, 'Restore Backup', 'بیک اپ بحال کریں'),
                description: appText(context, 'Restore your app data from an existing full backup ZIP file.',
                  'موجودہ مکمل بیک اپ ZIP فائل سے ایپ کا ڈیٹا بحال کریں۔'),
                buttonText: appText(context, 'Select ZIP File', 'ZIP فائل منتخب کریں'),
                color: Colors.teal, onPressed: _selectAndRestoreBackup,
              )),
            ])),
            const SizedBox(height: 9),
            _buildImportantNote(context),
          ]),
        )),
        if (_isProcessing) Positioned.fill(child: Container(
          color: Colors.black.withValues(alpha: 0.30),
          child: Center(child: Card(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 14),
              Text(appText(context, 'Please wait...', 'براہ کرم انتظار کریں...')),
            ]),
          ))),
        )),
      ]),
    );
  }

  Color colorsPrimary(BuildContext context) => Theme.of(context).colorScheme.primary;
}
