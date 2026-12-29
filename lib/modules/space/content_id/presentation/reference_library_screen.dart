import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:intl/intl.dart';

import '../application/services/fingerprint_catalog_service.dart';
import '../application/services/media_library_service.dart';
import '../domain/entities/fingerprint.dart';
import '../domain/entities/audio_fingerprint_identity.dart';
import '../domain/entities/media_file.dart';
import '../infrastructure/storage/storage_manager.dart';

/// Browse generated Content ID references and manage their catalog status.
class ReferenceLibraryScreen extends StatefulWidget {
  const ReferenceLibraryScreen({super.key});

  @override
  State<ReferenceLibraryScreen> createState() =>
      _ReferenceLibraryScreenState();
}

class _ReferenceLibraryScreenState
    extends State<ReferenceLibraryScreen> {
  final _catalog = FingerprintCatalogService();
  final _mediaLibrary = MediaLibraryService();
  final _storage = StorageManager();
  final _searchController = TextEditingController();

  List<Fingerprint> _fingerprints = [];
  Map<String, MediaFile> _mediaById = {};
  String _filter = 'All';
  String _search = '';
  static const int _pageSize = 50;
  int _nextOffset = 0;
  bool _hasMore = true;
  bool _loadingMore = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _load();
    _searchController.addListener(() {
      if (mounted) setState(() => _search = _searchController.text.trim());
    });
  }

  void _onAppDataChanged() {
    if (mounted) _load(showLoading: false);
  }

  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool showLoading = true}) async {
    if (!mounted) return;
    setState(() {
      if (showLoading) {
        _loading = true;
        _error = null;
        _fingerprints = [];
        _mediaById = {};
      }
      _loadingMore = false;
      _nextOffset = 0;
      _hasMore = true;
    });
    await _loadNextPage(replaceFirstPage: true);
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    await _loadNextPage();
  }

  Future<void> _loadNextPage({bool replaceFirstPage = false}) async {
    final loadCompleteCatalog = _search.isNotEmpty || _filter == 'Duplicates';
    try {
      while (true) {
        final mediaType = switch (_filter) {
          'Audio' => MediaType.audio,
          'Visual' => MediaType.video,
          'Images' => MediaType.image,
          _ => null,
        };
        final page = await _catalog.getAll(
          mediaType: mediaType,
          limit: _pageSize,
          offset: _nextOffset,
        );
        if (page.isEmpty) {
          if (!mounted) return;
          setState(() {
            if (replaceFirstPage) { _fingerprints = []; _mediaById = {}; }
            _hasMore = false;
            _loading = false;
            _loadingMore = false;
          });
          break;
        }
        final mediaIds = page.map((item) => item.mediaFileId).toSet();
        final mediaItems = await Future.wait(mediaIds.map(_mediaLibrary.getById));
        if (!mounted) return;
        final hasMore = page.length == _pageSize;
        setState(() {
          if (replaceFirstPage) {
            _fingerprints = List.of(page);
            _mediaById = {};
          } else {
            _fingerprints = [..._fingerprints, ...page];
          }
          for (final item in mediaItems) {
            if (item != null) _mediaById[item.id] = item;
          }
          _nextOffset += page.length;
          _hasMore = hasMore;
          _loading = loadCompleteCatalog && hasMore;
          _loadingMore = loadCompleteCatalog && hasMore;
        });
        if (!loadCompleteCatalog || !hasMore) break;
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Map<String, int> _duplicateCounts() {
    final counts = <String, int>{};
    for (final item in _fingerprints) {
      final checksum = item.checksumSha256;
      if (checksum == null || checksum.isEmpty) continue;
      final key = '${item.algorithmKey}|${item.algorithmVersion}|$checksum';
      counts.update(key, (value) => value + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  List<Fingerprint> get _visibleFingerprints {
    final duplicateCounts = _duplicateCounts();
    return _fingerprints.where((item) {
      final media = _mediaById[item.mediaFileId];
      if (_filter == 'Audio' && item.mediaType != MediaType.audio) {
        return false;
      }
      if (_filter == 'Visual' && item.mediaType != MediaType.video) {
        return false;
      }
      if (_filter == 'Images' && item.mediaType != MediaType.image) {
        return false;
      }
      if (_filter == 'Duplicates') {
        final checksum = item.checksumSha256;
        if (checksum == null || checksum.isEmpty) return false;
        final key = '${item.algorithmKey}|${item.algorithmVersion}|$checksum';
        if ((duplicateCounts[key] ?? 0) < 2) return false;
      }
      if (_search.isEmpty) return true;
      final name = media?.originalName ?? item.mediaFileId;
      return name.toLowerCase().contains(_search.toLowerCase()) ||
          item.algorithmKey.toLowerCase().contains(_search.toLowerCase()) ||
          item.status.name.toLowerCase().contains(_search.toLowerCase());
    }).toList(growable: false);
  }

  Future<void> _showDetails(Fingerprint fingerprint) async {
    try {
      final segments = await _catalog.getSegments(fingerprint.id);
      if (!mounted) return;
      final mediaName = _mediaById[fingerprint.mediaFileId]?.originalName ??
          fingerprint.mediaFileId;
      await BottomSheet.show<void>(
        context: context,
      useRootNavigator: true,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BottomSheet.header(
                title: appText(context, 'Reference details', 'ریفرنس کی تفصیلات'),
                onClose: () => Navigator.pop(context),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(mediaName),
                      const SizedBox(height: 14),
                  Text(mediaName),
                  const SizedBox(height: 14),
                  _detailRow('Type', fingerprint.mediaType.name),
                  _detailRow('Algorithm', fingerprint.algorithmKey == AudioFingerprintIdentity.algorithmKey
                      ? AudioFingerprintIdentity.algorithmLabel
                      : fingerprint.algorithmKey),
                  _detailRow('Version', fingerprint.algorithmVersion),
                  _detailRow('Format', AudioFingerprintIdentity.formatLabel(fingerprint.fingerprintFormat)),
                  _detailRow('Status', fingerprint.status.name),
                  _detailRow('Signatures / frames', fingerprint.frameCount.toString()),
                  _detailRow('Segments', segments.length.toString()),
                  _detailRow('Duration', fingerprint.durationMs == null
                      ? 'Unknown'
                      : '${(fingerprint.durationMs! / 1000).toStringAsFixed(1)} sec'),
                  if (fingerprint.sampleRate != null)
                    _detailRow('Sample rate', '${fingerprint.sampleRate} Hz'),
                  if (fingerprint.channels != null)
                    _detailRow('Channels', fingerprint.channels.toString()),
                  _detailRow('SHA-256', fingerprint.checksumSha256 ?? 'Unavailable'),
                  _detailRow('Created', DateFormat('dd MMM yyyy').format(fingerprint.createdAt.toLocal())),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Could not load reference details', 'ریفرنس کی تفصیلات لوڈ نہیں ہو سکیں')}: $error')),
      );
    }
  }

  Widget _detailRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 112, child: Text(appText(context, label, label),
                style: Theme.of(context).textTheme.bodySmall)),
            Expanded(child: SelectableText(value,
                style: Theme.of(context).textTheme.bodySmall)),
          ],
        ),
      );

  Future<void> _deleteReference(Fingerprint fingerprint) async {
    final name = _mediaById[fingerprint.mediaFileId]?.originalName ??
        fingerprint.mediaFileId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(appText(context, 'Remove reference?', 'ریفرنس ہٹائیں؟')),
        content: Text('${appText(context, 'Remove the fingerprint for', 'اس کا فنگر پرنٹ ہٹا دیں')} "$name"? ${appText(context, 'The imported media file will remain in the Content ID Media Library.', 'درآمد شدہ میڈیا فائل Content ID میڈیا لائبریری میں موجود رہے گی۔')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
              child: Text(appText(context, 'Keep', 'برقرار رکھیں'))),
          FilledButton(onPressed: () => Navigator.pop(context, true),
              child: Text(appText(context, 'Remove', 'ہٹائیں'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _catalog.remove(fingerprint.id);
      try {
        await _storage.deleteManagedFile(fingerprint.dataFilePath);
      } catch (_) {
        // An orphaned managed artifact is harmless and can be cleaned later.
      }
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, 'Reference removed. Original media was kept.', 'ریفرنس ہٹا دیا گیا۔ اصل میڈیا برقرار رکھا گیا۔'))),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Could not remove reference', 'ریفرنس نہیں ہٹایا جا سکا')}: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleFingerprints;
    final duplicates = _duplicateCounts();
    final duplicateCount = duplicates.values
        .where((count) => count > 1)
        .fold<int>(0, (sum, count) => sum + count);

    return Scaffold(
      appBar: SpaceAppBar(
        title: Text(appText(context, 'Reference Library', 'ریفرنس لائبریری')),
        actions: [
          IconButton(
            tooltip: appText(context, 'Refresh references', 'ریفرنسز تازہ کریں'),
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 28),
          children: [
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(appText(context, 'Content ID references', 'Content ID ریفرنسز'),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            )),
                    const SizedBox(height: 3),
                    Text(
                      appText(context, 'Fingerprints generated from your managed Content ID media. Audio and visual references stay indexed independently.', 'آپ کے زیرِ انتظام Content ID میڈیا سے بنائے گئے فنگر پرنٹس۔ آڈیو اور بصری ریفرنسز الگ الگ انڈیکس ہوتے ہیں۔'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _metric(context, appText(context, 'Loaded references', 'لوڈ شدہ ریفرنسز'), _fingerprints.length),
                        const SizedBox(width: 18),
                        _metric(context, appText(context, 'Duplicates loaded', 'لوڈ شدہ ڈپلیکیٹس'), duplicateCount),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: appText(context, 'Search media or algorithm', 'میڈیا یا الگورتھم تلاش کریں'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.isEmpty
                    ? null
                    : IconButton(
                        onPressed: _searchController.clear,
                        icon: const Icon(Icons.close_rounded),
                      ),
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) => _load(),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (var index = 0;
                      index < ['All', 'Audio', 'Visual', 'Images', 'Duplicates'].length;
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
                              ['All', 'Audio', 'Visual', 'Images', 'Duplicates'][index],
                              maxLines: 1,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                        selected: _filter ==
                            ['All', 'Audio', 'Visual', 'Images', 'Duplicates'][index],
                        onSelected: (_) {
                          final filter =
                              ['All', 'Audio', 'Visual', 'Images', 'Duplicates'][index];
                          setState(() => _filter = filter);
                          _load();
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(36),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.error_outline_rounded),
                  title: Text(appText(context, 'Reference library could not load', 'ریفرنس لائبریری لوڈ نہیں ہو سکی')),
                  subtitle: Text(_error!),
                  trailing: IconButton(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ),
              )
            else if (visible.isEmpty) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    children: [
                      const Icon(Icons.fingerprint_rounded, size: 34),
                      const SizedBox(height: 8),
                      Text(
                        _fingerprints.isEmpty
                            ? 'No references generated yet'
                            : 'No references on this page match this search',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _fingerprints.isEmpty
                            ? 'Run Audio Match or Visual Match on imported media to create references.'
                            : 'Load the next page or try another name or media filter.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              if (_hasMore)
                Align(
                  alignment: Alignment.center,
                  child: TextButton.icon(
                    onPressed: _loadingMore ? null : _loadMore,
                    icon: _loadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more_rounded),
                    label: Text(_loadingMore ? appText(context, 'Loading…', 'لوڈ ہو رہا ہے…') : appText(context, 'Load more references', 'مزید ریفرنسز لوڈ کریں')),
                  ),
                ),
            ]
            else ...[
              Text(
                'Showing ${visible.length} loaded references',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 8),
              ...visible.map((fingerprint) {
                final media = _mediaById[fingerprint.mediaFileId];
                final checksum = fingerprint.checksumSha256;
                final key = checksum == null
                    ? null
                    : '${fingerprint.algorithmKey}|${fingerprint.algorithmVersion}|$checksum';
                final isDuplicate = key != null && (duplicates[key] ?? 0) > 1;
                final isAudio = fingerprint.mediaType == MediaType.audio;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(13, 7, 8, 7),
                    leading: CircleAvatar(
                      child: Icon(isAudio
                          ? Icons.graphic_eq_rounded
                          : Icons.video_camera_back_outlined),
                    ),
                    title: Text(
                      media?.originalName ?? 'Missing source media',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 3),
                        Text(
                          '${isAudio ? 'Audio Match' : 'Visual Match'} • ${fingerprint.algorithmKey == AudioFingerprintIdentity.algorithmKey ? AudioFingerprintIdentity.algorithmLabel : fingerprint.algorithmKey} • ${fingerprint.algorithmVersion} • ${fingerprint.frameCount} signatures',
                        ),
                        Text(
                          'Status: ${fingerprint.status.name} • ${DateFormat('dd MMM yyyy').format(fingerprint.createdAt.toLocal())}',
                        ),
                        if (isDuplicate)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Exact fingerprint duplicate • ${duplicates[key]} entries',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.tertiary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    onTap: () => _showDetails(fingerprint),
                    trailing: PopupMenuButton<String>(
                      tooltip: appText(context, 'Reference actions', 'ریفرنس کے اختیارات'),
                      onSelected: (action) {
                        if (action == 'details') {
                          _showDetails(fingerprint);
                        } else if (action == 'delete') {
                          _deleteReference(fingerprint);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(value: 'details',
                            child: Text(appText(context, 'View details', 'تفصیلات دیکھیں'))),
                        PopupMenuItem(value: 'delete',
                            child: Text(appText(context, 'Remove reference', 'ریفرنس ہٹائیں'))),
                      ],
                    ),
                  ),
                );
              }),
              if (_hasMore)
                Align(
                  alignment: Alignment.center,
                  child: TextButton.icon(
                    onPressed: _loadingMore ? null : _loadMore,
                    icon: _loadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more_rounded),
                    label: Text(_loadingMore ? appText(context, 'Loading…', 'لوڈ ہو رہا ہے…') : appText(context, 'Load more references', 'مزید ریفرنسز لوڈ کریں')),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metric(BuildContext context, String label, int value) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value.toString(),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
}
