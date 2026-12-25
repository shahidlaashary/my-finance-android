import 'package:my_finance/core/services/app_refresh_service.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:ffmpeg_kit_flutter_new_full/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/return_code.dart';
import 'package:flutter/services.dart';

import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'ai_music_daw_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/processing_queue_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/audio_match_service.dart';
import 'ai_music_analyzer.dart';
import '../../domain/entities/ai_music_project.dart';
import '../../domain/entities/ai_voice_profile.dart';
import '../../infrastructure/database/ai_music_database_manager.dart';

/// AI Music local data boundary. Generation will run through the native
/// on-device model runtime; remote generation providers are not used.
/// Flutter-side coordinator for the native AI Music engine.
///
/// Model/device operations and generation progress cross the platform channels;
/// project and media workflows remain in the Dart application layer.
/// Coordinates AI Music project processing, generated media and persisted project metadata.
/// Heavy audio operations use the native processing pipeline; this service keeps their
/// outputs connected to the app's project and file records.
class AiMusicService {
  static final Set<String> _activeGenerationProjectIds = <String>{};
  static const MethodChannel _nativeChannel = MethodChannel('my_finance/ai_music');
  static const EventChannel _progressChannel = EventChannel('my_finance/ai_music_events');

  Stream<Map<String, dynamic>> get engineProgress => _progressChannel
      .receiveBroadcastStream()
      .map((event) => Map<String, dynamic>.from(event as Map));

  Future<Map<String, Object?>> deviceStatus() async {
    final value = await _nativeChannel.invokeMapMethod<String, dynamic>('deviceStatus');
    return Map<String, Object?>.from(value ?? const {});
  }

  Future<Map<String, Object?>> modelStorageStatus() async {
    final value = await _nativeChannel.invokeMapMethod<String, dynamic>('modelStorageStatus');
    return Map<String, Object?>.from(value ?? const {});
  }

  Future<Map<String, Object?>> requiredModelsStatus({String modelKey = 'acestep-v15-turbo'}) async {
    final value = await _nativeChannel.invokeMapMethod<String, dynamic>(
      'requiredModelsStatus',
      {'modelKey': modelKey},
    );
    return Map<String, Object?>.from(value ?? const {});
  }

  Future<bool> requestPersistentModelStorageAccess() async {
    return await _nativeChannel.invokeMethod<bool>('requestPersistentModelStorageAccess') ?? false;
  }

  Future<String> generateLyrics({
    required String topic,
    required String language,
    required String genre,
    required String mood,
    required String vocalGender,
    required int durationSeconds,
  }) async {
    final value = await _nativeChannel.invokeMapMethod<String, dynamic>('generateLyrics', {
      'topic': topic,
      'language': language,
      'genre': genre,
      'mood': mood,
      'vocalGender': vocalGender,
      'durationSeconds': durationSeconds,
    });
    final lyrics = value?['lyrics']?.toString().trim() ?? '';
    if (lyrics.isEmpty) throw StateError('The lyrics model returned an empty result.');
    return lyrics;
  }

  Future<Map<String, Object?>> prepareModel({String modelKey = 'acestep-v15-turbo'}) async {
    final value = await _nativeChannel.invokeMapMethod<String, dynamic>('prepareModel', {'modelKey': modelKey});
    return Map<String, Object?>.from(value ?? const {});
  }

  Future<void> cancelGeneration() async {
    await _nativeChannel.invokeMethod<void>('cancel');
  }
  AiMusicService({Database? database}) : _providedDatabase = database;
  final Database? _providedDatabase;
  Future<Database> get _database async => _providedDatabase ?? AiMusicDatabaseManager.instance.initialize();
  String _newId(String prefix) => prefix + '-' + DateTime.now().microsecondsSinceEpoch.toString();

