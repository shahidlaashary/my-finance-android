import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffmpeg_kit_flutter_new_full/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../infrastructure/database/ai_music_database_manager.dart';
import '../../infrastructure/storage/storage_manager.dart';

/// On-device multitrack mixing, effects processing and Standard MIDI export.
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
    await source.copy(target.path);
    try {
      final db = await _db;
      final count = Sqflite.firstIntValue(await db.rawQuery(
        'SELECT COUNT(*) FROM ai_music_tracks WHERE project_id = ?', [projectId],
      )) ?? 0;
      await db.insert('ai_music_tracks', {
        'id': id, 'project_id': projectId, 'display_name': displayName,
        'file_path': target.path, 'gain': 1.0, 'pan': 0.0, 'offset_ms': 0,
        'muted': 0, 'solo': 0, 'effects_json': '{}', 'sort_order': count,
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

  Future<void> updateTrack(String id, Map<String, Object?> values) async {
    const allowed = {'gain', 'pan', 'offset_ms', 'muted', 'solo',
      'effects_json', 'sort_order', 'display_name'};
    if (values.isEmpty || values.keys.any((key) => !allowed.contains(key))) {
      throw ArgumentError('Invalid track settings.');
    }
    await (await _db).update('ai_music_tracks', values, where: 'id = ?', whereArgs: [id]);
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
      final rawEffects = row['effects_json']?.toString() ?? '{}';
      final effects = jsonDecode(rawEffects) is Map
          ? Map<String, dynamic>.from(jsonDecode(rawEffects) as Map) : <String, dynamic>{};
      final chain = <String>[
        'aresample=48000', 'aformat=sample_fmts=fltp:channel_layouts=stereo',
        if (delay > 0) 'adelay=$delay|$delay',
        'volume=${gain.toStringAsFixed(3)}',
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
    final session = await FFmpegKit.execute(command);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code) || !await output.exists() || await output.length() == 0) {
      final logs = await session.getOutput();
      try { if (await output.exists()) await output.delete(); } catch (_) {}
      throw StateError('Mix export failed: ${logs ?? 'FFmpeg returned an error.'}');
    }
    return output;
  }

  /// Writes a Standard MIDI File (format 0, 480 PPQ) from piano-roll notes.
  Future<File> exportMidi({
    required List<Map<String, int>> notes,
    int tempoBpm = 110,
  }) async {
    if (notes.isEmpty) throw StateError('Add at least one piano-roll note first.');
    if (tempoBpm < 40 || tempoBpm > 240) throw ArgumentError('Tempo must be 40–240 BPM.');
    final events = <({int tick, List<int> bytes})>[];
    for (final note in notes) {
      final pitch = (note['pitch'] ?? 60).clamp(0, 127).toInt();
      final velocity = (note['velocity'] ?? 90).clamp(1, 127).toInt();
      final start = (note['start'] ?? 0).clamp(0, 65535).toInt() * 120;
      final length = (note['length'] ?? 1).clamp(1, 64).toInt() * 120;
      events
        ..add((tick: start, bytes: [0x90, pitch, velocity]))
        ..add((tick: start + length, bytes: [0x80, pitch, 0]));
    }
    events.sort((a, b) => a.tick.compareTo(b.tick));
    final track = BytesBuilder();
    final micros = (60000000 / tempoBpm).round();
    track.add([0x00, 0xFF, 0x51, 0x03,
      (micros >> 16) & 255, (micros >> 8) & 255, micros & 255]);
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
    await output.writeAsBytes(Uint8List.fromList(header), flush: true);
    return output;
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
