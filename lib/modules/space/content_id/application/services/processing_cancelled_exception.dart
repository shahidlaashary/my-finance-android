/// Raised when a persisted Content ID fingerprint job is cancelled while
/// its worker is processing. Engines check this between expensive steps and
/// before writing catalogue artifacts.
class ProcessingCancelledException implements Exception {
  const ProcessingCancelledException();

  @override
  String toString() => 'Content ID fingerprint processing was cancelled.';
}
