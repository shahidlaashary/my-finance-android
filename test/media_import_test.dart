import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_import_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/id3_metadata_reader.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_metadata_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/storage_health_service.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/repositories/sqlite_media_repository.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late Directory temporaryDirectory;
  late StorageManager storage;
  late MediaLibraryService library;
  late MediaImportService importer;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp('studio_test_');
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseSchema.create(database, DatabaseSchema.version);
    storage = StorageManager(rootDirectory: temporaryDirectory);
    library = MediaLibraryService(
      repository: SqliteMediaRepository(database),
    );
    importer = MediaImportService(
      storageManager: storage,
      mediaLibrary: library,
    );
  });

  tearDown(() async {
    await database.close();
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  test('imports media into managed storage and registers SHA-256', () async {
    final source = File('${temporaryDirectory.path}/source-track.wav');
    await source.writeAsBytes([1, 2, 3, 4, 5]);

    final imported = await importer.importFile(
      sourcePath: source.path,
      mediaType: MediaType.audio,
    );

    expect(imported.originalName, 'source-track.wav');
    expect(imported.fileSizeBytes, 5);
    expect(imported.checksumSha256, isNotEmpty);
    expect(await File(imported.storagePath).exists(), isTrue);
    expect(await library.getById(imported.id), isNotNull);
  });


  test('registers Studio audio by reference without creating a second file', () async {
    final source = await storage.allocateMediaFile(
      id: 'studio_recording_shared_1',
      extension: '.wav',
      isVideo: false,
    );
    await source.create(recursive: true);
    await source.writeAsBytes([1, 2, 3, 4, 5]);
    final registered = await importer.registerExistingStudioRecording(
      sourcePath: source.path,
      durationMs: 2500,
    );
    expect(registered.storagePath, source.path);
    expect(registered.isSharedSource, isTrue);
    expect(registered.fileSizeBytes, 5);
    expect(await library.getById(registered.id), isNotNull);
    expect(await storage.calculateTotalBytes(), 5);
  });

  test('imports MP3 files as audio/mpeg managed media', () async {
    final source = File('${temporaryDirectory.path}/reference-track.mp3');
    await source.writeAsBytes([0x49, 0x44, 0x33, 0x04, 0x00, 0x00, 0x00, 0x00]);
    final imported = await importer.importFile(
      sourcePath: source.path,
      mediaType: MediaType.audio,
    );

    expect(imported.fileExtension, 'mp3');
    expect(imported.mimeType, 'audio/mpeg');
    expect(imported.mediaType, MediaType.audio);
    expect(await File(imported.storagePath).exists(), isTrue);
  });

  test('persists MP3 tags through the injected Studio database', () async {
    final source = File('${temporaryDirectory.path}/tagged-track.mp3');
    await source.writeAsBytes([0x49, 0x44, 0x33, 0x04, 0x00, 0x00, 0x00, 0x00]);
    final taggedImporter = MediaImportService(
      storageManager: storage,
      mediaLibrary: library,
      metadataReader: _FixedMetadataReader(),
      metadataService: MediaMetadataService(database: database),
    );
    final imported = await taggedImporter.importFile(sourcePath: source.path, mediaType: MediaType.audio);
    final saved = await database.query('media_metadata', where: 'media_file_id = ?', whereArgs: [imported.id]);
    expect(saved, hasLength(1));
    expect(saved.single['title'], 'Test Track');
    expect(saved.single['artist'], 'Test Artist');
  });

  test('keeps imported media when optional MP3 metadata storage fails', () async {
    final source = File('${temporaryDirectory.path}/metadata-failure.mp3');
    await source.writeAsBytes([0x49, 0x44, 0x33, 0x04, 0x00, 0x00, 0x00, 0x00]);
    final resilientImporter = MediaImportService(
      storageManager: storage,
      mediaLibrary: library,
      metadataReader: _FixedMetadataReader(),
      metadataService: _FailingMetadataService(),
    );
    final imported = await resilientImporter.importFile(sourcePath: source.path, mediaType: MediaType.audio);
    expect(await File(imported.storagePath).exists(), isTrue);
    expect(await library.getById(imported.id), isNotNull);
  });

  test('rejects missing and empty source files', () async {
    await expectLater(
      importer.importFile(
        sourcePath: '${temporaryDirectory.path}/missing.mp4',
        mediaType: MediaType.video,
      ),
      throwsA(isA<FileSystemException>()),
    );

    final empty = File('${temporaryDirectory.path}/empty.mp4');
    await empty.create();
    await expectLater(
      importer.importFile(
        sourcePath: empty.path,
        mediaType: MediaType.video,
      ),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('storage health reports deleted managed media', () async {
    final source = File('${temporaryDirectory.path}/source.mp3');
    await source.writeAsBytes([9, 8, 7]);
    final imported = await importer.importFile(
      sourcePath: source.path,
      mediaType: MediaType.audio,
    );

    await File(imported.storagePath).delete();
    final report = await StorageHealthService(
      storageManager: storage,
      mediaLibrary: library,
    ).inspect();

    expect(report.registeredMediaCount, 1);
    expect(report.missingMediaIds, [imported.id]);
  });

  test('refuses to delete files outside Studio storage', () async {
    final outside = File('${temporaryDirectory.path}/outside.txt');
    await outside.writeAsString('keep');
    await expectLater(
      storage.deleteManagedFile(outside.path),
      throwsArgumentError,
    );
    expect(await outside.exists(), isTrue);
  });
}

class _FixedMetadataReader extends Id3MetadataReader {
  @override
  Future<AudioMetadata> readFile(String path) async =>
      const AudioMetadata(title: 'Test Track', artist: 'Test Artist');
}

class _FailingMetadataService extends MediaMetadataService {
  @override
  Future<void> saveAudioTags(String mediaFileId, AudioMetadata metadata,
      {String source = 'id3'}) async {
    throw StateError('Metadata database unavailable');
  }
}
