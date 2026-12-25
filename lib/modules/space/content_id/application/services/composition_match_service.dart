import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import '../../domain/entities/media_file.dart';
import '../../engines/composition_match/polyphonic_composition_matcher.dart';
import '../../engines/composition_match/polyphonic_model_manager.dart';
import '../../engines/composition_match/polyphonic_transcription_engine.dart';
import '../../../services/my_space_service.dart';
import 'media_library_service.dart';
import 'processing_cancelled_exception.dart';

class CompositionMatchCandidate {
  const CompositionMatchCandidate({
    required this.media,
    required this.similarity,
    required this.noteEventCount,
  });
  final MediaFile media;
  final Map<String, double> similarity;
  final int noteEventCount;
  double get score => similarity['polyphonicNoteSimilarity'] ?? 0;
  Map<String, Object?> toJson() => {
    'mediaFileId': media.id,
    'name': media.originalName,
    'noteEventCount': noteEventCount,
    'similarity': similarity,
  };
}

class CompositionMatchScanResult {
  const CompositionMatchScanResult({
    required this.matches,
    required this.comparedCount,
    required this.skippedCount,
  });
  final List<CompositionMatchCandidate> matches;
  final int comparedCount;
  final int skippedCount;
}

/// Composition Match owns its transcription model, inference bridge,
/// analysis cache and scan-history database. Media source records are read
/// from Content ID's existing media catalog.
/// Coordinates audio transcription and musical-composition similarity searches.
///
/// Candidate selection and the polyphonic matcher operate on extracted note
/// events; this is a similarity workflow, not a legal ownership determination.
/// Finds likely musical-work matches by comparing polyphonic note activity.
/// Audio transcription and matching results are tied back to the selected media records.
/// Orchestrates polyphonic composition matching between audio files.
/// It coordinates transcription, pitch-class/time alignment and candidate scoring.
class CompositionMatchService {
  CompositionMatchService({
    Database? database,
    Future<Database> Function()? databaseProvider,
    MediaLibraryService? mediaLibrary,
    PolyphonicTranscriptionEngine? transcriptionEngine,
    PolyphonicCompositionMatcher? matcher,
  }) : _databaseProvider = databaseProvider ??
           (() => database != null ? Future<Database>.value(database) : MySpaceService.instance.database),
       mediaLibrary = mediaLibrary ?? MediaLibraryService(),
       transcriptionEngine = transcriptionEngine ?? PolyphonicTranscriptionEngine(),
       matcher = matcher ?? const PolyphonicCompositionMatcher();

  static const String algorithmKey = PolyphonicModelManager.modelKey;
  static const String algorithmVersion = PolyphonicModelManager.modelVersion;
  static const double candidateThreshold = 0.46;
  static const int pageSize = 100;

  final Future<Database> Function() _databaseProvider;
  final MediaLibraryService mediaLibrary;
  final PolyphonicTranscriptionEngine transcriptionEngine;
  final PolyphonicCompositionMatcher matcher;
  Future<Database> get _db => _databaseProvider();

  String _id(String prefix) => prefix + DateTime.now().microsecondsSinceEpoch.toString() +
      '_' + Random.secure().nextInt(99999).toString();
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

  Future<String> _sourceSignature(MediaFile media) async {
    if (media.checksumSha256?.isNotEmpty == true) return media.checksumSha256!;
    final file = File(media.storagePath);
    if (!await file.exists()) throw FileSystemException('Composition source file is missing.', media.storagePath);
    final length = await file.length();
    final modified = await file.lastModified();
    return length.toString() + ':' + modified.microsecondsSinceEpoch.toString();
  }

  Future<PolyphonicTranscription> _transcriptionFor(
    MediaFile media, {
    Future<bool> Function()? shouldCancel,
    void Function(int completed, int total, String label)? onProgress,
  }) async {
    if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    final signature = await _sourceSignature(media);
    final db = await _db;
    final cached = await db.query(
      'composition_fingerprints',
      where: 'media_file_id = ? AND algorithm_key = ? AND algorithm_version = ?',
      whereArgs: [media.id, algorithmKey, algorithmVersion],
      limit: 1,
    );
    if (cached.isNotEmpty && cached.single['source_checksum_sha256'] == signature) {
      try {
        final decoded = jsonDecode(cached.single['features_json'] as String);
        if (decoded is List) {
          final events = decoded.whereType<Map>()
              .map((event) => Map<String, Object?>.from(event)).toList(growable: false);
          return PolyphonicTranscription(events: events, durationMs: cached.single['duration_ms'] as int);
        }
      } catch (_) {
        // Rebuild corrupt or incomplete note events from the original audio.
      }
    }

    onProgress?.call(0, 0, 'Preparing the polyphonic transcription model…');
    final transcription = await transcriptionEngine.transcribe(
      media.storagePath,
      shouldCancel: shouldCancel,
      onModelProgress: (received, total) {
        final percent = total <= 0 ? 0 : (received * 100 / total).round();
        onProgress?.call(0, 0, 'Downloading transcription model… ' + percent.toString() + '%');
      },
    );
    if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    final now = _now();
    await db.insert(
      'composition_fingerprints',
      {
        'media_file_id': media.id,
        'algorithm_key': algorithmKey,
        'algorithm_version': algorithmVersion,
        'source_checksum_sha256': signature,
        'duration_ms': transcription.durationMs,
        'features_json': jsonEncode(transcription.events),
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return transcription;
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

    onProgress?.call(0, 0, 'Transcribing all simultaneous notes in the selected composition…');
    final query = await _transcriptionFor(queryMedia, shouldCancel: shouldCancel, onProgress: onProgress);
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
        onProgress?.call(completed, total, 'Transcribing ' + file.originalName + '…');
        final candidate = await _transcriptionFor(file, shouldCancel: shouldCancel, onProgress: onProgress);
        final similarity = matcher.compare(
          leftEvents: query.events,
          leftDurationMs: query.durationMs,
          rightEvents: candidate.events,
          rightDurationMs: candidate.durationMs,
        );
        compared++;
        final result = CompositionMatchCandidate(
          media: file,
          similarity: similarity,
          noteEventCount: candidate.events.length,
        );
        if (result.score >= candidateThreshold) candidates.add(result);
      } catch (error) {
        if (error is ProcessingCancelledException) rethrow;
        skipped++;
      } finally {
        completed++;
        onProgress?.call(
          completed,
          total,
          total == 0 ? 'No other audio sources to compare.' : 'Compared ' + completed.toString() + ' of ' + total.toString() + ' audio sources…',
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

  Future<List<Map<String, Object?>>> history({int limit = 10}) async {
    final rows = await (await _db).query('composition_match_histories', orderBy: 'created_at DESC', limit: limit);
    final result = <Map<String, Object?>>[];
    for (final row in rows) {
      final media = await mediaLibrary.getById(row['query_media_id'] as String);
      result.add({...row, 'query_name': media?.originalName ?? 'Removed audio source'});
    }
    return result;
  }
}
