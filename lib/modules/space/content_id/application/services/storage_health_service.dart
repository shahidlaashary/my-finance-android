import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../domain/entities/media_file.dart';
import '../../domain/entities/fingerprint.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'fingerprint_catalog_service.dart';
import 'media_library_service.dart';

/// Snapshot of media and fingerprint files that need storage attention.
/// Snapshot of media-file and fingerprint integrity checks for Content ID.
class StorageHealthReport {
  const StorageHealthReport({
    required this.registeredMediaCount,
    required this.missingMediaIds,
    required this.corruptMediaIds,
    required this.unavailableMediaIds,
    required this.registeredFingerprintCount,
    required this.missingFingerprintIds,
    required this.corruptFingerprintIds,
    required this.unavailableFingerprintIds,
    required this.orphanedFingerprintArtifactPaths,
  });

  final int registeredMediaCount;
  final List<String> missingMediaIds;
  final List<String> corruptMediaIds;
  final List<String> unavailableMediaIds;
  final int registeredFingerprintCount;
  final List<String> missingFingerprintIds;
  final List<String> corruptFingerprintIds;
  final List<String> unavailableFingerprintIds;
  final List<String> orphanedFingerprintArtifactPaths;

  int get healthyMediaCount => registeredMediaCount -
      missingMediaIds.length -
      corruptMediaIds.length -
      unavailableMediaIds.length;

  int get healthyFingerprintCount => registeredFingerprintCount -
      missingFingerprintIds.length -
      corruptFingerprintIds.length -
      unavailableFingerprintIds.length;
}

/// Streams a bounded-page integrity audit of Content ID's managed storage.
/// Audits managed media and fingerprint storage for missing or orphaned files.
/// Checks Content ID media storage for missing files, stale links and fingerprint issues.
/// Repairs are limited to safe consistency fixes; source media is not silently rewritten.
class StorageHealthService {
  const StorageHealthService({
    required StorageManager storageManager,
    required MediaLibraryService mediaLibrary,
    FingerprintCatalogService? fingerprintCatalog,
  })  : _storageManager = storageManager,
        _mediaLibrary = mediaLibrary,
        _fingerprintCatalog = fingerprintCatalog;

  final StorageManager _storageManager;
  final MediaLibraryService _mediaLibrary;
  final FingerprintCatalogService? _fingerprintCatalog;

  Future<StorageHealthReport> inspect() async {
    const pageSize = 500;
    final root = await _storageManager.rootDirectory;
    final rootPath = p.normalize(root.absolute.path);
    final missingMedia = <String>[];
    final corruptMedia = <String>[];
    final unavailable = <String>[];
    final missingFingerprints = <String>[];
    final corruptFingerprints = <String>[];
    final unavailableFingerprints = <String>[];
    final registeredArtifactPaths = <String>{};
    var mediaCount = 0;
    var fingerprintCount = 0;

    var mediaOffset = 0;
    while (true) {
      final page = await _mediaLibrary.browse(
        limit: pageSize,
        offset: mediaOffset,
      );
      mediaCount += page.length;
      for (final item in page) {
        final path = p.normalize(p.absolute(item.storagePath));
        if (!p.isWithin(rootPath, path)) {
          corruptMedia.add(item.id);
          continue;
        }
        final type = await FileSystemEntity.type(path, followLinks: false);
        if (type == FileSystemEntityType.notFound) {
          missingMedia.add(item.id);
          continue;
        }
        if (type != FileSystemEntityType.file) {
          corruptMedia.add(item.id);
          continue;
        }
        if (item.importStatus != MediaImportStatus.imported) {
          unavailable.add(item.id);
          continue;
        }
        final checksum = item.checksumSha256?.trim().toLowerCase();
        if (checksum == null || checksum.isEmpty ||
            !await _matchesChecksum(path, checksum)) {
          corruptMedia.add(item.id);
        }
      }
      if (page.length < pageSize) break;
      mediaOffset += page.length;
    }

    // Keep media-only callers independent from the fingerprint database.
    final catalog = _fingerprintCatalog;
    if (catalog != null) {
      var fingerprintOffset = 0;
      while (true) {
        final page = await catalog.getAll(
          limit: pageSize,
          offset: fingerprintOffset,
        );
        fingerprintCount += page.length;
        for (final fingerprint in page) {
          final path = p.normalize(p.absolute(fingerprint.dataFilePath));
          registeredArtifactPaths.add(path);
          if (!p.isWithin(rootPath, path)) {
            corruptFingerprints.add(fingerprint.id);
            continue;
          }
          final type = await FileSystemEntity.type(path, followLinks: false);
          if (type == FileSystemEntityType.notFound) {
            missingFingerprints.add(fingerprint.id);
            continue;
          }
          if (type != FileSystemEntityType.file) {
            corruptFingerprints.add(fingerprint.id);
            continue;
          }
          if (fingerprint.status != FingerprintStatus.generated &&
              fingerprint.status != FingerprintStatus.indexed) {
            unavailableFingerprints.add(fingerprint.id);
            continue;
          }
          final checksum = fingerprint.checksumSha256?.trim().toLowerCase();
          if (checksum == null || checksum.isEmpty ||
              !await _matchesChecksum(path, checksum)) {
            corruptFingerprints.add(fingerprint.id);
          }
        }
        if (page.length < pageSize) break;
        fingerprintOffset += page.length;
      }
    }

    // Recursive traversal includes nested artifacts, but symlinks are never
    // followed and only regular files in the managed fingerprints directory
    // can be reported as orphaned.
    final fingerprintDirectory =
        await _storageManager.directoryFor('fingerprints');
    final orphanedArtifacts = <String>[];
    await for (final entity
        in fingerprintDirectory.list(recursive: true, followLinks: false)) {
      if (await FileSystemEntity.type(entity.path, followLinks: false) !=
          FileSystemEntityType.file) {
        continue;
      }
      final artifactPath = p.normalize(p.absolute(entity.path));
      if (!registeredArtifactPaths.contains(artifactPath)) {
        orphanedArtifacts.add(entity.path);
      }
    }
    orphanedArtifacts.sort();

    return StorageHealthReport(
      registeredMediaCount: mediaCount,
      missingMediaIds: List.unmodifiable(missingMedia),
      corruptMediaIds: List.unmodifiable(corruptMedia),
      unavailableMediaIds: List.unmodifiable(unavailable),
      registeredFingerprintCount: fingerprintCount,
      missingFingerprintIds: List.unmodifiable(missingFingerprints),
      corruptFingerprintIds: List.unmodifiable(corruptFingerprints),
      unavailableFingerprintIds: List.unmodifiable(unavailableFingerprints),
      orphanedFingerprintArtifactPaths:
          List.unmodifiable(orphanedArtifacts),
    );
  }

  Future<bool> _matchesChecksum(String path, String expected) async {
    final actual = await sha256.bind(File(path).openRead()).first;
    return actual.toString() == expected;
  }
}
