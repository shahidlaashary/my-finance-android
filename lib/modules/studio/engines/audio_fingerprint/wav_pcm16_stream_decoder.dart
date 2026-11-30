import 'dart:io';
import 'dart:typed_data';

import 'pcm_normalizer.dart';

/// Metadata and a bounded-memory stream of interleaved normalized PCM samples.
class DecodedAudioChunks {
  const DecodedAudioChunks({
    required this.sampleRate,
    required this.channels,
    required this.frameCount,
    required this.chunks,
    this.onDispose,
  });

  final int sampleRate;
  final int channels;
  final int frameCount;
  final Stream<Float32List> chunks;
  final Future<void> Function()? onDispose;

  Future<void> dispose() async => onDispose?.call();

  int get durationMs => ((frameCount / sampleRate) * 1000).round();
}

/// Incremental RIFF/WAVE PCM16 decoder. It reads only the WAV header up front
/// and emits bounded PCM chunks instead of materializing the complete file.
class WavPcm16StreamDecoder {
  const WavPcm16StreamDecoder({this.chunkFrames = 16384})
      : assert(chunkFrames > 0);

  final int chunkFrames;

  Future<DecodedAudioChunks> open(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw FileSystemException('Audio source does not exist.', path);
    }
    final handle = await file.open();
    int? sampleRate;
    int? channels;
    int? format;
    int? bits;
    int? dataOffset;
    int? dataLength;
    try {
      final header = await handle.read(12);
      if (header.length != 12 ||
          String.fromCharCodes(header.sublist(0, 4)) != 'RIFF' ||
          String.fromCharCodes(header.sublist(8, 12)) != 'WAVE') {
        throw const FormatException('Only RIFF/WAVE audio is supported.');
      }
      final fileLength = await handle.length();
      while (await handle.position() + 8 <= fileLength) {
        final chunkHeader = await handle.read(8);
        if (chunkHeader.length != 8) break;
        final chunkHeaderData = ByteData.sublistView(Uint8List.fromList(chunkHeader));
        final id = String.fromCharCodes(chunkHeader.sublist(0, 4));
        final length = chunkHeaderData.getUint32(4, Endian.little);
        final start = await handle.position();
        final end = start + length;
        if (end > fileLength) {
          throw const FormatException('WAV chunk exceeds file boundaries.');
        }
        if (id == 'fmt ') {
          if (length < 16) {
            throw const FormatException('Invalid WAV format chunk.');
          }
          final fmt = await handle.read(16);
          final view = ByteData.sublistView(Uint8List.fromList(fmt));
          format = view.getUint16(0, Endian.little);
          channels = view.getUint16(2, Endian.little);
          sampleRate = view.getUint32(4, Endian.little);
          bits = view.getUint16(14, Endian.little);
        } else if (id == 'data') {
          dataOffset = start;
          dataLength = length;
        }
        await handle.setPosition(end + (length.isOdd ? 1 : 0));
      }
    } finally {
      await handle.close();
    }

    if (format != 1 ||
        (channels! < 1 || channels! > 8) ||
        bits != 16 ||
        sampleRate == null ||
        sampleRate <= 0 ||
        dataOffset == null ||
        dataLength == null ||
        dataLength == 0 ||
        dataLength % (channels! * 2) != 0) {
      throw const FormatException(
        'Unsupported WAV format. Expected PCM16 mono or stereo.',
      );
    }

