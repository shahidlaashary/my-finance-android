import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:ffmpeg_kit_flutter_new_full/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/return_code.dart';
import 'package:image/image.dart' as img;

import '../../domain/entities/media_file.dart';
import '../../infrastructure/database/database_manager.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'media_library_service.dart';

/// Generates artwork-led 1920x1080 YouTube Art Tracks and registers the
/// resulting MP4 in the existing Studio Media Library.
class ArtTrackService {
  ArtTrackService({
    MediaLibraryService? mediaLibrary,
    StorageManager? storage,
  })  : _mediaLibrary = mediaLibrary ?? MediaLibraryService(),
        _storage = storage ?? StorageManager();

  final MediaLibraryService _mediaLibrary;
  final StorageManager _storage;

  Future<MediaFile?> existingMedia({
    required String targetType,
    required String targetId,
  }) async {
    final db = await DatabaseManager.instance.initialize();
    final rows = await db.rawQuery('''
      SELECT m.* FROM art_tracks a
      JOIN media_files m ON m.id = a.media_file_id
      WHERE a.target_type = ? AND a.target_id = ?
      LIMIT 1
    ''', [targetType, targetId]);
    return rows.isEmpty ? null : MediaFile.fromMap(rows.first);
  }

  Future<MediaFile> createTrackArt({
    required String trackId,
  }) async {
    final db = await DatabaseManager.instance.initialize();
    final rows = await db.rawQuery('''
      SELECT rt.id, rt.release_id, rt.title, rt.media_file_id, rt.artwork_path,
        r.title AS release_title, r.artwork_path AS release_artwork_path
      FROM release_tracks rt
      JOIN releases r ON r.id = rt.release_id
      WHERE rt.id = ?
      LIMIT 1
    ''', [trackId]);
    if (rows.isEmpty) throw ArgumentError('Track record was not found.');
    final track = rows.first;
    final audioId = track['media_file_id']?.toString();
    if (audioId == null || audioId.isEmpty) {
      throw StateError('Is Track ke saath Media Library audio file link karein.');
    }
    final artwork = _firstPath([
      track['artwork_path']?.toString(),
      track['release_artwork_path']?.toString(),
    ]);
    if (artwork == null) {
      throw StateError('Track Art Track ke liye square artwork select karein.');
    }
    final audio = await _mediaLibrary.getById(audioId);
    if (audio == null || audio.mediaType != MediaType.audio || !await File(audio.storagePath).exists()) {
      throw StateError('Linked audio file Media Library mein available nahi.');
    }
    var artists = await _artistNames(
      db,
      'SELECT a.display_name FROM release_track_artists ta '
      'JOIN artists a ON a.id = ta.artist_id WHERE ta.release_track_id = ? '
      'ORDER BY ta.position',
      [trackId],
    );
    if (artists.isEmpty) {
      artists = await _artistNames(
        db,
        'SELECT a.display_name FROM release_artists ra '
        'JOIN artists a ON a.id = ra.artist_id WHERE ra.release_id = ? '
        'ORDER BY ra.position',
        [track['release_id']],
      );
    }
    final artistLine = artists.isEmpty ? 'Artist' : artists.join(' • ');
    final releaseTitle = track['release_title']?.toString() ?? '';
    return _renderAndRegister(
      targetType: 'release_track',
      targetId: trackId,
      title: track['title']?.toString() ?? 'Untitled Track',
      artist: artistLine,
      releaseTitle: releaseTitle,
      artworkPath: artwork,
      audioPaths: [audio.storagePath],
    );
  }

