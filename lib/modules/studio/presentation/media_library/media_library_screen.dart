import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:flutter/material.dart';

import '../../application/services/media_import_service.dart';
import '../../application/services/media_library_service.dart';
import '../../application/services/media_metadata_service.dart';
import '../../domain/entities/media_file.dart';
import '../../infrastructure/storage/storage_manager.dart';

class MediaLibraryScreen extends StatefulWidget {
  const MediaLibraryScreen({super.key});

  @override
  State<MediaLibraryScreen> createState() =>
      _StudioMediaLibraryScreenState();
}

enum _MediaFilter { all, audio, video, image, artTracks }

class _StudioMediaLibraryScreenState extends State<MediaLibraryScreen> {
  final _searchController = TextEditingController();
  final _library = MediaLibraryService();
  final _storage = StorageManager();
  Timer? _searchDebounce;
  int _loadGeneration = 0;

  _MediaFilter _filter = _MediaFilter.all;
  List<MediaFile> _files = const [];
  bool _loading = true;
  bool _importing = false;
  String? _loadError;
  int? _storageBytes;

  MediaImportService get _importService => MediaImportService(
        storageManager: _storage,
        mediaLibrary: _library,
      );

  @override
  void initState() {
    super.initState();
    _load();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), _load);
  }

  Future<void> _load() async {
    if (!mounted) return;
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final type = switch (_filter) {
        _MediaFilter.all => null,
        _MediaFilter.audio => MediaType.audio,
        _MediaFilter.video || _MediaFilter.artTracks => MediaType.video,
        _MediaFilter.image => MediaType.image,
      };
      final status = switch (_filter) {
        _MediaFilter.all => null,
        _MediaFilter.artTracks => MediaImportStatus.generated,
        _MediaFilter.audio || _MediaFilter.video || _MediaFilter.image => MediaImportStatus.imported,
      };
      // Load every matching media item in stable pages. The former
      // 200-item cap hid older files from Media Library and Content ID entry.
      const pageSize = 200;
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
      final bytes = await _storage.calculateTotalBytes();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _files = results;
        _storageBytes = bytes;
        _loading = false;
      });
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
      await _load();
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

  Future<void> _deleteMedia(MediaFile file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete media file?'),
        content: Text('Delete "${file.originalName}" and its generated fingerprints from Studio storage? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _library.deleteManagedMedia(file.id, storageManager: _storage);
      if (!mounted) return;
      _showMessage('Media file and its fingerprints deleted.');
      await _load();
    } catch (error) {
      if (mounted) _showMessage('Could not delete media: $error');
    }
  }

  void _showDetails(MediaFile file) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(file.originalName,
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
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
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: LinearProgressIndicator(),
                        );
                      }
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
                          Text('Embedded audio metadata',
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
                  Text('SHA-256', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 4),
                  SelectableText(
                    file.checksumSha256!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ],
                const SizedBox(height: 12),
                Text('Managed file', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 4),
                SelectableText(file.storagePath,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final result = await OpenFilex.open(file.storagePath);
                        if (result.type != ResultType.done && mounted) {
                          _showMessage('Could not open media file: ${result.message}');
                        }
                      },
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Open file'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _deleteMedia(file);
                      },
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Delete'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Media Library'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search media and Art Tracks',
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: const Text('All', maxLines: 1, softWrap: false),
                    selected: _filter == _MediaFilter.all,
                    onSelected: (_) => _changeFilter(_MediaFilter.all),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    labelPadding: EdgeInsets.zero,
                    visualDensity: const VisualDensity(horizontal: -4, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: const Text('Audio', maxLines: 1, softWrap: false),
                    selected: _filter == _MediaFilter.audio,
                    onSelected: (_) => _changeFilter(_MediaFilter.audio),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    labelPadding: EdgeInsets.zero,
                    visualDensity: const VisualDensity(horizontal: -4, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: const Text('Video', maxLines: 1, softWrap: false),
                    selected: _filter == _MediaFilter.video,
                    onSelected: (_) => _changeFilter(_MediaFilter.video),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    labelPadding: EdgeInsets.zero,
                    visualDensity: const VisualDensity(horizontal: -4, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: const Text('Image', maxLines: 1, softWrap: false),
                    selected: _filter == _MediaFilter.image,
                    onSelected: (_) => _changeFilter(_MediaFilter.image),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    labelPadding: EdgeInsets.zero,
                    visualDensity: const VisualDensity(horizontal: -4, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: const Text('Art Tracks', maxLines: 1, softWrap: false),
                    selected: _filter == _MediaFilter.artTracks,
                    onSelected: (_) => _changeFilter(_MediaFilter.artTracks),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    labelPadding: EdgeInsets.zero,
                    visualDensity: const VisualDensity(horizontal: -4, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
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
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 26),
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
                                    trailing: PopupMenuButton<String>(
                                      tooltip: 'Media actions',
                                      onSelected: (action) {
                                        if (action == 'delete') _deleteMedia(file);
                                      },
                                      itemBuilder: (context) => const [
                                        PopupMenuItem<String>(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(Icons.delete_outline_rounded, size: 19),
                                              SizedBox(width: 10),
                                              Text('Delete'),
                                            ],
                                          ),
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
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: PopupMenuButton<MediaType>(
          tooltip: 'Import media',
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
                  const Text('Import Audio', style: TextStyle(fontSize: 13)),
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
                  const Text('Import Video', style: TextStyle(fontSize: 13)),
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
                  const Text('Import Image', style: TextStyle(fontSize: 13)),
                ],
              ),
            ),
          ],
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.add_rounded,
              size: 24,
              color: Theme.of(context).colorScheme.onPrimary,
            ),
          ),
        ),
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
            Text('No media files yet',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text(
              'Import audio, video or image files. Studio keeps managed copies in its own storage.',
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
            const Text('Could not load the Studio media library'),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