    final frames = dataLength ~/ (channels * 2);
    const normalizer = PcmNormalizer();
    final normalizedFrames = normalizer.normalizedFrameCount(frames, sampleRate);
    final rawChunks = _readPcmChunks(file, dataOffset, dataOffset + dataLength, channels);
    return DecodedAudioChunks(
      sampleRate: normalizer.targetSampleRate,
      channels: 1,
      frameCount: normalizedFrames,
      chunks: _normalizeChunks(
        rawChunks,
        sourceSampleRate: sampleRate,
        sourceFrames: frames,
        targetFrames: normalizedFrames,
        channels: channels,
      ),
    );
  }

  /// Opens a native decoder's temporary raw little-endian PCM16 file and
  /// returns normalized chunks. The file is removed after the stream completes.
  Future<DecodedAudioChunks> openRawPcmFile(
    String path, {
    required int sampleRate,
    required int channels,
    required int sourceFrameCount,
    bool deleteWhenDone = true,
    Future<void> Function()? onDispose,
  }) async {
    final file = File(path);
    Future<void> cleanup() async {
      if (deleteWhenDone && await file.exists()) await file.delete();
      await onDispose?.call();
    }
    if (!await file.exists()) {
      await cleanup();
      throw FileSystemException('Decoded PCM file is missing.', path);
    }
    if (sampleRate <= 0 || channels < 1 || channels > 8 || sourceFrameCount <= 0) {
      await cleanup();
      throw const FormatException('Invalid native PCM metadata.');
    }
    final expectedBytes = sourceFrameCount * channels * 2;
    if (await file.length() != expectedBytes) {
      await cleanup();
      throw const FormatException('Native PCM file length does not match its frame metadata.');
    }
    const normalizer = PcmNormalizer();
    final targetFrames = normalizer.normalizedFrameCount(sourceFrameCount, sampleRate);
    final raw = _readRawPcmFileChunks(file, channels);
    Stream<Float32List> normalized() async* {
      try {
        yield* _normalizeChunks(
          raw,
          sourceSampleRate: sampleRate,
          sourceFrames: sourceFrameCount,
          targetFrames: targetFrames,
          channels: channels,
        );
      } finally {
        await cleanup();
      }
    }
    return DecodedAudioChunks(
      sampleRate: normalizer.targetSampleRate,
      channels: 1,
      frameCount: targetFrames,
      chunks: normalized(),
      onDispose: cleanup,
    );
  }

  Stream<Float32List> _readRawPcmFileChunks(File file, int channels) async* {
    final bytesPerFrame = channels * 2;
    final maxChunkBytes = chunkFrames * bytesPerFrame;
    var pending = Uint8List(0);
    await for (final incoming in file.openRead()) {
      final joined = Uint8List(pending.length + incoming.length)
        ..setRange(0, pending.length, pending)
        ..setRange(pending.length, pending.length + incoming.length, incoming);
      final alignedLength = (joined.length ~/ bytesPerFrame) * bytesPerFrame;
      var offset = 0;
      while (alignedLength - offset >= bytesPerFrame) {
        final byteCount = (alignedLength - offset >= maxChunkBytes)
            ? maxChunkBytes
            : alignedLength - offset;
        final view = ByteData.sublistView(joined, offset, offset + byteCount);
        final samples = Float32List(byteCount ~/ 2);
        for (var i = 0; i < samples.length; i++) {
          samples[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
        }
        yield samples;
        offset += byteCount;
      }
      pending = Uint8List.fromList(joined.sublist(offset));
    }
    if (pending.isNotEmpty) {
      throw const FormatException('Native PCM file ends inside a sample frame.');
    }
  }

  /// Downmixes and resamples with a rolling source window. Only the source
  /// samples needed by the next interpolation point and one output chunk are kept.
  Stream<Float32List> _normalizeChunks(
    Stream<Float32List> source, {
    required int sourceSampleRate,
    required int sourceFrames,
    required int targetFrames,
    required int channels,
  }) async* {
    final targetRate = const PcmNormalizer().targetSampleRate;
    final pending = <double>[];
    final monoSample = Float32List(1);
    var baseFrame = 0;
    var receivedFrames = 0;
    var outputFrame = 0;
    final outputBatch = <double>[];

    await for (final chunk in source) {
      if (chunk.length % channels != 0) {
        throw const FormatException('PCM chunk ends inside a sample frame.');
      }
      final chunkFrames = chunk.length ~/ channels;
      for (var frame = 0; frame < chunkFrames; frame++) {
        var sum = 0.0;
        for (var channel = 0; channel < channels; channel++) {
          sum += chunk[frame * channels + channel];
        }
        monoSample[0] = sum / channels;
        pending.add(monoSample[0]);
      }
      receivedFrames += chunkFrames;
      while (outputFrame < targetFrames) {
        final position = outputFrame * sourceSampleRate / targetRate;
        final left = position.floor();
        final right = left + 1;
        if (right >= receivedFrames) break;
        final localLeft = left - baseFrame;
        final localRight = right - baseFrame;
        if (localLeft < 0 || localRight >= pending.length) {
          throw const FormatException('PCM resampler lost its rolling source window.');
        }
        final fraction = position - left;
        outputBatch.add(pending[localLeft] * (1 - fraction) + pending[localRight] * fraction);
        outputFrame++;
        if (outputBatch.length >= chunkFrames) {
          yield Float32List.fromList(outputBatch);
          outputBatch.clear();
        }
      }
      final nextLeft = outputFrame < targetFrames
          ? (outputFrame * sourceSampleRate / targetRate).floor()
          : sourceFrames;
      final dropFrames = (nextLeft - baseFrame).clamp(0, pending.length);
      if (dropFrames > 0) {
        pending.removeRange(0, dropFrames);
        baseFrame += dropFrames;
      }
    }

    if (receivedFrames != sourceFrames) {
      throw const FormatException('WAV source frame count does not match its data chunk.');
    }
    while (outputFrame < targetFrames) {
      final position = outputFrame * sourceSampleRate / targetRate;
      final left = position.floor().clamp(0, sourceFrames - 1);
      final right = (left + 1).clamp(0, sourceFrames - 1);
      final localLeft = left - baseFrame;
      final localRight = right - baseFrame;
      if (localLeft < 0 || localRight >= pending.length) {
        throw const FormatException('PCM resampler lost its final source window.');
      }
      final fraction = position - left;
      outputBatch.add(pending[localLeft] * (1 - fraction) + pending[localRight] * fraction);
      outputFrame++;
      if (outputBatch.length >= chunkFrames) {
        yield Float32List.fromList(outputBatch);
        outputBatch.clear();
      }
    }
    if (outputBatch.isNotEmpty) yield Float32List.fromList(outputBatch);
  }

  Stream<Float32List> _readPcmChunks(
    File file,
    int start,
    int end,
    int channels,
  ) async* {
    final bytesPerFrame = channels * 2;
    final maxChunkBytes = chunkFrames * bytesPerFrame;
    var pending = Uint8List(0);
    await for (final incoming in file.openRead(start, end)) {
      final joined = Uint8List(pending.length + incoming.length)
        ..setRange(0, pending.length, pending)
        ..setRange(pending.length, pending.length + incoming.length, incoming);
      var offset = 0;
      while (joined.length - offset >= bytesPerFrame) {
        final available = joined.length - offset;
        final byteCount = available >= maxChunkBytes
            ? maxChunkBytes
            : (available ~/ bytesPerFrame) * bytesPerFrame;
        if (byteCount == 0) break;
        final view = ByteData.sublistView(joined, offset, offset + byteCount);
        final samples = Float32List(byteCount ~/ 2);
        for (var i = 0; i < samples.length; i++) {
          samples[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
        }
        yield samples;
        offset += byteCount;
      }
      pending = Uint8List.fromList(joined.sublist(offset));
    }
    if (pending.isNotEmpty) {
      throw const FormatException('WAV PCM data ends inside a sample frame.');
    }
  }
}
