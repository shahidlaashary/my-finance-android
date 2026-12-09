import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Owns Content ID's private media directory. Content ID owns a private `content_id` root, separate from Studio storage.
///
/// All media stays inside the app's support directory and is independent
/// from My Space's document library.
class StorageManager {
  StorageManager({Directory? rootDirectory})
      : _providedRootDirectory = rootDirectory;

  final Directory? _providedRootDirectory;
  Future<Directory>? _rootDirectoryFuture;

  Future<Directory> get rootDirectory {
    return _rootDirectoryFuture ??= _resolveRootDirectory();
  }

  Future<Directory> _resolveRootDirectory() async {
    final base = _providedRootDirectory ?? await getApplicationSupportDirectory();
    final root = Directory(p.join(base.path, 'content_id'));
    await root.create(recursive: true);
    return root;
  }

  Future<Directory> directoryFor(String category) async {
    const supported = {
      'audio',
      'video',
      'image',
      'thumbnails',
      'fingerprints',
      'temporary',
      'evidence',
    };
    if (!supported.contains(category)) {
      throw ArgumentError.value(category, 'category', 'Unsupported Content ID storage category.');
    }

    final root = await rootDirectory;
    final directory = Directory(p.join(root.path, category));
    await directory.create(recursive: true);
    return directory;
  }

  void _validateId(String id, String parameterName) {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) {
      throw ArgumentError.value(
        id,
        parameterName,
        'A safe ID containing only letters, numbers, underscores or hyphens is required.',
      );
    }
  }

  String _normalizeExtension(String extension) {
    final trimmed = extension.trim().toLowerCase();
    final normalized = trimmed.startsWith('.') ? trimmed : '.$trimmed';
    if (!RegExp(r'^\.[a-z0-9]{1,16}$').hasMatch(normalized)) {
      throw ArgumentError.value(
        extension,
        'extension',
        'A simple file extension containing 1–16 letters or numbers is required.',
      );
    }
    return normalized;
  }

  Future<File> allocateMediaFile({
    required String id,
    required String extension,
    required bool isVideo,
    bool isImage = false,
  }) async {
    _validateId(id, 'id');
    final directory = await directoryFor(isImage ? 'image' : (isVideo ? 'video' : 'audio'));
    final normalizedExtension = _normalizeExtension(extension);
    return File(p.join(directory.path, '$id$normalizedExtension'));
  }

  Future<File> allocateFingerprintFile({
    required String fingerprintId,
    required String extension,
  }) async {
    _validateId(fingerprintId, 'fingerprintId');
    final directory = await directoryFor('fingerprints');
    final normalizedExtension = _normalizeExtension(extension);
    return File(p.join(directory.path, '$fingerprintId$normalizedExtension'));
  }

  Future<File> allocateEvidenceFile({
    required String evidenceId,
    required String extension,
  }) async {
    _validateId(evidenceId, 'evidenceId');
    final directory = await directoryFor('evidence');
    final normalizedExtension = _normalizeExtension(extension);
    return File(p.join(directory.path, '$evidenceId$normalizedExtension'));
  }

  Future<int> calculateTotalBytes() async {
    final root = await rootDirectory;
    if (!await root.exists()) return 0;

    var total = 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  Future<bool> fileExists(String path) async => File(path).exists();

  Future<void> deleteManagedFile(String path) async {
    final root = await rootDirectory;
    final normalizedRoot = p.normalize(root.absolute.path);
    final normalizedFile = p.normalize(p.absolute(path));
    if (!p.isWithin(normalizedRoot, normalizedFile)) {
      throw ArgumentError('Refusing to delete a file outside Content ID storage.');
    }

    final file = File(normalizedFile);
    if (await file.exists()) await file.delete();
  }
}
