import 'dart:io';
import 'dart:math';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

import '../../application/services/fingerprint_catalog_service.dart';
import '../../application/services/media_library_service.dart';
import '../../domain/entities/fingerprint.dart';
import '../../domain/entities/media_file.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'audio_fingerprint_contracts.dart';
import '../../application/services/processing_cancelled_exception.dart';
import 'auto_audio_decoder.dart';
import 'spectral_landmark_fingerprint.dart';
import 'wav_pcm16_stream_decoder.dart';


Future<DecodedAudio> _decodeAudioInBackground(String path) async {
  // The decoder is stateless and pure Dart for MP3/OGG and iOS audio
  // containers, so decode off the UI isolate and fingerprint afterward.
  return const AutoAudioDecoder().decode(path);
}


/// Coordinates decoding, algorithm execution, artifact storage and catalog
/// registration. It does not prescribe a codec or a fingerprint algorithm.
/// Generates and stores audio fingerprints used by Content ID matching.
/// Long-running analysis supports cancellation so incomplete jobs are not published.
class AudioFingerprintEngine {
  AudioFingerprintEngine({
    required AudioDecoder decoder,
    required AudioFingerprintAlgorithm algorithm,
    required StorageManager storageManager,
    required MediaLibraryService mediaLibrary,
    required FingerprintCatalogService fingerprintCatalog,
  })  : _decoder = decoder,
        _algorithm = algorithm,
        _storageManager = storageManager,
        _mediaLibrary = mediaLibrary,
        _fingerprintCatalog = fingerprintCatalog;

  final AudioDecoder _decoder;
  final AudioFingerprintAlgorithm _algorithm;
  final StorageManager _storageManager;
  final MediaLibraryService _mediaLibrary;
  final FingerprintCatalogService _fingerprintCatalog;
  final Random _random = Random.secure();

  String _newFingerprintId() {
    final timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    final entropy = _random.nextInt(0x7fffffff).toRadixString(16);
    return 'fp_audio_${timestamp}_$entropy';
  }

  Future<({int durationMs, int sampleRate, int channels, AudioFingerprintOutput output})>
      _decodeAndFingerprintLocally(
    String path, {
    Future<bool> Function()? shouldCancel,
  }) async {
    await _throwIfCancelled(shouldCancel);
    final decoded = await _decoder.decode(path);
    final output = _algorithm is SpectralLandmarkFingerprint
        ? await (_algorithm as SpectralLandmarkFingerprint)
            .generateCancellable(decoded, shouldCancel: shouldCancel)
        : await _algorithm.generate(decoded);
    await _throwIfCancelled(shouldCancel);
    return (
      durationMs: decoded.durationMs,
      sampleRate: decoded.sampleRate,
      channels: decoded.channels,
      output: output,
    );
  }

