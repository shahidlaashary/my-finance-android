import 'package:my_finance/core/settings/app_settings_service.dart';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_finance/core/database/database_platform.dart';
import 'package:my_finance/core/database/finance_database.dart';
import 'package:my_finance/core/theme/appearance_settings_service.dart';
import 'package:my_finance/core/preferences/language_settings_service.dart';
import 'package:my_finance/core/startup/app_startup_service.dart';
import 'package:my_finance/features/backup_restore/services/automatic_backup_service.dart';
import 'package:my_finance/core/security/installation_identity_service.dart';
import 'package:my_finance/core/security/firebase_installation_auth_service.dart';

/// Flutter, database platform aur saved app preferences ko startup ke liye tayyar karta hai.
/// Performs the ordered, app-wide setup required before the first screen opens.
///
/// This is the boundary for platform/database/preferences/security setup;
/// feature-specific recurring work is delegated to [AppStartupService].
class AppBootstrapService {
  AppBootstrapService._();

  static const _testingDataResetKey = 'testing_fresh_data_reset_v1';

  /// Purane test builds ka data sirf aik martaba clear karta hai; iske baad naya test data
  /// app uninstall hone tak normal tarah use hota rehta hai.
  static Future<void> _clearPreviousTestingDataIfNeeded() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_testingDataResetKey) == true) return;

    final databaseDirectory = Directory(await getDatabasesPath());
    if (await databaseDirectory.exists()) {
      // Remove the exact database files used by the current app as well as
      // temporary/previous files left by older test builds. The old prefix
      // filter did not match finance.db or ai_music.db.
      for (final databaseName in const ['finance.db', 'ai_music.db']) {
        for (final suffix in const ['', '-wal', '-shm', '-journal']) {
          final databaseFile = File(
            p.join(databaseDirectory.path, '$databaseName$suffix'),
          );
          if (await databaseFile.exists()) {
            await databaseFile.delete();
          }
        }
      }

      await for (final entity in databaseDirectory.list()) {
        if (entity is File &&
            (p.basename(entity.path).startsWith('my_finance') ||
                p.basename(entity.path).startsWith('my_finance_restore_') ||
                p.basename(entity.path).startsWith('my_finance_previous_'))) {
          await entity.delete();
        } else if (entity is Directory &&
            (p.basename(entity.path).startsWith('my_finance_restore_') ||
                p.basename(entity.path).startsWith('my_finance_previous_'))) {
          await entity.delete(recursive: true);
        }
      }
    }

    final documentsDirectory = await getApplicationDocumentsDirectory();
    // Workspace stores its own workspace.db under Documents/workspace;
    // it is outside sqflite's database directory and was previously missed.
    final workspaceDirectory = Directory(
      p.join(documentsDirectory.path, 'workspace'),
    );
    if (await workspaceDirectory.exists()) {
      await workspaceDirectory.delete(recursive: true);
    }

    final attachments = Directory(
      p.join(documentsDirectory.path, 'my_finance_attachments'),
    );
    if (await attachments.exists()) {
      await attachments.delete(recursive: true);
    }

    final supportDirectory = await getApplicationSupportDirectory();
    final automaticBackups = Directory(
      p.join(supportDirectory.path, 'automatic_backups'),
    );
    if (await automaticBackups.exists()) {
      await automaticBackups.delete(recursive: true);
    }

    final temporaryDirectory = await getTemporaryDirectory();
    if (await temporaryDirectory.exists()) {
      await for (final entity in temporaryDirectory.list()) {
        if (entity is File &&
            p.basename(entity.path).startsWith('my_finance_backup_')) {
          await entity.delete();
        }
      }
    }

    // Pehle se saved app preferences aur secure app-lock data clear karein.
    await preferences.clear();
    await const FlutterSecureStorage().deleteAll();
    await preferences.setBool(_testingDataResetKey, true);
  }

  static Future<void> initialize() async {
    WidgetsFlutterBinding.ensureInitialized();
    await initializeDatabasePlatform();
    await _clearPreviousTestingDataIfNeeded();
    await InstallationIdentityService.instance.initialize();
    // Owner ki Firebase project configuration milne tak Firebase auth optional hai.
    // Configuration missing ho to local Finance app startup kabhi block nahi hona chahiye.
    await FirebaseInstallationAuthService.instance.initialize();
    await FinanceDB.instance.init();

    // Database tayyar hone ke baad due recurring transactions process karta hai.
    // Is se app ke normal startup par scheduled income aur expenses miss nahi hote.
    await AppStartupService.initialize();

    // Daily full local backup runs only when the user has enabled it.
    try {
      await AutomaticBackupService.runIfDue();
    } catch (_) {
      // Backup errors must not prevent the app from opening.
    }

    final appearance = AppearanceSettingsService.instance;
    appearance.configure(
      readSetting: AppSettingsService.get,
      writeSetting: AppSettingsService.set,
    );
    await appearance.load();
    await LanguageSettingsService.instance.load();
  }
}
