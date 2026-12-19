import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/ai_music/application/services/ai_music_service.dart';
import 'package:my_finance/modules/space/ai_music/application/services/ai_music_daw_service.dart';
import 'package:my_finance/modules/space/ai_music/infrastructure/database/ai_music_database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late AiMusicService service;

  setUpAll(() { sqfliteFfiInit(); });

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AiMusicDatabaseSchema.create(database, AiMusicDatabaseSchema.version);
    service = AiMusicService(database: database);
  });

  tearDown(() async { await database.close(); });

  test('AI Music schema is independent and seeds original style profiles', () async {
    final tables = await database.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    final names = tables.map((row) => row['name']).toSet();
    expect(names, contains('ai_music_projects'));
    expect(names, contains('generation_jobs'));
    expect(names, contains('originality_checks'));
    expect(names, contains('recordings'));
    expect(names, isNot(contains('media_files')));
    final profiles = await service.listVoiceProfiles(includeBuiltIn: true);
    expect(profiles.length, greaterThanOrEqualTo(8));
    expect(profiles.any((profile) => profile.category == 'Saraiki Folk'), isTrue);
  });

  test('song title is optional and is derived from the prompt', () async {
    final project = await service.createProject(
      title: ' ',
      prompt: 'A soulful Saraiki folk song about home and longing\nWith warm dholak and expressive vocals',
      lyrics: '',
      genre: 'Saraiki Folk',
      language: 'Saraiki',
      mood: 'Emotional',
    );
    expect(project.title, 'A soulful Saraiki folk song about home and longing');
    expect((await service.listProjects()).single.title, project.title);
  });

  test('restores the generated audio path for in-library playback', () async {
    final project = await service.createProject(
      title: 'Playback test',
      prompt: 'Short test song',
      lyrics: '[Chorus] Hello world',
      genre: 'Pop',
      language: 'English',
      mood: 'Happy',
    );
    await database.update(
      'ai_music_projects',
      {'audio_path': '/test/ai_music_master.wav', 'status': 'completed'},
      where: 'id = ?',
      whereArgs: [project.id],
    );
    final restored = (await service.listProjects()).single;
    expect(restored.audioPath, '/test/ai_music_master.wav');
    expect(restored.status, 'completed');
  });

  test('creates and lists an advanced song project', () async {
    final project = await service.createProject(
      title: 'Saraiki test song',
      prompt: 'Natural Saraiki folk song with tumbi and dholak',
      lyrics: 'Original lyrics',
      genre: 'Saraiki Folk',
      language: 'Saraiki',
      mood: 'Emotional',
      modelKey: 'v6',
      targetDurationSeconds: 240,
      weirdness: .3,
      styleInfluence: .7,
    );
    expect(project.status, 'draft');
    expect(project.language, 'Saraiki');
    expect(project.targetDurationSeconds, 240);
    expect((await service.listProjects()).single.title, 'Saraiki test song');
  });

  test('requires a valid consented voice reference before assigning it', () async {
    final sample = File('${Directory.systemTemp.path}/ai_music_voice_reference_test.wav');
    await sample.writeAsBytes([0, 0, 0, 0], flush: true);
    final profile = await service.addVoiceProfile(
      displayName: 'My voice',
      ownerName: 'Voice owner',
      samplePath: sample.path,
      consentScope: 'Authorized AI singing reference conditioning',
    );
    final project = await service.createProject(
      title: 'Voice test', prompt: 'A melody', lyrics: '',
      genre: 'Pop', language: 'English', mood: 'Happy',
      voiceProfileId: profile.id,
    );
    expect(project.voiceProfileId, profile.id);
    await service.revokeVoiceConsent(profile.id);
    expect((await service.listVoiceProfiles()).where((v) => v.id == profile.id), isEmpty);
    expect((await service.listProjects()).single.voiceProfileId, isNull);
    await sample.delete();
  });

  test('AI Music schema includes trim metadata and persistent MIDI notes', () async {
    final tables = await database.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    expect(tables.map((row) => row['name']), contains('ai_music_midi_notes'));
    final columns = await database.rawQuery('PRAGMA table_info(ai_music_tracks)');
    expect(columns.map((row) => row['name']), containsAll(['trim_start_ms', 'trim_end_ms']));
  });

  test('DAW MIDI notes persist per project and reject invalid values', () async {
    final project = await service.createProject(
      title: 'MIDI persistence', prompt: 'Instrumental demo', lyrics: '',
      genre: 'Electronic', language: 'English', mood: 'Energetic',
    );
    final daw = AiMusicDawService(database: database);
    final notes = [
      {'pitch': 60, 'start': 0, 'length': 2, 'velocity': 100},
      {'pitch': 67, 'start': 4, 'length': 1, 'velocity': 85},
    ];
    await daw.saveMidiNotes(project.id, notes);
    expect(await daw.midiNotes(project.id), notes);
    await expectLater(
      daw.saveMidiNotes(project.id, [
        {'pitch': 200, 'start': 0, 'length': 1, 'velocity': 90},
      ]),
      throwsArgumentError,
    );
    expect(await daw.midiNotes(project.id), notes);
  });

  test('MIDI piano roll renders a playable, bounded PCM WAV preview', () async {
    final project = await service.createProject(
      title: 'MIDI preview', prompt: 'Local synth test', lyrics: '',
      genre: 'Electronic', language: 'English', mood: 'Calm',
    );
    final daw = AiMusicDawService(database: database);
    final wav = daw.buildMidiPreviewWav(
      notes: [
        {'pitch': 60, 'start': 0, 'length': 2, 'velocity': 100},
        {'pitch': 67, 'start': 2, 'length': 1, 'velocity': 90},
      ],
      tempoBpm: 110,
    );
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(wav.length, greaterThan(44));
    expect(wav.sublist(44).any((sample) => sample != 0), isTrue);
    expect(() => daw.buildMidiPreviewWav(notes: [], tempoBpm: 110), throwsStateError);
    expect(() => daw.buildMidiPreviewWav(
      notes: [{'pitch': 60, 'start': 0, 'length': 1, 'velocity': 90}],
      tempoBpm: 20,
    ), throwsArgumentError);
    expect(project.id, isNotEmpty);
  });

  test('DAW trim ranges are persisted and invalid ranges are rejected', () async {
    final project = await service.createProject(
      title: 'Trim editing', prompt: 'Audio edit test', lyrics: '',
      genre: 'Folk', language: 'Saraiki', mood: 'Calm',
    );
    await database.insert('ai_music_tracks', {
      'id': 'trim-track-1',
      'project_id': project.id,
      'display_name': 'Imported take.wav',
      'file_path': '/tmp/not-needed-for-metadata-test.wav',
      'gain': 1.0, 'pan': 0.0, 'offset_ms': 0,
      'muted': 0, 'solo': 0, 'effects_json': '{}',
      'sort_order': 0, 'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    final daw = AiMusicDawService(database: database);
    await daw.setTrackTrim(id: 'trim-track-1', startMs: 1250, endMs: 9800);
    final row = (await daw.tracks(project.id)).single;
    expect(row['trim_start_ms'], 1250);
    expect(row['trim_end_ms'], 9800);
    await expectLater(
      daw.setTrackTrim(id: 'trim-track-1', startMs: 9800, endMs: 1250),
      throwsArgumentError,
    );
    final unchanged = (await daw.tracks(project.id)).single;
    expect(unchanged['trim_start_ms'], 1250);
    expect(unchanged['trim_end_ms'], 9800);
  });

  test('recovers queued and running generation jobs after app restart', () async {
    final project = await service.createProject(
      title: 'Interrupted generation',
      prompt: 'A Saraiki folk song',
      lyrics: '',
      genre: 'Saraiki Folk',
      language: 'Saraiki',
      mood: 'Emotional',
    );
    final now = DateTime.now().toUtc().toIso8601String();
    for (final status in ['queued', 'running']) {
      await database.insert('generation_jobs', {
        'id': 'job-$status',
        'project_id': project.id,
        'provider_key': 'qvac_on_device',
        'model_key': 'acestep-v15-turbo',
        'status': status,
        'request_json': '{"projectId":"${project.id}"}',
        'progress': status == 'running' ? 35 : 0,
        'created_at': now,
        'updated_at': now,
      });
    }
    await database.update(
      'ai_music_projects',
      {'status': 'generating'},
      where: 'id = ?',
      whereArgs: [project.id],
    );

    expect(await service.recoverInterruptedGenerationJobs(), 2);
    final jobs = await database.query(
      'generation_jobs',
      where: 'project_id = ?',
      whereArgs: [project.id],
      orderBy: 'id',
    );
    expect(jobs.map((row) => row['status']), everyElement('failed'));
    expect(jobs.first['error_message'], contains('app restart'));
    final recoveredProject = (await database.query(
      'ai_music_projects',
      where: 'id = ?',
      whereArgs: [project.id],
    )).single;
    expect(recoveredProject['status'], 'failed');
    expect(await service.recoverInterruptedGenerationJobs(), 0);
  });

  test('generation request is transparently blocked when provider is absent', () async {
    final project = await service.createProject(
      title: 'Not generated', prompt: 'A prompt', lyrics: '',
      genre: 'Pop', language: 'Urdu', mood: 'Happy',
    );
    final request = await service.createGenerationRequest(project.id);
    expect(request['status'], 'blocked');
    expect((request['reason'] as String), contains('provider is configured'));
  });

  test('DAW volume automation persists with track effects metadata', () async {
    final project = await service.createProject(
      title: 'Automation', prompt: 'Volume envelope test', lyrics: '',
      genre: 'Electronic', language: 'English', mood: 'Calm',
    );
    await database.insert('ai_music_tracks', {
      'id': 'automation-track', 'project_id': project.id,
      'display_name': 'Automation take.wav', 'file_path': '/tmp/automation.wav',
      'gain': 1.0, 'pan': 0.0, 'offset_ms': 0, 'muted': 0, 'solo': 0,
      'effects_json': '{"highpass":120,"compressor":true}',
      'sort_order': 0, 'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    final daw = AiMusicDawService(database: database);
    final points = [
      {'time': 0.0, 'gain': 1.0},
      {'time': 8.0, 'gain': 0.35},
      {'time': 16.0, 'gain': 1.2},
    ];
    await daw.setVolumeAutomation('automation-track', points);
    expect(await daw.volumeAutomation('automation-track'), points);
    final row = (await daw.tracks(project.id)).single;
    expect(row['effects_json'], contains('highpass'));
    expect(row['effects_json'], contains('volumeAutomation'));
    await expectLater(
      daw.setVolumeAutomation('automation-track', [
        {'time': 2.0, 'gain': 1.0}, {'time': 1.0, 'gain': 0.5},
      ]),
      throwsArgumentError,
    );
  });

  test('DAW timeline reorder persists the dragged clip order', () async {
    final project = await service.createProject(
      title: 'Timeline reorder', prompt: 'Reorder clips', lyrics: '',
      genre: 'Electronic', language: 'English', mood: 'Calm',
    );
    for (var i = 0; i < 3; i++) {
      await database.insert('ai_music_tracks', {
        'id': 'track-$i', 'project_id': project.id,
        'display_name': 'Track $i.wav', 'file_path': '/tmp/track-$i.wav',
        'gain': 1.0, 'pan': 0.0, 'offset_ms': 0, 'muted': 0, 'solo': 0,
        'effects_json': '{}', 'sort_order': i,
        'created_at': DateTime.now().toUtc().add(Duration(microseconds: i)).toIso8601String(),
      });
    }
    final daw = AiMusicDawService(database: database);
    await daw.reorderTracks(project.id, 0, 3);
    final rows = await daw.tracks(project.id);
    expect(rows.map((row) => row['id']).toList(), ['track-1', 'track-2', 'track-0']);
    expect(rows.map((row) => row['sort_order']).toList(), [0, 1, 2]);
  });

  test('MIDI export writes percussion bank and channel 10 when requested', () async {
    // MIDI export writes a real file. Give the service an isolated test directory
    // instead of invoking path_provider's Android platform channel in this test.
    final tempRoot = await Directory.systemTemp.createTemp('ai_music_midi_export_');
    final daw = AiMusicDawService(
      database: database,
      storage: StorageManager(rootDirectory: tempRoot),
    );
    try {
      final file = await daw.exportMidi(
        notes: [{'pitch': 36, 'start': 0, 'length': 1, 'velocity': 100}],
        instrumentProgram: 0,
        midiChannel: 9,
        bank: 128,
      );
      final bytes = await file.readAsBytes();
      expect(bytes, containsAll([0xB9, 0x00, 0x01, 0xB9, 0x20, 0x00, 0xC9, 0x90 | 9, 36]));
    } finally {
      await tempRoot.delete(recursive: true);
    }
  });

  test('MIDI export rejects invalid channel and bank values', () async {
    final daw = AiMusicDawService(database: database);
    final notes = [{'pitch': 36, 'start': 0, 'length': 1, 'velocity': 90}];
    await expectLater(daw.exportMidi(notes: notes, midiChannel: 16), throwsArgumentError);
    await expectLater(daw.exportMidi(notes: notes, bank: 16384), throwsArgumentError);
  });

  test('MIDI preview renders every built-in lightweight instrument preset', () async {
    final daw = AiMusicDawService(database: database);
    final notes = [{'pitch': 60, 'start': 0, 'length': 1, 'velocity': 90}];
    final outputs = [for (var program = 0; program < 6; program++)
      daw.buildMidiPreviewWav(notes: notes, instrumentProgram: program)];
    expect(outputs, hasLength(6));
    for (final wav in outputs) {
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(wav.sublist(44).any((sample) => sample != 0), isTrue);
    }
    expect(() => daw.buildMidiPreviewWav(notes: notes, instrumentProgram: 6), throwsArgumentError);
  });

  test('rejects a custom voice without an explicit permission scope', () async {
    await expectLater(service.addVoiceProfile(
      displayName: 'Unapproved', ownerName: 'Owner',
      samplePath: '/audio/sample.wav', consentScope: ' ',
    ), throwsArgumentError);
  });
}