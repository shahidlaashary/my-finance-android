import 'dart:collection';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:video_thumbnail/video_thumbnail.dart';
import 'package:video_player/video_player.dart';
import '../../application/services/fingerprint_catalog_service.dart';
import '../../application/services/processing_cancelled_exception.dart';
import '../../application/services/media_library_service.dart';
import '../../domain/entities/fingerprint.dart';
import '../../domain/entities/media_file.dart';
import '../../infrastructure/storage/storage_manager.dart';

import '../../domain/entities/video_fingerprint_match.dart';
import 'video_fingerprint_matcher.dart';

/// Extracts visual fingerprints from video media for Content ID comparison.
/// Frame analysis stays outside the UI and supports cancellation of long-running jobs.
class VideoFingerprintEngine {
  VideoFingerprintEngine({required StorageManager storage,required MediaLibraryService media,required FingerprintCatalogService catalog,this.sampleIntervalMs=2000,this.maxFrames=300})
    :_storage=storage,_media=media,_catalog=catalog;
  final StorageManager _storage;final MediaLibraryService _media;final FingerprintCatalogService _catalog;
  final int sampleIntervalMs,maxFrames;
  static const key='studio.video.frame-dhash',version='1.0.0';
  static const int _maxCachedArtifactBytes = 8 * 1024 * 1024;
  final LinkedHashMap<String, Uint8List> _verifiedArtifacts = LinkedHashMap<String, Uint8List>();
  int _cachedArtifactBytes = 0;
  String _artifactCacheKey(Fingerprint fingerprint) =>
      '${fingerprint.id}:${fingerprint.checksumSha256 ?? ''}';
  Uint8List? _cachedArtifact(Fingerprint fingerprint) {
    final cacheKey = _artifactCacheKey(fingerprint);
    final bytes = _verifiedArtifacts.remove(cacheKey);
    if (bytes != null) _verifiedArtifacts[cacheKey] = bytes;
    return bytes;
  }
  void _rememberVerifiedArtifact(Fingerprint fingerprint, Uint8List bytes) {
    if (bytes.length > _maxCachedArtifactBytes) return;
    // Own the cached buffer: callers may supply or retain mutable Uint8Lists.
    // A later mutation must never turn a checksum-verified cache entry into
    // unverified bytes.
    final cachedBytes = Uint8List.fromList(bytes);
    final cacheKey = _artifactCacheKey(fingerprint);
    final previous = _verifiedArtifacts.remove(cacheKey);
    if (previous != null) _cachedArtifactBytes -= previous.length;
    while (_cachedArtifactBytes + cachedBytes.length > _maxCachedArtifactBytes && _verifiedArtifacts.isNotEmpty) {
      final oldestKey = _verifiedArtifacts.keys.first;
      _cachedArtifactBytes -= _verifiedArtifacts.remove(oldestKey)!.length;
    }
    _verifiedArtifacts[cacheKey] = cachedBytes;
    _cachedArtifactBytes += cachedBytes.length;
  }

  /// Produces sample positions strictly inside the clip duration. In
  /// particular, a frame is never requested at exactly durationMs, where
  /// native thumbnail extractors commonly return null and segment end time
  /// would otherwise equal its start time.
  static List<int> sampleTimestamps({
    required int durationMs,
    int sampleIntervalMs = 2000,
    int maxFrames = 300,
  }) {
    if (sampleIntervalMs <= 0 || maxFrames <= 0) {
      throw ArgumentError('Sample interval and maximum frame count must be positive.');
    }
    if (durationMs <= 0) return const [0];
    final interval = max(
      sampleIntervalMs,
      (durationMs / maxFrames).ceil(),
    );
    final count = min(maxFrames, (durationMs + interval - 1) ~/ interval);
    return List<int>.generate(count, (index) => index * interval);
  }

