import 'dart:io';

import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

import '../application/services/audio_match_service.dart';
import '../application/services/processing_queue_service.dart';
import '../domain/entities/media_file.dart';
import '../engines/audio_fingerprint/audio_fingerprint_matcher.dart';
import '../engines/audio_fingerprint/auto_audio_decoder.dart';

/// Searches the Content ID audio library for matching fingerprint references.
class AudioMatchScreen extends StatefulWidget {
  const AudioMatchScreen({super.key, required this.section});

  final String section;

  @override
  State<AudioMatchScreen> createState() => _AudioMatchScreenState();
}

class _AudioMatchScreenState extends State<AudioMatchScreen> {
  final _service = AudioMatchService();
  List<MediaFile> _files = [];
  List<AudioCandidate> _candidates = [];
  List<Map<String, Object?>> _history = [];
  bool _loading = false;
  bool _processing = false;
  bool _cancelScan = false;
  String? _scanSummary;
  String? _scanProgress;
  String? _error;
  String? _first;
  String? _second;
  AudioFingerprintMatch? _result;
  int _compareProgress = 0;
  String _compareProgressLabel = 'Preparing comparison…';

  bool get _isCompareMode => widget.section == 'Compare';

  String? _audioMatchUnavailableReason(MediaFile file) {
    if (file.mediaType == MediaType.video && !Platform.isAndroid) {
      return 'Embedded audio extraction from video is currently available on Android only.';
    }
    final extension = (file.fileExtension ?? '').toLowerCase();
    if (!AutoAudioDecoder.supportedExtensions.contains(extension)) {
      return 'Unsupported format • audio file or video with an audio track required';
    }
    if (file.fileSizeBytes > AutoAudioDecoder.maxEncodedFileBytes) {
      return 'Over 200 MB • current processing limit';
    }
    return null;
  }

  bool _supportsAudioMatch(MediaFile file) =>
      _audioMatchUnavailableReason(file) == null;