  Future<AiMusicProject> createProject({
    required String title, required String prompt, required String lyrics,
    required String genre, required String language, required String mood,
    String? voiceProfileId, String modelKey = 'acestep-v15-turbo', int targetDurationSeconds = 180,
    bool instrumental = false, String vocalGender = 'any', double weirdness = 0.35,
    double styleInfluence = 0.65, String excludedStyles = '', String structureJson = '[]',
  }) async {
    final normalizedPrompt = prompt.trim();
    final normalizedLyrics = lyrics.trim();
    if (normalizedPrompt.isEmpty && normalizedLyrics.isEmpty) {
      throw ArgumentError('Add a song description or lyrics before saving.');
    }
    final suppliedTitle = title.trim();
    final titleSource = normalizedPrompt.isNotEmpty ? normalizedPrompt : normalizedLyrics;
    final derivedTitle = titleSource.split(RegExp(r'\r?\n')).first.trim();
    final normalizedTitle = suppliedTitle.isNotEmpty
        ? suppliedTitle
        : derivedTitle.isEmpty
            ? 'Untitled song'
            : derivedTitle.length > 60
                ? derivedTitle.substring(0, 60).trimRight()
                : derivedTitle;
    if (targetDurationSeconds < 15 || targetDurationSeconds > 480) throw ArgumentError('Song duration must be between 15 seconds and 8 minutes.');
    if (weirdness < 0 || weirdness > 1 || styleInfluence < 0 || styleInfluence > 1) throw ArgumentError('Creative controls must be between 0 and 1.');
    final db = await _database;
    if (voiceProfileId != null) {
      final profiles = await db.query('ai_voice_profiles', columns: ['id'],
        where: 'id = ? AND is_enabled = 1 AND (profile_type = ? OR consent_granted = 1)',
        whereArgs: [voiceProfileId, 'built_in'], limit: 1);
      if (profiles.isEmpty) throw StateError('The selected voice profile is unavailable or not authorized.');
    }
    final now = DateTime.now().toUtc();
    final project = AiMusicProject(
      id: _newId('music'), title: normalizedTitle, prompt: prompt.trim(), lyrics: lyrics.trim(),
      genre: genre, language: language, mood: mood, status: 'draft',
      voiceProfileId: voiceProfileId, createdAt: now, updatedAt: now,
      modelKey: modelKey, targetDurationSeconds: targetDurationSeconds, instrumental: instrumental,
      vocalGender: vocalGender, weirdness: weirdness, styleInfluence: styleInfluence,
      excludedStyles: excludedStyles.trim(), structureJson: structureJson,
    );
    await db.insert('ai_music_projects', {
      'id': project.id, 'title': project.title, 'prompt': normalizedPrompt, 'lyrics': normalizedLyrics,
      'genre': project.genre, 'language': project.language, 'mood': project.mood,
      'voice_profile_id': project.voiceProfileId, 'model_key': modelKey,
      'target_duration_seconds': targetDurationSeconds, 'instrumental': instrumental ? 1 : 0,
      'vocal_gender': vocalGender, 'weirdness': weirdness, 'style_influence': styleInfluence,
      'excluded_styles': excludedStyles.trim(), 'structure_json': structureJson,
      'status': 'draft', 'created_at': now.toIso8601String(), 'updated_at': now.toIso8601String(),
    });

    AppRefreshController.notifyChanged();
      return project;
  }

  Future<List<AiMusicProject>> listProjects() async {
    final rows = await (await _database).query('ai_music_projects', orderBy: 'updated_at DESC', limit: 200);
    return rows.map(AiMusicProject.fromMap).toList(growable: false);
  }

