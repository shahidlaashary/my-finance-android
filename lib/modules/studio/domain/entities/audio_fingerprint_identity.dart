/// Stable identifiers and compatibility policy for audio fingerprints.
///
/// Bump [formatV2] only when the serialized landmark record layout changes
/// incompatibly. Algorithm tuning is tracked independently by semantic
/// [algorithmVersion]. Keep readers for older formats when adding a new one.
class AudioFingerprintIdentity {
  AudioFingerprintIdentity._();

  static const algorithmKey = 'audio.landmark';
  static const algorithmLabel = 'Spectral Landmark';
  static const algorithmVersion = '1.2.0';

  static const formatV1 = 'audio-landmark-v1';
  static const formatLabelV1 = 'Audio Landmark V1';

  /// Future format identifiers are added here with an explicit reader/indexer.
  static const formatV2 = 'audio-landmark-v2';
  static const supportedFormats = <String>{formatV1};

  static bool supportsFormat(String format) => supportedFormats.contains(format);

  static String formatLabel(String format) => switch (format) {
        formatV1 => formatLabelV1,
        formatV2 => 'Audio Landmark V2',
        _ => format,
      };
}
