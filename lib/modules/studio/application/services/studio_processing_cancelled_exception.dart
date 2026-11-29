/// Raised when a persisted Studio fingerprint job is cancelled while
/// its worker is processing. Engines check this between expensive steps and
/// before writing catalogue artifacts.
class StudioProcessingCancelledException implements Exception {
  const StudioProcessingCancelledException();

  @override
  String toString() => 'Studio fingerprint processing was cancelled.';
}
