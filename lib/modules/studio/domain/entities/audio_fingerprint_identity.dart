/// Current identity and version for the fresh audio fingerprint system.
///
/// Existing testing references are disposable. The app starts with this
/// current format; future incompatible format changes get a new version.
class AudioFingerprintIdentity {
  AudioFingerprintIdentity._();

  static const algorithmKey = 'audio.landmark';
  static const algorithmLabel = 'Spectral Landmark';
  static const algorithmVersion = '1.0.0';

  static const formatV1 = 'audio-landmark-v1';
  static const formatLabelV1 = 'Audio Landmark V1';

  static bool supportsFormat(String format) => format == formatV1;

  static String formatLabel(String format) =>
      format == formatV1 ? formatLabelV1 : format;
}
