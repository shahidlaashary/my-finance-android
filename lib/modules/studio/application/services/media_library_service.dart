import '../../domain/entities/media_file.dart';
import '../../domain/repositories/media_repository.dart';
import '../../infrastructure/database/database_manager.dart';
import '../../infrastructure/repositories/sqlite_media_repository.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'fingerprint_catalogue_service.dart';

/// Application boundary for Studio's media catalogue.
///
/// UI code calls this service rather than querying the Studio database.
class MediaLibraryService {
  MediaLibraryService({
    MediaRepository? repository,
  }) : _repository = repository;

  final MediaRepository? _repository;

  Future<MediaRepository> get _readyRepository async {
    final supplied = _repository;
    if (supplied != null) return supplied;

    final database = await DatabaseManager.instance.initialize();
    return SqliteMediaRepository(database);
  }

  Future<void> register(MediaFile mediaFile) async {
    if (mediaFile.id.trim().isEmpty ||
        mediaFile.originalName.trim().isEmpty ||
        mediaFile.storagePath.trim().isEmpty) {
      throw ArgumentError('Media ID, original name and storage path are required.');
    }
    if (mediaFile.fileSizeBytes < 0 ||
        (mediaFile.durationMs != null && mediaFile.durationMs! < 0)) {
      throw ArgumentError('Media size and duration cannot be negative.');
    }
    await (await _readyRepository).register(mediaFile);
  }

  Future<MediaFile?> getById(String id) async {
    return (await _readyRepository).getById(id);
  }

  Future<int> count({
    MediaType? mediaType,
    MediaImportStatus? importStatus,
    String? search,
  }) async =>
      (await _readyRepository).count(
        mediaType: mediaType,
        importStatus: importStatus,
        search: search,
      );

  Future<List<MediaFile>> browse({
    MediaType? mediaType,
    MediaImportStatus? importStatus,
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    return (await _readyRepository).getAll(
      mediaType: mediaType,
      importStatus: importStatus,
      search: search,
      limit: limit,
      offset: offset,
    );
  }

  Future<void> markImportStatus(
    String id,
    MediaImportStatus status,
  ) async {
    await (await _readyRepository).updateImportStatus(id, status);
  }

  /// Removes a media item and its generated fingerprint artifacts from
  /// Studio-managed storage before deleting the catalogue record.
  Future<void> deleteManagedMedia(
    String id, {
    StorageManager? storageManager,
  }) async {
    final media = await getById(id);
    if (media == null) throw ArgumentError('Studio media item not found.');
    final storage = storageManager ?? StorageManager();
    final database = await DatabaseManager.instance.initialize();
    // Remove every queue entry for this media item, including completed and
    // failed history. A running worker observes the missing job as cancelled.
    await database.delete(
      'processing_jobs',
      where: "target_type = 'media' AND target_id = ?",
      whereArgs: [id],
    );
    final catalogue = FingerprintCatalogueService(mediaLibrary: this);
    final fingerprints = await catalogue.getForMediaFile(id);
    for (final fingerprint in fingerprints) {
      // Remove the catalogue row and its landmark/segment indexes as well as
      // the artifact. Deleting only the file leaves a stale Management entry.
      await catalogue.remove(fingerprint.id);
      await storage.deleteManagedFile(fingerprint.dataFilePath);
    }
    await storage.deleteManagedFile(media.storagePath);
    await (await _readyRepository).removeRecord(id);
  }

  /// Removes only the database record. Use deleteManagedMedia when the
  /// corresponding managed files should also be removed.
  Future<void> removeRecord(String id) async {
    await (await _readyRepository).removeRecord(id);
  }
}