  Future<Fingerprint> generateForMedia(
    String mediaFileId, {
    Future<bool> Function()? shouldCancel,
  }) async {
    await _throwIfCancelled(shouldCancel);
    final media = await _mediaLibrary.getById(mediaFileId);
    if (media == null) {
      throw StateError('Content ID media file not found: $mediaFileId');
    }
    if (media.importStatus != MediaImportStatus.imported) {
      throw ArgumentError('Audio fingerprinting requires an imported media source.');
    }
    if (media.mediaType != MediaType.audio && media.mediaType != MediaType.video) {
      throw ArgumentError('Audio fingerprinting requires an audio or video source.');
    }
    if (!await File(media.storagePath).exists()) {
      await _mediaLibrary.markImportStatus(
        media.id,
        MediaImportStatus.missing,
      );
      throw FileSystemException('The managed audio file is missing.', media.storagePath);
    }

    final existing = await _fingerprintCatalog.getForMedia(
      mediaFileId: media.id,
      algorithmKey: _algorithm.algorithmKey,
      algorithmVersion: _algorithm.algorithmVersion,
    );
    if (existing != null) {
      if (existing.sourceChecksumSha256 != media.checksumSha256) {
        await _fingerprintCatalog.discardInvalidArtifact(
          existing,
          storageManager: _storageManager,
        );
      } else {
      try {
        await _fingerprintCatalog.readVerifiedArtifact(
          existing,
          storageManager: _storageManager,
        );
        await _throwIfCancelled(shouldCancel);
        return existing;
      } on FileSystemException {
        await _fingerprintCatalog.discardInvalidArtifact(
          existing,
          storageManager: _storageManager,
        );
      } on StateError {
        await _fingerprintCatalog.discardInvalidArtifact(
          existing,
          storageManager: _storageManager,
        );
      } on ArgumentError {
        await _fingerprintCatalog.discardInvalidArtifact(
          existing,
          storageManager: _storageManager,
        );
      }
      }
    }

    final extension = media.storagePath.split('.').last.toLowerCase();
    // Flutter platform channels are not registered in a plain Isolate.run
    // worker. Android MediaCodec-backed formats must therefore decode on the
    // platform-connected isolate; the bundled pure-Dart codecs remain isolated.
    final requiresPlatformCodec =
        const {'m4a', 'aac', 'flac', 'mp4', 'm4v', 'mov', '3gp', 'webm', 'mkv'}.contains(extension);
    final requiresAndroidCodec = requiresPlatformCodec && Platform.isAndroid;
    late final ({
      int durationMs,
      int sampleRate,
      int channels,
      AudioFingerprintOutput output
    }) computation;
    if (_decoder.runtimeType == AutoAudioDecoder &&
        _algorithm is SpectralLandmarkFingerprint &&
        extension == 'wav') {
      // PCM16 WAV is decoded and fingerprinted incrementally. The rolling
      // algorithm retains only its FFT overlap plus one bounded decoder chunk.
      try {
        final decoded = await const WavPcm16StreamDecoder().open(media.storagePath);
        await _throwIfCancelled(shouldCancel);
        final output = await (_algorithm as SpectralLandmarkFingerprint)
            .generateFromChunks(decoded, shouldCancel: shouldCancel);
        computation = (
          durationMs: decoded.durationMs,
          sampleRate: decoded.sampleRate,
          channels: decoded.channels,
          output: output,
        );
      } on FormatException {
        // WAV supports many PCM encodings beyond the bounded streaming
        // decoder's PCM16 mono/stereo profile. Fall back to the configured
        // decoder rather than rejecting otherwise supported WAV variants.
        if (_decoder.runtimeType == AutoAudioDecoder &&
            _algorithm is SpectralLandmarkFingerprint) {
          final decoded = await Isolate.run(
            () => _decodeAudioInBackground(media.storagePath),
          );
          await _throwIfCancelled(shouldCancel);
          final output = await (_algorithm as SpectralLandmarkFingerprint)
              .generateCancellable(decoded, shouldCancel: shouldCancel);
          computation = (
            durationMs: decoded.durationMs,
            sampleRate: decoded.sampleRate,
            channels: decoded.channels,
            output: output,
          );
        } else {
          computation = await _decodeAndFingerprintLocally(
            media.storagePath,
            shouldCancel: shouldCancel,
          );
        }
      }
    } else if (_decoder.runtimeType == AutoAudioDecoder &&
        _algorithm is SpectralLandmarkFingerprint &&
        requiresAndroidCodec) {
      final decoded = await (_decoder as AutoAudioDecoder)
          .decodeNativeAudioChunks(media.storagePath, shouldCancel: shouldCancel);
      try {
        await _throwIfCancelled(shouldCancel);
        final output = await (_algorithm as SpectralLandmarkFingerprint)
            .generateFromChunks(decoded, shouldCancel: shouldCancel);
        computation = (
          durationMs: decoded.durationMs,
          sampleRate: decoded.sampleRate,
          channels: decoded.channels,
          output: output,
        );
      } finally {
        await decoded.dispose();
      }
    } else if (_decoder.runtimeType == AutoAudioDecoder &&
        _algorithm is SpectralLandmarkFingerprint &&
        !requiresAndroidCodec) {
      final decoded = await Isolate.run(
        () => _decodeAudioInBackground(media.storagePath),
      );
      await _throwIfCancelled(shouldCancel);
      final output = await (_algorithm as SpectralLandmarkFingerprint)
          .generateCancellable(decoded, shouldCancel: shouldCancel);
      computation = (
        durationMs: decoded.durationMs,
        sampleRate: decoded.sampleRate,
        channels: decoded.channels,
        output: output,
      );
    } else {
      computation = await _decodeAndFingerprintLocally(
        media.storagePath,
        shouldCancel: shouldCancel,
      );
    }
    await _throwIfCancelled(shouldCancel);
    final output = computation.output;
    _validateOutput(output, computation.durationMs);

    final id = _newFingerprintId();
    final artifact = await _storageManager.allocateFingerprintFile(
      fingerprintId: id,
      extension: 'bin',
    );

    var catalogRegistered = false;
    try {
      await _throwIfCancelled(shouldCancel);
      await artifact.writeAsBytes(output.bytes, flush: true);
      final checksum = await sha256.bind(artifact.openRead()).first;
      final now = DateTime.now().toUtc();
      final fingerprint = Fingerprint(
        id: id,
        mediaFileId: media.id,
        mediaType: MediaType.audio,
        algorithmKey: _algorithm.algorithmKey,
        algorithmVersion: _algorithm.algorithmVersion,
        fingerprintFormat: _algorithm.fingerprintFormat,
        dataFilePath: artifact.path,
        checksumSha256: checksum.toString(),
        sourceChecksumSha256: media.checksumSha256,
        sampleRate: computation.sampleRate,
        channels: computation.channels,
        durationMs: computation.durationMs,
        frameCount: output.frameCount,
        status: FingerprintStatus.generated,
        createdAt: now,
        updatedAt: now,
      );

      await _throwIfCancelled(shouldCancel);
      await _fingerprintCatalog.register(fingerprint);
      catalogRegistered = true;
      final segments = output.segments
          .map(
            (segment) => FingerprintSegment(
              fingerprintId: id,
              segmentIndex: segment.segmentIndex,
              startMs: segment.startMs,
              endMs: segment.endMs,
              dataOffsetBytes: segment.dataOffsetBytes,
              dataLengthBytes: segment.dataLengthBytes,
              signatureHash: segment.signatureHash,
            ),
          )
          .toList(growable: false);
      await _throwIfCancelled(shouldCancel);
      await _fingerprintCatalog.replaceSegments(id, segments);
      await _fingerprintCatalog.ensureLandmarkIndex(
        fingerprint,
        storageManager: _storageManager,
      );
      return fingerprint;
    } catch (_) {
      if (catalogRegistered) {
        try {
          await _fingerprintCatalog.remove(id);
        } catch (_) {
          // Preserve the original processing error if rollback also fails.
        }
      }
      if (await artifact.exists()) await artifact.delete();
      rethrow;
    }
  }

  Future<void> _throwIfCancelled(Future<bool> Function()? shouldCancel) async {
    if (shouldCancel != null && await shouldCancel()) {
      throw const ProcessingCancelledException();
    }
  }

  void _validateOutput(
    AudioFingerprintOutput output,
    int decodedDurationMs,
  ) {
    if (output.bytes.isEmpty || output.frameCount < 0) {
      throw StateError('Fingerprint algorithm returned an empty or invalid artifact.');
    }

    for (var i = 0; i < output.segments.length; i++) {
      final segment = output.segments[i];
      if (segment.segmentIndex != i ||
          segment.startMs < 0 ||
          segment.endMs <= segment.startMs ||
          segment.endMs > decodedDurationMs ||
          segment.dataOffsetBytes < 0 ||
          segment.dataLengthBytes <= 0 ||
          segment.dataOffsetBytes + segment.dataLengthBytes > output.bytes.length) {
        throw StateError('Fingerprint algorithm returned invalid segment metadata.');
      }
      if (i > 0 && segment.startMs < output.segments[i - 1].startMs) {
        throw StateError('Fingerprint segments must be ordered by start time.');
      }
    }
  }
}
