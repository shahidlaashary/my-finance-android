import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';

import 'package:my_finance/modules/space/content_id/application/services/media_import_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/ai_music/application/services/studio_recording_service.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';

/// Captures microphone audio, previews takes and saves recordings to the shared media library.
class RecordingScreen extends StatefulWidget {
  const RecordingScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends State<RecordingScreen> {
  String _t(String value) => appText(context, value, value);
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();
  StreamSubscription<void>? _playbackCompleteSubscription;
  String? _playingRecordingId;
  final StorageManager _storage = StorageManager();
  final MediaLibraryService _library = MediaLibraryService();
  final StudioRecordingService _recordingService = StudioRecordingService();
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  bool _recording = false;
  bool _paused = false;
  bool _saving = false;
  Duration _elapsed = Duration.zero;
  String? _activePath;
  String? _error;
  List<StudioRecording> _recordings = const [];
  String? _sendingRecordingId;
  static const int _recordingPageSize = 10;
  int _recordingPage = 0;
  int _recordingTotal = 0;
  bool _loadingRecordings = false;
  bool _leavePromptOpen = false;

  @override
  void initState() {
    super.initState();
    _playbackCompleteSubscription = _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingRecordingId = null);
    });
    _loadRecordings();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _playbackCompleteSubscription?.cancel();
    _audioPlayer.dispose();
    _recorder.dispose();
    super.dispose();
  }

  String _format(Duration value) {
    final hours = value.inHours.toString().padLeft(2, '0');
    final minutes = (value.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  Future<void> _loadRecordings({int? page}) async {
    final targetPage = page ?? _recordingPage;
    if (mounted) setState(() => _loadingRecordings = true);
    try {
      final total = await _recordingService.count();
      final totalPages = total == 0 ? 1 : (total / _recordingPageSize).ceil();
      final safePage = targetPage.clamp(0, totalPages - 1);
      final recordings = await _recordingService.browse(
        limit: _recordingPageSize,
        offset: safePage * _recordingPageSize,
      );
      if (mounted) {
        setState(() {
          _recordings = recordings;
          _recordingTotal = total;
          _recordingPage = safePage;
          _loadingRecordings = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingRecordings = false);
    }
  }

  Future<void> _changeRecordingPage(int page) async {
    if (_loadingRecordings || page < 0) return;
    await _loadRecordings(page: page);
  }

  Future<void> _toggleRecordingPlayback(StudioRecording recording) async {
    try {
      if (_playingRecordingId == recording.id) {
        await _audioPlayer.pause();
        if (mounted) setState(() => _playingRecordingId = null);
        return;
      }

      await _audioPlayer.stop();
      if (!await File(recording.storagePath).exists()) {
        throw StateError('The recording file could not be found.');
      }
      await _audioPlayer.play(DeviceFileSource(recording.storagePath));
      if (mounted) setState(() => _playingRecordingId = recording.id);
    } catch (error) {
      if (mounted) {
        setState(() => _playingRecordingId = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${appText(context, 'Could not play recording', 'ریکارڈنگ نہیں چلائی جا سکی')}: $error')),
        );
      }
    }
  }

  Future<void> _deleteRecording(StudioRecording recording) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Delete recording?', 'ریکارڈنگ حذف کریں؟')),
        content: Text(
          recording.contentIdMediaFileId == null
              ? 'Delete "${recording.originalName}" from AI Music?'
              : 'This recording is registered in Content ID. Remove it from Content ID first, then delete it from AI Music.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Keep', 'برقرار رکھیں')),
          ),
          FilledButton(
            onPressed: recording.contentIdMediaFileId == null
                ? () => Navigator.pop(dialogContext, true)
                : null,
            child: Text(appText(context, 'Delete', 'حذف کریں')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _recordingService.delete(recording.id);
      await _loadRecordings(
        page: _recordings.length == 1 && _recordingPage > 0
            ? _recordingPage - 1
            : _recordingPage,
      );
      if (mounted) {
        setState(() {
          if (_recordings.isEmpty) _elapsed = Duration.zero;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appText(context, 'Recording deleted.', 'ریکارڈنگ حذف کر دی گئی۔'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${appText(context, 'Could not delete recording', 'ریکارڈنگ حذف نہیں ہو سکی')}: $error')),
        );
      }
    }
  }

  Future<void> _startRecording() async {
    if (_recording || _saving) return;
    try {
      final allowed = await _recorder.hasPermission();
      if (!mounted) return;
      if (!allowed) {
        setState(() => _error = 'Microphone permission is required to record audio.');
        return;
      }
      final id = 'studio_recording_${DateTime.now().microsecondsSinceEpoch}';
      final file = await _storage.allocateMediaFile(
        id: id,
        extension: '.wav',
        isVideo: false,
      );
      if (!mounted) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {
          // Best-effort cleanup when the user leaves during file allocation.
        }
        return;
      }
      // Keep the allocated path so a failed start can clean up its partial file.
      _activePath = file.path;
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 44100,
          numChannels: 2,
        ),
        path: file.path,
      );
      if (!mounted) {
        try {
          await _recorder.stop();
        } catch (_) {
          // The recorder may already have been disposed during navigation.
        }
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {
          // Best-effort cleanup; diagnostics can report an orphaned file.
        }
        _activePath = null;
        return;
      }
      _stopwatch
        ..reset()
        ..start();
      _ticker?.cancel();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _elapsed = _stopwatch.elapsed);
      });
      setState(() {
        _recording = true;
        _paused = false;
        _elapsed = Duration.zero;
        _error = null;
      });
    } catch (error) {
      // A native start can fail after partially opening the recorder. Stop it
      // before deleting the output path so the file is not still being written.
      try {
        await _recorder.stop();
      } catch (_) {
        // The recorder may not have started; preserve the original error.
      }
      final path = _activePath;
      var cleanupError;
      if (path != null) {
        try {
          final partial = File(path);
          if (await partial.exists()) await partial.delete();
          _activePath = null;
        } catch (cleanupFailure) {
          // Preserve the path so the user can retry saving or discard the
          // partial recording instead of losing the only remaining copy.
          cleanupError = cleanupFailure;
        }
      }
      if (mounted) setState(() {
        _recording = false;
        _error = cleanupError == null
            ? 'Could not start recording: $error'
            : 'Could not start recording: $error. The partial file was kept because cleanup failed: $cleanupError';
      });
    }
  }

  Future<void> _togglePause() async {
    if (!_recording || _saving) return;
    try {
      if (_paused) {
        await _recorder.resume();
        _stopwatch.start();
      } else {
        await _recorder.pause();
        _stopwatch.stop();
      }
      if (!mounted) return;
      setState(() {
        _paused = !_paused;
        _elapsed = _stopwatch.elapsed;
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not ${_paused ? 'resume' : 'pause'} recording: $error');
      }
    }
  }

  Future<void> _stopAndSave() async {
    if (_saving || (!_recording && _activePath == null)) return;
    setState(() => _saving = true);
    _ticker?.cancel();
    _stopwatch.stop();
    try {
      final path = _recording ? await _recorder.stop() : null;
      final sourcePath = path ?? _activePath;
      if (sourcePath == null || !await File(sourcePath).exists()) {
        throw StateError('The recording file was not created.');
      }
      await _recordingService.saveRecording(
        sourcePath: sourcePath,
        durationMs: _stopwatch.elapsedMilliseconds,
      );
      const String? cleanupWarning = null;
      if (!mounted) return;
      setState(() {

        _recording = false;
        _paused = false;
        _saving = false;
        _activePath = null;
        _elapsed = _stopwatch.elapsed;
        _error = cleanupWarning;
      });
      await _loadRecordings(page: 0);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(cleanupWarning == null
            ? 'Recording saved in AI Music.'
            : 'Recording saved. Temporary cleanup needs attention.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _recording = false;
        _saving = false;
        // Keep the managed recording path so the user can retry saving or
        // explicitly discard it instead of losing access to the recording.
        _error = 'Recording could not be saved: $error';
      });
    }
  }

  Future<void> _sendRecordingToContentId(StudioRecording recording) async {
    if (_sendingRecordingId != null || recording.contentIdMediaFileId != null) return;
    setState(() => _sendingRecordingId = recording.id);
    MediaFile? imported;
    try {
      imported = await MediaImportService(
        storageManager: _storage,
        mediaLibrary: _library,
      ).registerExistingStudioRecording(
        sourcePath: recording.storagePath,
        durationMs: recording.durationMs,
      );
      await _recordingService.markSentToContentId(recording.id, imported.id);
      await _loadRecordings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appText(context, 'Recording linked to Content ID without copying the audio.', 'آڈیو کی نقل بنائے بغیر ریکارڈنگ کو Content ID سے منسلک کر دیا گیا۔'))),
        );
      }
    } catch (error) {
      if (imported != null) {
        try {
          await _library.removeRecord(imported.id);
        } catch (_) {
          // Keep the original Studio recording; a failed rollback can be
          // cleaned up independently from the AI Music recording.
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${appText(context, 'Could not send recording to Content ID', 'ریکارڈنگ Content ID کو نہیں بھیجی جا سکی')}: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingRecordingId = null);
    }
  }

  Future<void> _discardRecording() async {
    if (_saving) return;
    try {
      if (_recording) {
        await _recorder.stop();
        // Stop succeeded: even if file deletion fails below, expose Retry Save
        // rather than leaving controls in a recording state.
        _recording = false;
        _ticker?.cancel();
        _stopwatch.stop();
      }
      final path = _activePath;
      if (path != null) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
      _ticker?.cancel();
      _stopwatch
        ..stop()
        ..reset();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _paused = false;
        _activePath = null;
        _elapsed = Duration.zero;
        _error = null;
      });
    } catch (error) {
      // Keep the path and recording controls available so a failed discard
      // never silently loses the user's only remaining copy.
      if (!mounted) return;
      setState(() {
        _error = 'Could not discard recording: $error';
      });
    }
  }

  Future<void> _handleBlockedPop() async {
    if (_leavePromptOpen || !mounted) return;
    _leavePromptOpen = true;
    try {
      final action = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_saving ? appText(context, 'Recording is being saved', 'ریکارڈنگ محفوظ کی جا رہی ہے') : appText(context, 'Unsaved recording', 'غیر محفوظ ریکارڈنگ')),
          content: Text(_saving
              ? 'Please wait until the current save operation finishes.'
              : 'Leave this screen only after saving or discarding the current recording.'),
          actions: [
            if (!_saving)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'discard'),
                child: Text(appText(context, 'Discard & Leave', 'خارج کریں اور واپس جائیں')),
              ),
            if (!_saving)
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, 'save'),
                child: Text(appText(context, 'Stop, Save & Leave', 'روکیں، محفوظ کریں اور واپس جائیں')),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'stay'),
              child: Text(appText(context, 'Stay', 'یہیں رہیں')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (action == 'save') {
        await _stopAndSave();
        if (mounted && _activePath == null) Navigator.of(context).pop();
      } else if (action == 'discard') {
        await _discardRecording();
        if (mounted && _activePath == null) Navigator.of(context).pop();
      }
    } finally {
      _leavePromptOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope<void>(
      canPop: !_recording && !_saving && _activePath == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBlockedPop();
      },
      child: Scaffold(
      appBar: widget.embedded ? null : SpaceAppBar(title: Text(appText(context, 'Recording Workspace', 'ریکارڈنگ ورک اسپیس'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 28),
        children: [
          Container(
            height: 167,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [colors.primaryContainer, colors.secondaryContainer, colors.primary],
              ),
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withValues(alpha: .18),
                  blurRadius: 24,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: colors.onPrimaryContainer.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      _recording ? Icons.graphic_eq_rounded : Icons.mic_none_rounded,
                      color: _recording ? colors.error : colors.onPrimaryContainer,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Recording',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const Spacer(),
                  Icon(Icons.graphic_eq_rounded, color: colors.onPrimaryContainer.withValues(alpha: .8), size: 19),
                ]),
                Center(
                  child: Column(children: [
                    Text(
                      _format(_elapsed),
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [],
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _recording ? (_paused ? 'RECORDING PAUSED' : 'RECORDING IN PROGRESS') : 'READY TO RECORD',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: _recording ? (_paused ? colors.tertiary : colors.error) : colors.onPrimaryContainer.withValues(alpha: .8),
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ]),
                ),
                if (!_recording && _activePath == null)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                        minimumSize: const Size.fromHeight(46),
                      ),
                      onPressed: _saving ? null : _startRecording,
                      icon: const Icon(Icons.fiber_manual_record_rounded),
                      label: Text(appText(context, 'Start Recording', 'ریکارڈنگ شروع کریں')),
                    ),
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_recording) ...[
                        Expanded(child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: colors.onPrimaryContainer, side: BorderSide(color: colors.outline.withValues(alpha: .55)), minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 4)),
                          onPressed: _saving ? null : _togglePause,
                          icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 18),
                          label: Text(_paused ? appText(context, 'Resume', 'دوبارہ شروع کریں') : appText(context, 'Pause', 'روکیں'), maxLines: 1, overflow: TextOverflow.ellipsis),
                        )),
                        const SizedBox(width: 6),
                        Expanded(child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.onPrimary, minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 4)),
                          onPressed: _saving ? null : _stopAndSave,
                          icon: const Icon(Icons.stop_rounded, size: 18),
                          label: Text(appText(context, 'Stop & Save', 'روکیں اور محفوظ کریں'), maxLines: 1, overflow: TextOverflow.ellipsis),
                        )),
                      ] else
                        Expanded(child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.onPrimary, minimumSize: const Size.fromHeight(44)),
                          onPressed: _saving ? null : _stopAndSave,
                          icon: const Icon(Icons.save_rounded),
                          label: Text(appText(context, 'Retry Save', 'دوبارہ محفوظ کریں')),
                        )),
                    ],
                  ),
                if (_saving) ...[
                  const SizedBox(height: 18),
                  LinearProgressIndicator(
                    color: colors.primary,
                    backgroundColor: colors.surfaceContainerHighest,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Saving recording to AI Music…',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),

          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: TextStyle(color: colors.error)),
          ],
          if (_recordingTotal > 0 || _loadingRecordings) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recording history ($_recordingTotal)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  'Page ${_recordingPage + 1}/${(_recordingTotal / _recordingPageSize).ceil().clamp(1, 999999)}',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_loadingRecordings)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              ..._recordings.map((recording) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  leading: const Icon(Icons.audio_file_rounded),
                  title: Text(recording.originalName,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${(recording.fileSizeBytes / 1024).toStringAsFixed(1)} KB • WAV • ${recording.createdAt.toLocal().toString().split('.').first}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: _playingRecordingId == recording.id
                            ? 'Pause recording'
                            : 'Play recording',
                        onPressed: _saving
                            ? null
                            : () => _toggleRecordingPlayback(recording),
                        icon: Icon(
                          _playingRecordingId == recording.id
                              ? Icons.pause_circle_outline_rounded
                              : Icons.play_circle_outline_rounded,
                        ),
                      ),
                      IconButton(
                        tooltip: recording.contentIdMediaFileId == null
                            ? 'Send to Content ID'
                            : 'Registered in Content ID',
                        onPressed: _saving || _sendingRecordingId != null ||
                                recording.contentIdMediaFileId != null
                            ? null
                            : () => _sendRecordingToContentId(recording),
                        icon: _sendingRecordingId == recording.id
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Icon(recording.contentIdMediaFileId == null
                                ? Icons.cloud_upload_outlined
                                : Icons.cloud_done_rounded),
                      ),
                      IconButton(
                        tooltip: appText(context, 'Delete recording', 'ریکارڈنگ حذف کریں'),
                        onPressed: _saving || _sendingRecordingId != null
                            ? null
                            : () => _deleteRecording(recording),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ),
              )),
              const SizedBox(height: 8),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _recordingPage > 0
                        ? () => _changeRecordingPage(_recordingPage - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: Text(appText(context, 'Previous', 'پچھلا')),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: (_recordingPage + 1) * _recordingPageSize < _recordingTotal
                        ? () => _changeRecordingPage(_recordingPage + 1)
                        : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(appText(context, 'Next', 'اگلا')),
                        SizedBox(width: 4),
                        Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: 14),
          Text(
            'Recordings are stored in AI Music. Send a recording to Content ID to register a shared reference for identification, comparison and catalog linking; the audio file is not duplicated.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
          ),
        ],
      ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: Theme.of(context).textTheme.bodySmall),
          ),
          Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}
