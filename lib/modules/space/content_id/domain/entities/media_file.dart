/// Media asset kind stored in the Content ID library.
enum MediaType {
  audio,
  video,
  image;

  static MediaType fromDatabase(String value) {
    return MediaType.values.firstWhere(
      (type) => type.name == value,
      orElse: () => throw FormatException('Unsupported Content ID media type: $value'),
    );
  }
}

/// Import lifecycle state for a managed media asset.
enum MediaImportStatus {
  pending,
  imported,
  missing,
  failed;

  static MediaImportStatus fromDatabase(String value) {
    return MediaImportStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => throw FormatException('Unsupported Content ID import status: $value'),
    );
  }
}

/// Domain representation of a media asset registered in Content ID.
///
/// The actual media bytes stay in managed file storage. SQLite stores only
/// metadata and the path to the managed file.
/// Workspace catalog entry for an imported audio, video or image asset.
/// The source path points to Content ID-managed storage rather than the original picker location.
/// Searchable metadata for a media asset stored in Content ID-managed storage.
class MediaFile {
  const MediaFile({
    required this.id,
    required this.mediaType,
    required this.originalName,
    required this.storagePath,
    required this.fileSizeBytes,
    required this.importStatus,
    required this.createdAt,
    required this.updatedAt,
    this.mimeType,
    this.fileExtension,
    this.durationMs,
    this.checksumSha256,
    this.isSharedSource = false,
  });

  final String id;
  final MediaType mediaType;
  final String originalName;
  final String storagePath;
  final String? mimeType;
  final String? fileExtension;
  final int fileSizeBytes;
  final int? durationMs;
  final String? checksumSha256;
  final bool isSharedSource;
  final MediaImportStatus importStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory MediaFile.fromMap(Map<String, Object?> map) {
    return MediaFile(
      id: map['id'] as String,
      mediaType: MediaType.fromDatabase(map['media_type'] as String),
      originalName: map['original_name'] as String,
      storagePath: map['storage_path'] as String,
      mimeType: map['mime_type'] as String?,
      fileExtension: map['file_extension'] as String?,
      fileSizeBytes: map['file_size_bytes'] as int,
      durationMs: map['duration_ms'] as int?,
      checksumSha256: map['checksum_sha256'] as String?,
      isSharedSource: ((map['is_shared_source'] as num?)?.toInt() ?? 0) == 1,
      importStatus: MediaImportStatus.fromDatabase(
        map['import_status'] as String,
      ),
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'media_type': mediaType.name,
      'original_name': originalName,
      'storage_path': storagePath,
      'mime_type': mimeType,
      'file_extension': fileExtension,
      'file_size_bytes': fileSizeBytes,
      'duration_ms': durationMs,
      'checksum_sha256': checksumSha256,
      'is_shared_source': isSharedSource ? 1 : 0,
      'import_status': importStatus.name,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }
}
