import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

import '../application/services/visual_match_service.dart';
import '../application/services/processing_queue_service.dart';
import '../domain/entities/media_file.dart';
import '../domain/entities/video_fingerprint_match.dart';

/// Scans video references and finds visually similar footage in the media library.
class VisualMatchScreen extends StatefulWidget {
  const VisualMatchScreen({super.key});
  @override
  State<VisualMatchScreen> createState() => _VisualMatchScreenState();
}

class _VisualMatchScreenState extends State<VisualMatchScreen> {
  final _service = VisualMatchService();
  List<MediaFile> _videos = [];
  List<VisualMatchCandidate> _scanCandidates = [];
  String? _scanSummary, _scanProgress, _error, _selected;
  bool _loading = true, _busy = false, _cancel = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final videos = await _service.videos();
      if (!mounted) return;
      videos.sort((a,b) => a.originalName.toLowerCase().compareTo(b.originalName.toLowerCase()));
      setState(() { _videos = videos; _selected = videos.isEmpty ? null : videos.first.id; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _fingerprint(MediaFile file) async {
    if (_busy) return;
    setState(() { _busy = true; _cancel = false; _scanProgress = 'Generating persistent fingerprint…'; });
    try {
      await ProcessingQueueService().runFingerprintJob(mediaId: file.id, mediaType: 'video', shouldCancel: () async => _cancel);
      if (mounted) _toast('Video fingerprint generated.');
    } catch (e) {
      if (mounted) _toast(_cancel ? 'Fingerprint cancelled.' : 'Fingerprint failed: $e');
    } finally {
      if (mounted) setState(() { _busy = false; _scanProgress = null; });
    }
  }

  Future<void> _scanLibrary() async {
    final id = _selected;
    if (id == null || _busy) return;
    setState(() { _busy = true; _cancel = false; _scanCandidates = []; _scanSummary = null; _scanProgress = 'Starting library scan…'; });
    try {
      final result = await _service.scanMatches(id, shouldCancel: () async => _cancel, onProgress: (done,total) {
        if (mounted) setState(() => _scanProgress = total == 0 ? 'No other videos to scan.' : 'Scanning $done of $total videos…');
      });
      if (mounted) setState(() {
        _scanCandidates = result.matches;
        _scanSummary = 'Scanned ${result.comparedCount} videos; skipped ${result.skippedCount} unreadable files.';
      });
    } catch (e) {
      if (mounted) _toast(_cancel ? 'Visual Match scan cancelled.' : 'Library scan failed: $e');
    } finally {
      if (mounted) setState(() { _busy = false; _scanProgress = null; });
    }
  }

  void _toast(String value) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  String _pct(double value) => '${(value * 100).toStringAsFixed(1)}%';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(title: const Text('Visual Match'), actions: [IconButton(onPressed: _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh_rounded))]),
    body: _loading ? const Center(child: CircularProgressIndicator()) : _error != null
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.error_outline_rounded, size: 40), const SizedBox(height: 12), Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12), FilledButton.tonalIcon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: const Text('Retry'))])))
      : RefreshIndicator(onRefresh: _load, child: _body()),
  );

  Widget _body() => ListView(padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16), children: [
    Text('Video fingerprint library', style: Theme.of(context).textTheme.titleMedium),
    const SizedBox(height: 4),
    Text('Generate persistent video fingerprints with the fingerprint icon, then scan an imported video against the library.', style: Theme.of(context).textTheme.bodySmall),
    const SizedBox(height: 12),
    if (_videos.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Import video files in Media Library first.'))),
    ..._videos.map((video) => Card(child: ListTile(
      leading: const Icon(Icons.video_file_outlined),
      title: Text(video.originalName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(video.durationMs == null ? 'Video file' : '${(video.durationMs! / 1000).toStringAsFixed(1)} sec'),
      trailing: IconButton.filledTonal(onPressed: _busy ? null : () => _fingerprint(video), tooltip: 'Generate video fingerprint', icon: const Icon(Icons.fingerprint_rounded)),
    ))),
    const Divider(height: 28),
    Text('Scan video library', style: Theme.of(context).textTheme.titleMedium),
    DropdownButtonFormField<String>(
      value: _videos.any((v) => v.id == _selected) ? _selected : null,
      items: _videos.map((v) => DropdownMenuItem(value: v.id, child: Text(v.originalName, overflow: TextOverflow.ellipsis))).toList(),
      decoration: const InputDecoration(labelText: 'Select video to scan', border: OutlineInputBorder()),
      onChanged: _busy ? null : (value) => setState(() => _selected = value),
    ),
    const SizedBox(height: 12),
    FilledButton.icon(onPressed: _busy || _videos.length < 2 ? null : _scanLibrary, icon: const Icon(Icons.search_rounded), label: Text(_busy ? 'Processing…' : 'Scan selected video')),
    if (_busy) ...[
      const SizedBox(height: 10),
      Text(_scanProgress ?? 'Processing…'),
      Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => setState(() => _cancel = true), icon: const Icon(Icons.stop_circle_outlined), label: const Text('Stop'))),
    ],
    if (_scanSummary != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_scanSummary!)),
    if (_scanSummary != null && _scanCandidates.isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('No strong visual matches were found.')),
    if (_scanCandidates.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Text('Library matches (${_scanCandidates.length})', style: Theme.of(context).textTheme.titleMedium)),
    ..._scanCandidates.map((candidate) => Card(child: ListTile(
      leading: const Icon(Icons.movie_filter_outlined),
      title: Text(candidate.media.originalName),
      subtitle: Text('${_pct(candidate.match.confidence)} confidence • ${candidate.match.matches} matching frames • offset ${candidate.match.offsetMs} ms'),
    ))),
  ]);
}
