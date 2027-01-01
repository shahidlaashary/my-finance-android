import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:path/path.dart' as p;

import '../../application/services/ai_music_service.dart';
import '../../domain/entities/ai_music_project.dart';
import '../../domain/entities/ai_voice_profile.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import '../design_system.dart';
import 'ai_music_daw_screen.dart';
import '../recording_screen.dart';

/// AI Music workspace for generation, voice tools and saved project playback.
class AiMusicScreen extends StatefulWidget {
  const AiMusicScreen({super.key});
  @override
  State<AiMusicScreen> createState() => AiMusicScreenState();
}

class AiMusicScreenState extends State<AiMusicScreen> {
  final _service = AiMusicService();
  final _storage = StorageManager();
  final _previewPlayer = AudioPlayer();
  StreamSubscription<void>? _previewCompleteSubscription;
  String? _playingProjectId;
  final _title = TextEditingController();
  final _prompt = TextEditingController();
  final _lyrics = TextEditingController();
  final _excluded = TextEditingController();
  int _selectedSectionIndex = 0;
  final Set<int> _initializedSectionIndexes = {0};

  static const _genres = ['Pop','Rock','Classical','Qawwali','Folk','Saraiki Folk','Saraiki Sufi','Ghazal','Hip-hop','Electronic','Acoustic','Cinematic','Other'];
  static const _languages = ['Saraiki','Urdu','Punjabi','English','Arabic','Other'];
  static const _moods = ['Emotional','Romantic','Sad','Happy','Energetic','Peaceful','Cinematic','Spiritual','Nostalgic','Other'];
  String _genre = 'Saraiki Folk', _language = 'Saraiki', _mood = 'Emotional';
  String _model = 'acestep-v15-turbo', _gender = 'any', _voiceId = '';
  static const _traditionalInstruments = ['Tabla', 'Dholak', 'Harmonium', 'Algoza', 'Sarangi', 'Rubab', 'Chimta'];
  final Set<String> _selectedTraditionalInstruments = {'Tabla', 'Dholak', 'Harmonium'};

  void selectSection(int index) {
    if (index == _selectedSectionIndex) return;
    setState(() {
      _initializedSectionIndexes.add(index);
      _selectedSectionIndex = index;
    });
  }

  bool get isHomeSection => _selectedSectionIndex == 0;

