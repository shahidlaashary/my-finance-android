import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

import '../../domain/entities/media_file.dart';
import '../../engines/audio_fingerprint/auto_audio_decoder.dart';
import '../../engines/audio_fingerprint/composition_feature_analyzer.dart';
import 'media_library_service.dart';
import 'processing_cancelled_exception.dart';

class CompositionMatchCandidate {
  const CompositionMatchCandidate({required this.media, required this.similarity});
  final MediaFile media;
  final Map<String, double> similarity;
  double get score => similarity['combinedHeuristicSimilarity'] ?? 0;

  Map<String, Object?> toJson() => {
    'mediaFileId': media.id,
    'name': media.originalName,
    'similarity': similarity,
  };
}

class CompositionMatchScanResult {
  const CompositionMatchScanResult({required this.matches, required this.comparedCount, required this.skippedCount});
  final List<CompositionMatchCandidate> matches;
  final int comparedCount;
  final int skippedCount;
}

class CompositionMatchService {
  CompositionMatchService({
    Database? database,
    Future<Database> Function()? databaseProvider,
    MediaLibraryService? mediaLibrary,
    CompositionFeatureAnalyzer? analyzer,
  }) : _databaseProvider = databaseProvider ??
           (() => database != null ? Future<Database>.value(database) : MySpaceService.instance.database),
       mediaLibrary = mediaLibrary ?? MediaLibraryService(),
       analyzer = analyzer ?? const CompositionFeatureAnalyzer();

  static const String algorithmKey = 'composition_melody_features';
  static const String algorithmVersion = '1.0.0';
  static const double candidateThreshold = 0.50;
  static const int pageSize = 100;

  final Future<Database> Function() _databaseProvider;
  final MediaLibraryService mediaLibrary;
  final CompositionFeatureAnalyzer analyzer;
  Future<Database> get _db => _databaseProvider();

  String _id(String prefix) => '$prefix\${DateTime.now().microsecondsSinceEpoch}_\${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<List<MediaFile>> audioFiles() async {
    final files = <MediaFile>[];
    for (final type in [MediaType.audio, MediaType.video]) {
      var offset = 0;
      while (true) {
        final page = await mediaLibrary.browse(
          mediaType: type,
          importStatus: MediaImportStatus.imported,
          limit: pageSize,
          offset: offset,
        );
        files.addAll(page);
        if (page.length < pageSize) break;
        offset += page.length;
      }
    }
    return files;
  }

  Future<Map<String, Object?>> _featuresFor(MediaFile media, {Future<bool> Function()? shouldCancel}) async {
    if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    final file = File(media.storagePath);
    if (!await file.exists()) throw FileSystemException('Composition source file is missing.', media.storagePath);
    if (media.fileSizeBytes > AutoAudioDecoder.maxEncodedFileBytes) {
      throw const FormatException('Composition analysis currently supports files up to 200 MB.');
    }

    final db = await _db;
    final stored = await db.query(
      'composition_fingerprints',
      where: 'media_file_id = ? AND algorithm_key = ? AND algorithm_version = ?',
      whereArgs: [media.id, algorithmKey, algorithmVersion],
      limit: 1,
    );
    if (media.checksumSha256 != null && stored.isNotEmpty &&
        stored.single['source_checksum_sha256'] == media.checksumSha256) {
      try {
        final decoded = jsonDecode(stored.single['features_json'] as String);
        if (decoded is Map) return Map<String, Object?>.from(decoded);
      } catch (_) {
        // Rebuild a corrupt or incomplete feature record from its source.
      }
    }

    final features = await analyzer.analyze(media.storagePath);
    if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    await db.insert('composition_fingerprints', {
      'media_file_id': media.id,
      'algorithm_key': algorithmKey,
      'algorithm_version': algorithmVersion,
      'source_checksum_sha256': media.checksumSha256,
      'duration_ms': media.durationMs ?? (features['durationMs'] as int?),
      'features_json': jsonEncode(features),
      'created_at': _now(),
      'updated_at': _now(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return features;
  }

  Future<CompositionMatchScanResult> scanMatches(
    String mediaId, {
    void Function(int completed, int total, String label)? onProgress,
    Future<bool> Function()? shouldCancel,
  }) async {
    Future<void> checkCancellation() async {
      if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    }

    await checkCancellation();
    final queryMedia = await mediaLibrary.getById(mediaId);
    if (queryMedia == null || queryMedia.importStatus != MediaImportStatus.imported ||
        (queryMedia.mediaType != MediaType.audio && queryMedia.mediaType != MediaType.video)) {
      throw ArgumentError('Select an imported audio file or a video with an audio track.');
    }

    onProgress?.call(0, 0, 'Analyzing selected composition…');
    final queryFeatures = await _featuresFor(queryMedia, shouldCancel: shouldCancel);
    final files = await audioFiles();
    final candidates = <CompositionMatchCandidate>[];
    var compared = 0;
    var skipped = 0;
    final total = files.where((file) => file.id != mediaId).length;
    var completed = 0;

    for (final file in files) {
      if (file.id == mediaId) continue;
      await checkCancellation();
      try {
        final features = await _featuresFor(file, shouldCancel: shouldCancel);
        final similarity = analyzer.compare(queryFeatures, features);
        compared++;
        final candidate = CompositionMatchCandidate(media: file, similarity: similarity);
        if (candidate.score >= candidateThreshold) candidates.add(candidate);
      } catch (error) {
        if (error is ProcessingCancelledException) rethrow;
        skipped++;
      } finally {
        completed++;
        onProgress?.call(
          completed,
          total,
          total == 0 ? 'No other audio sources to compare.' : 'Analyzing $completed of $total audio sources…',
        );
      }
    }

    candidates.sort((a, b) => b.score.compareTo(a.score));
    await (await _db).insert('composition_match_histories', {
      'id': _id('composition_scan'),
      'query_media_id': mediaId,
      'matches_count': candidates.length,
      'compared_count': compared,
      'skipped_count': skipped,
      'results_json': jsonEncode({
        'algorithmKey': algorithmKey,
        'algorithmVersion': algorithmVersion,
        'candidates': candidates.map((candidate) => candidate.toJson()).toList(),
      }),
      'created_at': _now(),
    });

    return CompositionMatchScanResult(matches: candidates, comparedCount: compared, skippedCount: skipped);
  }

  Future<List<Map<String, Object?>>> history({int limit = 10}) async =>
      (await _db).rawQuery(
        '''
        SELECT h.*, m.original_name AS query_name
        FROM composition_match_histories h
        JOIN media_files m ON m.id = h.query_media_id
        ORDER BY h.created_at DESC
        LIMIT ?
        ''',
        [limit],
      );
}
