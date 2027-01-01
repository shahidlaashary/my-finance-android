import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

import '../application/services/composition_match_service.dart';
import '../domain/entities/media_file.dart';
import '../engines/audio_fingerprint/auto_audio_decoder.dart';

/// Compares musical note content to find likely composition matches across media.
class CompositionMatchScreen extends StatefulWidget {
  const CompositionMatchScreen({super.key});
  @override
  State<CompositionMatchScreen> createState() => _CompositionMatchScreenState();
}

class _CompositionMatchScreenState extends State<CompositionMatchScreen> {
  final _service = CompositionMatchService();
  List<MediaFile> _files = [];
  List<CompositionMatchCandidate> _matches = [];
  List<Map<String, Object?>> _history = [];
  bool _loading = false, _busy = false, _cancel = false;
  String? _error, _summary, _progress;

  bool _supports(MediaFile media) =>
      AutoAudioDecoder.supportedExtensions.contains((media.fileExtension ?? '').toLowerCase()) &&
      media.fileSizeBytes <= AutoAudioDecoder.maxEncodedFileBytes;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load({bool showLoading = false}) async {
    if (mounted && showLoading) setState(() { _loading = true; _error = null; });
    try {
      final files = await _service.audioFiles();
      final history = await _service.history();
      if (!mounted) return;
      files.sort((a, b) => a.originalName.toLowerCase().compareTo(b.originalName.toLowerCase()));
      setState(() { _files = files; _history = history; _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _scan(MediaFile media) async {
    if (_busy) return;
    setState(() {
      _busy = true; _cancel = false; _matches = []; _summary = null;
      _error = null; _progress = 'Preparing composition analysis…';
    });
    try {
      final result = await _service.scanMatches(
        media.id,
        shouldCancel: () async => _cancel,
        onProgress: (completed, total, label) { if (mounted) setState(() => _progress = label); },
      );
      final history = await _service.history();
      if (!mounted) return;
      setState(() {
        _matches = result.matches;
        _history = history;
        _summary = 'Compared ${result.comparedCount} sources; skipped ${result.skippedCount} unreadable or unsupported files.';
        _progress = null;
      });
      _toast(result.matches.isEmpty
          ? 'No strong composition candidates found. Review the scan summary.'
          : 'Composition scan completed. ${result.matches.length} potential candidates found.');
    } catch (error) {
      if (!mounted) return;
      setState(() { _progress = null; if (!_cancel) _error = 'Composition Match failed: $error'; });
      _toast(_cancel ? 'Composition scan cancelled.' : 'Composition Match failed: $error');
    } finally {
      if (mounted) setState(() { _busy = false; _progress = null; });
    }
  }

  void _toast(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  String _pct(double value) => '${(value * 100).toStringAsFixed(1)}%';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(
      title: Text(appText(context, 'Composition Match', 'کمپوزیشن کی مماثلت')),
      actions: [IconButton(tooltip: appText(context, 'Refresh', 'تازہ کریں'), onPressed: _busy ? null : () => _load(showLoading: true), icon: const Icon(Icons.refresh_rounded))],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null && _files.isEmpty
            ? _errorState()
            : RefreshIndicator(onRefresh: _load, child: _body()),
  );

  Widget _errorState() => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 24, AppPagePadding.defaultHorizontal, 24),
    children: [
      const SizedBox(height: 90),
      Icon(Icons.error_outline_rounded, size: 42, color: Theme.of(context).colorScheme.error),
      const SizedBox(height: 12),
      Text(appText(context, 'Composition Match could not load', 'کمپوزیشن مماثلت لوڈ نہیں ہو سکی'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 6),
      Text(_error ?? appText(context, 'An unexpected error occurred.', 'ایک غیر متوقع خرابی پیش آئی۔'), textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Center(child: OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: Text(appText(context, 'Try again', 'دوبارہ کوشش کریں')))),
    ],
  );

  Widget _body() => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 14, AppPagePadding.defaultHorizontal, 26),
    children: [
      _intro(),
      const SizedBox(height: 16),
      Text(appText(context, 'Audio sources', 'آڈیو ذرائع'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text('${_files.length} ${appText(context, 'imported audio/video sources', 'درآمد شدہ آڈیو / ویڈیو ذرائع')}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 9),
      if (_files.isEmpty)
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Text(appText(context, 'Import audio files in Media Library before running Composition Match.', 'کمپوزیشن مماثلت چلانے سے پہلے میڈیا لائبریری میں آڈیو فائلیں درآمد کریں۔')))),
      if (_files.isNotEmpty && _files.where(_supports).isEmpty)
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Text(appText(context, 'No supported audio sources are available. Supported formats include MP3, OGG, WAV, M4A, AAC and FLAC.', 'کوئی معاون آڈیو ذریعہ دستیاب نہیں۔ معاون فارمیٹس میں MP3، OGG، WAV، M4A، AAC اور FLAC شامل ہیں۔')))),
      ..._files.map(_fileTile),
      if (_busy) ...[
        const SizedBox(height: 12),
        Card(child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(children: [
            const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 11),
            Expanded(child: Text(_progress ?? appText(context, 'Analyzing composition…', 'کمپوزیشن کا تجزیہ جاری ہے…'))),
          ]),
        )),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(onPressed: () => setState(() => _cancel = true), icon: const Icon(Icons.stop_circle_outlined), label: Text(appText(context, 'Stop scan', 'اسکین روکیں'))),
        ),
      ],
      if (_summary != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_summary!, style: Theme.of(context).textTheme.bodySmall)),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      if (_matches.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text('${appText(context, 'Potential composition matches', 'ممکنہ کمپوزیشن مماثلتیں')} (${_matches.length})', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ..._matches.map(_candidateTile),
      ],
      if (_summary != null && _matches.isEmpty)
        Card(margin: const EdgeInsets.only(top: 10), child: Padding(padding: const EdgeInsets.all(14), child: Text(appText(context, 'No candidates crossed the current similarity threshold. This does not prove that the composition is original.', 'کوئی امیدوار موجودہ مماثلت کی حد تک نہیں پہنچا۔ اس سے یہ ثابت نہیں ہوتا کہ کمپوزیشن اصل ہے۔')))),
      if (_history.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(appText(context, 'Recent scans', 'حالیہ اسکین'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 7),
        ..._history.take(5).map(_historyTile),
      ],
      const SizedBox(height: 10),
      Text(
        'Composition Match uses an on-device polyphonic note-transcription model to detect overlapping pitches and note events, then compares note activity over time with transposition and timing tolerance. Results are similarity leads, not proof of copyright ownership or infringement. Dense mixes, unusual instruments and recording quality can affect transcription accuracy.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.35),
      ),
    ],
  );

  Widget _intro() {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 42, height: 42,
            decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.music_note_rounded, color: colors.onPrimaryContainer),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(appText(context, 'Musical composition analysis', 'موسیقی کی کمپوزیشن کا تجزیہ'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'Transcribe overlapping notes, chords and melodies, then compare note sequences across imported tracks.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.35),
            ),
          ])),
        ]),
      ),
    );
  }

  Widget _fileTile(MediaFile media) {
    final supported = _supports(media);
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Icon(media.mediaType == MediaType.video ? Icons.video_file_outlined : Icons.audio_file_outlined),
        title: Text(media.originalName, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(!supported
            ? 'Unsupported format or over 200 MB'
            : media.mediaType == MediaType.video
                ? 'Video source • embedded audio analysis'
                : (media.fileExtension ?? 'Audio').toUpperCase()),
        trailing: IconButton.filledTonal(
          tooltip: supported ? appText(context, 'Run Composition Match', 'کمپوزیشن مماثلت چلائیں') : appText(context, 'Unsupported source', 'غیر معاون ذریعہ'),
          onPressed: _busy || !supported ? null : () => _scan(media),
          icon: const Icon(Icons.graphic_eq_rounded),
        ),
      ),
    );
  }

  Widget _candidateTile(CompositionMatchCandidate candidate) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      child: ListTile(
        leading: Icon(Icons.library_music_outlined, color: colors.primary),
        title: Text(candidate.media.originalName, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          'Polyphonic similarity: ${_pct(candidate.score)} • Notes detected: ${candidate.noteEventCount} • Transposition: ${(candidate.similarity['bestTranspositionSemitones'] ?? 0).toStringAsFixed(0)} semitones',
        ),
        isThreeLine: true,
      ),
    );
  }

  Widget _historyTile(Map<String, Object?> row) {
    final date = DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal();
    final dateLabel = date == null ? '' : date.toString().split('.').first;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        leading: const Icon(Icons.history_rounded),
        title: Text(row['query_name']?.toString() ?? appText(context, 'Composition scan', 'کمپوزیشن اسکین'), maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${row['matches_count'] ?? 0} ${appText(context, 'candidates', 'امیدوار')} • ${row['compared_count'] ?? 0} ${appText(context, 'compared', 'موازنہ شدہ')} • $dateLabel'),
      ),
    );
  }
}