  List<MediaFile> get _supportedAudioFiles =>
      _files.where(_supportsAudioMatch).toList(growable: false);


  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showLoading = false}) async {
    if (mounted && showLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final files = await _service.audioFiles();
      final history = await _service.comparisonHistory();
      if (!mounted) return;
      files.sort((a, b) =>
          a.originalName.toLowerCase().compareTo(b.originalName.toLowerCase()));
      setState(() {
        _files = files;
        _history = history;
        final supported = files.where(_supportsAudioMatch).toList(growable: false);
        _first = supported.any((file) => file.id == _first)
            ? _first
            : (supported.isNotEmpty ? supported.first.id : null);
        _second = supported.any((file) => file.id == _second)
            ? _second
            : (supported.length > 1 ? supported[1].id : null);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _identify(MediaFile file) async {
    if (_processing) return;
    setState(() {
      _processing = true;
      _cancelScan = false;
      _scanProgress = 'Preparing fingerprint…';
      _scanSummary = null;
      _candidates = [];
      _error = null;
    });
    try {
      await ProcessingQueueService()
          .runFingerprintJob(mediaId: file.id, mediaType: 'audio', shouldCancel: () async => _cancelScan);
      if (!mounted) return;
      setState(() => _scanProgress = 'Scanning local audio library…');
      final scan = await _service.scanMatches(file.id,
          shouldCancel: () async => _cancelScan,
          onProgress: (completed, total) {
        if (!mounted) return;
        setState(() => _scanProgress = total == 0
            ? 'No other audio files to compare.'
            : 'Comparing $completed of $total files…');
      });
      if (!mounted) return;
      final summary =
          'Compared ${scan.comparedCount} files; skipped ${scan.skippedCount} unreadable or unsupported files.';
      setState(() {
        _candidates = scan.matches;
        _scanSummary = summary;
        _scanProgress = null;
      });
      _toast(scan.matches.isEmpty
          ? 'No matching candidates. $summary'
          : 'Scan completed. ${scan.matches.length} candidates. $summary');
    } catch (error) {
      if (mounted) {
        setState(() {
          _scanProgress = null;
          if (!_cancelScan) _error = 'Audio Match failed: $error';
        });
        if (_cancelScan) {
          _toast('Audio Match scan cancelled.');
        } else {
          _toast('Audio Match failed: $error');
        }
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _runComparison() async {
    if (_first == null || _second == null || _first == _second ||
        !_supportedAudioFiles.any((file) => file.id == _first) ||
        !_supportedAudioFiles.any((file) => file.id == _second)) {
      _toast('Select two different audio files.');
      return;
    }
    setState(() {
      _processing = true;
      _cancelScan = false;
      _compareProgress = 0;
      _compareProgressLabel = 'Preparing comparison…';
      _error = null;
    });
    try {
      final result = await _service.compare(
        _first!,
        _second!,
        shouldCancel: () async => _cancelScan,
        onProgress: (progress, label) {
          if (!mounted) return;
          setState(() {
            _compareProgress = progress;
            _compareProgressLabel = label;
          });
        },
      );
      final history = await _service.comparisonHistory();
      if (!mounted) return;
      setState(() {
        _result = result;
        _history = history;
      });
    } catch (error) {
      _toast(_cancelScan ? 'Audio comparison cancelled.' : 'Comparison failed: $error');
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _pct(double value) => '${(value * 100).toStringAsFixed(1)}%';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SpaceAppBar(
        title: Text(widget.section),
        actions: [
          IconButton(
            tooltip: appText(context, 'Refresh', 'تازہ کریں'),
            onPressed: () => _load(showLoading: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _files.isEmpty
              ? _errorState()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _isCompareMode ? _compareBody() : _musicBody(),
                ),
    );
  }

  Widget _errorState() => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 24, AppPagePadding.defaultHorizontal, 24),
        children: [
          const SizedBox(height: 90),
          Icon(Icons.error_outline_rounded,
              size: 42, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 12),
          Text(appText(context, 'Content ID Audio Match could not load', 'Content ID آڈیو مماثلت لوڈ نہیں ہو سکی'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(_error ?? appText(context, 'An unexpected error occurred.', 'ایک غیر متوقع خرابی پیش آئی۔'),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Center(
              child: OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(appText(context, 'Try again', 'دوبارہ کوشش کریں')))),
        ],
      );

  Widget _introCard({required IconData icon, required String title, required String description}) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: colors.onPrimaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          )),
                  const SizedBox(height: 4),
                  Text(description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.35,
                          )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 9),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        )),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        )),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _musicBody() => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 14, AppPagePadding.defaultHorizontal, 26),
        children: [
          _introCard(
            icon: Icons.graphic_eq_rounded,
            title: appText(context, 'Audio identification', 'آڈیو شناخت'),
            description:
                'Identify audio from imported tracks or audio embedded in videos, then search the local Content ID Media Library.',
          ),
          _sectionTitle(
            'Audio library',
            '${_files.length} managed audio sources',
          ),
          if (_supportedAudioFiles.isEmpty)
            _emptyCard(
              icon: Icons.library_music_outlined,
              title: _files.isEmpty ? appText(context, 'Your audio library is empty', 'آپ کی آڈیو لائبریری خالی ہے') : appText(context, 'No supported audio files yet', 'ابھی کوئی معاون آڈیو فائل موجود نہیں'),
              message: Platform.isAndroid ? "Audio Match supports MP3, OGG, WAV, M4A, AAC and FLAC, plus video files with an audio track. Files over 200 MB remain unavailable." : "Audio Match supports MP3, OGG, WAV, M4A, AAC and FLAC. Embedded video audio extraction is currently Android-only.",
            ),
          ..._files.map(_audioFileTile),
          if (_processing || _scanProgress != null)
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(_scanProgress ?? appText(context, 'Processing audio…', 'آڈیو پر کارروائی جاری ہے…'),
                          style: Theme.of(context).textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
            ),
          if (_processing && !_isCompareMode && _scanProgress != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _cancelScan = true),
                icon: const Icon(Icons.stop_circle_outlined),
                label: Text(appText(context, 'Stop scan', 'اسکین روکیں')),
              ),
            ),
          if (_scanSummary != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_scanSummary!,
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          if (_candidates.isNotEmpty) ...[
            _sectionTitle(
              'Candidate matches',
              '${_candidates.length} possible ${_candidates.length == 1 ? 'match' : 'matches'} found',
            ),
            ..._candidates.map(_candidateTile),
            _disclaimer(),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      );

  Widget _audioFileTile(MediaFile file) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: colors.secondaryContainer,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(file.mediaType == MediaType.video ? Icons.video_file_rounded : Icons.audio_file_rounded,
              color: colors.onSecondaryContainer),
        ),
        title: Text(file.originalName,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(_audioMatchUnavailableReason(file) ??
            (file.mediaType == MediaType.video ? 'VIDEO AUDIO TRACK' : (file.fileExtension ?? 'Audio').toUpperCase())),
        trailing: IconButton.filledTonal(
          tooltip: _audioMatchUnavailableReason(file) ??
              (file.mediaType == MediaType.video ? 'Identify embedded audio track' : 'Identify in library'),
          onPressed: _processing || !_supportsAudioMatch(file)
              ? null
              : () => _identify(file),
          icon: const Icon(Icons.fingerprint_rounded),
        ),
      ),
    );
  }

  Widget _candidateTile(AudioCandidate candidate) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      child: ListTile(
        dense: true,
        leading: Icon(
          candidate.match.isMatch
              ? Icons.check_circle_outline_rounded
              : Icons.info_outline_rounded,
          color: candidate.match.isMatch ? colors.primary : colors.onSurfaceVariant,
        ),
        title: Text(candidate.media.originalName,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          'Confidence: ${_pct(candidate.match.confidence)} • ${candidate.match.matchedLandmarks} landmarks',
        ),
      ),
    );
  }

  Widget _compareBody() {
    final choices = _supportedAudioFiles
        .map((file) => DropdownMenuItem<String>(
              value: file.id,
              child: Text(file.originalName, overflow: TextOverflow.ellipsis),
            ))
        .toList();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 14, AppPagePadding.defaultHorizontal, 26),
      children: [
        _introCard(
          icon: Icons.compare_arrows_rounded,
          title: appText(context, 'Audio comparison', 'آڈیو کا موازنہ'),
          description:
              'Compare two managed audio files using their generated fingerprints and review similarity signals.',
        ),
        _sectionTitle('Select audio files', 'Choose two different files'),
        if (_supportedAudioFiles.length < 2)
          _emptyCard(
            icon: Icons.library_add_outlined,
            title: appText(context, 'More audio files needed', 'مزید آڈیو فائلیں درکار ہیں'),
            message: appText(context, 'Import at least two supported audio files in Media Library before comparing.', 'موازنہ کرنے سے پہلے میڈیا لائبریری میں کم از کم دو معاون آڈیو فائلیں درآمد کریں۔'),
          ),
        DropdownButtonFormField<String>(
          value: _supportedAudioFiles.any((file) => file.id == _first) ? _first : null,
          items: choices,
          decoration: InputDecoration(
            labelText: appText(context, 'First audio file', 'پہلی آڈیو فائل'),
            prefixIcon: Icon(Icons.looks_one_outlined),
            border: OutlineInputBorder(),
          ),
          onChanged: _processing ? null : (value) => setState(() => _first = value),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _supportedAudioFiles.any((file) => file.id == _second) ? _second : null,
          items: choices,
          decoration: InputDecoration(
            labelText: appText(context, 'Second audio file', 'دوسری آڈیو فائل'),
            prefixIcon: Icon(Icons.looks_two_outlined),
            border: OutlineInputBorder(),
          ),
          onChanged: _processing ? null : (value) => setState(() => _second = value),
        ),
        const SizedBox(height: 13),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: _processing || _supportedAudioFiles.length < 2 ? null : _runComparison,
            icon: const Icon(Icons.compare_arrows_rounded),
            label: Text(_processing ? appText(context, 'Processing…', 'عمل جاری ہے…') : appText(context, 'Compare audio', 'آڈیو کا موازنہ کریں')),
          ),
        ),
        if (_processing)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text(_compareProgressLabel, style: Theme.of(context).textTheme.bodySmall)),
                    const SizedBox(width: 8),
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: _compareProgress.toDouble()),
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.linear,
                      builder: (context, value, child) => Text(
                        '${value.round()}%',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: _compareProgress / 100),
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.linear,
                  builder: (context, value, child) =>
                      LinearProgressIndicator(value: value),
                ),
              ],
            ),
          ),
        if (_processing)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              onPressed: () => setState(() => _cancelScan = true),
              icon: const Icon(Icons.stop_circle_outlined),
              label: Text(appText(context, 'Stop comparison', 'موازنہ روکیں')),
            ),
          ),
        if (_result != null) _audioComparisonResult(),
        if (_history.isNotEmpty) ...[
          _sectionTitle('Recent comparisons', 'Latest saved local comparisons'),
          ..._history.map(_historyTile),
        ],
      ],
    );
  }

  Widget _audioComparisonResult() {
    final result = _result!;
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  result.isMatch ? Icons.verified_outlined : Icons.insights_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    result.isMatch ? 'Potential audio match' : 'No strong match found',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            _resultMetric('Confidence', _pct(result.confidence)),
            _resultMetric('Matched landmarks',
                '${result.matchedLandmarks} / ${result.queryLandmarks}'),
            _resultMetric('Query coverage', _pct(result.queryCoverage)),
            _resultMetric('Reference coverage', _pct(result.referenceCoverage)),
            _resultMetric('Estimated offset', '${result.offsetMs} ms'),
            _resultMetric('Matched query timestamps', _timestampSummary(result.matchedQueryTimestampsMs)),
            _resultMetric('Matched reference timestamps', _timestampSummary(result.matchedReferenceTimestampsMs)),
            if (result.matchedQueryTimestampsMs.isNotEmpty &&
                result.matchedReferenceTimestampsMs.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                'Matched segment timeline',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 8),
              _matchTimeline(
                result.matchedQueryTimestampsMs,
                result.matchedReferenceTimestampsMs,
              ),
            ],
            const SizedBox(height: 9),
            _disclaimer(),
          ],
        ),
      ),
    );
  }

  Widget _matchTimeline(
    List<int> queryTimestamps,
    List<int> referenceTimestamps,
  ) {
    final colors = Theme.of(context).colorScheme;
    final maxTimestamp = [
      ...queryTimestamps,
      ...referenceTimestamps,
    ].fold<int>(1, (maximum, value) => value > maximum ? value : maximum);

    Widget track(String label, List<int> timestamps, Color color) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Text(label, style: Theme.of(context).textTheme.labelMedium),
                const Spacer(),
                Text(
                  '${timestamps.length} matched points',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return SizedBox(
                  height: 18,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 7,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      for (final timestamp in timestamps)
                        Positioned(
                          left: (timestamp / maxTimestamp * width)
                              .clamp(0.0, width - 7),
                          top: 3,
                          child: Tooltip(
                            message: '${(timestamp / 1000).toStringAsFixed(2)}s',
                            child: Container(
                              width: 7,
                              height: 11,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          track('Query audio', queryTimestamps, colors.primary),
          track('Reference audio', referenceTimestamps, colors.tertiary),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('0.0s', style: Theme.of(context).textTheme.labelSmall),
              Text(
                '${(maxTimestamp / 1000).toStringAsFixed(1)}s',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _historyTile(Map<String, Object?> item) {
    final score = ((item['match_score'] as num).toDouble() * 100)
        .toStringAsFixed(1);
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      child: ListTile(
        dense: true,
        leading: const Icon(Icons.history_rounded),
        title: Text('${item['left_name']} vs ${item['right_name']}',
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${appText(context, 'Score', 'اسکور')}: $score% • ${item['matched_landmarks']} ${appText(context, 'landmarks', 'مماثل نشانات')}'),
      ),
    );
  }

  String _timestampSummary(List<int> timestamps) {
    if (timestamps.isEmpty) return 'Not recorded';
    final visible = timestamps.take(5)
        .map((ms) => '${(ms / 1000).toStringAsFixed(1)}s')
        .join(', ');
    return timestamps.length > 5
        ? '$visible, … (${timestamps.length} total)'
        : visible;
  }

  Widget _resultMetric(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      )),
            ),
            Text(value,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    )),
          ],
        ),
      );

  Widget _emptyCard({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Icon(icon, size: 32,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: 8),
            Text(title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    )),
            const SizedBox(height: 4),
            Text(message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    )),
          ],
        ),
      ),
    );
  }

  Widget _disclaimer() => Text(
        'Similarity results are candidate signals, not proof of ownership or infringement.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      );
}
