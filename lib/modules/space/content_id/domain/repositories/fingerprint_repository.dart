import '../entities/fingerprint.dart';
import '../entities/media_file.dart';

/// Persistence contract for versioned media fingerprints.
/// Implementations own storage details; application services depend on this interface.
abstract interface class FingerprintRepository {
  Future<void> register(Fingerprint fingerprint);

  Future<Fingerprint?> getById(String id);

  Future<List<Fingerprint>> getAll({
    MediaType? mediaType,
    int limit = 500,
    int offset = 0,
  });

  Future<Fingerprint?> getForMedia({
    required String mediaFileId,
    required String algorithmKey,
    required String algorithmVersion,
  });

  Future<List<Fingerprint>> getForMediaFile(String mediaFileId);

  Future<void> replaceSegments(
    String fingerprintId,
    List<FingerprintSegment> segments,
  );

  Future<bool> hasLandmarkIndex(String fingerprintId);

  Future<void> replaceLandmarkBins(
    String fingerprintId,
    String algorithmKey,
    String algorithmVersion,
    Set<int> bins,
  );

  Future<List<String>> findMediaIdsMissingLandmarkIndex({
    required String algorithmKey,
    required String algorithmVersion,
    required String excludedMediaId,
  });

  Future<Set<String>> findMediaIdsByLandmarkBins({
    required String algorithmKey,
    required String algorithmVersion,
    required Set<int> bins,
  });

  Future<List<FingerprintSegment>> getSegments(String fingerprintId);

  Future<void> updateStatus(String id, FingerprintStatus status);

  Future<void> remove(String id);
}
