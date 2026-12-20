import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_finance/features/backup_restore/services/backup_restore_service.dart';

/// Daily on-device backups using the same complete archive as manual backup.
class AutomaticBackupService {
  AutomaticBackupService._();

  static const _enabledKey = 'automatic_local_backup_enabled';
  static const _lastBackupKey = 'automatic_local_backup_last_success';
  static const _statusKey = 'automatic_local_backup_status';
  static const _backupFolderName = 'automatic_backups';
  static const _retentionCount = 7;
  static const _oneDay = Duration(days: 1);

  static Future<bool> isEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_enabledKey) ?? false;

  static Future<DateTime?> lastSuccessfulBackup() async {
    final value = (await SharedPreferences.getInstance()).getString(_lastBackupKey);
    return value == null ? null : DateTime.tryParse(value);
  }

  static Future<String?> lastStatus() async =>
      (await SharedPreferences.getInstance()).getString(_statusKey);

  static Future<Directory> _backupDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, _backupFolderName));
    await directory.create(recursive: true);
    return directory;
  }

  static Future<void> setEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_enabledKey, enabled);
    if (enabled) await createBackupNow();
  }

  static Future<void> createBackupNow() async {
    final preferences = await SharedPreferences.getInstance();
    try {
      final bytes = await BackupRestoreService.instance.createBackupBytes();
      final directory = await _backupDirectory();
      final filename = 'my_finance_auto_${DateTime.now().toIso8601String().replaceAll(':', '-')}.zip';
      final file = File(p.join(directory.path, filename));
      await file.writeAsBytes(bytes, flush: true);
      await preferences.setString(_lastBackupKey, DateTime.now().toIso8601String());
      await preferences.setString(_statusKey, 'success');
      await _removeOldBackups(directory);
    } catch (_) {
      await preferences.setString(_statusKey, 'failed');
      rethrow;
    }
  }

  static Future<void> runIfDue() async {
    if (!await isEnabled()) return;
    final last = await lastSuccessfulBackup();
    if (last != null && DateTime.now().difference(last) < _oneDay) return;
    await createBackupNow();
  }

  static Future<void> _removeOldBackups(Directory directory) async {
    final files = <File>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File && p.basename(entity.path).startsWith('my_finance_auto_') &&
          p.extension(entity.path).toLowerCase() == '.zip') {
        files.add(entity);
      }
    }
    files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    for (final file in files.skip(_retentionCount)) {
      await file.delete();
    }
  }
}
