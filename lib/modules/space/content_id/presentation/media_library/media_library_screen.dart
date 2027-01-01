import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

import '../../application/services/media_import_service.dart';
import '../../application/services/media_library_service.dart';
import '../../application/services/media_metadata_service.dart';
import '../../domain/entities/media_file.dart';
import '../../infrastructure/storage/storage_manager.dart';

/// Browses and manages imported audio, video and image records in Content ID.
class MediaLibraryScreen extends StatefulWidget {
  const MediaLibraryScreen({super.key});

  @override
  State<MediaLibraryScreen> createState() =>
      _ContentIdMediaLibraryScreenState();
}

enum _MediaFilter { all, audio, video, image }

class _ContentIdMediaLibraryScreenState extends State<MediaLibraryScreen> {
  final _searchController = TextEditingController();
  final _library = MediaLibraryService();
  final _storage = StorageManager();
  final AudioPlayer _audioPlayer = AudioPlayer();
  StreamSubscription<void>? _playbackCompleteSubscription;
  String? _playingMediaId;
  Timer? _searchDebounce;
  int _loadGeneration = 0;

  _MediaFilter _filter = _MediaFilter.all;
  List<MediaFile> _files = const [];
  bool _loading = false;
  bool _importing = false;
  String? _loadError;
  int? _storageBytes;
  Future<int>? _storageBytesFuture;
  int _storageScanGeneration = 0;

