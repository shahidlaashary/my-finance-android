import 'package:my_finance/core/services/app_refresh_service.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffmpeg_kit_flutter_new_full/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../infrastructure/database/ai_music_database_manager.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';

/// On-device multitrack mixing, effects processing and Standard MIDI export.
/// Runs AI Music DAW project operations, including arrangement and audio rendering.
/// Project state is persisted separately from the rendered media files.
class AiMusicDawService {
  AiMusicDawService({Database? database, StorageManager? storage})
      : _providedDatabase = database, _storage = storage ?? StorageManager();

  final Database? _providedDatabase;
  final StorageManager _storage;
  Future<Database> get _db async =>
      _providedDatabase ?? AiMusicDatabaseManager.instance.initialize();

  String _id(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(99999)}';

  Future<String> addAudioTrack({
    required String projectId,
    required String sourcePath,
    required String displayName,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists() || await source.length() == 0) {
      throw FileSystemException('Selected audio file is missing or empty.', sourcePath);
    }
    final ext = p.extension(displayName).isEmpty
        ? p.extension(sourcePath).toLowerCase()
        : p.extension(displayName).toLowerCase();
    if (!const {'.wav', '.mp3', '.m4a', '.flac', '.aac', '.ogg'}.contains(ext)) {
      throw ArgumentError('Use WAV, MP3, M4A, FLAC, AAC or OGG audio.');
    }
    final id = _id('dawtrack');
    final target = await _storage.allocateMediaFile(id: id, extension: ext, isVideo: false);
    try {
      await source.copy(target.path);
      final db = await _db;
      final nextOrder = Sqflite.firstIntValue(await db.rawQuery(
        'SELECT COALESCE(MAX(sort_order), -1) + 1 FROM ai_music_tracks WHERE project_id = ?',
        [projectId],
      )) ?? 0;
      await db.insert('ai_music_tracks', {
        'id': id, 'project_id': projectId, 'display_name': displayName,
        'file_path': target.path, 'gain': 1.0, 'pan': 0.0, 'offset_ms': 0,
        'muted': 0, 'solo': 0, 'effects_json': '{}', 'sort_order': nextOrder,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      return id;
    } catch (_) {
      await _storage.deleteManagedFile(target.path);
      rethrow;
    }
  }

  Future<List<Map<String, Object?>>> tracks(String projectId) async =>
      (await _db).query('ai_music_tracks', where: 'project_id = ?',
          whereArgs: [projectId], orderBy: 'sort_order ASC, created_at ASC');

  /// Creates a small cached waveform thumbnail using the bundled local FFmpeg runtime.
  /// The thumbnail is temporary UI data; it never modifies the source recording.
  Future<File?> waveformPreview(String trackId) async {
    final rows = await (await _db).query('ai_music_tracks', columns: ['file_path'],
      where: 'id = ?', whereArgs: [trackId], limit: 1);
    if (rows.isEmpty) return null;
    final sourcePath = rows.single['file_path']?.toString() ?? '';
    final source = File(sourcePath);
    if (sourcePath.isEmpty || !await source.exists()) return null;
    final safeId = trackId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final output = File(p.join(Directory.systemTemp.path, 'ai_music_waveform_$safeId.png'));
    if (await output.exists() && await output.length() > 0) return output;
    final command = '-y -i ${_quote(sourcePath)} -filter_complex '
        '"aformat=channel_layouts=mono,showwavespic=s=720x56:scale=sqrt" '
        '-frames:v 1 ${_quote(output.path)}';
    final session = await FFmpegKit.execute(command);
    if (!ReturnCode.isSuccess(await session.getReturnCode()) ||
        !await output.exists() || await output.length() == 0) {
      try { if (await output.exists()) await output.delete(); } catch (_) {}
      return null;
    }
    return output;
  }

  Future<void> updateTrack(String id, Map<String, Object?> values) async {
    const allowed = {'gain', 'pan', 'offset_ms', 'muted', 'solo',
      'effects_json', 'sort_order', 'display_name', 'trim_start_ms', 'trim_end_ms'};
    if (values.isEmpty || values.keys.any((key) => !allowed.contains(key))) {
      throw ArgumentError('Invalid track settings.');
    }
    await (await _db).update('ai_music_tracks', values, where: 'id = ?', whereArgs: [id]);
  
    AppRefreshController.notifyChanged();
  }

  /// Reorders clips using stable sequential sort positions in one transaction.
  Future<void> reorderTracks(String projectId, int oldIndex, int newIndex) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query('ai_music_tracks', where: 'project_id = ?',
        whereArgs: [projectId], orderBy: 'sort_order ASC, created_at ASC');
      if (oldIndex < 0 || oldIndex >= rows.length) return;
      final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
      if (target < 0 || target >= rows.length || target == oldIndex) return;
      final reordered = rows.toList();
      final moved = reordered.removeAt(oldIndex);
      reordered.insert(target, moved);
      final batch = txn.batch();
      for (var i = 0; i < reordered.length; i++) {
        batch.update('ai_music_tracks', {'sort_order': i},
          where: 'id = ?', whereArgs: [reordered[i]['id']]);
      }
      await batch.commit(noResult: true);
    });
  
