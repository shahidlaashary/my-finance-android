/// Stable identifiers and compatibility policy for audio fingerprints.
///
/// These machine identifiers are persisted in the reference catalogue. Keep
/// V1 identifiers stable; only the user-facing labels are shortened. A new
/// format version is required only when serialized landmark bytes change
/// incompatibly. Algorithm tuning is versioned independently.
class AudioFingerprintIdentity {
  AudioFingerprintIdentity._();

  static const algorithmKey = 'studio.audio.spectral-landmark';
  static const algorithmLabel = 'Spectral Landmark';
  static const algorithmVersion = '1.2.0';

  static const formatV1 = 'studio-audio-landmarks-v1';
  static const formatLabelV1 = 'Audio Landmark V1';

  /// Reserved for a future incompatible serialization change.
  /// Add it to [supportedFormats] only when its reader/indexer is implemented.
  static const formatV2 = 'studio-audio-landmarks-v2';
  static const supportedFormats = <String>{formatV1};

  static bool supportsFormat(String format) => supportedFormats.contains(format);

  static String formatLabel(String format) => switch (format) {
        formatV1 => formatLabelV1,
        formatV2 => 'Audio Landmark V2',
        _ => format,
      };
}
