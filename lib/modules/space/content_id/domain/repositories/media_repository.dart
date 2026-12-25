import '../entities/media_file.dart';

/// Persistence contract for Content ID media-library records.
/// Query filters and paging are implemented by the selected storage adapter.
abstract interface class MediaRepository {
  Future<void> register(MediaFile mediaFile);

  Future<MediaFile?> getById(String id);

  Future<int> count({MediaType? mediaType, MediaImportStatus? importStatus, String? search});

  Future<List<MediaFile>> getAll({
    MediaType? mediaType,
    MediaImportStatus? importStatus,
    String? search,
    int limit = 50,
    int offset = 0,
  });

  Future<void> updateImportStatus(
    String id,
    MediaImportStatus status,
  );

  /// Removes the catalog record only; it does not delete the physical file.
  Future<void> removeRecord(String id);
}