  Future<Fingerprint> generate(
    String mediaId, {
    Future<bool> Function()? shouldCancel,
  }) async {
    await _throwIfCancelled(shouldCancel);
    final source=await _media.getById(mediaId);
    if(source==null)throw StateError('Video file is missing from Studio catalog.');
    if(source.importStatus!=MediaImportStatus.imported)throw ArgumentError('Video fingerprint requires an imported media source.');
    if(source.mediaType!=MediaType.video)throw ArgumentError('Video fingerprint requires a video asset.');
    if (!await File(source.storagePath).exists()) {
      // Keep the media catalog truthful so missing videos stop appearing in
      // future Visual Match scans instead of being skipped on every run.
      await _media.markImportStatus(source.id, MediaImportStatus.missing);
      throw FileSystemException('Managed video is missing.', source.storagePath);
    }
    final prior=await _catalog.getForMedia(mediaFileId:source.id,algorithmKey:key,algorithmVersion:version);
    if (prior != null) {
      if (prior.sourceChecksumSha256 != source.checksumSha256) {
        await _catalog.discardInvalidArtifact(prior, storageManager: _storage);
      } else {
      // A prior scan may already have verified and cached this immutable
      // artifact. Reuse it before touching disk again; the cache key includes
      // both fingerprint ID and artifact checksum, and source checksum is
      // checked above before this fast path.
      final cachedBytes = _cachedArtifact(prior);
      if (cachedBytes != null) {
        await _throwIfCancelled(shouldCancel);
        return prior;
      }
      try {
        final verifiedBytes = await _catalog.readVerifiedArtifact(prior, storageManager: _storage);
        _rememberVerifiedArtifact(prior, verifiedBytes);
        await _throwIfCancelled(shouldCancel);
        return prior;
      } on FileSystemException {
        await _catalog.discardInvalidArtifact(prior, storageManager: _storage);
      } on StateError {
        await _catalog.discardInvalidArtifact(prior, storageManager: _storage);
      } on ArgumentError {
        await _catalog.discardInvalidArtifact(prior, storageManager: _storage);
      }
      }
    }
    var duration=source.durationMs??0;
    if(duration<=0){final controller=VideoPlayerController.file(File(source.storagePath));try{await controller.initialize();duration=controller.value.duration.inMilliseconds;}catch(_){duration=0;}finally{try{await controller.dispose();}catch(_){}}}
    final timestamps = sampleTimestamps(
      durationMs: duration,
      sampleIntervalMs: sampleIntervalMs,
      maxFrames: maxFrames,
    );
    final effectiveInterval = timestamps.length > 1
        ? timestamps[1] - timestamps[0]
        : sampleIntervalMs;
    final artifactBytes=BytesBuilder(copy:false);final segments=<FingerprintSegment>[];
    for(final timestamp in timestamps){
      await _throwIfCancelled(shouldCancel);
      Uint8List? data;
      try {
        data = await VideoThumbnail.thumbnailData(
          video: source.storagePath,
          imageFormat: ImageFormat.JPEG,
          maxWidth: 144,
          timeMs: timestamp,
          quality: 70,
        );
      } catch (_) {
        // A failed sample should not discard other successfully decoded
        // frames from the same video. The minimum-frame check below prevents
        // persisting an artifact that cannot satisfy the match threshold.
        continue;
      }
      if (data == null || data.isEmpty) continue;
      final decoded = img.decodeImage(data);
      if (decoded == null) continue;
      final hash=_differenceHash(decoded);
      final record=Uint8List(16);final view=ByteData.sublistView(record);
      view.setInt64(0,timestamp,Endian.little);for(var byte=0;byte<8;byte++){record[8+byte]=(hash>>(byte*8))&0xff;}
      final start=artifactBytes.length;artifactBytes.add(record);
      final segmentEnd = duration > 0
          ? min(duration, timestamp + effectiveInterval)
          : timestamp + effectiveInterval;
      if (segmentEnd <= timestamp) continue;
      segments.add(FingerprintSegment(fingerprintId:'',segmentIndex:segments.length,startMs:timestamp,endMs:segmentEnd,dataOffsetBytes:start,dataLengthBytes:record.length,signatureHash:hash.toRadixString(16)));
    }
    final bytes = artifactBytes.takeBytes();
    if (segments.length < 3) {
      throw StateError(
        'At least three video frames are required for a reliable Visual Match fingerprint.',
      );
    }
    final id='fp_video_'+DateTime.now().microsecondsSinceEpoch.toString()+'_'+Random.secure().nextInt(999999).toString();
    final file=await _storage.allocateFingerprintFile(fingerprintId:id,extension:'bin');
    var registered = false;
    try {
      await _throwIfCancelled(shouldCancel);
      await file.writeAsBytes(bytes,flush:true);
      final now=DateTime.now().toUtc();
      final fingerprint=Fingerprint(id:id,mediaFileId:source.id,mediaType:MediaType.video,algorithmKey:key,algorithmVersion:version,fingerprintFormat:'studio-video-frame-dhash-v1',dataFilePath:file.path,checksumSha256:sha256.convert(bytes).toString(),sourceChecksumSha256:source.checksumSha256,durationMs:duration>0?duration:null,frameCount:segments.length,status:FingerprintStatus.generated,createdAt:now,updatedAt:now);
      await _throwIfCancelled(shouldCancel);
      await _catalog.register(fingerprint);
      registered = true;
      await _throwIfCancelled(shouldCancel);
      await _catalog.replaceSegments(id,segments.map((s)=>FingerprintSegment(fingerprintId:id,segmentIndex:s.segmentIndex,startMs:s.startMs,endMs:s.endMs,dataOffsetBytes:s.dataOffsetBytes,dataLengthBytes:s.dataLengthBytes,signatureHash:s.signatureHash)).toList());
      return fingerprint;
    } catch (_) {
      if (registered) {
        try { await _catalog.remove(id); } catch (_) {}
      }
      if(await file.exists())await file.delete();
      rethrow;
    }
  }
  Future<void> _throwIfCancelled(Future<bool> Function()? shouldCancel) async {
    if (shouldCancel != null && await shouldCancel()) {
      throw const ProcessingCancelledException();
    }
  }

