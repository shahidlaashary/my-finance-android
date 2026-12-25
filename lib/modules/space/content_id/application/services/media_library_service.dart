import 'package:sqflite/sqflite.dart';

import '../../domain/entities/media_file.dart';
import '../../domain/repositories/media_repository.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import '../../infrastructure/repositories/sqlite_media_repository.dart';
import '../../infrastructure/repositories/sqlite_fingerprint_repository.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'fingerprint_catalog_service.dart';
import 'media_reference_cleanup_service.dart';

/// Application boundary for Content ID's media catalog.
///
/// UI code calls this service rather than querying the Content ID database.
/// Coordinates the Content ID media library, repositories and stored media files.
/// Cleanup keeps database references aligned when a media item or its file is removed.
class MediaLibraryService {
  MediaLibraryService({
    MediaRepository? repository,
    Database? database,
    MediaReferenceCleanupService? referenceCleanupService,
  })  : _repository = repository,
        _database = database,
        _referenceCleanupService =
            referenceCleanupService ?? MediaReferenceCleanupService();

  final MediaRepository? _repository;
  final Database? _database;
  final MediaReferenceCleanupService _referenceCleanupService;

  Future<MediaRepository> get _readyRepository async {
    final supplied = _repository;
    if (supplied != null) return supplied;

    final database = _database ?? await MySpaceService.instance.database;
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
    AppRefreshController.notifyChanged();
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
  /// Content ID-managed storage before deleting the catalog record.
  Future<void> deleteManagedMedia(
    String id, {
    StorageManager? storageManager,
  }) async {
    final media = await getById(id);
    if (media == null) throw ArgumentError('Content ID media item not found.');
    final storage = storageManager ?? StorageManager();
    final database = _database ?? await MySpaceService.instance.database;
    final catalog = FingerprintCatalogService(
      repository: SqliteFingerprintRepository(database),
      mediaLibrary: this,
    );
    final fingerprints = await catalog.getForMediaFile(id);

    // Detach references owned by Workspace and AI Music before removing the
    // Content ID record. If either owner database is unavailable, keep the media
    // and its managed files so the user can retry without breaking references.
    await _referenceCleanupService.detachMediaFile(id);

    // Remove the queue history, fingerprint catalog and source media in one
    // transaction. This prevents a failed/interrupted cleanup from leaving a
    // fingerprint visible in Management after its recording was deleted.
    await database.transaction((txn) async {
      await txn.delete(
        'processing_jobs',
        where: "target_type = 'media' AND target_id = ?",
        whereArgs: [id],
      );
      await txn.delete(
        'fingerprint_indexes',
        where: 'fingerprint_id IN (SELECT id FROM fingerprints WHERE media_file_id = ?)',
        whereArgs: [id],
      );
      await txn.delete(
        'fingerprint_segments',
        where: 'fingerprint_id IN (SELECT id FROM fingerprints WHERE media_file_id = ?)',
        whereArgs: [id],
      );
      await txn.delete(
        'fingerprints',
        where: 'media_file_id = ?',
        whereArgs: [id],
      );
      await txn.delete(
        'media_files',
        where: 'id = ?',
        whereArgs: [id],
      );
    });
    AppRefreshController.notifyChanged();

    // Database visibility is already cleared. Remove managed files afterward
    // so a filesystem error cannot leave stale queue/catalog rows behind.
    for (final fingerprint in fingerprints) {
      await storage.deleteManagedFile(fingerprint.dataFilePath);
    }
    if (!media.isSharedSource) {
      await storage.deleteManagedFile(media.storagePath);
    }
  }

  /// Removes only the Content ID catalog row. This is used for import rollback;
  /// user-initiated deletion must go through deleteManagedMedia.
  Future<void> removeRecord(String id) async {
    await (await _readyRepository).removeRecord(id);
    AppRefreshController.notifyChanged();
  }
}