  Future<MediaFile> createReleaseArt({
    required String releaseId,
  }) async {
    final db = await DatabaseManager.instance.initialize();
    final releases = await db.rawQuery('''
      SELECT r.id, r.title, r.artwork_path, l.name AS label_name, r.release_date
      FROM releases r LEFT JOIN labels l ON l.id = r.label_id
      WHERE r.id = ? LIMIT 1
    ''', [releaseId]);
    if (releases.isEmpty) throw ArgumentError('Release record was not found.');
    final release = releases.first;
    final artwork = release['artwork_path']?.toString();
    if (artwork == null || artwork.trim().isEmpty || !await File(artwork).exists()) {
      throw StateError('Full Release Art Track ke liye release square artwork zaroori hai.');
    }
    final tracks = await db.rawQuery('''
      SELECT rt.id, rt.title, rt.media_file_id, rt.disc_number, rt.track_number
      FROM release_tracks rt
      WHERE rt.release_id = ?
      ORDER BY rt.disc_number, rt.track_number
    ''', [releaseId]);
    if (tracks.isEmpty) throw StateError('Is release mein abhi koi track nahi hai.');
    final audioPaths = <String>[];
    final missing = <String>[];
    for (final track in tracks) {
      final mediaId = track['media_file_id']?.toString();
      final media = mediaId == null || mediaId.isEmpty
          ? null
          : await _mediaLibrary.getById(mediaId);
      if (media == null || media.mediaType != MediaType.audio || !await File(media.storagePath).exists()) {
        missing.add(track['title']?.toString() ?? 'Unknown track');
      } else {
        audioPaths.add(media.storagePath);
      }
    }
    if (missing.isNotEmpty) {
      throw StateError('In tracks ke saath audio link nahi: ${missing.join(', ')}');
    }
    final artists = await _artistNames(
      db,
      'SELECT a.display_name FROM release_artists ra '
      'JOIN artists a ON a.id = ra.artist_id WHERE ra.release_id = ? '
      'ORDER BY ra.position',
      [releaseId],
    );
    final details = [
      if ((release['label_name']?.toString() ?? '').isNotEmpty) release['label_name'].toString(),
      if ((release['release_date']?.toString() ?? '').isNotEmpty) release['release_date'].toString(),
      '${tracks.length} tracks',
    ].join(' • ');
    return _renderAndRegister(
      targetType: 'release',
      targetId: releaseId,
      title: release['title']?.toString() ?? 'Untitled Release',
      artist: artists.isEmpty ? 'Artist' : artists.join(' • '),
      releaseTitle: details,
      artworkPath: artwork,
      audioPaths: audioPaths,
    );
  }

