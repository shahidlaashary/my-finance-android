import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../domain/entities/studio_media_file.dart';
import '../../infrastructure/storage/studio_storage_manager.dart';
import 'studio_fingerprint_catalogue_service.dart';
import 'studio_media_library_service.dart';

class StudioStorageHealthReport {
  const StudioStorageHealthReport({
    required this.totalManagedBytes,
    required this.registeredMediaCount,
    required this.missingMediaIds,
    required this.corruptMediaIds,
    required this.unavailableMediaIds,
    required this.registeredFingerprintCount,
    required this.missingFingerprintIds,
    required this.corruptFingerprintIds,
    required this.orphanedFingerprintArtifactPaths,
  });

  final int totalManagedBytes;
  final int registeredMediaCount;
  final List<String> missingMediaIds;
  final List<String> corruptMediaIds;
  final List<String> unavailableMediaIds;
  final int registeredFingerprintCount;
  final List<String> missingFingerprintIds;
  final List<String> corruptFingerprintIds;
  final List<String> orphanedFingerprintArtifactPaths;

  int get healthyMediaCount => registeredMediaCount -
      missingMediaIds.length -
      corruptMediaIds.length -
      unavailableMediaIds.length;

  int get healthyFingerprintCount => registeredFingerprintCount -
      missingFingerprintIds.length -
      corruptFingerprintIds.length;
}

/// Streams a bounded-page integrity audit of Studio's managed storage.
class StudioStorageHealthService {
  const StudioStorageHealthService({
    required StudioStorageManager storageManager,
    required StudioMediaLibraryService mediaLibrary,
    StudioFingerprintCatalogueService? fingerprintCatalogue,
  })  : _storageManager = storageManager,
        _mediaLibrary = mediaLibrary,
        _fingerprintCatalogue = fingerprintCatalogue;

  final StudioStorageManager _storageManager;
  final StudioMediaLibraryService _mediaLibrary;
  final StudioFingerprintCatalogueService? _fingerprintCatalogue;

  Future<StudioStorageHealthReport> inspect() async {
    const pageSize = 500;
    final root = await _storageManager.rootDirectory;
    final rootPath = p.normalize(root.absolute.path);
    final missingMedia = <String>[];
    final corruptMedia = <String>[];
    final unavailable = <String>[];
    final missingFingerprints = <String>[];
    final corruptFingerprints = <String>[];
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
        if (item.importStatus != StudioMediaImportStatus.imported) {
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
    final catalogue = _fingerprintCatalogue;
    if (catalogue != null) {
      var fingerprintOffset = 0;
      while (true) {
        final page = await catalogue.getAll(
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

    return StudioStorageHealthReport(
      totalManagedBytes: await _storageManager.calculateTotalBytes(),
      registeredMediaCount: mediaCount,
      missingMediaIds: List.unmodifiable(missingMedia),
      corruptMediaIds: List.unmodifiable(corruptMedia),
      unavailableMediaIds: List.unmodifiable(unavailable),
      registeredFingerprintCount: fingerprintCount,
      missingFingerprintIds: List.unmodifiable(missingFingerprints),
      corruptFingerprintIds: List.unmodifiable(corruptFingerprints),
      orphanedFingerprintArtifactPaths:
          List.unmodifiable(orphanedArtifacts),
    );
  }

  Future<bool> _matchesChecksum(String path, String expected) async {
    final actual = await sha256.bind(File(path).openRead()).first;
    return actual.toString() == expected;
  }
}