    AppRefreshController.notifyChanged();
  }

  /// Automation is stored alongside existing track effects, without a schema change.
  Future<List<Map<String, double>>> volumeAutomation(String trackId) async {
    final rows = await (await _db).query('ai_music_tracks', columns: ['effects_json'],
      where: 'id = ?', whereArgs: [trackId], limit: 1);
    if (rows.isEmpty) throw StateError('Track not found.');
    final raw = rows.single['effects_json']?.toString() ?? '{}';
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['volumeAutomation'] is! List) return [];
    return (decoded['volumeAutomation'] as List).whereType<Map>().map((point) => {
      'time': (point['time'] as num).toDouble(),
      'gain': (point['gain'] as num).toDouble(),
    }).toList(growable: false);
  }

  Future<void> setVolumeAutomation(String trackId, List<Map<String, double>> points) async {
    if (points.length < 2 || points.length > 16) {
      throw ArgumentError('Volume automation needs 2 to 16 points.');
    }
    var previousTime = -1.0;
    for (final point in points) {
      final time = point['time'];
      final gain = point['gain'];
      if (time == null || gain == null || !time.isFinite || !gain.isFinite ||
          time < 0 || time > 3600 || gain < 0 || gain > 2 || time <= previousTime) {
        throw ArgumentError('Automation times must increase; gain must be between 0 and 2.');
      }
      previousTime = time;
    }
    if (points.first['time'] != 0) {
      throw ArgumentError('The first automation point must start at 0 seconds.');
    }
    final db = await _db;
    final rows = await db.query('ai_music_tracks', columns: ['effects_json'],
      where: 'id = ?', whereArgs: [trackId], limit: 1);
    if (rows.isEmpty) throw StateError('Track not found.');
    final raw = rows.single['effects_json']?.toString() ?? '{}';
    final decoded = jsonDecode(raw);
    final effects = decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{};
    effects['volumeAutomation'] = points.map((point) => {
      'time': point['time'], 'gain': point['gain'],
    }).toList();
    await updateTrack(trackId, {'effects_json': jsonEncode(effects)});
  }

  String? _volumeAutomationFilter(dynamic rawPoints) {
    if (rawPoints is! List || rawPoints.length < 2) return null;
    final points = rawPoints.whereType<Map>().map((point) => (
      time: (point['time'] as num).toDouble(),
      gain: (point['gain'] as num).toDouble(),
    )).toList();
    if (points.length < 2 || points.first.time != 0) return null;
    for (var i = 1; i < points.length; i++) {
      if (points[i].time <= points[i - 1].time) return null;
    }
    var expression = points.last.gain.toStringAsFixed(4);
    for (var i = points.length - 2; i >= 0; i--) {
      final a = points[i], b = points[i + 1];
      final start = a.time.toStringAsFixed(4);
      final end = b.time.toStringAsFixed(4);
      final from = a.gain.toStringAsFixed(4);
      final to = b.gain.toStringAsFixed(4);
      expression = 'if(lt(t,$end),$from+($to-$from)*(t-$start)/($end-$start),$expression)';
    }
    return "volume='$expression'";
  }

  Future<void> setTrackTrim({required String id, required int startMs, required int endMs}) async {
    if (startMs < 0 || endMs < 0 || (endMs > 0 && endMs <= startMs)) {
      throw ArgumentError('Trim end must be greater than trim start, or 0 for the full tail.');
    }
    await updateTrack(id, {'trim_start_ms': startMs, 'trim_end_ms': endMs});
  }

  Future<List<String>> splitTrack({required String id, required int splitAtMs}) async {
    if (splitAtMs < 100) throw ArgumentError('Split point must be at least 100 ms.');
    final db = await _db;
    final rows = await db.query('ai_music_tracks', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) throw StateError('Track not found.');
    final row = rows.single;
    final sourcePath = row['file_path']?.toString() ?? '';
    if (sourcePath.isEmpty || !await File(sourcePath).exists()) {
      throw FileSystemException('Track source file is missing.', sourcePath);
    }
    final first = await _storage.allocateMediaFile(id: _id('dawsplit-a'), extension: '.wav', isVideo: false);
    File? second;
    try {
      final secondFile = await _storage.allocateMediaFile(id: _id('dawsplit-b'), extension: '.wav', isVideo: false);
      second = secondFile;
      final point = (splitAtMs / 1000).toStringAsFixed(3);
      final commands = [
        '-y -i ${_quote(sourcePath)} -filter_complex "[0:a]atrim=start=0:end=$point,asetpts=PTS-STARTPTS[a]" -map "[a]" -c:a pcm_s16le ${_quote(first.path)}',
        '-y -i ${_quote(sourcePath)} -filter_complex "[0:a]atrim=start=$point,asetpts=PTS-STARTPTS[a]" -map "[a]" -c:a pcm_s16le ${_quote(secondFile.path)}',
      ];
      for (var i = 0; i < commands.length; i++) {
        final session = await FFmpegKit.execute(commands[i]);
        final output = i == 0 ? first : secondFile;
        if (!ReturnCode.isSuccess(await session.getReturnCode()) || !await output.exists() || await output.length() == 0) {
          throw StateError('Track split failed: ${await session.getOutput() ?? 'FFmpeg could not render the segment.'}');
        }
      }
      final firstId = _id('dawtrack');
      final secondId = _id('dawtrack');
      final order = (row['sort_order'] as num?)?.toInt() ?? 0;
      final now = DateTime.now().toUtc().toIso8601String();
      await db.transaction((txn) async {
        await txn.update('ai_music_tracks', {'sort_order': order + 2},
          where: 'project_id = ? AND sort_order > ?', whereArgs: [row['project_id'], order]);
        final common = {
          'project_id': row['project_id'], 'gain': row['gain'] ?? 1.0, 'pan': row['pan'] ?? 0.0,
          'offset_ms': row['offset_ms'] ?? 0, 'trim_start_ms': 0, 'trim_end_ms': 0,
          'muted': row['muted'] ?? 0, 'solo': row['solo'] ?? 0,
          'effects_json': row['effects_json'] ?? '{}', 'created_at': now,
        };
        await txn.insert('ai_music_tracks', {...common, 'id': firstId,
          'display_name': '${row['display_name']} (Part 1)', 'file_path': first.path, 'sort_order': order});
        await txn.insert('ai_music_tracks', {...common, 'id': secondId,
          'display_name': '${row['display_name']} (Part 2)', 'file_path': secondFile.path, 'sort_order': order + 1});
        await txn.delete('ai_music_tracks', where: 'id = ?', whereArgs: [id]);
      });
      try { await _storage.deleteManagedFile(sourcePath); } catch (_) {}
      return [firstId, secondId];
    } catch (_) {
      try { if (await first.exists()) await _storage.deleteManagedFile(first.path); } catch (_) {}
      try { if (second != null && await second.exists()) await _storage.deleteManagedFile(second.path); } catch (_) {}
      rethrow;
    }
  }

  Future<void> moveTrack(String projectId, String id, int direction) async {
    if (direction != -1 && direction != 1) throw ArgumentError('Direction must be -1 or 1.');
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query('ai_music_tracks', where: 'project_id = ?',
        whereArgs: [projectId], orderBy: 'sort_order ASC, created_at ASC');
      final index = rows.indexWhere((row) => row['id'] == id);
      final target = index + direction;
      if (index < 0 || target < 0 || target >= rows.length) return;
      final current = rows[index], other = rows[target];
      final currentOrder = (current['sort_order'] as num?)?.toInt() ?? index;
      final otherOrder = (other['sort_order'] as num?)?.toInt() ?? target;
      await txn.update('ai_music_tracks', {'sort_order': otherOrder}, where: 'id = ?', whereArgs: [id]);
      await txn.update('ai_music_tracks', {'sort_order': currentOrder}, where: 'id = ?', whereArgs: [other['id']]);
    });
  }

  Future<List<Map<String, int>>> midiNotes(String projectId) async {
    final rows = await (await _db).query('ai_music_midi_notes',
      where: 'project_id = ?', whereArgs: [projectId], orderBy: 'position ASC');
    return rows.map((row) => <String, int>{
      'pitch': (row['pitch'] as num).toInt(), 'start': (row['start_beat'] as num).toInt(),
      'length': (row['length_beats'] as num).toInt(), 'velocity': (row['velocity'] as num).toInt(),
    }).toList(growable: true);
  }

  Future<void> saveMidiNotes(String projectId, List<Map<String, int>> notes) async {
    for (final note in notes) {
      final pitch = note['pitch'] ?? 60, start = note['start'] ?? 0;
      final length = note['length'] ?? 1, velocity = note['velocity'] ?? 90;
      if (pitch < 0 || pitch > 127 || start < 0 || length < 1 || length > 64 || velocity < 1 || velocity > 127) {
        throw ArgumentError('MIDI note values are outside the supported range.');
      }
    }
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('ai_music_midi_notes', where: 'project_id = ?', whereArgs: [projectId]);
      final batch = txn.batch();
      for (var i = 0; i < notes.length; i++) {
        final note = notes[i];
        batch.insert('ai_music_midi_notes', {
          'id': _id('midinote'), 'project_id': projectId, 'pitch': note['pitch'] ?? 60,
          'start_beat': note['start'] ?? 0, 'length_beats': note['length'] ?? 1,
          'velocity': note['velocity'] ?? 90, 'position': i,
        });
      }
      await batch.commit(noResult: true);
    });
  
    AppRefreshController.notifyChanged();
  }

  Future<void> removeTrack(String id) async {
    final db = await _db;
    final rows = await db.query('ai_music_tracks', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    await db.delete('ai_music_tracks', where: 'id = ?', whereArgs: [id]);
    final path = rows.single['file_path']?.toString() ?? '';
    if (path.isNotEmpty) {
      try { await _storage.deleteManagedFile(path); } catch (_) {}
    }
  
    AppRefreshController.notifyChanged();
  }

  Future<File> mixdown(String projectId) async {
    final rows = await tracks(projectId);
    if (rows.isEmpty) throw StateError('Import at least one audio track before exporting a mix.');
    final hasSolo = rows.any((row) => row['solo'] == 1);
    final active = rows.where((row) =>
        row['muted'] != 1 && (!hasSolo || row['solo'] == 1)).toList();
    if (active.isEmpty) throw StateError('All tracks are muted. Unmute a track or clear Solo.');
    final inputs = <String>[];
    final filters = <String>[];
    for (var i = 0; i < active.length; i++) {
      final row = active[i];
      final path = row['file_path']?.toString() ?? '';
      if (path.isEmpty || !await File(path).exists()) {
        throw FileSystemException('A track source file is missing.', path);
      }
      inputs.addAll(['-i', _quote(path)]);
      final gain = ((row['gain'] as num?)?.toDouble() ?? 1).clamp(0.0, 2.0);
      final pan = ((row['pan'] as num?)?.toDouble() ?? 0).clamp(-1.0, 1.0);
      final delay = ((row['offset_ms'] as num?)?.toInt() ?? 0).clamp(0, 600000);
      final trimStart = ((row['trim_start_ms'] as num?)?.toInt() ?? 0).clamp(0, 3600000);
      final trimEnd = ((row['trim_end_ms'] as num?)?.toInt() ?? 0).clamp(0, 3600000);
      if (trimEnd > 0 && trimEnd <= trimStart) throw StateError('Track trim range is invalid.');
      final rawEffects = row['effects_json']?.toString() ?? '{}';
      final decodedEffects = jsonDecode(rawEffects);
      final effects = decodedEffects is Map
          ? Map<String, dynamic>.from(decodedEffects) : <String, dynamic>{};
      final automation = _volumeAutomationFilter(effects['volumeAutomation']);
      final chain = <String>[
        'aresample=48000', 'aformat=sample_fmts=fltp:channel_layouts=stereo',
        if (trimEnd > 0) 'atrim=start=${(trimStart / 1000).toStringAsFixed(3)}:end=${(trimEnd / 1000).toStringAsFixed(3)}',
        if (trimEnd == 0 && trimStart > 0) 'atrim=start=${(trimStart / 1000).toStringAsFixed(3)}',
        if (trimStart > 0 || trimEnd > 0) 'asetpts=PTS-STARTPTS',
        if (delay > 0) 'adelay=$delay|$delay',
        'volume=${gain.toStringAsFixed(3)}',
        if (automation != null) automation,
        'pan=stereo|c0=${(1 - pan).toStringAsFixed(3)}*c0|c1=${(1 + pan).toStringAsFixed(3)}*c1',
        if ((effects['highpass'] as num? ?? 0) > 0) 'highpass=f=${(effects['highpass'] as num).round()}',
        if ((effects['lowpass'] as num? ?? 0) > 0) 'lowpass=f=${(effects['lowpass'] as num).round()}',
        if ((effects['delay'] as num? ?? 0) > 0) 'aecho=0.8:0.7:${(effects['delay'] as num).round()}:0.25',
        if ((effects['reverb'] as num? ?? 0) > 0)
          'aecho=0.8:0.88:60|120:${((effects['reverb'] as num).toDouble() / 100).toStringAsFixed(2)}',
        if (effects['compressor'] == true) 'acompressor=threshold=0.125:ratio=3:attack=20:release=250',
        'alimiter=limit=0.98',
      ].join(',');
      filters.add('[$i:a]$chain[t$i]');
    }
    filters.add('${List.generate(active.length, (i) => '[t$i]').join()}'
        'amix=inputs=${active.length}:duration=longest:normalize=0,alimiter=limit=0.95[out]');
    final output = await _storage.allocateMediaFile(
      id: _id('dawmix'), extension: '.wav', isVideo: false,
    );
    final command = [
      '-y', ...inputs, '-filter_complex', _quoteDouble(filters.join(';')),
      '-map "[out]"', '-c:a pcm_s16le', '-ar 48000', '-ac 2', _quote(output.path),
    ].join(' ');
    try {
      final session = await FFmpegKit.execute(command);
      final code = await session.getReturnCode();
      if (!ReturnCode.isSuccess(code) || !await output.exists() || await output.length() == 0) {
        final logs = await session.getOutput();
        throw StateError('Mix export failed: ${logs ?? 'FFmpeg returned an error.'}');
      }
      return output;
    } catch (_) {
      try { if (await output.exists()) await output.delete(); } catch (_) {}
      rethrow;
    }
  }

  /// Builds a small, self-contained PCM preview for the MIDI piano roll.
  /// This is a lightweight synthesized electric-piano-like voice, not a SoundFont.
  Uint8List buildMidiPreviewWav({
    required List<Map<String, int>> notes,
    int tempoBpm = 110,
    int instrumentProgram = 0,
  }) {
    if (notes.isEmpty) throw StateError('Add at least one piano-roll note first.');
    if (tempoBpm < 40 || tempoBpm > 240) {
      throw ArgumentError('Tempo must be 40–240 BPM.');
    }
    if (instrumentProgram < 0 || instrumentProgram > 5) {
      throw ArgumentError('Choose one of the six built-in MIDI instrument presets.');
    }
    if (notes.length > 256) throw ArgumentError('Preview supports up to 256 notes at a time.');
    const sampleRate = 22050;
    final secondsPerBeat = 60 / tempoBpm;
    var durationSeconds = 0.0;
    for (final note in notes) {
      final pitch = note['pitch'] ?? 60;
      final start = note['start'] ?? 0;
      final length = note['length'] ?? 1;
      final velocity = note['velocity'] ?? 90;
      if (pitch < 0 || pitch > 127 || start < 0 || length < 1 ||
          length > 64 || velocity < 1 || velocity > 127) {
        throw ArgumentError('MIDI note values are outside the supported range.');
      }
      final end = (start + length) * secondsPerBeat + 0.25;
      if (end > durationSeconds) durationSeconds = end;
    }
    durationSeconds = durationSeconds.clamp(0.1, 30.0).toDouble();
    final frameCount = (durationSeconds * sampleRate).ceil();
    final mix = Float64List(frameCount);
    for (final note in notes) {
      final startFrame = ((note['start'] ?? 0) * secondsPerBeat * sampleRate).round();
      final noteFrames = ((note['length'] ?? 1) * secondsPerBeat * sampleRate).round();
      final endFrame = (startFrame + noteFrames).clamp(0, frameCount).toInt();
      final frequency = 440 * pow(2, ((note['pitch'] ?? 60) - 69) / 12);
      final velocity = (note['velocity'] ?? 90) / 127;
      for (var frame = startFrame.clamp(0, frameCount).toInt(); frame < endFrame; frame++) {
        final elapsed = (frame - startFrame) / sampleRate;
        final remaining = (endFrame - frame) / sampleRate;
        final phase = 2 * pi * frequency * elapsed;
        final fundamental = sin(phase);
        final tone = switch (instrumentProgram) {
          1 => fundamental + 0.18 * sin(phase * 2) + 0.08 * sin(phase * 3),
          2 => 2 * ((phase / (2 * pi)) - ((phase / (2 * pi) + 0.5).floor())),
          3 => fundamental >= 0 ? 1.0 : -1.0,
          4 => (2 / pi) * asin(fundamental),
          5 => fundamental + 0.42 * sin(phase * 2.01) + 0.18 * sin(phase * 4.03),
          _ => fundamental + 0.32 * sin(phase * 2) + 0.11 * sin(phase * 3),
        };
        final attackSeconds = instrumentProgram == 4 ? 0.18 : 0.012;
        final attack = (elapsed / attackSeconds).clamp(0.0, 1.0);
        final release = (remaining / (instrumentProgram == 1 ? 0.035 : 0.09)).clamp(0.0, 1.0);
        final decay = switch (instrumentProgram) {
          1 => 1.0,
          4 => 0.9 + 0.1 * exp(-elapsed * 0.3),
          5 => exp(-elapsed * 3.8),
          _ => 0.72 + 0.28 * exp(-elapsed * 2.4),
        };
        mix[frame] += tone * attack * release * decay * velocity * 0.18;
      }
    }
    var peak = 0.0;
    for (final sample in mix) {
      final magnitude = sample.abs();
      if (magnitude > peak) peak = magnitude;
    }
    final pcmBytes = frameCount * 2;
    final header = ByteData(44)
      ..setUint32(0, 0x46464952, Endian.little)
      ..setUint32(4, 36 + pcmBytes, Endian.little)
      ..setUint32(8, 0x45564157, Endian.little)
      ..setUint32(12, 0x20746d66, Endian.little)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, sampleRate, Endian.little)
      ..setUint32(28, sampleRate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(36, 0x61746164, Endian.little)
      ..setUint32(40, pcmBytes, Endian.little);
    final output = BytesBuilder(copy: false)..add(header.buffer.asUint8List());
    final pcm = ByteData(pcmBytes);
    final normalization = peak > 0 ? 0.82 / peak : 0.0;
    for (var i = 0; i < frameCount; i++) {
      final value = (mix[i] * normalization * 32767).round().clamp(-32768, 32767).toInt();
      pcm.setInt16(i * 2, value, Endian.little);
    }
    output.add(pcm.buffer.asUint8List());
    return output.takeBytes();
  }

  Future<File> renderMidiPreview({
    required List<Map<String, int>> notes,
    int tempoBpm = 110,
    int instrumentProgram = 0,
  }) async {
    final bytes = buildMidiPreviewWav(
      notes: notes, tempoBpm: tempoBpm, instrumentProgram: instrumentProgram,
    );
    final output = await _storage.allocateMediaFile(
      id: _id('midi-preview'), extension: '.wav', isVideo: false,
    );
    try {
      await output.writeAsBytes(bytes, flush: true);
      return output;
    } catch (_) {
      try { if (await output.exists()) await output.delete(); } catch (_) {}
      rethrow;
    }
  }

  /// Writes a Standard MIDI File (format 0, 480 PPQ) from piano-roll notes.
  Future<File> exportMidi({
    required List<Map<String, int>> notes,
    int tempoBpm = 110,
    int instrumentProgram = 0,
    int midiChannel = 0,
    int bank = 0,
  }) async {
    if (instrumentProgram < 0 || instrumentProgram > 127) throw ArgumentError('Invalid General MIDI instrument program.');
    if (midiChannel < 0 || midiChannel > 15) throw ArgumentError('MIDI channel must be between 0 and 15.');
    if (bank < 0 || bank > 16383) throw ArgumentError('MIDI bank must be between 0 and 16383.');
    if (notes.isEmpty) throw StateError('Add at least one piano-roll note first.');
    if (tempoBpm < 40 || tempoBpm > 240) throw ArgumentError('Tempo must be 40–240 BPM.');
    final events = <({int tick, List<int> bytes})>[];
    for (final note in notes) {
      final pitch = (note['pitch'] ?? 60).clamp(0, 127).toInt();
      final velocity = (note['velocity'] ?? 90).clamp(1, 127).toInt();
      final start = (note['start'] ?? 0).clamp(0, 65535).toInt() * 120;
      final length = (note['length'] ?? 1).clamp(1, 64).toInt() * 120;
      events
        ..add((tick: start, bytes: [0x90 | midiChannel, pitch, velocity]))
        ..add((tick: start + length, bytes: [0x80 | midiChannel, pitch, 0]));
    }
    events.sort((a, b) => a.tick.compareTo(b.tick));
    final track = BytesBuilder();
    final micros = (60000000 / tempoBpm).round();
    track.add([0x00, 0xFF, 0x51, 0x03,
      (micros >> 16) & 255, (micros >> 8) & 255, micros & 255]);
    if (bank > 0) {
      // Bank select MSB/LSB followed by the 0-based General MIDI program.
      track.add([0x00, 0xB0 | midiChannel, 0x00, (bank >> 7) & 0x7F]);
      track.add([0x00, 0xB0 | midiChannel, 0x20, bank & 0x7F]);
    }
    track.add([0x00, 0xC0 | midiChannel, instrumentProgram]);
    var previous = 0;
    for (final event in events) {
      track.add(_vlq(event.tick - previous));
      track.add(event.bytes);
      previous = event.tick;
    }
    track.add([0x00, 0xFF, 0x2F, 0x00]);
    final bytes = track.toBytes();
    final header = <int>[
      0x4D, 0x54, 0x68, 0x64, 0, 0, 0, 6, 0, 0, 0, 1, 0x01, 0xE0,
      0x4D, 0x54, 0x72, 0x6B,
      (bytes.length >> 24) & 255, (bytes.length >> 16) & 255,
      (bytes.length >> 8) & 255, bytes.length & 255, ...bytes,
    ];
    final output = await _storage.allocateMediaFile(
      id: _id('midi'), extension: '.mid', isVideo: false,
    );
    try {
      await output.writeAsBytes(Uint8List.fromList(header), flush: true);
      return output;
    } catch (_) {
      try { if (await output.exists()) await output.delete(); } catch (_) {}
      rethrow;
    }
  }

  List<int> _vlq(int value) {
    var buffer = value & 0x7F;
    final result = <int>[];
    while ((value >>= 7) > 0) {
      buffer <<= 8;
      buffer |= (value & 0x7F) | 0x80;
    }
    while (true) {
      result.add(buffer & 0xFF);
      if ((buffer & 0x80) != 0) {
        buffer >>= 8;
      } else {
        break;
      }
    }
    return result;
  }

  String _quote(String value) => "'${value.replaceAll("'", "'\\''")}'";
  String _quoteDouble(String value) => '"${value.replaceAll('"', r'\"')}"';
}