  String _promptWithInstrumentDirection() {
    final base = _prompt.text.trim();
    if (_selectedTraditionalInstruments.isEmpty) return base;
    final names = _selectedTraditionalInstruments.join(', ');
    return [
      base,
      'Traditional Pakistani / Saraiki instrumentation requested: $names.',
      'Feature the selected instruments audibly in the arrangement where musically appropriate; preserve their recognizable acoustic character, give them complementary melodic and rhythmic roles, and avoid replacing the folk ensemble with generic electronic sounds. This is creative guidance, not a guarantee that every instrument will be rendered distinctly.',
    ].where((part) => part.trim().isNotEmpty).join('\n\n');
  }
  int _duration = 30;
  double _weirdness = .32, _styleInfluence = .72;
  bool _instrumental = false, _aiLyricsMode = true, _generatingLyrics = false, _loading = false, _saving = false, _importing = false, _generating = false, _preparingModel = false;
  String _engineProgress = '';
  double? _engineProgressPercent;
  StreamSubscription<Map<String, dynamic>>? _engineProgressSubscription;
  List<AiMusicProject> _projects = [];
  List<AiVoiceProfile> _voices = [];
  String? _error;
  Map<String, Object?> _deviceStatus = const {};
  Map<String, Object?> _modelStorage = const {};
  bool _loadingModelStorage = false, _showModelStorageLoading = false, _modelDownloadPaused = false;
  bool? _requiredModelsReady;
  Map<String, Object?> _requiredModelsStatus = const {};
  bool _checkingRequiredModels = false;
  int _requiredModelsCheckToken = 0;

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _previewCompleteSubscription = _previewPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingProjectId = null);
    });
    _engineProgressSubscription = _service.engineProgress.listen((event) {
      if (!mounted) return;
      setState(() {
        _engineProgress = event['message']?.toString() ?? '';
        final percent = event['percent'];
        _engineProgressPercent = percent is num
            ? percent.toDouble().clamp(0.0, 100.0).toDouble()
            : null;
      });
    }, onError: (_) {});
    _recoverAndLoad();
    _loadDeviceStatus();
    _refreshModelStorage();
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    _engineProgressSubscription?.cancel();
    _previewCompleteSubscription?.cancel();
    unawaited(_previewPlayer.dispose());
    _title.dispose();
    _prompt.dispose();
    _lyrics.dispose();
    _excluded.dispose();
    super.dispose();
  }

  void _onAppDataChanged() { if (mounted) _load(); }

  Future<void> _recoverAndLoad() async {
    // Show saved projects first; stale-job recovery must not delay the page.
    await _load();
    try {
      final recovered = await _service.recoverInterruptedGenerationJobs();
      if (recovered > 0 && mounted) await _load();
    } catch (_) {
      // Recovery is best-effort; saved projects remain available.
    }
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait([
        _service.listProjects(),
        _service.listVoiceProfiles(includeBuiltIn: true),
      ]);
      if (!mounted) return;
      setState(() {
        _projects = values[0] as List<AiMusicProject>;
        _voices = values[1] as List<AiVoiceProfile>;
        if (_voiceId.isNotEmpty && !_voices.any((v) => v.id == _voiceId)) _voiceId = '';
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString(); });
    }
  }

  Future<void> _loadDeviceStatus() async {
    try {
      final status = await _service.deviceStatus();
      if (!mounted) return;
      final tier = status['performanceTier']?.toString() ?? 'balanced';
      final recommended = (status['recommendedMaxDurationSeconds'] as num?)?.toInt() ?? 480;
      setState(() {
        _deviceStatus = status;
        if (tier == 'compatibility' && _duration > recommended) {
          _duration = recommended;
        }
      });
    } catch (_) {
      // Device profiling is advisory; it must never block the local music library.
    }
  }

  Future<void> _refreshModelStorage({bool showLoading = false}) async {
    if (_loadingModelStorage) return;
    setState(() {
      _loadingModelStorage = true;
      _showModelStorageLoading = showLoading;
    });
    try {
      final status = await _service.modelStorageStatus();
      if (mounted) setState(() => _modelStorage = status);
      await _refreshRequiredModelsStatus();
    } catch (error) {
      if (mounted) _message('Model storage information unavailable: $error');
    } finally {
      if (mounted) {
        setState(() {
          _loadingModelStorage = false;
          _showModelStorageLoading = false;
        });
      }
    }
  }

  Future<void> _refreshRequiredModelsStatus() async {
    final modelKey = _model;
    final checkToken = ++_requiredModelsCheckToken;
    setState(() => _checkingRequiredModels = true);
    try {
      final status = await _service.requiredModelsStatus(modelKey: modelKey);
      if (mounted && checkToken == _requiredModelsCheckToken && modelKey == _model) {
        setState(() {
          _requiredModelsStatus = status;
          _requiredModelsReady = status['ready'] == true;
        });
      }
    } catch (_) {
      // If status cannot be verified, keep the download/retry action visible.
      if (mounted && checkToken == _requiredModelsCheckToken && modelKey == _model) {
        setState(() => _requiredModelsReady = false);
      }
    } finally {
      if (mounted && checkToken == _requiredModelsCheckToken) {
        setState(() => _checkingRequiredModels = false);
      }
    }
  }

  String _formatStorageBytes(Object? raw) {
    final bytes = (raw as num?)?.toDouble() ?? 0;
    if (bytes >= 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
    return '${bytes.toStringAsFixed(0)} bytes';
  }

  Widget _modelStorageCard(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final exists = _modelStorage['cacheExists'] == true;
    final shared = _modelStorage['persistentSharedStorage'] == true;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.storage_rounded, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(appText(context, 'Downloaded AI models', 'ڈاؤن لوڈ کیے گئے AI ماڈلز'), style: const TextStyle(fontWeight: FontWeight.w800))),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: appText(context, 'Refresh model storage', 'ماڈل اسٹوریج تازہ کریں'),
            onPressed: _loadingModelStorage
                ? null
                : () => _refreshModelStorage(showLoading: true),
            icon: _showModelStorageLoading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh_rounded, size: 19),
          ),
        ]),
        Text(
          exists
              ? '${_formatStorageBytes(_modelStorage['totalBytes'])} stored · ${_modelStorage['fileCount'] ?? 0} files'
              : 'No model cache files found in the selected storage location.',
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
        ),
        const SizedBox(height: 4),
        if (_requiredModelsStatus.isNotEmpty)
          Text(
            '${_requiredModelsStatus['cachedCount'] ?? 0}/${_requiredModelsStatus['requiredCount'] ?? 0} model assets ready · this is separate from the physical file count above',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
          ),
        const SizedBox(height: 4),
        if (_requiredModelsStatus['assets'] is List)
          ...(_requiredModelsStatus['assets'] as List).whereType<Map>().map((asset) {
            final cached = asset['cached'] == true;
            final blocked = asset['blocked'] == true;
            return Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Row(children: [
                Icon(blocked ? Icons.block_rounded : cached ? Icons.check_circle_rounded : Icons.download_for_offline_outlined,
                  size: 15, color: blocked ? colors.error : cached ? colors.primary : colors.onSurfaceVariant),
                const SizedBox(width: 7),
                Expanded(child: Text(asset['name']?.toString() ?? 'Model asset',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10))),
                Text(_formatStorageBytes(asset['expectedBytes']),
                  style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant)),
              ]),
            );
          }),
        const SizedBox(height: 4),
        Text(
          shared ? 'Persistent location: Documents/MyFinance/AIModels'
              : 'App-private model cache is being used on this Android version or until shared storage access is granted.',
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
        ),
        const SizedBox(height: 4),
        Text(appText(context, 'Downloaded model files are preserved. This screen does not delete them.', 'ڈاؤن لوڈ کی گئی ماڈل فائلیں محفوظ رہیں گی۔ یہ اسکرین انہیں حذف نہیں کرتی۔'),
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _saveDraft() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final project = await _service.createProject(
        title: _title.text, prompt: _promptWithInstrumentDirection(), lyrics: _lyrics.text,
        genre: _genre, language: _language, mood: _mood,
        voiceProfileId: _voiceId.isEmpty ? null : _voiceId,
        modelKey: _model, targetDurationSeconds: _duration,
        instrumental: _instrumental, vocalGender: _gender,
        weirdness: _weirdness, styleInfluence: _styleInfluence,
        excludedStyles: _excluded.text,
        structureJson: '["Intro","Verse 1","Pre-Chorus","Chorus","Verse 2","Bridge","Final Chorus","Outro"]',
      );
      _title.clear();
      if (!mounted) return;
      _message('Song project saved in AI Music library.');
      await _load();
      selectSection(2);
      if (project.id.isEmpty) _message('Project could not be created.');
    } catch (e) {
      _message('Could not save project: ' + e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  Future<void> _prepareModel() async {
    if (_preparingModel || _generating || _generatingLyrics) return;
    setState(() {
      _preparingModel = true;
      _modelDownloadPaused = false;
      _engineProgress = 'Preparing persistent on-device AI Music models...';
      _engineProgressPercent = 0;
    });
    try {
      final storageAccess = await _service.requestPersistentModelStorageAccess();
      if (!storageAccess) {
        _message('Android storage permission screen opened. Allow access, return to AI Music, then tap Get AI models again.');
        return;
      }
      final prepared = await _service.prepareModel(modelKey: _model);
      if (!mounted) return;
      // prepareModel returns only after every approved song + lyrics asset is
      // cached and both runtimes have loaded successfully. Reflect that verified
      // result immediately so the download action does not remain available due
      // to a stale catalog cache-status response.
      await _refreshModelStorage();
      if (prepared['ready'] == true && mounted) {
        final requiredCount = (_requiredModelsStatus['requiredCount'] as num?)?.toInt() ?? 5;
        setState(() {
          _requiredModelsReady = true;
          _requiredModelsStatus = {
            ..._requiredModelsStatus,
            'ready': true,
            'cachedCount': requiredCount,
            'requiredCount': requiredCount,
          };
        });
      } else if (mounted) {
        await _refreshRequiredModelsStatus();
      }
      final songFit = prepared['songModelFit']?.toString() ?? 'unknown';
      final lyricsFit = prepared['lyricsModelFit']?.toString() ?? 'unknown';
      final fitMessage = songFit == 'unknown' || lyricsFit == 'unknown'
          ? ' Memory fit could not be fully measured; keep other apps closed during generation.'
          : ' QVAC confirmed both models fit the current memory.';
      _message('AI Music song and lyrics models are ready on this phone.$fitMessage');
    } catch (e) {
      if (mounted) {
        if (_modelDownloadPaused) {
          setState(() => _engineProgress = 'Model download paused. Your downloaded bytes are kept; tap Resume to continue.');
          _message('Model download paused safely. Partial files are preserved.');
        } else {
          _message('AI Music models could not be prepared: $e');
        }
      }
    } finally {
      if (mounted) setState(() => _preparingModel = false);
    }
  }

  Future<void> _cancelEngineTask() async {
    final pausingModelDownload = _preparingModel;
    if (pausingModelDownload && mounted) setState(() => _modelDownloadPaused = true);
    try {
      await _service.cancelGeneration();
      _message(pausingModelDownload
          ? 'Pause requested. Downloaded model parts will be kept for resume.'
          : 'Cancellation requested. The current AI Music task is stopping...');
    } catch (error) {
      _message('Could not cancel the AI Music task: $error');
    }
  }

  Future<String> _requestLyrics() async {
    if (_prompt.text.trim().isEmpty) {
      throw ArgumentError('Pehle Song description mein song ka topic ya kahani likhein.');
    }
    final storageAccess = await _service.requestPersistentModelStorageAccess();
    if (!storageAccess) {
      throw StateError('Android storage permission allow karein, phir AI Lyrics dobara generate karein.');
    }
    return _service.generateLyrics(
      topic: _prompt.text.trim(),
      language: _language,
      genre: _genre,
      mood: _mood,
      vocalGender: _gender,
      durationSeconds: _duration,
    );
  }

  Future<void> _generateLyrics() async {
    if (_generatingLyrics || _generating || _preparingModel || _instrumental) return;
    setState(() {
      _generatingLyrics = true;
      _engineProgress = 'Preparing Qwen3 1.7B offline lyrics writer...';
      _engineProgressPercent = 1;
    });
    try {
      final lyrics = await _requestLyrics();
      if (!mounted) return;
      _lyrics.text = lyrics;
      setState(() {});
      _message('AI lyrics tayyar hain. Song generate karne se pehle aap inhein edit bhi kar sakte hain.');
    } catch (e) {
      if (mounted) _message('AI lyrics generate nahi huay: $e');
    } finally {
      if (mounted) {
        setState(() {
          _generatingLyrics = false;
          _engineProgress = '';
          _engineProgressPercent = null;
        });
      }
      await _refreshModelStorage();
    }
  }

  Future<void> _generateSong() async {
    if (_saving || _generating || _generatingLyrics || _preparingModel) return;
    setState(() {
      _generating = true;
      _engineProgress = 'Preparing on-device song generation...';
      _engineProgressPercent = 0;
    });
    try {
      final storageAccess = await _service.requestPersistentModelStorageAccess();
      if (!storageAccess) {
        _message('Android storage permission screen opened. Allow access, return to AI Music, then tap Generate again.');
        return;
      }
      if (!_instrumental && _aiLyricsMode && _lyrics.text.trim().isEmpty) {
        _engineProgress = 'Generating song lyrics first...';
        _engineProgressPercent = 1;
        if (mounted) setState(() {});
        final generatedLyrics = await _requestLyrics();
        _lyrics.text = generatedLyrics;
        if (mounted) setState(() {});
      }
      final project = await _service.createProject(
        title: _title.text,
        prompt: _promptWithInstrumentDirection(),
        lyrics: _lyrics.text,
        genre: _genre,
        language: _language,
        mood: _mood,
        voiceProfileId: _voiceId.isEmpty ? null : _voiceId,
        modelKey: _model,
        targetDurationSeconds: _duration,
        instrumental: _instrumental,
        vocalGender: _gender,
        weirdness: _weirdness,
        styleInfluence: _styleInfluence,
        excludedStyles: _excluded.text,
        structureJson: '["Intro","Verse 1","Pre-Chorus","Chorus","Verse 2","Bridge","Final Chorus","Outro"]',
      );
      _title.clear();
      if (!mounted) return;
      _message('Project saved. Preparing on-device generation...');
      final result = await _service.generateProject(project.id);
      await _load();
      if (!mounted) return;
      if (result['fingerprintStatus'] == 'completed') {
        _message('Song generated and added to the Content ID Media Library. Audio fingerprint is ready.');
      } else {
        _message('Song generated and added to the Content ID Media Library, but audio fingerprinting needs attention.');
      }
      selectSection(2);
    } catch (e) {
      _message('Song generation could not finish: ' + e.toString());
      await _load();
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }


  Future<void> _retryProjectGeneration(AiMusicProject project) async {
    if (_generating || _preparingModel || _generatingLyrics) return;
    setState(() {
      _generating = true;
      _engineProgress = 'Preparing to generate this saved project...';
      _engineProgressPercent = null;
    });
    try {
      final result = await _service.generateProject(project.id);
      if (!mounted) return;
      await _load();
      _message('Song generated successfully. ' +
          (result['fingerprintStatus'] == 'completed'
              ? 'Content ID fingerprint is ready.'
              : 'Fingerprinting needs attention.'));
    } catch (error) {
      if (mounted) {
        await _load();
        _message('Song generation failed: $error');
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _toggleProjectPlayback(AiMusicProject project) async {
    final path = project.audioPath;
    if (path == null || path.isEmpty || !await File(path).exists()) {
      _message('No saved song audio is available for this project yet.');
      return;
    }
    try {
      if (_playingProjectId == project.id) {
        await _previewPlayer.stop();
        if (mounted) setState(() => _playingProjectId = null);
        return;
      }
      await _previewPlayer.stop();
      await _previewPlayer.play(DeviceFileSource(path));
      if (mounted) setState(() => _playingProjectId = project.id);
    } catch (error) {
      if (mounted) {
        setState(() => _playingProjectId = null);
        _message('Could not play this song: $error');
      }
    }
  }

  Future<void> _importFinalAudio(AiMusicProject project) async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: false, withData: false);
    if (!mounted || picked == null || picked.files.isEmpty) return;
    final path = picked.files.single.path;
    if (path == null || path.isEmpty) { _message('Selected final audio could not be accessed.'); return; }
    setState(() => _importing = true);
    try {
      final result = await _service.registerFinalAudioForContentId(
        projectId: project.id,
        sourceAudioPath: path,
        originalName: picked.files.single.name,
      );
      await _load();
      if (result['fingerprintStatus'] == 'completed') {
        if (result['originalityStatus'] == 'partial_check_complete') {
          _message('Content ID fingerprint ready. First-pass scan: ' + result['audioMatchCount'].toString() + ' audio matches, ' + result['exactLyricsMatchCount'].toString() + ' exact lyric matches. Melody and arrangement analysis is not yet connected.');
        } else {
          _message('Content ID fingerprint created; originality scan needs attention: ' + (result['originalityError']?.toString() ?? 'unknown error'));
        }
      } else {
        _message('Song imported into Content ID catalog; fingerprinting needs attention: ' + (result['fingerprintError']?.toString() ?? 'unknown error'));
      }
    } catch (e) {
      _message('Could not import final song: ' + e.toString());
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _addVoiceProfile() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: false, withData: false);
    if (!mounted || picked == null || picked.files.isEmpty) return;
    final source = picked.files.single.path;
    if (source == null || source.isEmpty) { _message('Selected audio sample could not be accessed.'); return; }

    final name = TextEditingController();
    final owner = TextEditingController();
    var consent = false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: Text(appText(context, 'Add authorized voice reference', 'اجازت یافتہ آواز کا نمونہ شامل کریں')),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, onChanged: (_) => setDialogState(() {}), decoration: InputDecoration(labelText: appText(context, 'Voice profile name', 'آواز کے پروفائل کا نام'))),
          const SizedBox(height: 10),
          TextField(controller: owner, onChanged: (_) => setDialogState(() {}), decoration: InputDecoration(labelText: appText(context, 'Voice owner name', 'آواز کے مالک کا نام'))),
          const SizedBox(height: 10),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero, value: consent,
            onChanged: (v) => setDialogState(() => consent = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(appText(context, 'I own this recording or have explicit permission to use it as an AI singing reference.', 'یہ ریکارڈنگ میری ہے یا مجھے اسے AI گائیکی کے نمونے کے طور پر استعمال کرنے کی واضح اجازت حاصل ہے۔'), style: TextStyle(fontSize: 13)),
          ),
          Text(appText(context, 'The sample guides generated vocal timbre and style; it does not train an exact voice clone. Use only recordings you are authorized to use.', 'یہ نمونہ تیار کردہ آواز کے لہجے اور انداز کی رہنمائی کرتا ہے؛ یہ کسی آواز کی عین نقل تیار کرنے کی تربیت نہیں دیتا۔ صرف وہ ریکارڈنگ استعمال کریں جس کی آپ کو اجازت ہو۔'), style: const TextStyle(fontSize: 12)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
          FilledButton(onPressed: consent && name.text.trim().isNotEmpty && owner.text.trim().isNotEmpty ? () => Navigator.pop(dialogContext, true) : null, child: Text(appText(context, 'Save voice', 'آواز محفوظ کریں'))),
        ],
      )),
    );
    if (!mounted || accepted != true) { name.dispose(); owner.dispose(); return; }

    try {
      final id = 'ai-voice-' + DateTime.now().microsecondsSinceEpoch.toString();
      final ext = p.extension(source).isEmpty ? '.audio' : p.extension(source);
      final destination = await _storage.allocateMediaFile(id: id, extension: ext, isVideo: false);
      await File(source).copy(destination.path);
      await _service.addVoiceProfile(
        displayName: name.text, ownerName: owner.text, samplePath: destination.path,
        consentScope: 'Explicit owner permission for AI singing generation; recorded in AI Music database',
      );
      await _load();
      _message('Authorized voice reference saved. It can now guide vocal timbre during song generation.');
    } catch (e) {
      _message('Voice profile could not be saved: ' + e.toString());
    } finally {
      name.dispose();
      owner.dispose();
    }
  }

  Future<void> _revokeVoice(AiVoiceProfile voice) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(appText(context, 'Revoke voice permission?', 'آواز کے استعمال کی اجازت واپس لیں؟')),
      content: Text(appText(context, 'Disable', 'غیر فعال کریں') + ' ' + voice.displayName + ' ' + appText(context, 'and detach it from saved projects?', 'اور اسے محفوظ شدہ پروجیکٹس سے الگ کریں؟')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(appText(context, 'Revoke', 'اجازت واپس لیں'))),
      ],
    ));
    if (yes != true) return;
    await _service.revokeVoiceConsent(voice.id);
    if (voice.samplePath.isNotEmpty) {
      try { await _storage.deleteManagedFile(voice.samplePath); } catch (_) {}
    }
    await _load();
    _message('Voice permission revoked and the stored sample cleanup was attempted.');
  }

  Widget _field(String label, {String? hint, TextEditingController? controller, int minLines = 1, int maxLines = 1}) =>
    TextField(controller: controller, minLines: minLines, maxLines: maxLines,
      decoration: InputDecoration(labelText: appText(context, label, label), hintText: hint == null ? null : appText(context, hint, hint), alignLabelWithHint: maxLines > 1));

  Widget _select(String label, String value, List<String> options, ValueChanged<String?> changed) =>
    DropdownButtonFormField<String>(
      initialValue: value, isExpanded: true, decoration: InputDecoration(labelText: appText(context, label, label)),
      items: options.map((v) => DropdownMenuItem(value: v, child: Text(appText(context, v, v), overflow: TextOverflow.ellipsis))).toList(),
      onChanged: changed,
    );

  Future<void> _showDeviceModelsSheet() async {
    await BottomSheet.show<void>(
      context: context,
      title: appText(context, 'Device & AI models', 'ڈیوائس اور اے آئی ماڈلز'),
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppPagePadding.defaultHorizontal, 8,
                AppPagePadding.defaultHorizontal, 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _performanceProfileCard(sheetContext),
                  const SizedBox(height: 10),
                  _modelStorageCard(sheetContext),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _performanceProfileCard(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tier = _deviceStatus['performanceTier']?.toString() ?? 'balanced';
    final lowMemory = tier == 'compatibility';
    final ramBytes = (_deviceStatus['totalRamBytes'] as num?)?.toInt() ?? 0;
    final ramGb = ramBytes / (1024 * 1024 * 1024);
    final maxDuration = (_deviceStatus['recommendedMaxDurationSeconds'] as num?)?.toInt() ?? 240;
    final gpu = _deviceStatus['gpuAcceleration'] == true;
    final message = _deviceStatus['performanceMessage']?.toString() ??
        appText(context, 'Performance profile is selected automatically for this phone.', 'اس فون کے لیے کارکردگی کا پروفائل خودکار طور پر منتخب کیا گیا ہے۔');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(lowMemory ? Icons.speed_outlined : Icons.memory_rounded,
          color: lowMemory ? colors.tertiary : colors.primary),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            appText(context, lowMemory ? 'Compatibility performance mode' : tier == 'balanced' ? 'Balanced performance mode' : 'Performance mode', lowMemory ? 'مطابقتی کارکردگی موڈ' : tier == 'balanced' ? 'متوازن کارکردگی موڈ' : 'کارکردگی موڈ'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 3),
          Text(
            '${ramGb.toStringAsFixed(1)} GB RAM · ${_deviceStatus['cpuCores'] ?? '?'} ${appText(context, 'CPU cores', 'CPU کورز')} · ${gpu ? appText(context, 'GPU enabled', 'GPU فعال') : appText(context, 'CPU mode', 'CPU موڈ')}',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
          ),
          const SizedBox(height: 4),
          Text(message, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
          if (lowMemory) ...[
            const SizedBox(height: 4),
            Text('${appText(context, 'Suggested maximum song length:', 'تجویز کردہ زیادہ سے زیادہ گانے کا دورانیہ:')} ${(maxDuration / 60).round()} ${appText(context, 'minutes. Longer generation may fail or take much longer.', 'منٹ۔ طویل گانا بنانے میں ناکامی یا زیادہ وقت لگ سکتا ہے۔')}',
              style: TextStyle(color: colors.tertiary, fontSize: 11, fontWeight: FontWeight.w600)),
          ],
        ])),
      ]),
    );
  }

  Widget _homeTab(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final recent = _projects.take(3).toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.65,
          children: [
            _homeActionCard(context, icon: Icons.auto_awesome_rounded, title: appText(context, 'Create song', 'گانا بنائیں'),
              subtitle: appText(context, 'Start a new track', 'نیا ٹریک شروع کریں'), onTap: () => selectSection(1)),
            _homeActionCard(context, icon: Icons.multitrack_audio_rounded, title: appText(context, 'Studio', 'اسٹوڈیو'),
              subtitle: appText(context, 'Edit and mix projects', 'پروجیکٹس میں ترمیم اور مکسنگ کریں'), onTap: () => selectSection(2)),
            _homeActionCard(context, icon: Icons.mic_none_rounded, title: appText(context, 'Recording', 'ریکارڈنگ'),
              subtitle: appText(context, 'Record audio on this device', 'اس ڈیوائس پر آڈیو ریکارڈ کریں'), onTap: () => selectSection(3)),
            _homeActionCard(context, icon: Icons.library_music_rounded, title: appText(context, 'Library', 'لائبریری'),
              subtitle: '${_projects.length} saved projects', onTap: () => selectSection(4)),
          ],
        ),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: _heading(context, 'Recent projects', 'Continue where you left off.')),
          TextButton(onPressed: () => selectSection(4), child: Text(appText(context, 'View all', 'سب دیکھیں'))),
        ]),
        if (recent.isEmpty)
          Card(child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Icon(Icons.music_note_rounded, color: colors.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(child: Text(appText(context, 'No projects yet. Create your first song to see it here.', 'ابھی کوئی پروجیکٹ نہیں۔ اپنا پہلا گانا بنائیں تو یہاں نظر آئے گا۔'))),
              IconButton(onPressed: () => selectSection(1), icon: const Icon(Icons.add_circle_outline_rounded)),
            ]),
          ))
        else
          ...recent.map((project) => Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.music_note_rounded)),
              title: Text(project.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${project.genre} · ${project.language} · ${project.status}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => selectSection(4),
            ),
          )),
      ],
    );
  }

  Widget _homeActionCard(BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: colors.primary, size: 25),
            const SizedBox(height: 8),
            Text(appText(context, title, title), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(appText(context, subtitle, subtitle), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11)),
          ]),
        ),
      ),
    );
  }

  Widget _toolsTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
      children: [
        _heading(context, 'Music tools', 'Open the utilities already available in AI Music.'),
        const SizedBox(height: 12),
        Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.memory_rounded)),
          title: Text(appText(context, 'AI models & downloads', 'اے آئی ماڈلز اور ڈاؤن لوڈز')),
          subtitle: Text(appText(context, 'Device performance, model storage and download controls', 'ڈیوائس کی کارکردگی، ماڈل اسٹوریج اور ڈاؤن لوڈ کنٹرولز')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _showDeviceModelsSheet,
        )),
        Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.multitrack_audio_rounded)),
          title: Text(appText(context, 'Audio editor & production', 'آڈیو ایڈیٹر اور پروڈکشن')),
          subtitle: Text(appText(context, 'Multitrack editing, effects, mixing and MIDI workspace', 'ملٹی ٹریک ایڈیٹنگ، ایفیکٹس، مکسنگ اور MIDI ورک اسپیس')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => selectSection(2),
        )),
        Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.fingerprint_rounded)),
          title: Text(appText(context, 'Content ID & originality', 'کانٹینٹ آئی ڈی اور اصلیت')),
          subtitle: Text(appText(context, 'Import a finished master, create its fingerprint and review reports', 'مکمل تیار شدہ ماسٹر درآمد کریں، اس کا فنگر پرنٹ بنائیں اور رپورٹس دیکھیں')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => selectSection(4),
        )),
        Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.record_voice_over_rounded)),
          title: Text(appText(context, 'Voice profiles', 'آواز کے پروفائلز')),
          subtitle: Text(appText(context, 'Browse built-in profiles and manage authorized voice references', 'بلٹ اِن پروفائلز دیکھیں اور اجازت یافتہ آواز کے نمونے منظم کریں')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => selectSection(5),
        )),
        const SizedBox(height: 8),
        _heading(context, 'More audio tools', 'These are not available yet and are not shown as working features.'),
        const SizedBox(height: 8),
        Card(child: ListTile(
          leading: const Icon(Icons.graphic_eq_rounded),
          title: Text(appText(context, 'AI stem separation', 'اے آئی اسٹیم سیپریشن')),
          subtitle: Text(appText(context, 'Vocal, drums, bass and instrument separation — pending implementation', 'آواز، ڈرمز، باس اور ساز الگ کرنا — تیاری باقی ہے')), 
        )),
        Card(child: ListTile(
          leading: const Icon(Icons.tune_rounded),
          title: Text(appText(context, 'Pitch, tempo & mastering tools', 'پچ، ٹیمپو اور ماسٹرنگ ٹولز')),
          subtitle: Text(appText(context, 'Dedicated standalone utilities — pending implementation', 'مخصوص الگ ٹولز — تیاری باقی ہے')), 
        )),
      ],
    );
  }

  Widget _createTab(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 28),
      children: [
        _field('Song title (optional)', hint: 'Name your track', controller: _title),
        const SizedBox(height: 10),
        _field(
          'Describe your song',
          hint: 'Example: A heartfelt Saraiki folk song with warm dholak, soulful melody and expressive male vocals...',
          controller: _prompt,
          minLines: 4,
          maxLines: 7,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.lyrics_outlined, size: 19),
              const SizedBox(width: 8),
              Expanded(child: Text(appText(context, 'Lyrics', 'بول'), style: const TextStyle(fontWeight: FontWeight.w900))),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(value: true, label: Text(appText(context, 'AI', 'اے آئی'))),
                  ButtonSegment(value: false, label: Text(appText(context, 'My lyrics', 'میرے بول'))),
                ],
                selected: {_aiLyricsMode},
                onSelectionChanged: _generatingLyrics || _generating
                    ? null
                    : (values) => setState(() => _aiLyricsMode = values.first),
              ),
            ]),
            if (_aiLyricsMode && !_instrumental) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _generatingLyrics || _generating || _preparingModel ? null : _generateLyrics,
                  icon: _generatingLyrics
                      ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.auto_awesome_rounded),
                  label: Text(_generatingLyrics ? 'Writing lyrics...' : 'Write lyrics with AI'),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _field(
              'Song lyrics',
              hint: _instrumental
                  ? 'Lyrics are disabled for instrumental tracks.'
                  : _aiLyricsMode
                      ? 'AI lyrics will appear here. You can edit them...'
                      : 'Write or paste your own lyrics...',
              controller: _lyrics,
              minLines: 4,
              maxLines: 9,
            ),
          ]),
        ),
        const SizedBox(height: 10),
        ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colors.outlineVariant),
          ),
          collapsedShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colors.outlineVariant),
          ),
          leading: const Icon(Icons.tune_rounded),
          title: Text(appText(context, 'Song settings', 'گانے کی ترتیبات'), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(appText(context, 'Language, genre, mood and vocal profile', 'زبان، صنف، موڈ اور آواز کا پروفائل'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
          children: [
            Row(children: [
              Expanded(child: _select('Language', _language, _languages, (v) => setState(() => _language = v ?? _language))),
              const SizedBox(width: 10),
              Expanded(child: _select('Genre', _genre, _genres, (v) => setState(() => _genre = v ?? _genre))),
            ]),
            const SizedBox(height: 10),
            _select('Mood', _mood, _moods, (v) => setState(() => _mood = v ?? _mood)),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(appText(context, 'Traditional Pakistani instruments', 'روایتی پاکستانی ساز'),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 4),
            Text(appText(context, 'Choose the folk instruments you want the song model to emphasize.', 'وہ لوک ساز منتخب کریں جنہیں آپ گانے کے ماڈل میں نمایاں رکھنا چاہتے ہیں۔'),
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 7,
              runSpacing: 0,
              children: _traditionalInstruments.map((instrument) => FilterChip(
                label: Text(instrument),
                selected: _selectedTraditionalInstruments.contains(instrument),
                onSelected: _generating || _saving ? null : (selected) => setState(() {
                  if (selected) {
                    _selectedTraditionalInstruments.add(instrument);
                  } else {
                    _selectedTraditionalInstruments.remove(instrument);
                  }
                }),
              )).toList(),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _voiceId,
              isExpanded: true,
              decoration: InputDecoration(labelText: appText(context, 'Vocal profile / voice reference', 'آواز کا پروفائل / آواز کا نمونہ')),
              items: [
                DropdownMenuItem(value: '', child: Text(appText(context, 'Original default voice', 'اصل ڈیفالٹ آواز'))),
                ..._voices.map((voice) => DropdownMenuItem(
                  value: voice.id,
                  child: Text(voice.displayName, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => setState(() => _voiceId = value ?? ''),
            ),
            const SizedBox(height: 10),
            _select('Vocal range', _gender, ['any', 'male', 'female', 'duet'], (v) => setState(() => _gender = v ?? _gender)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _instrumental,
              onChanged: (v) => setState(() { _instrumental = v; if (v) _lyrics.clear(); }),
              title: Text(appText(context, 'Instrumental only', 'صرف سازینہ')),
              subtitle: Text(appText(context, 'Create music without lead vocals', 'مرکزی آواز کے بغیر موسیقی بنائیں')),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colors.outlineVariant),
          ),
          collapsedShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colors.outlineVariant),
          ),
          leading: const Icon(Icons.settings_suggest_outlined),
          title: Text(appText(context, 'Advanced controls', 'اعلیٰ ترتیبات'), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(appText(context, 'Duration, creativity and excluded sounds', 'دورانیہ، تخلیقی انداز اور خارج کیے گئے ساؤنڈز'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
          children: [
            _slider(
                'Song length',
                _duration.toDouble(),
                30,
                (((_deviceStatus['recommendedMaxDurationSeconds'] as num?)?.toDouble() ?? 480).clamp(30.0, 480.0)).toDouble(),

                (v) => setState(() => _duration = v.round()),
                trailing: _duration >= 60
                    ? '${_duration ~/ 60}m ${_duration % 60}s'
                    : '${_duration}s'),
            _slider('Weirdness', _weirdness, 0, 1,
                (v) => setState(() => _weirdness = v),
                trailing: '${(_weirdness * 100).round()}%'),
            _slider('Style influence', _styleInfluence, 0, 1,
                (v) => setState(() => _styleInfluence = v),
                trailing: '${(_styleInfluence * 100).round()}%'),
            _field('Exclude styles / sounds',
                hint: 'e.g. trap drums, heavy autotune, distorted guitars',
                controller: _excluded),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _model,
              isExpanded: true,
              decoration: InputDecoration(labelText: appText(context, 'AI model', 'AI ماڈل')),
              items: [
                DropdownMenuItem(value: 'acestep-v15-turbo', child: Text(appText(context, 'ACE-Step Turbo Q4 · Fast / Low RAM', 'ACE-Step Turbo Q4 · تیز / کم RAM'))),
                DropdownMenuItem(value: 'acestep-v15-turbo-q8', child: Text(appText(context, 'ACE-Step Turbo Q8 · Higher precision', 'ACE-Step Turbo Q8 · زیادہ درستگی'))),
                DropdownMenuItem(value: 'acestep-v15-sft-q8', child: Text(appText(context, 'ACE-Step SFT Q8 · Quality profile', 'ACE-Step SFT Q8 · معیاری پروفائل'))),
              ],
              onChanged: (value) {
                setState(() {
                  _model = value ?? _model;
                  _requiredModelsReady = null;
                });
                _refreshRequiredModelsStatus();
              },
            ),
            if (((_deviceStatus['totalRamBytes'] as num?)?.toDouble() ?? 0) < 8 * 1024 * 1024 * 1024)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'This phone is below the recommended memory tier for Q8 models. Keep Turbo Q4 selected on 4 GB devices.',
                  style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 54,
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _generating || _saving || _preparingModel || _generatingLyrics ? null : _generateSong,
            icon: _generating
                ? const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_awesome_rounded),
            label: Text(_generating ? appText(context, 'Creating your song...', 'آپ کا گانا تیار کیا جا رہا ہے...') : appText(context, 'Create song', 'گانا بنائیں')),
          ),
        ),
        if (_generating || _generatingLyrics || _preparingModel) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _cancelEngineTask,
              icon: const Icon(Icons.stop_circle_outlined, size: 18),
              label: Text(_preparingModel ? appText(context, 'Pause model download', 'ماڈل ڈاؤن لوڈ روکیں') : appText(context, 'Cancel current task', 'موجودہ کام منسوخ کریں')),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: _saving ? null : _saveDraft,
            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
            label: Text(_saving ? appText(context, 'Saving...', 'محفوظ کیا جا رہا ہے...') : appText(context, 'Save project', 'پروجیکٹ محفوظ کریں')),
          )),
          const SizedBox(width: 8),
          if (_requiredModelsReady != true)
            Expanded(child: OutlinedButton.icon(
              onPressed: _preparingModel || _generating || _generatingLyrics || _checkingRequiredModels
                  ? null
                  : _prepareModel,
              icon: _preparingModel || _checkingRequiredModels
                  ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download_rounded, size: 18),
              label: Text(_preparingModel
                  ? 'Preparing...'
                  : _modelDownloadPaused
                      ? 'Resume model download'
                      : _checkingRequiredModels
                      ? 'Checking models...'
                      : ((_requiredModelsStatus['cachedCount'] as num?)?.toInt() ?? 0) > 0
                  ? 'Resume / get remaining models'
                  : 'Get AI models'),
            )),
        ]),
        if (_engineProgress.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Text(_engineProgress,
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12))),
            const SizedBox(width: 8),
            Text(
              _engineProgressPercent == null ? '...' : '${_engineProgressPercent!.round()}%',
              style: TextStyle(color: colors.primary, fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: _engineProgressPercent == null
                  ? null
                  : (_engineProgressPercent! / 100).clamp(0.0, 1.0),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          "After both song and lyrics models are downloaded, generation runs on this phone. On Android 11+, models are stored in Documents/MyFinance/AIModels; Android 10 uses private app storage.",
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.4),
        ),
      ],
    );
  }

  Widget _slider(String label, double value, double min, double max, ValueChanged<double> changed, {required String trailing}) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))), Text(trailing, style: const TextStyle(fontWeight: FontWeight.w800))]),
      Slider(value: value, min: min, max: max, onChanged: changed),
    ]);

  Widget _heading(BuildContext context, String title, String subtitle) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(appText(context, title, title), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
    const SizedBox(height: 3),
    Text(appText(context, subtitle, subtitle), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
  ]);

  Widget _studioTab(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16), children: [
      _heading(context, 'Production workspace',
          'On-device audio editing tools for your saved song projects.'),
      const SizedBox(height: 12),
      if (_projects.isEmpty)
        Card(child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(appText(context, 'Create or save a song project first to open its production workspace.', 'پروڈکشن ورک اسپیس کھولنے کے لیے پہلے گانے کا پروجیکٹ بنائیں یا محفوظ کریں۔')),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => selectSection(1),
              icon: const Icon(Icons.add),
              label: Text(appText(context, 'Create a song project', 'گانے کا پروجیکٹ بنائیں')),
            ),
          ]),
        )),
      ..._projects.map((project) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(project.title, style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('${project.genre} • ${project.language} • ${project.status}',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => AiMusicDawScreen(
                  projectId: project.id,
                  projectTitle: project.title,
                ),
              )),
              icon: const Icon(Icons.multitrack_audio_rounded),
              label: Text(appText(context, 'Open production workspace', 'پروڈکشن ورک اسپیس کھولیں')),
            )),
          ]),
        ),
      )),
      const SizedBox(height: 8),
      Card(child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(appText(context, 'Available in this workspace', 'اس ورک اسپیس میں دستیاب'), style: TextStyle(fontWeight: FontWeight.w900)),
          SizedBox(height: 6),
          Text('Multitrack audio import, volume, pan, mute/solo, track offset, EQ filters, delay, reverb, compression, WAV mixdown and Standard MIDI note creation/export.'),
          SizedBox(height: 10),
          Text(appText(context, 'Stem separation note', 'اسٹیم علیحدگی سے متعلق نوٹ'), style: TextStyle(fontWeight: FontWeight.w800)),
          SizedBox(height: 4),
          Text('True vocal / drums / bass AI separation still requires a dedicated offline separation model. The current ACE-Step generation model does not provide stem separation, so this is not presented as an active AI stem tool.'),
        ]),
      )),
    ]);
  }

  Future<void> _showOriginalityReport(AiMusicProject project) async {
    final result = await _service.latestOriginalityReport(project.id);
    if (!mounted) return;
    if (result == null) {
      _message('No originality report is available yet. Import a finished master first.');
      return;
    }
    final report = result['report'] as Map<String, Object?>? ?? {};
    final audioMatches = report['audioMatches'] as List? ?? const [];
    final lyricMatches = report['exactLyricsMatches'] as List? ?? const [];
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(appText(context, 'Originality report', 'اصلیت کی رپورٹ')),
      content: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Status: ' + (result['overall_risk']?.toString() ?? 'not checked').replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text(appText(context, 'Audio fingerprint matches', 'آڈیو فنگر پرنٹ مماثلتیں') + ': ' + audioMatches.length.toString()),
        Text(appText(context, 'Exact lyric duplicates', 'بولوں کے عین مطابق نقول') + ': ' + lyricMatches.length.toString()),
        Text(appText(context, 'Compared audio files', 'موازنہ کی گئی آڈیو فائلیں') + ': ' + (report['comparedAudioCount']?.toString() ?? '0')),
        const SizedBox(height: 12),
        Text(report['scopeNote']?.toString() ?? 'No analysis scope details are available.', style: const TextStyle(fontSize: 12)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(appText(context, 'Close', 'بند کریں')))],
    ));
  }

  Widget _libraryTab(BuildContext context) {
    if (_projects.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.library_music_outlined, size: 48), const SizedBox(height: 12),
      Text(appText(context, 'Your song projects will appear here.', 'آپ کے گانوں کے پروجیکٹس یہاں نظر آئیں گے۔')),
      const SizedBox(height: 10), FilledButton(onPressed: () => selectSection(1), child: Text(appText(context, 'Create a song', 'گانا بنائیں'))),
    ])));
    return ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16), children: [
      _heading(context, 'Your music library', _projects.length.toString() + ' saved projects'),
      const SizedBox(height: 12),
      ..._projects.map((project) => Card(child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(child: Icon(Icons.music_note_rounded)),
            title: Text(project.title, style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(project.genre + ' • ' + project.language + ' • ' + project.mood + '\\n' + project.modelKey + ' • ' + (project.targetDurationSeconds ~/ 60).toString() + ' min target'),
            isThreeLine: true,
            trailing: Chip(label: Text(project.status.toUpperCase())),
          ),
          if (project.audioPath != null && project.audioPath!.isNotEmpty)
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: () => _toggleProjectPlayback(project),
              icon: Icon(_playingProjectId == project.id ? Icons.stop_circle_outlined : Icons.play_circle_fill_rounded),
              label: Text(_playingProjectId == project.id ? 'Stop song preview' : 'Play generated song'),
            )),
          if (project.status == 'draft' || project.status == 'failed')
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: _generating || _preparingModel || _generatingLyrics
                  ? null
                  : () => _retryProjectGeneration(project),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: Text(project.status == 'failed' ? 'Retry song generation' : 'Generate song'),
            )),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: _importing ? null : () => _importFinalAudio(project),
            icon: const Icon(Icons.fingerprint_rounded),
            label: Text(_importing ? 'Importing final master...' : 'Import final audio & create Content ID fingerprint'),
          )),
          SizedBox(width: double.infinity, child: TextButton.icon(
            onPressed: () => _showOriginalityReport(project),
            icon: const Icon(Icons.fact_check_outlined),
            label: Text(appText(context, 'View originality report', 'اصلیت کی رپورٹ دیکھیں')),
          )),
        ]),
      ))),
    ]);
  }

  Widget _voicesTab(BuildContext context) {
    final builtIn = _voices.where((v) => v.isBuiltIn).toList();
    final custom = _voices.where((v) => !v.isBuiltIn).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16), children: [
      Row(children: [
        Expanded(child: _heading(context, 'Vocal profiles', 'Original Pakistani and Saraiki style profiles, plus authorized reference recordings.')),
        IconButton(onPressed: _addVoiceProfile, icon: const Icon(Icons.add_circle_outline_rounded), tooltip: appText(context, 'Add authorized voice reference', 'اجازت یافتہ آواز کا نمونہ شامل کریں')),
      ]),
      const SizedBox(height: 10),
      Text('PAKISTANI & SARAIKI STYLE LIBRARY', style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: .7)),
      const SizedBox(height: 8),
      ...builtIn.map((v) => _voiceCard(v)),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: Text('AUTHORIZED VOICE REFERENCES', style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: .7))),
        TextButton.icon(onPressed: _addVoiceProfile, icon: const Icon(Icons.add, size: 17), label: Text(appText(context, 'Add', 'شامل کریں'))),
      ]),
      if (custom.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No voice references yet. Add a recording only when you own it or have explicit permission from its owner.'))),
      ...custom.map((v) => _voiceCard(v)),
    ]);
  }

  Widget _voiceCard(AiVoiceProfile voice) => Card(
    child: ListTile(
      leading: CircleAvatar(child: Icon(voice.isBuiltIn ? Icons.graphic_eq_rounded : Icons.record_voice_over_outlined)),
      title: Text(voice.displayName, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(voice.category + '\n' + voice.voiceDescription, maxLines: 3, overflow: TextOverflow.ellipsis),
      isThreeLine: true,
      trailing: voice.isBuiltIn ? const Icon(Icons.verified_outlined, size: 19) : PopupMenuButton<String>(
        onSelected: (v) { if (v == 'revoke') _revokeVoice(voice); },
        itemBuilder: (_) => const [PopupMenuItem(value: 'revoke', child: Text('Revoke permission'))],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return DesignSystem.wrap(context, child: _loading
      ? const Center(child: CircularProgressIndicator())
      : _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.error_outline_rounded, size: 42),
              const SizedBox(height: 10),
              Text(_error!, textAlign: TextAlign.center),
              TextButton(onPressed: _load, child: Text(appText(context, 'Retry', 'دوبارہ کوشش کریں'))),
            ])))
          : IndexedStack(index: _selectedSectionIndex, children: [
              _homeTab(context),
              _initializedSectionIndexes.contains(1)
                  ? _createTab(context)
                  : const SizedBox.shrink(),
              _initializedSectionIndexes.contains(2)
                  ? _studioTab(context)
                  : const SizedBox.shrink(),
              _initializedSectionIndexes.contains(3)
                  ? const RecordingScreen(embedded: true)
                  : const SizedBox.shrink(),
              _initializedSectionIndexes.contains(4)
                  ? _libraryTab(context)
                  : const SizedBox.shrink(),
              _initializedSectionIndexes.contains(5)
                  ? _voicesTab(context)
                  : const SizedBox.shrink(),
              _initializedSectionIndexes.contains(6)
                  ? _toolsTab(context)
                  : const SizedBox.shrink(),
            ]));
  }
}