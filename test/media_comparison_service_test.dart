import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:my_finance/modules/space/content_id/application/services/audio_match_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/comparison_history_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_comparison_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/repositories/sqlite_media_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late Directory directory;
  late MediaLibraryService library;
  late ComparisonHistoryService history;
  late MediaComparisonService comparison;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseSchema.create(database, DatabaseSchema.version);
    directory = await Directory.systemTemp.createTemp('studio-image-compare-');
    library = MediaLibraryService(repository: SqliteMediaRepository(database));
    history = ComparisonHistoryService(databaseProvider: () async => database);
    comparison = MediaComparisonService(
      audio: AudioMatchService(mediaLibrary: library, comparisonHistory: history),
      history: history,
    );
  });

  tearDown(() async {
    await database.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Future<MediaFile> addImage(String id, String name) async {
    final image = img.Image(width: 24, height: 24);
    for (var y = 0; y < 24; y++) {
      for (var x = 0; x < 24; x++) {
        image.setPixelRgb(x, y, 120, 80, 200);
      }
    }
    final path = '${directory.path}/$id.png';
    await File(path).writeAsBytes(img.encodePng(image));
    final now = DateTime.now().toUtc();
    final media = MediaFile(
      id: id,
      mediaType: MediaType.image,
      originalName: name,
      storagePath: path,
      mimeType: 'image/png',
      fileExtension: 'png',
      fileSizeBytes: await File(path).length(),
      importStatus: MediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    );
    await library.register(media);
    return media;
  }

  test('compares imported images and stores only shared comparison history', () async {
    final first = await addImage('image-one', 'one.png');
    final second = await addImage('image-two', 'two.png');

    final result = await comparison.compare(first, second);

    expect(result.mediaType, MediaType.image);
    expect(result.score, 1);
    expect(result.matches, 64);
    expect(result.details['hammingDistance'], 0);

    final historyRows = await database.query('comparison_histories');
    expect(historyRows, hasLength(1));
    expect(historyRows.single['algorithm_key'], MediaComparisonService.imageAlgorithm);
    expect((await database.rawQuery('SELECT COUNT(*) AS total FROM fingerprints')).single['total'], 0);
    expect((await database.rawQuery('SELECT COUNT(*) AS total FROM fingerprint_segments')).single['total'], 0);
    expect((await database.rawQuery('SELECT COUNT(*) AS total FROM fingerprint_indexes')).single['total'], 0);
  });

  test('rejects comparing two different media types', () async {
    final image = await addImage('image-one', 'one.png');
    final now = DateTime.now().toUtc();
    final audio = MediaFile(
      id: 'audio-one',
      mediaType: MediaType.audio,
      originalName: 'one.mp3',
      storagePath: '${directory.path}/missing.mp3',
      fileSizeBytes: 1,
      importStatus: MediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    );
    await library.register(audio);

    expect(comparison.compare(image, audio), throwsArgumentError);
  });
}