  Future<int> recoverInterruptedGenerationJobs() async {
    final db = await _database;
    final rows = await db.query(
      'generation_jobs',
      columns: ['id', 'project_id'],
      where: "status IN ('queued', 'running')",
    );
    final staleRows = rows.where((row) {
      final projectId = row['project_id']?.toString();
      return projectId == null || !_activeGenerationProjectIds.contains(projectId);
    }).toList(growable: false);
    if (staleRows.isEmpty) return 0;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      for (final row in staleRows) {
        final jobId = row['id']?.toString();
        final projectId = row['project_id']?.toString();
        if (jobId == null || projectId == null) continue;
        await txn.update(
          'generation_jobs',
          {
            'status': 'failed',
            'error_message': 'Generation was interrupted by an app restart. Retry this song.',
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [jobId],
        );
        await txn.update(
          'ai_music_projects',
          {'status': 'failed', 'updated_at': now},
          where: 'id = ? AND status = ?',
          whereArgs: [projectId, 'generating'],
        );
      }
    });
    return staleRows.length;
  }


  Future<AiVoiceProfile> addVoiceProfile({
    required String displayName, required String ownerName, required String samplePath,
    required String consentScope,
  }) async {
    if (displayName.trim().isEmpty || ownerName.trim().isEmpty) throw ArgumentError('Voice profile and voice owner names are required.');
    if (samplePath.trim().isEmpty || consentScope.trim().isEmpty) throw ArgumentError('A voice sample and explicit permission scope are required.');
    final sample = File(samplePath);
    if (!await sample.exists() || await sample.length() == 0) {
      throw FileSystemException('The selected voice reference sample is missing or empty.', samplePath);
    }
    if (!const {'.wav', '.mp3', '.m4a', '.flac', '.aac', '.ogg'}.contains(p.extension(samplePath).toLowerCase())) {
      throw ArgumentError('Use WAV, MP3, M4A, FLAC, AAC or OGG for a voice reference sample.');
    }
    final db = await _database;
    final now = DateTime.now().toUtc();
    final profile = AiVoiceProfile(
      id: _newId('voice'), displayName: displayName.trim(), ownerName: ownerName.trim(),
      samplePath: samplePath, consentGranted: true, consentScope: consentScope.trim(),
      createdAt: now, updatedAt: now, profileType: 'custom', category: 'Custom voice',
      voiceDescription: 'Owner-authorized reference audio for vocal timbre conditioning; not a trained voice clone.',
    );
    await db.transaction((txn) async {
      await txn.insert('ai_voice_profiles', {
        'id': profile.id, 'display_name': profile.displayName, 'profile_type': 'custom',
        'category': profile.category, 'voice_description': profile.voiceDescription,
        'language_tags': '', 'style_tags': '', 'owner_name': profile.ownerName,
        'sample_path': profile.samplePath, 'consent_granted': 1, 'consent_scope': profile.consentScope,
        'consent_recorded_at': now.toIso8601String(), 'is_enabled': 1,
        'created_at': now.toIso8601String(), 'updated_at': now.toIso8601String(),
      });
      await txn.insert('ai_voice_consent_events', {
        'id': _newId('consent'), 'voice_profile_id': profile.id, 'event_type': 'granted',
        'owner_name': profile.ownerName, 'consent_scope': profile.consentScope,
        'created_at': now.toIso8601String(),
      });
    });

    AppRefreshController.notifyChanged();
      return profile;
  }

  Future<List<AiVoiceProfile>> listVoiceProfiles({bool includeBuiltIn = false}) async {
    final rows = await (await _database).query('ai_voice_profiles',
      where: includeBuiltIn ? 'is_enabled = 1 AND (profile_type = ? OR consent_granted = 1)' : 'is_enabled = 1 AND profile_type = ? AND consent_granted = 1',
      whereArgs: includeBuiltIn ? ['built_in'] : ['custom'],
      orderBy: 'profile_type ASC, category COLLATE NOCASE, display_name COLLATE NOCASE', limit: 200);
    return rows.map(AiVoiceProfile.fromMap).toList(growable: false);
  }

  Future<void> revokeVoiceConsent(String profileId) async {
    final db = await _database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query('ai_voice_profiles',
        where: 'id = ? AND profile_type = ? AND consent_granted = 1',
        whereArgs: [profileId, 'custom'], limit: 1);
      if (rows.isEmpty) return;
      final owner = rows.single['owner_name'] as String? ?? 'Unknown owner';
      final scope = rows.single['consent_scope'] as String? ?? '';
      await txn.update('ai_voice_profiles', {'consent_granted': 0, 'is_enabled': 0, 'updated_at': now},
        where: 'id = ?', whereArgs: [profileId]);
      await txn.update('ai_music_projects', {'voice_profile_id': null, 'updated_at': now},
        where: 'voice_profile_id = ?', whereArgs: [profileId]);
      await txn.insert('ai_voice_consent_events', {
        'id': _newId('consent'), 'voice_profile_id': profileId, 'event_type': 'revoked',
        'owner_name': owner, 'consent_scope': scope, 'created_at': now,
      });
    });
  
    AppRefreshController.notifyChanged();
  }

  /// Stores a blocked request transparently; it does not generate or fabricate audio.
  Future<Map<String, Object?>> createGenerationRequest(String projectId) async {
    final db = await _database;
    final rows = await db.query('ai_music_projects', where: 'id = ?', whereArgs: [projectId], limit: 1);
    if (rows.isEmpty) throw StateError('Song project not found.');
    final now = DateTime.now().toUtc().toIso8601String();
    final id = _newId('generation');
    const reason = 'No licensed AI music generation provider is configured on the secure backend.';
    await db.insert('generation_jobs', {
      'id': id, 'project_id': projectId, 'provider_key': 'unconfigured',
      'model_key': rows.single['model_key'] as String, 'status': 'blocked',
      'request_json': '{"projectId":"$projectId"}', 'error_message': reason,
      'created_at': now, 'updated_at': now,
    });
    return {'id': id, 'projectId': projectId, 'model': rows.single['model_key'], 'status': 'blocked', 'reason': reason};
  }
  /// Registers a finished AI Music master in Studio's shared media catalog,
  /// then runs the existing Content ID audio fingerprint pipeline.
  Future<Map<String, Object?>> registerFinalAudioForContentId({
    required String projectId,
    required String sourceAudioPath,
    required String originalName,
    int? durationMs,
  }) async {
    final source = File(sourceAudioPath);
    if (!await source.exists()) throw FileSystemException('Final song audio file not found.', sourceAudioPath);
    final extension = p.extension(originalName).isEmpty ? p.extension(sourceAudioPath).toLowerCase() : p.extension(originalName).toLowerCase();
    if (!const {'.wav', '.mp3', '.m4a', '.flac', '.aac', '.ogg'}.contains(extension)) {
      throw ArgumentError('Unsupported final song format. Use WAV, MP3, M4A, FLAC, AAC or OGG.');
    }
    final db = await _database;
    final project = await db.query('ai_music_projects', where: 'id = ?', whereArgs: [projectId], limit: 1);
    if (project.isEmpty) throw StateError('AI Music project not found.');
    final id = 'aimusic-' + DateTime.now().microsecondsSinceEpoch.toString();
    final storage = StorageManager();
    final managed = await storage.allocateMediaFile(id: id, extension: extension, isVideo: false);
    try {
      await source.copy(managed.path);
      final bytes = await managed.length();
      final checksum = await sha256.bind(managed.openRead()).first;
      final now = DateTime.now().toUtc();
      final media = MediaFile(
        id: id,
        mediaType: MediaType.audio,
        originalName: originalName,
        storagePath: managed.path,
        mimeType: extension == '.wav' ? 'audio/wav' : 'audio/' + extension.substring(1),
        fileExtension: extension.substring(1),
        fileSizeBytes: bytes,
        durationMs: durationMs,
        checksumSha256: checksum.toString(),
        importStatus: MediaImportStatus.imported,
        createdAt: now,
        updatedAt: now,
      );
      await MediaLibraryService().register(media);
      await db.update('ai_music_projects', {
        'audio_path': managed.path,
        'content_id_media_file_id': id,
        'status': 'completed',
        'updated_at': now.toIso8601String(),
      }, where: 'id = ?', whereArgs: [projectId]);
    } catch (_) {
      try { await MediaLibraryService().removeRecord(id); } catch (_) {}
      try { await storage.deleteManagedFile(managed.path); } catch (_) {}
      rethrow;
    }

    try {
      await ProcessingQueueService().runFingerprintJob(mediaId: id, mediaType: 'audio');
    } catch (error) {
      return {'mediaFileId': id, 'fingerprintStatus': 'failed', 'fingerprintError': error.toString()};
    }

    // Reuse Content ID's real audio fingerprint matcher for a first-pass
    // recording-level duplicate scan. This is not a melody/composition
    // plagiarism detector; those specialist models are a separate backend task.
    try {
      final scan = await AudioMatchService().scanMatches(id);
      final analyzer = const AiMusicAnalyzer();
      final compositionFeatures = await analyzer.analyze(managed.path);
      final priorChecks = await db.query(
        'originality_checks',
        columns: ['project_id', 'report_json', 'checked_at'],
        where: 'project_id != ?',
        whereArgs: [projectId],
        orderBy: 'checked_at DESC',
        limit: 100,
      );
      final compositionComparisons = <Map<String, Object?>>[];
      for (final prior in priorChecks) {
        try {
          final decoded = jsonDecode(prior['report_json']?.toString() ?? '{}');
          if (decoded is! Map || decoded['compositionFeatures'] is! Map) continue;
          final comparison = analyzer.compare(
            compositionFeatures,
            Map<String, Object?>.from(decoded['compositionFeatures'] as Map),
          );
          compositionComparisons.add({
            'projectId': prior['project_id'],
            ...comparison,
          });
        } catch (_) {
          // Older reports do not contain musical feature vectors.
        }
      }
      compositionComparisons.sort((a, b) =>
        (b['combinedHeuristicSimilarity'] as num).compareTo(
          a['combinedHeuristicSimilarity'] as num));
      final lyricRows = await db.query(
        'ai_music_projects',
        columns: ['id', 'title'],
        where: 'id != ? AND lyrics = ? AND lyrics != ?',
        whereArgs: [projectId, project.single['lyrics'] as String? ?? '', ''],
      );
      final report = <String, Object?>{
        'audioMatches': scan.matches.map((candidate) => {
          'mediaFileId': candidate.media.id,
          'title': candidate.media.originalName,
        }).toList(),
        'comparedAudioCount': scan.comparedCount,
        'skippedAudioCount': scan.skippedCount,
        'exactLyricsMatches': lyricRows,
        'compositionFeatures': compositionFeatures,
        'compositionSimilarityChecks': compositionComparisons.take(20).toList(),
        'scopeNote': 'Includes recording fingerprint matching, exact-lyrics duplicates, and heuristic tempo/rhythm-envelope/pitch-class/energy-shape comparisons against previously analyzed AI Music masters. It is not legal proof of originality; polyphonic melody transcription, stem-wise arrangement and semantic lyric similarity remain outside this analysis.',
      };
      final now = DateTime.now().toUtc().toIso8601String();
      await db.insert('originality_checks', {
        'id': _newId('originality'),
        'project_id': projectId,
        'audio_checksum': (await MediaLibraryService().getById(id))?.checksumSha256,
        'lyrics_similarity': lyricRows.isEmpty ? 0.0 : 1.0,
        'overall_risk': scan.matches.isNotEmpty || lyricRows.isNotEmpty ? 'potential_match' : 'no_match_detected',
        'report_json': jsonEncode(report),
        'checked_at': now,
      });
      return {
        'mediaFileId': id,
        'fingerprintStatus': 'completed',
        'originalityStatus': 'partial_check_complete',
        'audioMatchCount': scan.matches.length,
        'exactLyricsMatchCount': lyricRows.length,
        'compositionComparisons': compositionComparisons.length,
        'highestCompositionSimilarity': compositionComparisons.isEmpty
            ? null
            : compositionComparisons.first['combinedHeuristicSimilarity'],
        'originalityScope': report['scopeNote'],
      };
    } catch (error) {
      return {
        'mediaFileId': id,
        'fingerprintStatus': 'completed',
        'originalityStatus': 'failed',
        'originalityError': error.toString(),
      };
    }
  }


  /// Generates a song on-device and persists the task so interrupted jobs
  /// can be identified and safely retried after the app is restarted.
  Future<Map<String, Object?>> generateProject(String projectId) async {
    final db = await _database;
    final projects = await db.query(
      'ai_music_projects',
      where: 'id = ?',
      whereArgs: [projectId],
      limit: 1,
    );
    if (projects.isEmpty) throw StateError('Song project not found.');
    final project = projects.single;
    String voiceDescription = '';
    String? referenceAudioPath;
    final voiceId = project['voice_profile_id'] as String?;
    if (voiceId != null && voiceId.isNotEmpty) {
      final voices = await db.query(
        'ai_voice_profiles',
        where: 'id = ? AND is_enabled = 1',
        whereArgs: [voiceId],
        limit: 1,
      );
      if (voices.isEmpty) throw StateError('Selected voice profile is no longer available.');
      final voice = voices.single;
      if (voice['profile_type'] == 'built_in') {
        voiceDescription = voice['voice_description'] as String? ?? '';
      } else {
        if ((voice['consent_granted'] as num?)?.toInt() != 1) {
          throw StateError('Permission for this voice reference has been revoked.');
        }
        final samplePath = voice['sample_path']?.toString() ?? '';
        final sample = File(samplePath);
        if (samplePath.isEmpty || !await sample.exists() || await sample.length() == 0) {
          throw FileSystemException('The saved voice reference sample is missing. Add it again in Vocal profiles.', samplePath);
        }
        referenceAudioPath = samplePath;
      }
    }

    final modelKey = project['model_key']?.toString() ?? 'acestep-v15-turbo';
    const supportedModelKeys = {
      'acestep-v15-turbo',
      'acestep-v15-turbo-q8',
      'acestep-v15-sft-q8',
    };
    if (!supportedModelKeys.contains(modelKey)) {
      throw StateError('The selected AI Music model profile is not supported.');
    }
    final durationSeconds = (project['target_duration_seconds'] as num?)?.toInt() ?? 180;
    final instrumental = (project['instrumental'] as num?)?.toInt() == 1;
    final weirdness = ((project['weirdness'] as num?)?.toDouble() ?? 0.35).clamp(0.0, 1.0);
    final styleInfluence = ((project['style_influence'] as num?)?.toDouble() ?? 0.65).clamp(0.0, 1.0);
    final structureItems = <String>[];
    try {
      final decoded = jsonDecode(project['structure_json']?.toString() ?? '[]');
      if (decoded is List) {
        structureItems.addAll(decoded.map((item) => item.toString().trim()).where((item) => item.isNotEmpty));
      }
    } catch (_) {
      // Invalid optional structure metadata must not block song generation.
    }
    final rawLyrics = project['lyrics']?.toString() ?? '';
    final songLyrics = rawLyrics
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .join('\n')
        .trim();
    final promptParts = <String>[
      project['prompt']?.toString() ?? '',
      'Genre: ${project['genre']}.',
      'Mood: ${project['mood']}.',
      'Vocal language: ${project['language']}.',
      if ((project['language']?.toString().toLowerCase().contains('saraiki') ?? false))
        'Use native Saraiki from South Punjab. Preserve the user lyrics and Shahmukhi script; pronounce Saraiki letters and phonemes such as ٻ، ڄ، ݙ، ݨ and ڳ clearly. Do not translate into Urdu, Punjabi or Hindi, and do not switch scripts.',
      'Vocal direction: ${project['vocal_gender']}.',
      if (instrumental) 'Create instrumental music only; do not include vocals.',
      if (structureItems.isNotEmpty) 'Song structure: ${structureItems.join(' → ')}.',
      'Creative variation target: ${(weirdness * 100).round()} out of 100; higher values allow more unexpected musical ideas.',
      'Style adherence target: ${(styleInfluence * 100).round()} out of 100; higher values should follow the requested style more closely.',
      if (voiceDescription.isNotEmpty) 'Original vocal style: $voiceDescription.',
      if ((project['excluded_styles']?.toString() ?? '').trim().isNotEmpty)
        'Avoid: ${project['excluded_styles']}.',
    ].where((part) => part.trim().isNotEmpty).toList();

    final requestedSegments = _buildGenerationSegments(
      caption: promptParts.join(' '),
      lyrics: songLyrics,
      instrumental: instrumental,
      totalDurationSeconds: durationSeconds,
      structureItems: structureItems,
    );
    final resumableRows = await db.query(
      'generation_jobs',
      where: "project_id = ? AND provider_key = ? AND status IN ('running', 'failed')",
      whereArgs: [projectId, 'qvac_on_device'],
      orderBy: 'created_at DESC',
      limit: 5,
    );
    Map<String, Object?>? resumeRow;
    Map<String, Object?>? resumeRequest;
    for (final row in resumableRows) {
      try {
        final decoded = jsonDecode(row['request_json']?.toString() ?? '{}');
        if (decoded is Map && decoded['resumable'] == true &&
            decoded['modelKey'] == modelKey &&
            decoded['segments'] is List) {
          resumeRow = row;
          resumeRequest = Map<String, Object?>.from(decoded);
          break;
        }
      } catch (_) {
        // Older generation jobs are not resumable section manifests.
      }
    }
    final jobId = resumeRow?['id']?.toString() ?? _newId('generation');
    final segmentRequests = resumeRequest == null
        ? requestedSegments
        : (resumeRequest['segments'] as List)
            .whereType<Map>()
            .map((item) => Map<String, Object?>.from(item))
            .toList(growable: false);
    if (segmentRequests.isEmpty) throw StateError('No valid song sections were prepared for generation.');
    final createdAt = DateTime.now().toUtc().toIso8601String();
    final requestManifest = <String, Object?>{
      'resumable': true,
      'manifestVersion': 1,
      'projectId': projectId,
      'modelKey': modelKey,
      'durationSeconds': durationSeconds,
      'instrumental': instrumental,
      'segments': segmentRequests,
    };
    if (resumeRow == null) {
      await db.insert('generation_jobs', {
        'id': jobId,
        'project_id': projectId,
        'provider_key': 'qvac_on_device',
        'model_key': modelKey,
        'status': 'queued',
        'request_json': jsonEncode(requestManifest),
        'progress': 0,
        'created_at': createdAt,
        'updated_at': createdAt,
      });
    } else {
      await db.update('generation_jobs', {
        'status': 'running',
        'error_message': null,
        'updated_at': createdAt,
      }, where: 'id = ?', whereArgs: [jobId]);
    }
    await db.update(
      'ai_music_projects',
      {'status': 'generating', 'updated_at': createdAt},
      where: 'id = ?',
      whereArgs: [projectId],
    );
    _activeGenerationProjectIds.add(projectId);

    final progressSubscription = engineProgress.listen((event) {
      final percent = (event['percent'] as num?)?.toDouble();
      if (percent == null) return;
      unawaited(db.update(
        'generation_jobs',
        {
          'progress': percent.clamp(0.0, 100.0),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [jobId],
      ).then((_) {}));
    });
    try {
      await db.update(
        'generation_jobs',
        {'status': 'running', 'progress': 0, 'updated_at': DateTime.now().toUtc().toIso8601String()},
        where: 'id = ?',
        whereArgs: [jobId],
      );
      final nativeResult = await _nativeChannel.invokeMapMethod<String, dynamic>('generate', {
        'caption': promptParts.join(' '),
        'lyrics': songLyrics,
        'durationSeconds': durationSeconds,
        'instrumental': instrumental,
        'language': project['language']?.toString() ?? 'English',
        'modelKey': modelKey,
        'recoveryJobId': jobId,
        'segments': segmentRequests,
        if (referenceAudioPath != null) 'referenceAudioPath': referenceAudioPath,
      });
      final rawSegments = nativeResult?['segments'];
      if (rawSegments is! List || rawSegments.isEmpty) {
        throw StateError('The on-device engine returned no completed song sections.');
      }
      final segmentPaths = rawSegments.map((item) => item.toString()).toList(growable: false);
      for (final segmentPath in segmentPaths) {
        final file = File(segmentPath);
        if (!await file.exists() || await file.length() <= 44) {
          throw FileSystemException('A saved recovery section is missing or incomplete.', segmentPath);
        }
      }
      final assembled = await StorageManager().allocateMediaFile(
        id: 'aimusic-recovery-$jobId',
        extension: '.wav',
        isVideo: false,
      );
      try {
        await _assembleGeneratedSegments(segmentPaths, assembled);
        final imported = await registerFinalAudioForContentId(
          projectId: projectId,
          sourceAudioPath: assembled.path,
          originalName: 'ai_music_master.wav',
          durationMs: (nativeResult?['durationMs'] as num?)?.toInt(),
        );
        await db.update(
          'generation_jobs',
          {
            'status': 'completed',
            'progress': 100,
            'error_message': null,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [jobId],
        );
        final recoveryDirectory = Directory(p.dirname(segmentPaths.first));
        try { if (await recoveryDirectory.exists()) await recoveryDirectory.delete(recursive: true); } catch (_) {}

    AppRefreshController.notifyChanged();
          return <String, Object?>{
          ...imported,
          'generationJobId': jobId,
          'generationStatus': 'completed',
          'resumed': resumeRow != null,
          'segmentsGenerated': segmentPaths.length,
          'engine': nativeResult?['engine'] ?? 'QVAC ACE-Step 1.5',
          'offline': nativeResult?['offline'] ?? true,
          'performanceTier': nativeResult?['performanceTier'],
          'modelFit': nativeResult?['modelFit'] ?? 'unknown',
        };
      } finally {
        try { if (await assembled.exists()) await assembled.delete(); } catch (_) {}
      }
    } catch (error) {
      final cancelled = error is PlatformException && error.code == 'CANCELLED';
      final jobStatus = cancelled ? 'cancelled' : 'failed';
      final errorText = error.toString();
      await db.update(
        'generation_jobs',
        {
          'status': jobStatus,
          'error_message': errorText.length > 1000 ? errorText.substring(0, 1000) : errorText,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [jobId],
      );
      await db.update(
        'ai_music_projects',
        {
          'status': cancelled ? 'draft' : 'failed',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [projectId],
      );
      rethrow;
    } finally {
      await progressSubscription.cancel();
      _activeGenerationProjectIds.remove(projectId);
    }
  }

  List<Map<String, Object?>> _buildGenerationSegments({
    required String caption,
    required String lyrics,
    required bool instrumental,
    required int totalDurationSeconds,
    required List<String> structureItems,
  }) {
    final segmentCount = ((totalDurationSeconds + 59) ~/ 60)
        .clamp(1, (totalDurationSeconds ~/ 15).clamp(1, 32))
        .toInt();
    final baseDuration = totalDurationSeconds ~/ segmentCount;
    final remainder = totalDurationSeconds % segmentCount;
    final lyricParts = instrumental
        ? List<String>.filled(segmentCount, '[Instrumental]')
        : _partitionLyrics(lyrics, segmentCount);
    return List<Map<String, Object?>>.generate(segmentCount, (index) {
      final sectionDuration = baseDuration + (index < remainder ? 1 : 0);
      final sectionName = structureItems.isEmpty
          ? 'song section ${index + 1}'
          : structureItems[index % structureItems.length];
      final sectionLyrics = instrumental
          ? '[Instrumental]'
          : (lyricParts[index].trim().isEmpty ? lyrics : lyricParts[index].trim());
      return <String, Object?>{
        'index': index,
        'durationSeconds': sectionDuration,
        'caption': [
          caption,
          'This is section ${index + 1} of $segmentCount of one continuous song.',
          'Section role: $sectionName.',
          'Keep tempo, key, harmony, sound palette, vocal identity and production coherent with the other sections.',
          if (index > 0) 'Do not restart with a new intro; continue the musical development naturally.',
          if (index < segmentCount - 1) 'Leave a natural transition into the next section.',
        ].join(' '),
        'lyrics': sectionLyrics,
      };
    }, growable: false);
  }

  List<String> _partitionLyrics(String lyrics, int count) {
    final sectionBlocks = lyrics
        .split(RegExp(r'(?=\[(?:Verse|Chorus|Pre-Chorus|Bridge|Outro|Intro|Final Chorus)[^\]]*\])', caseSensitive: false))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    final source = sectionBlocks.length >= count
        ? sectionBlocks
        : lyrics.split(RegExp(r'\r?\n')).map((line) => line.trim()).where((line) => line.isNotEmpty).toList();
    if (source.isEmpty) return List<String>.filled(count, lyrics);
    final groups = List<String>.filled(count, '');
    for (var i = 0; i < source.length; i++) {
      final group = ((i * count) ~/ source.length).clamp(0, count - 1).toInt();
      groups[group] = groups[group].isEmpty ? source[i] : '${groups[group]}\n${source[i]}';
    }
    return groups;
  }

  Future<void> _assembleGeneratedSegments(List<String> paths, File output) async {
    if (paths.isEmpty) throw StateError('No generated sections to assemble.');
    if (paths.length == 1) {
      await File(paths.single).copy(output.path);
      return;
    }
    final inputs = <String>[];
    final filters = <String>[];
    for (var i = 0; i < paths.length; i++) {
      inputs.add('-i ${_quoteShell(paths[i])}');
      filters.add('[$i:a]aresample=44100,aformat=channel_layouts=stereo[a$i]');
    }
    final labels = List.generate(paths.length, (i) => '[a$i]').join();
    filters.add('$labels concat=n=${paths.length}:v=0:a=1[out]');
    final command = [
      '-y', ...inputs, '-filter_complex', _quoteShell(filters.join(';')),
      '-map "[out]"', '-c:a pcm_s16le', _quoteShell(output.path),
    ].join(' ');
    final session = await FFmpegKit.execute(command);
    if (!ReturnCode.isSuccess(await session.getReturnCode()) ||
        !await output.exists() || await output.length() <= 44) {
      final details = await session.getOutput();
      try { if (await output.exists()) await output.delete(); } catch (_) {}
      throw StateError('Could not assemble recovered song sections: ${details ?? 'FFmpeg failed.'}');
    }
  }

  String _quoteShell(String value) => "'${value.replaceAll("'", "'\\''")}'";
  /// Generates a replacement section as a new editable DAW clip.
  /// The original master and existing clips are never overwritten.
  Future<Map<String, Object?>> regenerateSectionClip({
    required String projectId,
    required String sectionTitle,
    required String lyrics,
    required String direction,
    required int durationSeconds,
  }) async {
    final title = sectionTitle.trim();
    if (title.isEmpty) throw ArgumentError('Enter a section name.');
    if (durationSeconds < 15 || durationSeconds > 120) {
      throw ArgumentError('A replacement section must be 15 to 120 seconds.');
    }
    final db = await _database;
    final rows = await db.query('ai_music_projects', where: 'id = ?',
      whereArgs: [projectId], limit: 1);
    if (rows.isEmpty) throw StateError('Song project not found.');
    final project = rows.single;
    final instrumental = (project['instrumental'] as num?)?.toInt() == 1;
    if (!instrumental && lyrics.trim().isEmpty) {
      throw ArgumentError('Add the lyrics for this vocal section.');
    }
    final modelKey = project['model_key']?.toString() ?? 'acestep-v15-turbo';
    const allowedModels = {'acestep-v15-turbo', 'acestep-v15-turbo-q8', 'acestep-v15-sft-q8'};
    if (!allowedModels.contains(modelKey)) throw StateError('The project model profile is not supported.');

    String voiceDescription = '';
    String? referenceAudioPath;
    final voiceId = project['voice_profile_id']?.toString();
    if (voiceId != null && voiceId.isNotEmpty) {
      final voices = await db.query('ai_voice_profiles', where: 'id = ? AND is_enabled = 1',
        whereArgs: [voiceId], limit: 1);
      if (voices.isEmpty) throw StateError('The selected voice profile is no longer available.');
      final voice = voices.single;
      if (voice['profile_type'] == 'built_in') {
        voiceDescription = voice['voice_description']?.toString() ?? '';
      } else {
        if ((voice['consent_granted'] as num?)?.toInt() != 1) {
          throw StateError('Permission for this voice reference has been revoked.');
        }
        final path = voice['sample_path']?.toString() ?? '';
        final sample = File(path);
        if (path.isEmpty || !await sample.exists() || await sample.length() == 0) {
          throw FileSystemException('The authorized voice reference is missing.', path);
        }
        referenceAudioPath = path;
      }
    }

    final caption = [
      project['prompt']?.toString() ?? '',
      'Generate only the musical section named $title.',
      'Genre: ${project['genre']}. Mood: ${project['mood']}. Language: ${project['language']}.',
      if ((project['language']?.toString().toLowerCase().contains('saraiki') ?? false))
        'Keep this section in native Saraiki from South Punjab, preserve Shahmukhi lyrics and Saraiki phonemes, and do not substitute Urdu/Punjabi/Hindi wording.',
      'Vocal direction: ${project['vocal_gender']}.',
      if (voiceDescription.isNotEmpty) 'Original vocal style: $voiceDescription.',
      if (direction.trim().isNotEmpty) 'Section direction: ${direction.trim()}.',
      if (instrumental) 'Instrumental section only; do not generate vocals.',
      'Make this section musically coherent and suitable for editing into the existing song. Do not claim to reproduce the original recording.',
    ].where((part) => part.trim().isNotEmpty).join(' ');
    final native = await _nativeChannel.invokeMapMethod<String, dynamic>('generate', {
      'caption': caption,
      'lyrics': instrumental ? '[Instrumental]' : lyrics.trim(),
      'durationSeconds': durationSeconds,
      'instrumental': instrumental,
      'language': project['language']?.toString() ?? 'English',
      'modelKey': modelKey,
      if (referenceAudioPath != null) 'referenceAudioPath': referenceAudioPath,
    });
    final audioPath = native?['path']?.toString();
    if (audioPath == null || audioPath.isEmpty) {
      throw StateError('The on-device engine did not return a section audio file.');
    }
    try {
      final trackId = await AiMusicDawService(database: _providedDatabase).addAudioTrack(
        projectId: projectId,
        sourcePath: audioPath,
        displayName: '$title (replacement take)',
      );
      return {
        'trackId': trackId,
        'sectionTitle': title,
        'durationSeconds': native?['durationSeconds'] ?? durationSeconds,
        'offline': native?['offline'] ?? true,
      };
    } finally {
      try {
        final generated = File(audioPath);
        if (await generated.exists()) await generated.delete();
      } catch (_) {}
    }
  }

  Future<Map<String, Object?>?> latestOriginalityReport(String projectId) async {
    final rows = await (await _database).query(
      'originality_checks',
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'checked_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = Map<String, Object?>.from(rows.first);
    final raw = row['report_json'] as String? ?? '{}';
    final decoded = jsonDecode(raw);
    row['report'] = decoded is Map<String, dynamic> ? decoded : <String, Object?>{};
    return row;
  }

}