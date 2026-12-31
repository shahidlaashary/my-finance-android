import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_finance/core/database/finance_database.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/ai_music/infrastructure/database/ai_music_database_manager.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';

/// Full local backup containing Finance, attachments and Workspace data.
/// Creates and restores complete on-device app backups.
///
/// The archive coordinates Finance and Workspace databases plus their managed
/// media so restore can recover a consistent app data set.
class BackupRestoreService {
  BackupRestoreService._();

  static final instance = BackupRestoreService._();

  static const _backupFormatVersion = 1;
  static const _databaseFileName = 'finance.db';
  static const _aiMusicDatabaseFileName = AiMusicDatabaseManager.databaseName;

  Future<Uint8List> createBackupBytes() async {
    final temporary = await getTemporaryDirectory();
    final work = await Directory(
      p.join(temporary.path, 'my_finance_backup_${DateTime.now().microsecondsSinceEpoch}'),
    ).create(recursive: true);

    var financeClosed = false;
    var aiMusicClosed = false;
    try {
      await FinanceDB.instance.close();
      financeClosed = true;
      await AiMusicDatabaseManager.instance.initialize();
      await AiMusicDatabaseManager.instance.close();
      aiMusicClosed = true;

      final financePath = p.join(await getDatabasesPath(), _databaseFileName);
      final financeFile = File(financePath);
      if (!await financeFile.exists()) {
        throw StateError('Finance database file was not found.');
      }
      await financeFile.copy(p.join(work.path, _databaseFileName));

      final databaseDirectory = Directory(await getDatabasesPath());
      final aiMusicDatabase = File(p.join(databaseDirectory.path, _aiMusicDatabaseFileName));
      if (!await aiMusicDatabase.exists()) {
        throw StateError('AI Music database file was not found.');
      }
      await aiMusicDatabase.copy(p.join(work.path, _aiMusicDatabaseFileName));

      final managedMedia = await StorageManager().rootDirectory;
      final managedMediaBackup = Directory(p.join(work.path, 'managed_media'));
      if (await managedMedia.exists()) {
        await _copyDirectory(managedMedia, managedMediaBackup);
      } else {
        await managedMediaBackup.create(recursive: true);
      }

      // The fresh backup format captures the complete app-owned Documents tree.
      final documents = await getApplicationDocumentsDirectory();
      await _copyDirectory(documents, Directory(p.join(work.path, 'app_documents')));

      final support = await getApplicationSupportDirectory();
      await _copyDirectoryExcludingTopLevel(
        support,
        Directory(p.join(work.path, 'app_support')),
        const {'databases', 'automatic_backups', 'studio'},
      );
      await _writePreferencesBackup(File(p.join(work.path, 'preferences.json')));

      await MySpaceService.instance.copyIntoFullBackup(work);

      final workspaceRoot = await MySpaceService.instance.spaceDirectory;
      final fileChecksums = await _calculateFileChecksums(work);
      final manifest = {
        'format': 'my_finance_full_backup',
        'file_checksums': fileChecksums,
        'format_version': _backupFormatVersion,
        'created_at': DateTime.now().toIso8601String(),
        'storage_roots': {
          'documents': documents.absolute.path,
          'support': support.absolute.path,
          'managed_media': managedMedia.absolute.path,
          'workspace': workspaceRoot.absolute.path,
        },
        'contents': [
          _databaseFileName, _aiMusicDatabaseFileName,
          'workspace', 'managed_media', 'app_documents', 'app_support', 'preferences.json',
        ],
      };
      await File(p.join(work.path, 'manifest.json')).writeAsString(jsonEncode(manifest));

      final archive = Archive();
      await for (final entity in work.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          final relative = p.relative(entity.path, from: work.path).replaceAll('\\', '/');
          final bytes = await entity.readAsBytes();
          archive.addFile(ArchiveFile(relative, bytes.length, bytes));
        }
      }
      final encoded = ZipEncoder().encode(archive);
      if (encoded == null || encoded.isEmpty) {
        throw StateError('Backup archive could not be created.');
      }
      return Uint8List.fromList(encoded);
    } finally {
      if (financeClosed) await FinanceDB.instance.init();
      if (aiMusicClosed) await AiMusicDatabaseManager.instance.initialize();
      if (await work.exists()) await work.delete(recursive: true);
    }
  }

  Future<String?> exportBackup() async {
    final bytes = await createBackupBytes();
    return FilePicker.platform.saveFile(
      dialogTitle: 'Save My Finance Backup',
      fileName: 'my_finance_backup_${DateTime.now().toIso8601String().replaceAll(':', '-')}.zip',
      bytes: bytes,
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
  }

  Future<bool> restoreFromPicker() async {
    final selection = await FilePicker.platform.pickFiles(
      dialogTitle: 'Select My Finance Backup',
      type: FileType.custom,
      allowedExtensions: const ['zip'],
      withData: true,
      allowMultiple: false,
    );
    if (selection == null || selection.files.isEmpty) return false;
    final bytes = selection.files.single.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('The selected backup file could not be read.');
    }
    await restoreFromBytes(bytes);
    return true;
  }

  Future<void> restoreFromBytes(List<int> bytes) async {
    final decoded = ZipDecoder().decodeBytes(bytes);
    final temporary = await getTemporaryDirectory();
    final staging = await Directory(
      p.join(temporary.path, 'my_finance_restore_${DateTime.now().microsecondsSinceEpoch}'),
    ).create(recursive: true);

    try {
      for (final entry in decoded.files) {
        final name = entry.name.replaceAll('\\', '/');
        final normalized = p.normalize(name);
        if (p.isAbsolute(normalized) || normalized == '..' || normalized.startsWith('../')) {
          throw const FormatException('Backup contains an invalid file path.');
        }
        final target = File(p.join(staging.path, normalized));
        if (entry.isFile) {
          await target.parent.create(recursive: true);
          final content = entry.content;
          if (content is List<int>) {
            await target.writeAsBytes(content, flush: true);
          } else {
            throw const FormatException('Backup contains an unreadable file.');
          }
        }
      }

      final manifestFile = File(p.join(staging.path, 'manifest.json'));
      final financeFile = File(p.join(staging.path, _databaseFileName));
      final aiMusicDatabaseFile = File(p.join(staging.path, _aiMusicDatabaseFileName));
      final spaceDirectory = Directory(p.join(staging.path, 'workspace'));
      final workspaceDatabaseFile = File(p.join(spaceDirectory.path, 'workspace.db'));
      final appDocumentsSource = Directory(p.join(staging.path, 'app_documents'));
      final appSupportSource = Directory(p.join(staging.path, 'app_support'));
      final managedMediaSource = Directory(p.join(staging.path, 'managed_media'));
      final preferencesFile = File(p.join(staging.path, 'preferences.json'));
      if (!await manifestFile.exists() || !await financeFile.exists() ||
          !await aiMusicDatabaseFile.exists() || !await spaceDirectory.exists() ||
          !await workspaceDatabaseFile.exists() || !await appDocumentsSource.exists() ||
          !await appSupportSource.exists() || !await managedMediaSource.exists() ||
          !await preferencesFile.exists()) {
        throw const FormatException('This is not a complete My Finance backup.');
      }
      final manifest = jsonDecode(await manifestFile.readAsString());
      if (manifest is! Map<String, dynamic> ||
          manifest['format'] != 'my_finance_full_backup' ||
          manifest['format_version'] != _backupFormatVersion) {
        throw const FormatException('This backup format is not supported.');
      }
      // Reject truncated/corrupt SQLite files before replacing any live app data.
      await _validateSqliteDatabase(financeFile);
      await _validateSqliteDatabase(aiMusicDatabaseFile);
      await _validateSqliteDatabase(workspaceDatabaseFile);
      final savedPreferences = jsonDecode(await preferencesFile.readAsString());
      if (savedPreferences is! Map) {
        throw const FormatException('Backup preferences are invalid.');
      }
      final checksumsValue = manifest['file_checksums'];
      if (checksumsValue is! Map || checksumsValue.isEmpty) {
        throw const FormatException('Backup file verification data is missing.');
      }
      final fileChecksums = <String, String>{
        for (final entry in checksumsValue.entries)
          entry.key.toString(): entry.value.toString(),
      };
      await _verifyBackupPayloadChecksums(staging, fileChecksums);

      final savedRootsValue = manifest['storage_roots'];
      if (savedRootsValue is! Map) {
        throw const FormatException('Backup storage paths are missing.');
      }
      final savedRoots = <String, String>{};
      for (final key in const ['documents', 'support', 'managed_media', 'workspace']) {
        final value = savedRootsValue[key]?.toString().trim() ?? '';
        if (value.isEmpty || !p.isAbsolute(value)) {
          throw FormatException('Backup storage path is invalid: $key.');
        }
        savedRoots[key] = p.normalize(value);
      }

      final databaseDirectory = Directory(await getDatabasesPath());
      await databaseDirectory.create(recursive: true);
      final destinationDatabase = File(p.join(databaseDirectory.path, _databaseFileName));
      final stagedAiMusicDatabase = File(p.join(staging.path, _aiMusicDatabaseFileName));
      final destinationAiMusicDatabase = File(p.join(databaseDirectory.path, _aiMusicDatabaseFileName));
      final previousAiMusicDatabase = File('${destinationAiMusicDatabase.path}.restore_previous');
      final previousDatabase = File('${destinationDatabase.path}.restore_previous');
      final stagedDatabase = File('${staging.path}/${_databaseFileName}');

      final documents = await getApplicationDocumentsDirectory();
      final previousDocuments = Directory('${documents.path}_restore_previous');
      final support = await getApplicationSupportDirectory();
      final previousSupportData = Directory(p.join(staging.path, 'support_restore_previous'));
      final previousPreferences = await _readPreferences();
      final managedMediaDestination = await StorageManager().rootDirectory;
      final currentRoots = <String, String>{
        'documents': p.normalize(documents.absolute.path),
        'support': p.normalize(support.absolute.path),
        'managed_media': p.normalize(managedMediaDestination.absolute.path),
        'workspace': p.normalize(p.join(documents.path, 'workspace')),
      };
      final previousManagedMedia = Directory('${managedMediaDestination.path}_restore_previous');

      await FinanceDB.instance.close();
      await AiMusicDatabaseManager.instance.close();
      await MySpaceService.instance.closeForBackupOrRestore();

      var hadDatabase = false;
      var hadAiMusicDatabase = false;
      var hadManagedMedia = false;
      var hadDocuments = false;
      var documentsUpdated = false;
      var supportUpdated = false;
      var managedMediaUpdated = false;
      var preferencesUpdated = false;
      try {
        if (await previousDatabase.exists()) await previousDatabase.delete();
        if (await destinationDatabase.exists()) {
          await destinationDatabase.rename(previousDatabase.path);
          hadDatabase = true;
        }
        await stagedDatabase.copy(destinationDatabase.path);
        // Restore ke baad backup DB par bhi current central Finance schema
        // ensure karein; optional modules kholne ki zaroorat nahi hogi.
        await FinanceDB.instance.init();
        await FinanceDB.instance.ensureSchema();

        if (await previousAiMusicDatabase.exists()) await previousAiMusicDatabase.delete();
        if (await destinationAiMusicDatabase.exists()) {
          await destinationAiMusicDatabase.rename(previousAiMusicDatabase.path);
          hadAiMusicDatabase = true;
        }
        await stagedAiMusicDatabase.copy(destinationAiMusicDatabase.path);

        if (await previousDocuments.exists()) await previousDocuments.delete(recursive: true);
        if (await documents.exists()) {
          await documents.rename(previousDocuments.path);
          hadDocuments = true;
        }
        documentsUpdated = true;
        await _copyDirectory(appDocumentsSource, documents);

        if (await previousSupportData.exists()) await previousSupportData.delete(recursive: true);
        await _copyDirectoryExcludingTopLevel(
          support, previousSupportData,
          const {'databases', 'automatic_backups', 'studio'},
        );
        supportUpdated = true;
        await _replaceDirectoryContentsExcept(
          support, appSupportSource,
          const {'databases', 'automatic_backups', 'studio'},
        );

        preferencesUpdated = true;
        await _restorePreferences(
          _remapPreferencePaths(
            Map<String, Object?>.from(savedPreferences as Map),
            savedRoots: savedRoots,
            currentRoots: currentRoots,
          ),
        );

        if (await previousManagedMedia.exists()) {
          await previousManagedMedia.delete(recursive: true);
        }
        if (await managedMediaDestination.exists()) {
          await managedMediaDestination.rename(previousManagedMedia.path);
          hadManagedMedia = true;
        }
        managedMediaUpdated = true;
        await _copyDirectory(managedMediaSource, managedMediaDestination);


        // Rewrite absolute local paths from the source device to this
        // installation before checking that the restored files are reachable.
        await _remapDatabaseFileReferences(
          destinationDatabase,
          savedRoots: savedRoots,
          currentRoots: currentRoots,
        );
        await _remapDatabaseFileReferences(
          destinationAiMusicDatabase,
          savedRoots: savedRoots,
          currentRoots: currentRoots,
        );
        await _remapDatabaseFileReferences(
          workspaceDatabaseFile,
          savedRoots: savedRoots,
          currentRoots: currentRoots,
        );

        // Verify the restored databases and every backed-up file tree before
        // deleting the rollback copies. A mismatch fails restore and triggers
        // the existing rollback path.
        await _validateSqliteDatabase(destinationDatabase);
        await _validateSqliteDatabase(destinationAiMusicDatabase);
        await _validateSqliteDatabase(workspaceDatabaseFile);
        await _verifyDatabaseFileReferences(
          destinationDatabase,
          label: 'Finance',
          validRoots: currentRoots.values.toList(),
        );
        await _verifyDatabaseFileReferences(
          destinationAiMusicDatabase,
          label: 'AI Music',
          validRoots: currentRoots.values.toList(),
        );
        await _verifyDatabaseFileReferences(
          workspaceDatabaseFile,
          label: 'Workspace',
          validRoots: currentRoots.values.toList(),
        );
        await _verifyDirectoryMatches(
          appDocumentsSource, documents,
          label: 'Documents',
        );
        await _verifyDirectoryMatches(
          appSupportSource, support,
          label: 'App support',
          excludedTopLevel: const {'databases', 'automatic_backups', 'studio'},
        );
        await _verifyDirectoryMatches(
          managedMediaSource, managedMediaDestination,
          label: 'Managed media',
        );

        // Restore Workspace last: its own staged replacement verifies and
        // rolls back atomically, after all other restore checks have passed.
        await MySpaceService.instance.restoreFromFullBackup(staging);

        // Cleanup is best-effort only: a cleanup failure must never roll back
        // already-restored Workspace data after its own atomic replacement.
        for (final oldPath in [
          previousDatabase.path,
          previousAiMusicDatabase.path,
        ]) {
          try {
            final oldFile = File(oldPath);
            if (await oldFile.exists()) await oldFile.delete();
          } catch (_) {}
        }
        for (final oldPath in [
          previousDocuments.path,
          previousSupportData.path,
          previousManagedMedia.path,
        ]) {
          try {
            final oldDirectory = Directory(oldPath);
            if (await oldDirectory.exists()) await oldDirectory.delete(recursive: true);
          } catch (_) {}
        }
      } catch (_) {
        // Database connection band karke hi failed restore file replace karein.
        try {
          await FinanceDB.instance.close();
        } catch (_) {}
        if (await destinationDatabase.exists()) await destinationDatabase.delete();
        if (hadDatabase && await previousDatabase.exists()) {
          await previousDatabase.rename(destinationDatabase.path);
        }
        if (await destinationAiMusicDatabase.exists()) await destinationAiMusicDatabase.delete();
        if (hadAiMusicDatabase && await previousAiMusicDatabase.exists()) {
          await previousAiMusicDatabase.rename(destinationAiMusicDatabase.path);
        }
        if (documentsUpdated) {
          if (await documents.exists()) await documents.delete(recursive: true);
          if (hadDocuments && await previousDocuments.exists()) {
            await previousDocuments.rename(documents.path);
          }
        }
        if (supportUpdated) {
          await _replaceDirectoryContentsExcept(
            support, previousSupportData,
            const {'databases', 'automatic_backups', 'studio'},
          );
        }
        if (preferencesUpdated) await _restorePreferences(previousPreferences);
        if (managedMediaUpdated && await managedMediaDestination.exists()) {
          await managedMediaDestination.delete(recursive: true);
        }
        if (hadManagedMedia && await previousManagedMedia.exists()) {
          await previousManagedMedia.rename(managedMediaDestination.path);
        }
        rethrow;
      } finally {
        await FinanceDB.instance.init();
        await AiMusicDatabaseManager.instance.initialize();
      }
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  Future<Map<String, String>> _calculateFileChecksums(Directory root) async {
    final checksums = <String, String>{};
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File || entity.path == p.join(root.path, 'manifest.json')) continue;
      final relative = p.relative(entity.path, from: root.path).replaceAll(p.separator, '/');
      checksums[relative] =
          (await sha256.bind(entity.openRead()).first).toString();
    }
    return checksums;
  }

  Future<void> _verifyBackupPayloadChecksums(
    Directory root,
    Map<String, String> expected,
  ) async {
    final actualPaths = <String>{};
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File || entity.path == p.join(root.path, 'manifest.json')) continue;
      final relative = p.relative(entity.path, from: root.path).replaceAll(p.separator, '/');
      actualPaths.add(relative);
    }
    if (actualPaths.length != expected.length ||
        !actualPaths.containsAll(expected.keys)) {
      throw const FormatException('Backup file list does not match its manifest.');
    }
    for (final entry in expected.entries) {
      final normalized = p.normalize(entry.key);
      if (p.isAbsolute(normalized) || normalized == '..' || normalized.startsWith('../')) {
        throw const FormatException('Backup manifest contains an invalid file path.');
      }
      final file = File(p.join(root.path, normalized));
      if (!await file.exists()) {
        throw FormatException('A backup file is missing: ${entry.key}.');
      }
      final actual = (await sha256.bind(file.openRead()).first).toString();
      if (actual != entry.value) {
        throw FormatException('Backup file checksum failed: ${entry.key}.');
      }
    }
  }

  Map<String, Object?> _remapPreferencePaths(
    Map<String, Object?> values, {
    required Map<String, String> savedRoots,
    required Map<String, String> currentRoots,
  }) {
    Object? remap(Object? value) {
      if (value is String) {
        return _remapStoredPath(
          value,
          savedRoots: savedRoots,
          currentRoots: currentRoots,
        );
      }
      if (value is List) return value.map(remap).toList();
      if (value is Map) {
        return value.map((key, item) => MapEntry(key.toString(), remap(item)));
      }
      return value;
    }

    return values.map((key, value) => MapEntry(key, remap(value)));
  }

  String _remapStoredPath(
    String rawPath, {
    required Map<String, String> savedRoots,
    required Map<String, String> currentRoots,
  }) {
    final value = rawPath.trim();
    if (value.isEmpty || !p.isAbsolute(value)) return rawPath;
    final normalized = p.normalize(value);
    final mappings = savedRoots.keys.toList()
      ..sort((a, b) => savedRoots[b]!.length.compareTo(savedRoots[a]!.length));
    for (final key in mappings) {
      final oldRoot = savedRoots[key]!;
      if (normalized != oldRoot && !p.isWithin(oldRoot, normalized)) continue;
      final relative = normalized == oldRoot ? '' : p.relative(normalized, from: oldRoot);
      return relative.isEmpty ? currentRoots[key]! : p.join(currentRoots[key]!, relative);
    }
    return rawPath;
  }

  Future<void> _remapDatabaseFileReferences(
    File databaseFile, {
    required Map<String, String> savedRoots,
    required Map<String, String> currentRoots,
  }) async {
    Database? database;
    try {
      database = await openDatabase(databaseFile.path);
      final tables = await database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%'",
      );
      for (final tableRow in tables) {
        final tableName = tableRow['name']?.toString();
        if (tableName == null || tableName.isEmpty) continue;
        final columns = await database.rawQuery(
          'PRAGMA table_info(${_quoteSqlIdentifier(tableName)})',
        );
        final pathColumns = columns
            .map((column) => column['name']?.toString() ?? '')
            .where((name) => name.toLowerCase().contains('path'))
            .toList();
        for (final columnName in pathColumns) {
          final quotedTable = _quoteSqlIdentifier(tableName);
          final quotedColumn = _quoteSqlIdentifier(columnName);
          final rows = await database.rawQuery(
            'SELECT DISTINCT $quotedColumn FROM $quotedTable '
            'WHERE $quotedColumn IS NOT NULL',
          );
          for (final row in rows) {
            final rawPath = row[columnName]?.toString() ?? '';
            if (rawPath.isEmpty) continue;
            final remapped = _remapStoredPath(
              rawPath,
              savedRoots: savedRoots,
              currentRoots: currentRoots,
            );
            if (remapped == rawPath) continue;
            await database.rawUpdate(
              'UPDATE $quotedTable SET $quotedColumn = ? '
              'WHERE $quotedColumn = ?',
              [remapped, rawPath],
            );
          }
        }
      }
    } finally {
      await database?.close();
    }
  }

  /// Checks persisted local file references in every restored SQLite database.
  /// Remote URLs and content-provider URIs are intentionally excluded because
  /// they are not files owned by this app's backup.
  Future<void> _verifyDatabaseFileReferences(
    File databaseFile, {
    required String label,
    required List<String> validRoots,
  }) async {
    Database? database;
    final missing = <String>[];
    try {
      database = await openDatabase(databaseFile.path, readOnly: true);
      final tables = await database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%'",
      );
      for (final tableRow in tables) {
        final tableName = tableRow['name']?.toString();
        if (tableName == null || tableName.isEmpty) continue;
        final columns = await database.rawQuery(
          'PRAGMA table_info(${_quoteSqlIdentifier(tableName)})',
        );
        final pathColumns = columns
            .map((column) => column['name']?.toString() ?? '')
            .where((name) => name.toLowerCase().contains('path'))
            .toList();
        for (final columnName in pathColumns) {
          final quotedTable = _quoteSqlIdentifier(tableName);
          final quotedColumn = _quoteSqlIdentifier(columnName);
          final rows = await database.rawQuery(
            'SELECT $quotedColumn FROM $quotedTable WHERE $quotedColumn IS NOT NULL',
          );
          for (final row in rows) {
            final rawPath = row[columnName]?.toString().trim() ?? '';
            if (rawPath.isEmpty) continue;
            final uri = Uri.tryParse(rawPath);
            if (uri != null && uri.hasScheme) continue;
            if (!p.isAbsolute(rawPath)) continue;
            final normalizedPath = p.normalize(rawPath);
            final isAppOwned = validRoots.any((root) =>
                normalizedPath == root || p.isWithin(root, normalizedPath));
            if (!isAppOwned) continue;
            if (!await File(normalizedPath).exists()) {
              missing.add('$tableName.$columnName -> $normalizedPath');
              if (missing.length >= 20) break;
            }
          }
          if (missing.length >= 20) break;
        }
        if (missing.length >= 20) break;
      }
    } finally {
      await database?.close();
    }
    if (missing.isNotEmpty) {
      throw StateError(
        '$label restore verification found missing linked files: '
        '${missing.join(', ')}.',
      );
    }
  }

  String _quoteSqlIdentifier(String value) =>
      '"${value.replaceAll('"', '""')}"';

  Future<void> _verifyDirectoryMatches(
    Directory source,
    Directory destination, {
    required String label,
    Set<String> excludedTopLevel = const {},
  }) async {
    if (!await source.exists() || !await destination.exists()) {
      throw StateError('$label restore verification failed: directory is missing.');
    }

    final expected = <String, int>{};
    final actual = <String, int>{};

    Future<void> collect(Directory root, Map<String, int> files) async {
      await for (final entity in root.list(recursive: true, followLinks: false)) {
        final relative = p.relative(entity.path, from: root.path);
        if (excludedTopLevel.contains(p.split(relative).first)) continue;
        if (entity is File) {
          files[relative.replaceAll('\\\\', '/')] = await entity.length();
        }
      }
    }

    await collect(source, expected);
    await collect(destination, actual);

    if (expected.length != actual.length) {
      throw StateError(
        '$label restore verification failed: expected ${expected.length} files, '
        'found ${actual.length}.',
      );
    }

    for (final entry in expected.entries) {
      final actualLength = actual[entry.key];
      if (actualLength == null || actualLength != entry.value) {
        throw StateError(
          '$label restore verification failed for ${entry.key}.',
        );
      }
      final sourceFile = File(p.join(source.path, entry.key));
      final restoredFile = File(p.join(destination.path, entry.key));
      final sourceHash = await sha256.bind(sourceFile.openRead()).first;
      final restoredHash = await sha256.bind(restoredFile.openRead()).first;
      if (sourceHash.toString() != restoredHash.toString()) {
        throw StateError(
          '$label restore verification checksum mismatch for ${entry.key}.',
        );
      }
    }
  }

  Future<void> _validateSqliteDatabase(File file) async {
    Database? database;
    try {
      database = await openDatabase(file.path, readOnly: true);
      final result = await database.rawQuery('PRAGMA integrity_check');
      if (result.isEmpty || result.first.values.first?.toString().toLowerCase() != 'ok') {
        throw FormatException('Database integrity check failed: ${p.basename(file.path)}.');
      }
    } catch (error) {
      if (error is FormatException) rethrow;
      throw FormatException('Backup database is unreadable: ${p.basename(file.path)}.');
    } finally {
      await database?.close();
    }
  }

  Future<void> _copyDirectory(Directory source, Directory destination) async {
    await destination.create(recursive: true);
    await for (final entity in source.list(recursive: true, followLinks: false)) {
      final relative = p.relative(entity.path, from: source.path);
      final target = p.join(destination.path, relative);
      if (entity is Directory) {
        await Directory(target).create(recursive: true);
      } else if (entity is File) {
        await Directory(p.dirname(target)).create(recursive: true);
        await entity.copy(target);
      }
    }
  }

  Future<void> _copyDirectoryExcludingTopLevel(
    Directory source, Directory destination, Set<String> excluded,
  ) async {
    if (!await source.exists()) return;
    await destination.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      if (excluded.contains(p.basename(entity.path))) continue;
      final target = p.join(destination.path, p.basename(entity.path));
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(target));
      } else if (entity is File) {
        await entity.copy(target);
      }
    }
  }

  Future<void> _replaceDirectoryContentsExcept(
    Directory destination, Directory source, Set<String> excluded,
  ) async {
    await destination.create(recursive: true);
    await for (final entity in destination.list(followLinks: false)) {
      if (excluded.contains(p.basename(entity.path))) continue;
      if (entity is Directory) {
        await entity.delete(recursive: true);
      } else if (entity is File) {
        await entity.delete();
      }
    }
    if (!await source.exists()) return;
    await for (final entity in source.list(followLinks: false)) {
      final target = p.join(destination.path, p.basename(entity.path));
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(target));
      } else if (entity is File) {
        await entity.copy(target);
      }
    }
  }

  Future<Map<String, Object?>> _readPreferences() async {
    final preferences = await SharedPreferences.getInstance();
    return {
      for (final key in preferences.getKeys())
        if (preferences.get(key) != null) key: preferences.get(key),
    };
  }

  Future<void> _writePreferencesBackup(File file) async {
    await file.writeAsString(jsonEncode(await _readPreferences()), flush: true);
  }

  Future<void> _restorePreferences(Map<String, Object?> values) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.clear();
    for (final entry in values.entries) {
      final value = entry.value;
      if (value is String) {
        await preferences.setString(entry.key, value);
      } else if (value is bool) {
        await preferences.setBool(entry.key, value);
      } else if (value is int) {
        await preferences.setInt(entry.key, value);
      } else if (value is double) {
        await preferences.setDouble(entry.key, value);
      } else if (value is List) {
        await preferences.setStringList(entry.key, value.map((item) => item.toString()).toList());
      } else {
        throw FormatException('Unsupported saved preference type for ${entry.key}.');
      }
    }
  }
}