  MediaImportService get _importService => MediaImportService(
        storageManager: _storage,
        mediaLibrary: _library,
      );

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _playbackCompleteSubscription = _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingMediaId = null);
    });
    _load();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    _searchDebounce?.cancel();
    _playbackCompleteSubscription?.cancel();
    _audioPlayer.dispose();
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onAppDataChanged() { if (mounted) _load(showLoading: false); }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), _load);
  }

  Future<void> _refreshStorageBytes({bool forceRefresh = false}) async {
    if (forceRefresh) _storageBytesFuture = null;
    final future = _storageBytesFuture ??= _storage.calculateTotalBytes();
    final generation = ++_storageScanGeneration;
    try {
      final bytes = await future;
      if (mounted && generation == _storageScanGeneration) {
        setState(() => _storageBytes = bytes);
      }
    } catch (_) {
      if (identical(_storageBytesFuture, future)) {
        _storageBytesFuture = null;
      }
    }
  }

  Future<void> _load({
    bool showLoading = false,
    bool refreshStorage = false,
  }) async {
    if (!mounted) return;
    final generation = ++_loadGeneration;
    if (showLoading) setState(() { _loading = true; _loadError = null; });

    try {
      final type = switch (_filter) {
        _MediaFilter.all => null,
        _MediaFilter.audio => MediaType.audio,
        _MediaFilter.video => MediaType.video,
        _MediaFilter.image => MediaType.image,
      };
      final status = switch (_filter) {
        _MediaFilter.all => null,
        _MediaFilter.audio || _MediaFilter.video || _MediaFilter.image => MediaImportStatus.imported,
      };
      // Load every matching media item in stable pages. The former
      // 200-item cap hid older files from Media Library and Content ID entry.
      const pageSize = 500;
      final results = <MediaFile>[];
      var offset = 0;
      while (true) {
        final page = await _library.browse(
          mediaType: type,
          importStatus: status,
          search: _searchController.text,
          limit: pageSize,
          offset: offset,
        );
        results.addAll(page);
        if (page.length < pageSize) break;
        offset += page.length;
      }
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _files = results;
        _loading = false;
      });
      if (refreshStorage || _storageBytesFuture == null) {
        unawaited(_refreshStorageBytes(forceRefresh: refreshStorage));
      }
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _loadError = error.toString();
      });
    }
  }

  void _changeFilter(_MediaFilter filter) {
    setState(() => _filter = filter);
    _load();
  }

  Future<void> _pickAndImport(MediaType type) async {
    if (_importing) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: switch (type) { MediaType.audio => FileType.audio, MediaType.video => FileType.video, MediaType.image => FileType.image },
        allowMultiple: false,
        withData: false,
      );
      if (!mounted || result == null || result.files.isEmpty) return;

      final selected = result.files.single;
      final sourcePath = selected.path;
      if (sourcePath == null || sourcePath.isEmpty) {
        _showMessage('The selected file could not be accessed.');
        return;
      }

      setState(() => _importing = true);
      final imported = await _importService.importFile(
        sourcePath: sourcePath,
        mediaType: type,
      );
      if (!mounted) return;

      if (!mounted) return;
      _showMessage('${imported.originalName} imported successfully.');
      await _load(refreshStorage: true);
    } catch (error) {
      if (mounted) _showMessage('Import failed: $error');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString().padLeft(4, '0');
    return '$day/$month/$year';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _playMedia(MediaFile file) async {
    try {
      if (_playingMediaId == file.id) {
        await _audioPlayer.pause();
        if (mounted) setState(() => _playingMediaId = null);
        return;
      }

      await _audioPlayer.stop();
      if (!await File(file.storagePath).exists()) {
        throw StateError('The media file could not be found.');
      }

      if (file.mediaType == MediaType.audio) {
        await _audioPlayer.play(DeviceFileSource(file.storagePath));
        if (mounted) setState(() => _playingMediaId = file.id);
      } else if (file.mediaType == MediaType.video) {
        final result = await OpenFilex.open(file.storagePath);
        if (result.type != ResultType.done) {
          throw StateError(result.message);
        }
        if (mounted) setState(() => _playingMediaId = null);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _playingMediaId = null);
        _showMessage('Could not play media: $error');
      }
    }
  }

  Future<void> _deleteMedia(MediaFile file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(dialogContext, 'Delete media file?', 'Delete media file?')),
        content: Text(file.isSharedSource
            ? 'Remove "${file.originalName}" and its generated fingerprints from Content ID? The original Studio recording will remain in AI Music.'
            : 'Delete "${file.originalName}" and its generated fingerprints from Content ID storage? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(dialogContext, 'Keep', 'Keep'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(dialogContext, 'Delete', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _library.deleteManagedMedia(file.id, storageManager: _storage);
      if (!mounted) return;
      _showMessage(file.isSharedSource
          ? 'Content ID registration and fingerprints deleted. Original Studio audio retained.'
          : 'Media file and its fingerprints deleted.');
      await _load(refreshStorage: true);
    } catch (error) {
      if (mounted) _showMessage('Could not delete media: $error');
    }
  }

  void _showDetails(MediaFile file) {
    BottomSheet.show<void>(
      title: file.originalName,
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                _DetailRow(label: 'Type', value: file.mediaType.name.toUpperCase()),
                _DetailRow(label: 'Size', value: _formatBytes(file.fileSizeBytes)),
                _DetailRow(label: 'Format', value: file.fileExtension ?? 'Unknown'),
                _DetailRow(label: 'Status', value: file.importStatus.name),
                _DetailRow(label: 'MIME type', value: file.mimeType ?? 'Unknown'),
                if (file.mediaType == MediaType.audio)
                  FutureBuilder<Map<String, Object?>?>(
                    future: MediaMetadataService().getForMedia(file.id),
                    builder: (context, snapshot) {
                      final tags = snapshot.data;
                      if (tags == null) {
                        return const _DetailRow(
                          label: 'Audio tags',
                          value: 'No embedded ID3 tags found',
                        );
                      }
                      final values = [
                        ('Title', tags['title']),
                        ('Artist', tags['artist']),
                        ('Album', tags['album']),
                        ('Track', tags['track']),
                        ('Year', tags['year']),
                        ('Genre', tags['genre']),
                      ];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 10),
                          Text(appText(context, 'Embedded audio metadata', 'Embedded audio metadata'),
                              style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(height: 4),
                          ...values.where((entry) =>
                            entry.$2 != null && entry.$2.toString().trim().isNotEmpty
                          ).map((entry) => _DetailRow(
                            label: entry.$1,
                            value: entry.$2.toString(),
                          )),
                        ],
                      );
                    },
                  ),
                _DetailRow(
                  label: 'Imported',
                  value: _formatDate(file.createdAt),
                ),
                if (file.checksumSha256 != null) ...[
                  const SizedBox(height: 8),
                  Text(appText(context, 'SHA-256', 'SHA-256'), style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 4),
                  SelectableText(
                    file.checksumSha256!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(appText(context, 'Managed file', 'Managed file'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 4),
                SelectableText(file.storagePath,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 18),

                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SpaceAppBar(
        title: Text(appText(context, 'Media Library', 'میڈیا لائبریری')),
        actions: [
          PopupMenuButton<MediaType>(
                    tooltip: appText(context, 'Import media', 'Import media'),
                    onSelected: _pickAndImport,
                    padding: EdgeInsets.zero,
                    menuPadding: const EdgeInsets.symmetric(vertical: 3),
                    constraints: const BoxConstraints(minWidth: 148, maxWidth: 148),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: MediaType.audio,
                        height: 42,
                        child: Row(
                          children: [
                            Icon(Icons.audio_file_outlined,
                                size: 17, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            const SizedBox(width: 9),
                            Text(appText(context, 'Import Audio', 'Import Audio'), style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: MediaType.video,
                        height: 42,
                        child: Row(
                          children: [
                            Icon(Icons.video_file_outlined,
                                size: 17, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            const SizedBox(width: 9),
                            Text(appText(context, 'Import Video', 'Import Video'), style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: MediaType.image,
                        height: 42,
                        child: Row(
                          children: [
                            Icon(Icons.image_outlined,
                                size: 17, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            const SizedBox(width: 9),
                            Text(appText(context, 'Import Image', 'Import Image'), style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                    ],
                    icon: const Icon(Icons.add_rounded),
          ),
          IconButton(
            tooltip: appText(context, 'Refresh', 'Refresh'),
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: appText(context, 'Search media', 'Search media'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () => _searchController.clear(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (var index = 0;
                    index < _MediaFilter.values.length;
                    index++) ...[
                  if (index > 0) const SizedBox(width: 3),
                  Expanded(
                    child: ChoiceChip(
                      showCheckmark: false,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: const VisualDensity(horizontal: -4, vertical: -3),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      labelPadding: EdgeInsets.zero,
                      label: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            const ['All', 'Audio', 'Video', 'Image'][index],
                            maxLines: 1,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                      selected: _filter == _MediaFilter.values[index],
                      onSelected: (_) => _changeFilter(_MediaFilter.values[index]),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 4, AppPagePadding.defaultHorizontal, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_files.length} files • ${_storageBytes == null ? '—' : _formatBytes(_storageBytes!)} managed storage',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ),
                if (_importing)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _loadError != null
                    ? _ErrorState(message: _loadError!, onRetry: _load)
                    : _files.isEmpty
                        ? _EmptyState(filter: _filter)
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 14, AppPagePadding.defaultHorizontal, 26),
                              itemCount: _files.length,
                              itemBuilder: (context, index) {
                                final file = _files[index];
                                final isVideo = file.mediaType == MediaType.video;
                                final isImage = file.mediaType == MediaType.image;
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 7),
                                  child: ListTile(
                                    dense: true,
                                    leading: Icon(
                                      isVideo
                                          ? Icons.videocam_outlined
                                          : isImage
                                              ? Icons.image_outlined
                                              : Icons.music_note_rounded,
                                      color: colors.primary,
                                    ),
                                    title: Text(
                                      file.originalName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '${file.mediaType.name[0].toUpperCase()}${file.mediaType.name.substring(1)} • ${_formatBytes(file.fileSizeBytes)} • ${file.importStatus.name}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (file.mediaType != MediaType.image)
                                          IconButton(
                                            tooltip: _playingMediaId == file.id
                                                ? 'Pause media'
                                                : 'Play media',
                                            onPressed: () => _playMedia(file),
                                            icon: Icon(
                                              _playingMediaId == file.id
                                                  ? Icons.pause_circle_outline_rounded
                                                  : Icons.play_circle_outline_rounded,
                                            ),
                                          ),
                                        IconButton(
                                          tooltip: appText(context, 'Delete media', 'Delete media'),
                                          onPressed: () => _deleteMedia(file),
                                          icon: const Icon(Icons.delete_outline_rounded),
                                        ),
                                      ],
                                    ),
                                    onTap: () => _showDetails(file),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(label,
                style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.filter});

  final _MediaFilter filter;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.perm_media_outlined,
                size: 54,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: 14),
            Text(appText(context, 'No media files yet', 'No media files yet'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text(
              'Import audio, video or image files. Studio recordings can also be linked without creating another audio copy.',
              textAlign: TextAlign.center,
            ),

          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 42),
            const SizedBox(height: 12),
            Text(appText(context, 'Could not load the Content ID Media Library', 'Content ID میڈیا لائبریری لوڈ نہیں ہو سکی')),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onRetry,
              child: Text(appText(context, 'Retry', 'دوبارہ کوشش کریں')),
            ),
          ],
        ),
      ),
    );
  }
}
