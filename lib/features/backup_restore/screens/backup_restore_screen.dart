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
            ? 'Automatic backup enabled. First backup created.'
            : 'Automatic backup disabled.');
      }
    } catch (error) {
      if (mounted) _showMessage('Automatic backup failed: $error', isError: true);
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
      if (mounted) _showMessage('Automatic backup successfully created.');
    } catch (error) {
      if (mounted) _showMessage('Automatic backup failed: $error', isError: true);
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
          ? 'Backup save cancelled.'
          : 'Backup created successfully.');
    } catch (error) {
      if (mounted) _showMessage('Backup failed: $error', isError: true);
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
        _showMessage('Backup restore successfully complete ho gaya.');
      }
    } catch (error) {
      if (mounted) _showMessage('Restore failed: $error', isError: true);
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
          'بحالی سے موجودہ Finance، My Space، AI Music ڈیٹا اور فائلیں منتخب بیک اپ سے تبدیل ہو جائیں گی۔',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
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
        backgroundColor: isError ? Colors.red : null,
        behavior: SnackBarBehavior.floating,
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
    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(height: 6),
            Text(title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            Text(description,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9.5, color: Colors.grey, height: 1.15)),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 32,
              child: FilledButton(
                onPressed: _isProcessing ? null : onPressed,
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                ),
                child: Text(buttonText, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final lastBackupText = _lastAutomaticBackup == null
        ? 'Last backup: Not yet'
        : 'Last backup: ${DateFormat('d MMM, h:mm a').format(_lastAutomaticBackup!)}';

    return Scaffold(
      appBar: AppBar(
        title: Text(appText(context, 'Backup & Restore', 'بیک اپ اور بحالی')),
      ),
      body: Stack(
        children: [
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      colors.primary.withOpacity(0.13),
                      colors.primary.withOpacity(0.04),
                    ]),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: colors.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.shield_outlined, size: 27, color: colors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(appText(context, 'Protect Your Finance Data', 'Protect Your Finance Data'),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(appText(context, 'Keep your records safe with regular backups.', 'Keep your records safe with regular backups.'),
                            style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant)),
                      ],
                    )),
                  ]),
                ),
                const SizedBox(height: 9),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                    child: Column(children: [
                      Row(children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Colors.teal.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.autorenew_rounded, color: Colors.teal),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text('Automatic Local Backup',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                            Text('Daily backup on this device',
                                style: TextStyle(fontSize: 11, color: Colors.grey)),
                          ],
                        )),
                        Switch.adaptive(
                          value: _automaticEnabled,
                          onChanged: _isProcessing ? null : _toggleAutomaticBackup,
                        ),
                      ]),
                      const Divider(height: 13),
                      Row(children: [
                        Expanded(child: Text(lastBackupText, style: const TextStyle(fontSize: 11))),
                        TextButton.icon(
                          onPressed: _isProcessing ? null : _createAutomaticBackupNow,
                          icon: const Icon(Icons.backup_rounded, size: 17),
                          label: Text(appText(context, 'Back Up Now', 'ابھی بیک اپ لیں')),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ]),
                      if (_automaticStatus == 'failed')
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text('Last backup failed. Try again.',
                              style: TextStyle(color: Colors.red, fontSize: 11)),
                        ),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Keeps 7 newest backups. A due backup runs when the app starts.',
                            style: TextStyle(fontSize: 10, color: Colors.grey)),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 9),
                SizedBox(
                  height: 184,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: _buildActionCard(
                      icon: Icons.cloud_upload_rounded,
                      title: appText(context, 'Create Backup', 'دستی بیک اپ بنائیں'),
                      description: 'Save all app databases and managed files as a ZIP file.',
                      buttonText: 'Create Backup',
                      color: Colors.indigo,
                      onPressed: _createBackup,
                    )),
                    const SizedBox(width: 9),
                    Expanded(child: _buildActionCard(
                      icon: Icons.settings_backup_restore_rounded,
                      title: appText(context, 'Restore Backup', 'بیک اپ بحال کریں'),
                      description: 'Restore from an existing full My Finance ZIP backup.',
                      buttonText: 'Select ZIP File',
                      color: Colors.teal,
                      onPressed: _selectAndRestoreBackup,
                    )),
                  ]),
                ),
                const SizedBox(height: 9),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.09),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.info_outline_rounded, color: Colors.orange, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(
                      appText(context,
                        'Important: Restoring replaces current Finance, My Space, AI Music data and managed files with the selected backup.',
                        'اہم: بحالی سے موجودہ ڈیٹا منتخب بیک اپ سے تبدیل ہو جائے گا۔'),
                      style: const TextStyle(fontSize: 10.5, height: 1.25),
                    )),
                  ]),
                ),
              ],
            ),
          ),
          if (_isProcessing)
            Positioned.fill(
              child: Container(
                color: Colors.black.withOpacity(0.3),
                child: Center(child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: const [
                      CircularProgressIndicator(),
                      SizedBox(height: 14),
                      Text('Please wait...'),
                    ]),
                  ),
                )),
              ),
            ),
        ],
      ),
    );
  }
}