  int _differenceHash(img.Image image){
    final small=img.copyResize(image,width:9,height:8);
    var hash=0;var bit=0;
    for(var y=0;y<8;y++)for(var x=0;x<8;x++){
      final a=small.getPixel(x,y),b=small.getPixel(x+1,y);
      final la=0.299*a.r.toDouble()+0.587*a.g.toDouble()+0.114*a.b.toDouble();
      final lb=0.299*b.r.toDouble()+0.587*b.g.toDouble()+0.114*b.b.toDouble();
      if(la>lb)hash|=(1<<bit);bit++;
    }
    return hash;
  }
  Future<VideoFingerprintMatch> compare(
    String queryId,
    String referenceId, {
    Future<bool> Function()? shouldCancel,
  }) async {
    await _throwIfCancelled(shouldCancel);
    final query = await generate(queryId, shouldCancel: shouldCancel);
    await _throwIfCancelled(shouldCancel);
    final reference = await generate(referenceId, shouldCancel: shouldCancel);
    return comparePrepared(
      query,
      reference,
      shouldCancel: shouldCancel,
    );
  }

  /// Compares already generated fingerprints. Library scans can reuse the
  /// query artifact across every candidate instead of hashing and reading it
  /// again for each reference.
  Future<VideoFingerprintMatch> comparePrepared(
    Fingerprint query,
    Fingerprint reference, {
    Uint8List? queryArtifact,
    Future<bool> Function()? shouldCancel,
  }) async {
    await _throwIfCancelled(shouldCancel);
    if (query.mediaType != MediaType.video ||
        reference.mediaType != MediaType.video) {
      throw ArgumentError('Visual Match requires video fingerprints.');
    }
    if (query.algorithmKey != key ||
        reference.algorithmKey != key ||
        query.algorithmVersion != version ||
        reference.algorithmVersion != version) {
      throw StateError('Video fingerprints use an incompatible algorithm.');
    }
    final queryBytes = queryArtifact ?? _cachedArtifact(query) ??
        await _catalog.readVerifiedArtifact(query, storageManager: _storage);
    _rememberVerifiedArtifact(query, queryBytes);
    final referenceBytes = _cachedArtifact(reference) ??
        await _catalog.readVerifiedArtifact(reference, storageManager: _storage);
    _rememberVerifiedArtifact(reference, referenceBytes);
    await _throwIfCancelled(shouldCancel);
    final queryRecords = _records(queryBytes, query.frameCount);
    final referenceRecords = _records(referenceBytes, reference.frameCount);
    final result = const VideoFingerprintMatcher().compare(
      query: queryRecords.map((frame) => VideoFrameSignature(
        timeMs: frame.time,
        hash: frame.hash,
      )).toList(growable: false),
      reference: referenceRecords.map((frame) => VideoFrameSignature(
        timeMs: frame.time,
        hash: frame.hash,
      )).toList(growable: false),
    );
    await _throwIfCancelled(shouldCancel);
    return result;
  }
  List<_FrameRecord> _records(Uint8List bytes, int expectedFrameCount) {
    if (bytes.length % 16 != 0 ||
        bytes.length ~/ 16 != expectedFrameCount ||
        expectedFrameCount < 1) {
      throw const FormatException('Video fingerprint artifact has an invalid frame count or record length.');
    }
    final data = ByteData.sublistView(bytes);
    final records = <_FrameRecord>[];
    var previousTimestamp = -1;
    for (var offset = 0; offset < bytes.length; offset += 16) {
      final timestamp = data.getInt64(offset, Endian.little);
      if (timestamp < 0 || timestamp <= previousTimestamp) {
        throw const FormatException('Video fingerprint timestamps must be non-negative and strictly increasing.');
      }
      var hash = 0;
      for (var byte = 0; byte < 8; byte++) {
        hash |= bytes[offset + 8 + byte] << (byte * 8);
      }
      records.add(_FrameRecord(timestamp, hash));
      previousTimestamp = timestamp;
    }
    return records;
  }
}
class _FrameRecord{const _FrameRecord(this.time,this.hash);final int time,hash;}