  Future<List<String>> _artistNames(
    dynamic db,
    String sql,
    List<Object?> args,
  ) async {
    final List<Map<String, Object?>> rows =
        await db.rawQuery(sql, args) as List<Map<String, Object?>>;
    return rows
        .map<String>((row) => row['display_name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
  }

  String? _firstPath(List<String?> paths) {
    for (final path in paths) {
      if (path != null && path.trim().isNotEmpty && File(path).existsSync()) {
        return path;
      }
    }
    return null;
  }

  Future<MediaFile> _renderAndRegister({
    required String targetType,
    required String targetId,
    required String title,
    required String artist,
    required String releaseTitle,
    required String artworkPath,
    required List<String> audioPaths,
  }) async {
    if (audioPaths.isEmpty) throw StateError('Audio file missing hai.');
    if (!await File(artworkPath).exists()) throw FileSystemException('Artwork file not found.', artworkPath);

    final artworkBytes = await File(artworkPath).readAsBytes();
    final decoded = img.decodeImage(artworkBytes);
    if (decoded == null) throw FormatException('Artwork image decode nahi ho saki.');
    final palette = _palette(decoded);
    final seed = sha256.convert(utf8.encode('$targetType:$targetId')).toString();
    final mediaId = 'arttrack_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(999999)}';
    final output = await _storage.allocateMediaFile(
      id: mediaId,
      extension: '.mp4',
      isVideo: true,
    );
    final titleText = _wrap(title, 25);
    final artistText = _wrap(artist, 30);
    final detailText = _wrap(releaseTitle, 34);
    final artworkInput = audioPaths.length;
    final inputArgs = <String>[];
    for (final audio in audioPaths) {
      inputArgs.addAll(['-i', _quote(audio)]);
    }
    inputArgs.addAll(['-loop', '1', '-framerate', '30', '-i', _quote(artworkPath)]);

    final filter = _buildFilter(
      palette: palette,
      seed: seed,
      artworkInput: artworkInput,
      title: titleText,
      artist: artistText,
      details: detailText,
    );
    final audioMap = audioPaths.length == 1
        ? '-map 0:a:0'
        : '-map "[aout]"';
    final audioFilter = audioPaths.length == 1
        ? ''
        : _concatAudioFilter(audioPaths.length);
    final command = [
      '-y',
      ...inputArgs,
      '-filter_complex',
      _quoteDouble(audioPaths.length == 1 ? filter : '$audioFilter;$filter'),
      '-map "[v]"',
      audioMap,
      '-c:v h264_mediacodec',
      '-b:v 8M',
      '-r 30',
      '-pix_fmt yuv420p',
      '-c:a aac',
      '-b:a 320k',
      '-ar 48000',
      '-shortest',
      '-movflags +faststart',
      '-metadata',
      _quote('title=$title - Art Track'),
      _quote(output.path),
    ].join(' ');

    try {
      var session = await FFmpegKit.execute(command);
      var code = await session.getReturnCode();
      if (!ReturnCode.isSuccess(code)) {
        final fallback = command.replaceFirst('-c:v h264_mediacodec', '-c:v mpeg4 -q:v 3');
        session = await FFmpegKit.execute(fallback);
        code = await session.getReturnCode();
      }
      if (!ReturnCode.isSuccess(code) || !await output.exists() || await output.length() == 0) {
        final logs = await session.getOutput();
        throw StateError('Art Track render failed: ${logs ?? 'Video encoder error'}');
      }

      final now = DateTime.now().toUtc();
      final checksum = await sha256.bind(output.openRead()).first;
      final media = MediaFile(
        id: mediaId,
        mediaType: MediaType.video,
        originalName: '${_safeName(title)}_${targetType == 'release' ? 'Full_Release_Art_Track' : 'Art_Track'}.mp4',
        storagePath: output.path,
        mimeType: 'video/mp4',
        fileExtension: 'mp4',
        fileSizeBytes: await output.length(),
        checksumSha256: checksum.toString(),
        importStatus: MediaImportStatus.generated,
        createdAt: now,
        updatedAt: now,
      );

      final old = await existingMedia(targetType: targetType, targetId: targetId);
      if (old != null) {
        await _mediaLibrary.deleteManagedMedia(old.id, storageManager: _storage);
      }
      await _mediaLibrary.register(media);
      final db = await DatabaseManager.instance.initialize();
      await db.insert('art_tracks', {
        'id': mediaId,
        'target_type': targetType,
        'target_id': targetId,
        'media_file_id': mediaId,
        'palette_json': jsonEncode(palette),
        'animation_seed': seed,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      return media;
    } catch (_) {
      if (await output.exists()) await output.delete();
      rethrow;
    }
  }

  String _concatAudioFilter(int count) {
    final parts = <String>[];
    for (var i = 0; i < count; i++) {
      parts.add('[$i:a:0]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[a$i]');
    }
    parts.add('${List.generate(count, (i) => '[a$i]').join()}concat=n=$count:v=0:a=1[aout]');
    return parts.join(';');
  }

  String _buildFilter({
    required List<Map<String, int>> palette,
    required String seed,
    required int artworkInput,
    required String title,
    required String artist,
    required String details,
  }) {
    final a = palette[0];
    final b = palette[1];
    final c = palette[2];
    final phase = int.parse(seed.substring(0, 4), radix: 16) / 65535;
    final redHex = (a['r'] as int).toRadixString(16).padLeft(2, '0');
    final greenHex = (a['g'] as int).toRadixString(16).padLeft(2, '0');
    final blueHex = (a['b'] as int).toRadixString(16).padLeft(2, '0');
    final r = "${a['r']}+54*(0.5+0.5*sin(2*PI*(Y/H*1.15+sin(X/W*2.2+T*0.13+$phase))))";
    final g = "${b['g']}+48*(0.5+0.5*sin(2*PI*(Y/H*0.82+sin(X/W*1.8-T*0.11+$phase))))";
    final bl = "${c['b']}+62*(0.5+0.5*sin(2*PI*(Y/H*1.35+sin(X/W*2.6+T*0.09+$phase))))";
    final fontBold = '/system/fonts/Roboto-Bold.ttf';
    final fontRegular = '/system/fonts/Roboto-Regular.ttf';
    final titleLines = title.split('\n').length;
    final artistLines = artist.split('\n').length;
    final artistOffset = titleLines * 82 + 24;
    final detailOffset = artistOffset + artistLines * 52 + 32;
    final titleDraw = _drawText(title, fontBold, 68, 0);
    final artistDraw = _drawText(artist, fontRegular, 44, artistOffset);
    final detailDraw = _drawText(details, fontRegular, 28, detailOffset);
    return '[$artworkInput:v]scale=1920:1080:force_original_aspect_ratio=increase,'
        'crop=1920:1080,boxblur=42:18,eq=saturation=1.65:brightness=-0.30[blur];'
        'nullsrc=s=1920x1080:r=30,geq=r=\'$r\':g=\'$g\':b=\'$bl\'[waves];'
        '[blur][waves]blend=all_mode=screen:all_opacity=0.22,'
        'gblur=sigma=10,noise=alls=9:allf=t+u,'
        "drawbox=x='960+850*sin(t*0.13+$phase)':y='540+460*cos(t*0.09+$phase)':w=5:h=5:color=white@0.42:t=fill,"
        "drawbox=x='960+780*sin(t*0.08+$phase+1.7)':y='540+420*cos(t*0.12+$phase+1.7)':w=3:h=3:color=white@0.30:t=fill,"
        "drawbox=x='960+700*sin(t*0.17+$phase+3.1)':y='540+390*cos(t*0.07+$phase+3.1)':w=4:h=4:color=white@0.24:t=fill,"
        "drawbox=x='960+820*sin(t*0.05+$phase+4.2)':y='540+440*cos(t*0.10+$phase+4.2)':w=180:h=3:color=0x$redHex$greenHex$blueHex@0.32:t=fill[ambient];"
        '[ambient]drawbox=x=850:y=0:w=1070:h=1080:color=black@0.36:t=fill[panel];'
        '[$artworkInput:v]scale=720:720:force_original_aspect_ratio=decrease[cover];'
        '[panel][cover]overlay=x=70:y=(H-h)/2[composed];'
        '[composed]$titleDraw,$artistDraw,$detailDraw,'
        'drawtext=fontfile=$fontRegular:text=\'ART TRACK • OFFICIAL AUDIO\':'
        'fontcolor=white@0.70:fontsize=22:x=880:y=850[v]';
  }

  String _drawText(String text, String font, int size, int y) {
    return 'drawtext=fontfile=$font:text=\'${_escapeText(text)}\':'
        'fontcolor=white:fontsize=$size:line_spacing=12:'
        'shadowcolor=black@0.65:shadowx=2:shadowy=3:'
        'x=880:y=360+$y:fix_bounds=1';
  }

  String _escapeText(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll("'", "\\'")
      .replaceAll(':', '\\:')
      .replaceAll(',', '\\,')
      .replaceAll('%', '\\%')
      .replaceAll('[', '\\[')
      .replaceAll(']', '\\]')
      .replaceAll('\n', r'\n');

  String _quote(String value) => "'${value.replaceAll("'", "'\\''")}'";

  String _quoteDouble(String value) {
    final escaped = value.replaceAll('"', r'\"');
    return '"' + escaped + '"';
  }

  String _wrap(String value, int maxChars) {
    final words = value.trim().split(RegExp(r'\s+'));
    final lines = <String>[];
    var line = '';
    for (final word in words) {
      final candidate = line.isEmpty ? word : '$line $word';
      if (candidate.length > maxChars && line.isNotEmpty) {
        lines.add(line);
        line = word;
      } else {
        line = candidate;
      }
    }
    if (line.isNotEmpty) lines.add(line);
    return lines.join('\n');
  }

  String _safeName(String value) => value
      .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '_');

  List<Map<String, int>> _palette(img.Image image) {
    final counts = <int, int>{};
    for (var y = 0; y < image.height; y += max(1, image.height ~/ 48)) {
      for (var x = 0; x < image.width; x += max(1, image.width ~/ 48)) {
        final pixel = image.getPixel(x, y);
        final red = (pixel.r.toInt() ~/ 32) * 32 + 16;
        final green = (pixel.g.toInt() ~/ 32) * 32 + 16;
        final blue = (pixel.b.toInt() ~/ 32) * 32 + 16;
        final key = (red.clamp(0, 255).toInt() << 16) | (green.clamp(0, 255).toInt() << 8) | blue.clamp(0, 255).toInt();
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final selected = sorted.take(3).toList();
    while (selected.length < 3) selected.add(selected.isEmpty ? const MapEntry(0x303060, 1) : selected.last);
    return selected.map((entry) => {
      'r': (entry.key >> 16) & 255,
      'g': (entry.key >> 8) & 255,
      'b': entry.key & 255,
    }).toList();
  }
}
