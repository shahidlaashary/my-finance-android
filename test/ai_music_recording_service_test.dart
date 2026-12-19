import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/ai_music/application/services/studio_recording_service.dart';
import 'package:my_finance/modules/space/ai_music/infrastructure/database/ai_music_database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late Directory root;
  late StorageManager storage;
  late StudioRecordingService service;

  setUpAll(() => sqfliteFfiInit());

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AiMusicDatabaseSchema.create(database, AiMusicDatabaseSchema.version);
    root = await Directory.systemTemp.createTemp('studio-recordings-');
    storage = StorageManager(rootDirectory: root);
    service = StudioRecordingService(database: database, storageManager: storage);
  });

  tearDown(() async {
    await database.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('saves, lists and deletes recordings in the AI Music database', () async {
    final file = await storage.allocateMediaFile(
      id: 'studio_recording_123',
      extension: '.wav',
      isVideo: false,
    );
    await file.parent.create(recursive: true);
    await file.writeAsBytes([1, 2, 3, 4, 5]);

    final saved = await service.saveRecording(
      sourcePath: file.path,
      durationMs: 2450,
    );

    expect(await service.count(), 1);
    final listed = await service.browse();
    expect(listed.single.id, saved.id);
    expect(listed.single.durationMs, 2450);
    expect(listed.single.fileSizeBytes, 5);
    expect(listed.single.contentIdMediaFileId, isNull);

    await service.delete(saved.id);
    expect(await service.count(), 0);
    expect(await file.exists(), isFalse);
  });

  test('prevents deleting a recording while it is registered in Content ID', () async {
    final file = await storage.allocateMediaFile(
      id: 'studio_recording_linked',
      extension: '.wav',
      isVideo: false,
    );
    await file.parent.create(recursive: true);
    await file.writeAsBytes([1, 2, 3, 4, 5]);

    final saved = await service.saveRecording(
      sourcePath: file.path,
      durationMs: 2450,
    );
    await service.markSentToContentId(saved.id, 'content-id-media-1');

    expect((await service.browse()).single.contentIdMediaFileId, 'content-id-media-1');
    await expectLater(
      service.delete(saved.id),
      throwsA(isA<StateError>().having(
        (error) => error.message,
        'message',
        'Remove this recording from Content ID before deleting it from Studio.',
      )),
    );
    expect(await service.count(), 1);
    expect(await file.exists(), isTrue);
  });
}
