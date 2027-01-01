import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

import '../application/services/media_comparison_service.dart';
import '../application/services/comparison_history_service.dart';
import '../application/services/media_library_service.dart';
import '../domain/entities/media_file.dart';

/// Compares selected audio or video assets and presents their match evidence.
class MediaComparisonScreen extends StatefulWidget {
  const MediaComparisonScreen({super.key});
  @override
  State<MediaComparisonScreen> createState() => _MediaComparisonScreenState();
}

class _MediaComparisonScreenState extends State<MediaComparisonScreen> {
  final _library = MediaLibraryService();
  final _comparison = MediaComparisonService();
  final _history = ComparisonHistoryService();
  MediaType _type = MediaType.audio;
  List<MediaFile> _files = [];
  List<Map<String, Object?>> _historyRows = [];
  String? _first, _second, _error;
  MediaComparisonResult? _result;
  bool _loading = false, _busy = false;
  int _progress = 0;
  String _progressLabel = 'Preparing comparison…';

  List<MediaFile> get _choices => _files.where((f) => f.mediaType == _type).toList(growable: false);

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load({bool showLoading = false}) async {
    if (showLoading) {
      setState(() { _loading = true; _error = null; });
    }
    try {
      final files = <MediaFile>[];
      var offset = 0;
      while (true) {
        final page = await _library.browse(importStatus: MediaImportStatus.imported, limit: 200, offset: offset);
        files.addAll(page);
        if (page.length < 200) break;
        offset += page.length;
      }
      final history = await _history.comparisonHistory();
      if (!mounted) return;
      files.sort((a,b) => a.originalName.toLowerCase().compareTo(b.originalName.toLowerCase()));
      setState(() {
        _files = files;
        _historyRows = history;
        _error = null;
        _first = _choices.isNotEmpty ? _choices.first.id : null;
        _second = _choices.length > 1 ? _choices[1].id : null;
        _loading = false;
      });
    } catch (e) {
      if (mounted && showLoading) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  void _changeType(MediaType type) {
    setState(() {
      _type = type;
      _first = _files.where((f) => f.mediaType == type).isNotEmpty ? _files.firstWhere((f) => f.mediaType == type).id : null;
      final matches = _files.where((f) => f.mediaType == type).toList();
      _second = matches.length > 1 ? matches[1].id : null;
      _result = null;
    });
  }

  Future<void> _run() async {
    final firstMatches = _files.where((f) => f.id == _first);
    final secondMatches = _files.where((f) => f.id == _second);
    final a = firstMatches.isEmpty ? null : firstMatches.first;
    final b = secondMatches.isEmpty ? null : secondMatches.first;
    if (a == null || b == null || a.id == b.id) { _toast('Choose two different files of the selected type.'); return; }
    setState(() { _busy = true; _progress = 0; _progressLabel = 'Preparing comparison…'; _error = null; _result = null; });
    try {
      final result = await _comparison.compare(a, b, onProgress: (p, label) {
        if (mounted) setState(() { _progress = p; _progressLabel = label; });
      });
      final rows = await _history.comparisonHistory();
      if (mounted) setState(() { _result = result; _historyRows = rows; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String value) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  String _typeLabel(String key) => key == 'audio.landmark' ? 'Audio' : key.contains('video') ? 'Video' : key.contains('image') ? 'Image' : 'Media';
  IconData _typeIcon(String key) => key == 'audio.landmark' ? Icons.graphic_eq_rounded : key.contains('video') ? Icons.videocam_outlined : key.contains('image') ? Icons.image_outlined : Icons.compare_arrows_rounded;

  @override
  Widget build(BuildContext context) {
    final choices = _choices;
    return Scaffold(
      appBar: SpaceAppBar(title: Text(appText(context, 'Media Comparison', 'میڈیا کا موازنہ')), actions: [IconButton(onPressed: () => _load(showLoading: false), tooltip: appText(context, 'Refresh', 'تازہ کریں'), icon: const Icon(Icons.refresh_rounded))]),
      body: _loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
        onRefresh: () => _load(showLoading: false),
        child: ListView(padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16), children: [
          Text(appText(context, 'Compare two imported files without generating permanent fingerprints or Reference Library entries.', 'مستقل فنگر پرنٹس یا ریفرنس لائبریری اندراجات بنائے بغیر درآمد شدہ دو فائلوں کا موازنہ کریں۔'), style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 16),
          SegmentedButton<MediaType>(
            segments: [
              ButtonSegment(value: MediaType.audio, label: Text(appText(context, 'Audio', 'آڈیو')), icon: Icon(Icons.graphic_eq_rounded)),
              ButtonSegment(value: MediaType.video, label: Text(appText(context, 'Video', 'ویڈیو')), icon: Icon(Icons.videocam_outlined)),
              ButtonSegment(value: MediaType.image, label: Text(appText(context, 'Image', 'تصویر')), icon: Icon(Icons.image_outlined)),
            ],
            selected: {_type},
            onSelectionChanged: _busy ? null : (value) => _changeType(value.first),
          ),
          const SizedBox(height: 14),
          if (choices.length < 2) Card(child: Padding(padding: const EdgeInsets.all(16), child: Text('${appText(context, 'Import at least two', 'کم از کم دو')} ${appText(context, _type.name, _type.name)} ${appText(context, 'files in Media Library to compare them.', 'فائلیں میڈیا لائبریری میں درآمد کریں تاکہ ان کا موازنہ کیا جا سکے۔')} '))),
          DropdownButtonFormField<String>(
            value: choices.any((f) => f.id == _first) ? _first : null,
            items: choices.map((f) => DropdownMenuItem(value: f.id, child: Text(f.originalName, overflow: TextOverflow.ellipsis))).toList(),
            decoration: InputDecoration(labelText: '${appText(context, 'First', 'پہلی')} ${appText(context, _type.name, _type.name)} ${appText(context, 'file', 'فائل')}', border: const OutlineInputBorder()),
            onChanged: _busy ? null : (v) => setState(() => _first = v),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: choices.any((f) => f.id == _second) ? _second : null,
            items: choices.map((f) => DropdownMenuItem(value: f.id, child: Text(f.originalName, overflow: TextOverflow.ellipsis))).toList(),
            decoration: InputDecoration(labelText: '${appText(context, 'Second', 'دوسری')} ${appText(context, _type.name, _type.name)} ${appText(context, 'file', 'فائل')}', border: const OutlineInputBorder()),
            onChanged: _busy ? null : (v) => setState(() => _second = v),
          ),
          const SizedBox(height: 14),
          SizedBox(height: 48, child: FilledButton.icon(onPressed: _busy || choices.length < 2 ? null : _run, icon: const Icon(Icons.compare_arrows_rounded), label: Text(_busy ? appText(context, 'Comparing…', 'موازنہ جاری ہے…') : '${appText(context, 'Compare', 'موازنہ کریں')} ${appText(context, _type.name, _type.name)}'))),
          if (_busy) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(value: _progress / 100),
            const SizedBox(height: 6),
            Text(_progressLabel, style: Theme.of(context).textTheme.bodySmall),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          if (_result != null) Card(margin: const EdgeInsets.only(top: 16), child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(appText(context, 'Comparison result', 'موازنے کا نتیجہ'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('${(_result!.score * 100).toStringAsFixed(1)}% ${appText(context, 'similarity', 'مماثلت')}', style: Theme.of(context).textTheme.headlineSmall),
            Text('${appText(context, 'Matched signals', 'مماثل اشارے')}: ${_result!.matches}'),
            if (_type != MediaType.image) Text('${appText(context, 'Estimated offset', 'تخمینی فرق')}: ${_result!.offsetMs} ms'),
            if (_type == MediaType.image) Text('${appText(context, 'Hash distance', 'ہیش کا فرق')}: ${_result!.details['hammingDistance']} / 64'),
            const SizedBox(height: 4),
            Text(appText(context, 'Similarity is a candidate signal, not proof of ownership or originality.', 'مماثلت ایک ابتدائی اشارہ ہے، ملکیت یا اصل ہونے کا ثبوت نہیں۔')),
          ]))),
          const SizedBox(height: 24),
          Text(appText(context, 'Comparison History', 'موازنے کی تاریخ'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_historyRows.isEmpty) Text(appText(context, 'No comparisons yet.', 'ابھی کوئی موازنہ موجود نہیں۔')),
          ..._historyRows.map((row) {
            final key = row['algorithm_key']?.toString() ?? '';
            final score = ((row['match_score'] as num?)?.toDouble() ?? 0) * 100;
            return Card(child: ListTile(
              leading: Icon(_typeIcon(key)),
              title: Text('${row['left_name'] ?? appText(context, 'Unknown', 'نامعلوم')} vs ${row['right_name'] ?? appText(context, 'Unknown', 'نامعلوم')}', maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text('${_typeLabel(key)} • ${score.toStringAsFixed(1)}% similarity • ${row['created_at'] ?? ''}'),
            ));
          }),
        ]),
      ),
    );
  }
}
