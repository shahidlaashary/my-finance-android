import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/application/services/fingerprint_catalogue_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/processing_cancelled_exception.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/fingerprint.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/audio_fingerprint_contracts.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/audio_fingerprint_engine.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/repositories/sqlite_fingerprint_repository.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/repositories/sqlite_media_repository.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late Directory temporaryRoot;
  late MediaLibraryService mediaLibrary;
  late FingerprintCatalogueService catalogue;
  late _FakeDecoder decoder;
  late _FakeAlgorithm algorithm;
  late AudioFingerprintEngine engine;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseSchema.create(database, DatabaseSchema.version);
    temporaryRoot = await Directory.systemTemp.createTemp('studio-audio-engine-');
    final source = File('${temporaryRoot.path}/source.wav');
    await source.writeAsBytes([1, 2, 3, 4]);
    mediaLibrary = MediaLibraryService(
      repository: SqliteMediaRepository(database),
    );
    catalogue = FingerprintCatalogueService(
      repository: SqliteFingerprintRepository(database),
      mediaLibrary: mediaLibrary,
    );
    await mediaLibrary.register(_media(source.path));
    decoder = _FakeDecoder();
    algorithm = _FakeAlgorithm();
    engine = AudioFingerprintEngine(
      decoder: decoder,
      algorithm: algorithm,
      storageManager: StorageManager(rootDirectory: temporaryRoot),
      mediaLibrary: mediaLibrary,
      fingerprintCatalogue: catalogue,
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryRoot.delete(recursive: true);
  });

  test('decodes, generates, stores and catalogues an audio fingerprint', () async {
    final fingerprint = await engine.generateForMedia('audio-source');

    expect(fingerprint.mediaType, MediaType.audio);
    expect(fingerprint.sampleRate, 8000);
    expect(File(fingerprint.dataFilePath).existsSync(), isTrue);
    expect(await catalogue.getSegments(fingerprint.id), hasLength(1));
    expect(decoder.decodeCount, 1);
    expect(algorithm.generateCount, 1);
  });

  test('reuses an existing fingerprint for the same algorithm version', () async {
    final first = await engine.generateForMedia('audio-source');
    final second = await engine.generateForMedia('audio-source');

    expect(second.id, first.id);
    expect(decoder.decodeCount, 1);
    expect(algorithm.generateCount, 1);
  });

  test('regenerates a fingerprint when the source checksum changes', () async {
    final first = await engine.generateForMedia('audio-source');
    await database.update(
      'media_files',
      {'checksum_sha256': 'updated-source-checksum'},
      where: 'id = ?',
      whereArgs: ['audio-source'],
    );

    final second = await engine.generateForMedia('audio-source');

    expect(second.id, isNot(first.id));
    expect(second.sourceChecksumSha256, 'updated-source-checksum');
    expect(decoder.decodeCount, 2);
    expect(algorithm.generateCount, 2);
  });

  test('does not register a fingerprint when cancellation arrives during decoding', () async {
    var cancelled = false;
    decoder.onDecode = () => cancelled = true;

    await expectLater(
      engine.generateForMedia(
        'audio-source',
        shouldCancel: () async => cancelled,
      ),
      throwsA(isA<ProcessingCancelledException>()),
    );

    expect(decoder.decodeCount, 1);
    expect(algorithm.generateCount, 1);
    expect(
      await catalogue.getForMedia(
        mediaFileId: 'audio-source',
        algorithmKey: algorithm.algorithmKey,
        algorithmVersion: algorithm.algorithmVersion,
      ),
      isNull,
    );
  });

  test('rejects media that has not completed import', () async {
    await database.update(
      'media_files',
      {'import_status': MediaImportStatus.failed.name},
      where: 'id = ?',
      whereArgs: ['audio-source'],
    );

    await expectLater(
      engine.generateForMedia('audio-source'),
      throwsArgumentError,
    );
    expect(decoder.decodeCount, 0);
    expect(algorithm.generateCount, 0);
  });

  test('accepts video media as an embedded-audio fingerprint source', () async {
    final video = File('${temporaryRoot.path}/clip.mp4');
    await video.writeAsBytes([5, 6, 7]);
    await mediaLibrary.register(_media(video.path, type: MediaType.video, id: 'video-source'));

    final fingerprint = await engine.generateForMedia('video-source');

    expect(fingerprint.mediaType, MediaType.audio);
    expect(decoder.decodeCount, 1);
    expect(algorithm.generateCount, 1);
  });

}

MediaFile _media(
  String path, {
  MediaType type = MediaType.audio,
  String id = 'audio-source',
}) {
  final now = DateTime.utc(2026, 11, 28);
  return MediaFile(
    id: id,
    mediaType: type,
    originalName: type == MediaType.audio ? 'source.wav' : 'clip.mp4',
    storagePath: path,
    fileSizeBytes: 4,
    importStatus: MediaImportStatus.imported,
    createdAt: now,
    updatedAt: now,
  );
}

class _FakeDecoder implements AudioDecoder {
  int decodeCount = 0;
  void Function()? onDecode;

  @override
  Future<DecodedAudio> decode(String managedMediaPath) async {
    decodeCount++;
    onDecode?.call();
    return DecodedAudio(
      samples: Float32List(8000),
      sampleRate: 8000,
      channels: 1,
    );
  }
}

class _FakeAlgorithm implements AudioFingerprintAlgorithm {
  int generateCount = 0;
  AudioFingerprintOutput output = AudioFingerprintOutput(
    bytes: Uint8List.fromList([1, 2, 3, 4]),
    frameCount: 1,
    segments: [
      AudioFingerprintSegmentData(
        segmentIndex: 0,
        startMs: 0,
        endMs: 500,
        dataOffsetBytes: 0,
        dataLengthBytes: 4,
        signatureHash: 'segment-0',
      ),
    ],
  );

  @override
  String get algorithmKey => 'studio.audio.test-algorithm';

  @override
  String get algorithmVersion => '1.0.0';

  @override
  String get fingerprintFormat => 'test-binary-v1';

  @override
  Future<AudioFingerprintOutput> generate(DecodedAudio audio) async {
    generateCount++;
    return output;
  }
}
