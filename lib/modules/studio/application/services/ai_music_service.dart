import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:path_provider/path_provider.dart';
import 'local_ai_music_engine.dart';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/entities/media_file.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'media_library_service.dart';
import 'processing_queue_service.dart';
import 'audio_match_service.dart';
import '../../domain/entities/ai_music_project.dart';
import '../../domain/entities/ai_voice_profile.dart';
import '../../infrastructure/database/ai_music_database_manager.dart';

/// AI Music local data boundary. Generation is unavailable until a licensed
/// self-hosted ACE-Step engine is configured on the secure backend.
class AiMusicService {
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
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) throw ArgumentError('A song project title is required.');
    if (prompt.trim().isEmpty && lyrics.trim().isEmpty) throw ArgumentError('Add a song description or lyrics before saving.');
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
      'id': project.id, 'title': project.title, 'prompt': project.prompt, 'lyrics': project.lyrics,
      'genre': project.genre, 'language': project.language, 'mood': project.mood,
      'voice_profile_id': project.voiceProfileId, 'model_key': modelKey,
      'target_duration_seconds': targetDurationSeconds, 'instrumental': instrumental ? 1 : 0,
      'vocal_gender': vocalGender, 'weirdness': weirdness, 'style_influence': styleInfluence,
      'excluded_styles': excludedStyles.trim(), 'structure_json': structureJson,
      'status': 'draft', 'created_at': now.toIso8601String(), 'updated_at': now.toIso8601String(),
    });
    return project;
  }

  Future<List<AiMusicProject>> listProjects() async {
    final rows = await (await _database).query('ai_music_projects', orderBy: 'updated_at DESC', limit: 200);
    return rows.map(AiMusicProject.fromMap).toList(growable: false);
  }

  Future<AiVoiceProfile> addVoiceProfile({
    required String displayName, required String ownerName, required String samplePath,
    required String consentScope,
  }) async {
    if (displayName.trim().isEmpty || ownerName.trim().isEmpty) throw ArgumentError('Voice profile and voice owner names are required.');
    if (samplePath.trim().isEmpty || consentScope.trim().isEmpty) throw ArgumentError('A voice sample and explicit permission scope are required.');
    final db = await _database;
    final now = DateTime.now().toUtc();
    final profile = AiVoiceProfile(
      id: _newId('voice'), displayName: displayName.trim(), ownerName: ownerName.trim(),
      samplePath: samplePath, consentGranted: true, consentScope: consentScope.trim(),
      createdAt: now, updatedAt: now, profileType: 'custom', category: 'Custom voice',
      voiceDescription: 'Owner-authorized custom voice sample',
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
  /// Registers a finished AI Music master in Studio's shared media catalogue,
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
        'scopeNote': 'Audio fingerprint similarity and exact-lyrics duplicate check only. Melody, rhythm, arrangement and semantic lyric similarity require specialist analysis.',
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


  /// Runs a real generation job through the authenticated, self-hosted ACE-Step gateway.
  /// The generated master is imported into Studio and fingerprinted before returning.
  Future<Map<String, Object?>> generateProject(String projectId) async {
    final db = await _database;
    final projects = await db.query('ai_music_projects', where: 'id = ?', whereArgs: [projectId], limit: 1);
    if (projects.isEmpty) throw StateError('Song project not found.');
    final project = projects.single;
    String voiceDescription = '';
    final voiceId = project['voice_profile_id'] as String?;
    if (voiceId != null && voiceId.isNotEmpty) {
      final voices = await db.query('ai_voice_profiles', where: 'id = ? AND is_enabled = 1', whereArgs: [voiceId], limit: 1);
      if (voices.isEmpty) throw StateError('Selected voice profile is no longer available.');
      final voice = voices.single;
      if (voice['profile_type'] != 'built_in') {
        throw StateError('Custom voice conditioning is not connected yet. Choose an original built-in voice profile for this generation.');
      }
      voiceDescription = voice['voice_description'] as String? ?? '';
    }

    final localEngine = LocalAiMusicEngine();
    final localBaseUrl = await localEngine.configuredBaseUrl;
    if (localBaseUrl != null && localBaseUrl.isNotEmpty) {
      final localJobId = _newId('generation');
      final now = DateTime.now().toUtc().toIso8601String();
      await db.insert('generation_jobs', {
        'id': localJobId,
        'project_id': projectId,
        'provider_key': 'local-ace-step-lan',
        'model_key': project['model_key'],
        'status': 'queued',
        'request_json': jsonEncode({
          'projectId': projectId,
          'engineMode': 'local_lan',
          'durationSeconds': project['target_duration_seconds'],
        }),
        'progress': 0,
        'created_at': now,
        'updated_at': now,
      });
      await db.update('ai_music_projects',
          {'status': 'generating', 'updated_at': now},
          where: 'id = ?', whereArgs: [projectId]);
      File? generatedFile;
      try {
        await db.update('generation_jobs', {
          'status': 'running',
          'progress': 5,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, where: 'id = ?', whereArgs: [localJobId]);
        generatedFile = await localEngine.generate(
          prompt: [
            project['prompt'] as String? ?? '',
            'Genre: ${project['genre']}. Language: ${project['language']}. Mood: ${project['mood']}.',
            voiceDescription.isEmpty ? '' : 'Original vocal direction: $voiceDescription.',
            (project['excluded_styles'] as String? ?? '').isEmpty
                ? ''
                : 'Avoid these styles: ${project['excluded_styles']}.',
            (project['instrumental'] as int? ?? 0) == 1
                ? 'Instrumental only. No singing or vocals.'
                : '',
            'Create an original composition; do not imitate a named artist or reproduce a known song.',
          ].where((part) => part.isNotEmpty).join(' '),
          lyrics: project['lyrics'] as String? ?? '',
          language: project['language'] as String? ?? 'Saraiki',
          durationSeconds: project['target_duration_seconds'] as int? ?? 180,
          instrumental: (project['instrumental'] as int? ?? 0) == 1,
          modelKey: project['model_key'] as String? ?? 'acestep-v15-turbo',
          outputName: '${project['title']}.mp3',
        );
        final imported = await registerFinalAudioForContentId(
          projectId: projectId,
          sourceAudioPath: generatedFile.path,
          originalName: '${project['title']}.mp3',
        );
        await db.update('generation_jobs', {
          'status': 'completed',
          'progress': 100,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, where: 'id = ?', whereArgs: [localJobId]);
        return {'jobId': localJobId, 'engineMode': 'local_lan', ...imported};
      } catch (error) {
        await db.update('generation_jobs', {
          'status': 'failed',
          'error_message': error.toString(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, where: 'id = ?', whereArgs: [localJobId]);
        await db.update('ai_music_projects', {
          'status': 'failed',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, where: 'id = ?', whereArgs: [projectId]);
        rethrow;
      } finally {
        if (generatedFile != null) {
          try { await generatedFile.delete(); } catch (_) {}
        }
        localEngine.dispose();
      }
    }
    localEngine.dispose();

    final requestData = <String, Object?>{
      'title': project['title'],
      'prompt': project['prompt'],
      'lyrics': project['lyrics'],
      'genre': project['genre'],
      'language': project['language'],
      'mood': project['mood'],
      'durationSeconds': project['target_duration_seconds'],
      'instrumental': (project['instrumental'] as int? ?? 0) == 1,
      'modelKey': project['model_key'],
      'excludedStyles': project['excluded_styles'] ?? '',
      'voiceDescription': voiceDescription,
    };
    final created = await FirebaseFunctions.instance
        .httpsCallable('createAiMusicGeneration')
        .call<Map<String, dynamic>>(requestData);
    final remoteJobId = created.data['jobId'] as String?;
    if (remoteJobId == null || remoteJobId.isEmpty) {
      throw StateError('Secure music backend did not return a generation job ID.');
    }

    final localJobId = _newId('generation');
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('generation_jobs', {
      'id': localJobId,
      'project_id': projectId,
      'provider_key': 'ace-step-1.5',
      'model_key': project['model_key'],
      'status': 'queued',
      'request_json': jsonEncode(requestData),
      'provider_job_id': remoteJobId,
      'progress': 0,
      'created_at': now,
      'updated_at': now,
    });
    await db.update('ai_music_projects', {'status': 'generating', 'updated_at': now},
        where: 'id = ?', whereArgs: [projectId]);

    try {
      for (var attempt = 0; attempt < 180; attempt++) {
        await Future<void>.delayed(const Duration(seconds: 5));
        final response = await FirebaseFunctions.instance
            .httpsCallable('getAiMusicGenerationStatus')
            .call<Map<String, dynamic>>({'jobId': remoteJobId});
        final data = response.data;
        final status = data['status'] as String? ?? 'running';
        final progress = (data['progress'] as num?)?.toDouble() ?? 0;
        await db.update('generation_jobs', {
          'status': status == 'completed' ? 'completed' : status == 'failed' ? 'failed' : 'running',
          'progress': progress.clamp(0, 100),
          'error_message': data['error']?.toString(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, where: 'id = ?', whereArgs: [localJobId]);

        if (status == 'failed') {
          throw StateError(data['error']?.toString() ?? 'AI music generation failed.');
        }
        if (status == 'completed') {
          final audioUrl = data['audioUrl'] as String?;
          if (audioUrl == null || audioUrl.isEmpty) throw StateError('Generated audio URL is missing.');
          final storage = StorageManager();
          final tempId = _newId('ai-master');
          final outputName = data['fileName'] as String? ?? '${project['title']}.mp3';
          final outputExtension = p.extension(outputName).isEmpty ? '.mp3' : p.extension(outputName).toLowerCase();
          final tempFile = await storage.allocateMediaFile(id: tempId, extension: outputExtension, isVideo: false);
          final client = HttpClient();
          try {
            final request = await client.getUrl(Uri.parse(audioUrl));
            final audioResponse = await request.close();
            if (audioResponse.statusCode != HttpStatus.ok) {
              throw HttpException('Could not download generated master (HTTP ${audioResponse.statusCode}).');
            }
            await audioResponse.pipe(tempFile.openWrite());
          } finally {
            client.close(force: true);
          }
          try {
            final imported = await registerFinalAudioForContentId(
              projectId: projectId,
              sourceAudioPath: tempFile.path,
              originalName: outputName,
            );
            await db.update('generation_jobs', {
              'status': 'completed',
              'progress': 100,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            }, where: 'id = ?', whereArgs: [localJobId]);
            return {'jobId': localJobId, 'providerJobId': remoteJobId, ...imported};
          } finally {
            try { await storage.deleteManagedFile(tempFile.path); } catch (_) {}
          }
        }
      }
      throw TimeoutException('Song generation is taking longer than expected. The server job may still be running.');
    } catch (error) {
      await db.update('generation_jobs', {
        'status': 'failed',
        'error_message': error.toString(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, where: 'id = ?', whereArgs: [localJobId]);
      await db.update('ai_music_projects', {
        'status': 'failed',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, where: 'id = ?', whereArgs: [projectId]);
      rethrow;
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