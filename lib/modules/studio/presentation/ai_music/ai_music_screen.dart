import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../../application/services/ai_music_service.dart';
import '../../domain/entities/ai_music_project.dart';
import '../../domain/entities/ai_voice_profile.dart';
import '../../infrastructure/storage/storage_manager.dart';
import '../design_system.dart';

class AiMusicScreen extends StatefulWidget {
  const AiMusicScreen({super.key});
  @override
  State<AiMusicScreen> createState() => _AiMusicScreenState();
}

class _AiMusicScreenState extends State<AiMusicScreen> with SingleTickerProviderStateMixin {
  final _service = AiMusicService();
  final _storage = StorageManager();
  final _title = TextEditingController();
  final _prompt = TextEditingController();
  final _lyrics = TextEditingController();
  final _excluded = TextEditingController();
  late final TabController _tabs;

  static const _genres = ['Pop','Rock','Classical','Qawwali','Folk','Saraiki Folk','Saraiki Sufi','Ghazal','Hip-hop','Electronic','Acoustic','Cinematic','Other'];
  static const _languages = ['Saraiki','Urdu','Punjabi','English','Arabic','Hindi','Other'];
  static const _moods = ['Emotional','Romantic','Sad','Happy','Energetic','Peaceful','Cinematic','Spiritual','Nostalgic','Other'];
  String _genre = 'Saraiki Folk', _language = 'Saraiki', _mood = 'Emotional';
  String _model = 'acestep-v15-turbo', _gender = 'any', _voiceId = '';
  int _duration = 240;
  double _weirdness = .32, _styleInfluence = .72;
  bool _instrumental = false, _loading = true, _saving = false, _importing = false, _generating = false, _preparingModel = false;
  String _engineProgress = '';
  StreamSubscription<Map<String, dynamic>>? _engineProgressSubscription;
  List<AiMusicProject> _projects = [];
  List<AiVoiceProfile> _voices = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _engineProgressSubscription = _service.engineProgress.listen((event) {
      if (!mounted) return;
      setState(() => _engineProgress = event['message']?.toString() ?? '');
    }, onError: (_) {});
    _load();
  }

  @override
  void dispose() {
    _engineProgressSubscription?.cancel();
    _tabs.dispose();
    _title.dispose();
    _prompt.dispose();
    _lyrics.dispose();
    _excluded.dispose();
    super.dispose();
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

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _saveDraft() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final project = await _service.createProject(
        title: _title.text, prompt: _prompt.text, lyrics: _lyrics.text,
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
      _tabs.animateTo(2);
      if (project.id.isEmpty) _message('Project could not be created.');
    } catch (e) {
      _message('Could not save project: ' + e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  Future<void> _prepareModel() async {
    if (_preparingModel || _generating) return;
    setState(() { _preparingModel = true; _engineProgress = 'Preparing on-device AI Music model...'; });
    try {
      await _service.prepareModel();
      if (!mounted) return;
      _message('ACE-Step model is ready on this phone. It can now be used offline.');
    } catch (e) {
      if (mounted) _message('AI Music model could not be prepared: $e');
    } finally {
      if (mounted) setState(() => _preparingModel = false);
    }
  }

  Future<void> _generateSong() async {
    if (_saving || _generating) return;
    setState(() => _generating = true);
    try {
      final project = await _service.createProject(
        title: _title.text,
        prompt: _prompt.text,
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
        _message('Song generated, added to Studio Content ID and fingerprinted.');
      } else {
        _message('Song generated and imported. Content ID fingerprint needs attention.');
      }
      _tabs.animateTo(2);
    } catch (e) {
      _message('Song generation could not finish: ' + e.toString());
      await _load();
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }


  /// Opens the hosted, no-model-download ACE-Step experience.
  /// The hosted website has no public free generation API, so the user
  /// downloads the finished master there and imports it into this project's
  /// existing Content ID workflow.
  Future<void> _openOnlineGenerator() async {
    final hasSongContent = _prompt.text.trim().isNotEmpty || _lyrics.text.trim().isNotEmpty;
    if (hasSongContent) {
      try {
        await _service.createProject(
          title: _title.text.trim().isEmpty
              ? 'Online Song ' + DateTime.now().toString().substring(0, 16)
              : _title.text.trim(),
          prompt: _prompt.text,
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
        await _load();
      } catch (error) {
        _message('Could not save this song brief: $error');
        return;
      }
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Free online AI music — no account'),
        content: const Text(
          'This opens the public ACE-Step 1.5 demo on Hugging Face. You do not need '
          'an ACE Music account or a local model download. Enter your prompt and lyrics '
          'in the demo, generate a short track, then download the audio if the demo '
          'provides the download option. Return to this app, open Library and import '
          'the downloaded master to create its Content ID fingerprint. '
          'The public demo has a small shared free GPU allowance and a queue, so it '
          'may be slow or temporarily unavailable. Your saved song brief is not '
          'automatically sent to the demo.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Continue online')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final opened = await launchUrl(
      Uri.parse('https://huggingface.co/spaces/ACE-Music/Ace-Step-v1.5'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) _message('Could not open the public ACE-Step demo. Check your internet connection and try again.');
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
        _message('Song imported into Content ID catalogue; fingerprinting needs attention: ' + (result['fingerprintError']?.toString() ?? 'unknown error'));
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
        title: const Text('Add authorized voice'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, onChanged: (_) => setDialogState(() {}), decoration: const InputDecoration(labelText: 'Voice profile name')),
          const SizedBox(height: 10),
          TextField(controller: owner, onChanged: (_) => setDialogState(() {}), decoration: const InputDecoration(labelText: 'Voice owner name')),
          const SizedBox(height: 10),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero, value: consent,
            onChanged: (v) => setDialogState(() => consent = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('I own this voice or have explicit permission from its owner for AI singing use.', style: TextStyle(fontSize: 13)),
          ),
          const Text('Unlicensed celebrity voice cloning is not supported. Permission can be revoked later.', style: TextStyle(fontSize: 12)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: consent && name.text.trim().isNotEmpty && owner.text.trim().isNotEmpty ? () => Navigator.pop(dialogContext, true) : null, child: const Text('Save voice')),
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
      _message('Authorized voice profile added.');
    } catch (e) {
      _message('Voice profile could not be saved: ' + e.toString());
    } finally {
      name.dispose();
      owner.dispose();
    }
  }

  Future<void> _revokeVoice(AiVoiceProfile voice) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Revoke voice permission?'),
      content: Text('Disable ' + voice.displayName + ' and detach it from saved projects?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Revoke')),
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
      decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: maxLines > 1));

  Widget _select(String label, String value, List<String> options, ValueChanged<String?> changed) =>
    DropdownButtonFormField<String>(
      initialValue: value, isExpanded: true, decoration: InputDecoration(labelText: label),
      items: options.map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(),
      onChanged: changed,
    );

  Widget _hero(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFF10283C), Color(0xFF1F5667), Color(0xFF267B7A)]),
        boxShadow: [BoxShadow(color: const Color(0xFF174A5A).withValues(alpha: .18), blurRadius: 22, offset: const Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.graphic_eq_rounded, color: Color(0xFF8FE1D1))),
          const SizedBox(width: 12),
          const Expanded(child: Text('AI MUSIC STUDIO', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: .6))),
          const Icon(Icons.auto_awesome_rounded, color: Color(0xFF8FE1D1)),
        ]),
        const SizedBox(height: 14),
        const Text('Create music without limits', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text('Full song creation workspace with Saraiki-first language intelligence and professional production controls.',
          style: TextStyle(color: Colors.white.withValues(alpha: .82), height: 1.4)),
        const SizedBox(height: 14),
        Wrap(spacing: 7, runSpacing: 7, children: ['Suno-style creation','Saraiki intelligence','Originality workflow'].map((v) =>
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .10), borderRadius: BorderRadius.circular(20)),
            child: Text(v, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)))).toList()),
      ]),
    );
  }

  Widget _createTab(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 28), children: [
      _hero(context),
      const SizedBox(height: 18),
      _heading(context, 'Start with an idea', 'Describe the song, write lyrics, or combine both.'),
      const SizedBox(height: 12),
      _field('Song title', hint: 'Give your song a name', controller: _title),
      const SizedBox(height: 10),
      _field('Song description', hint: 'Describe the sound, story, instruments, energy and vocal delivery...', controller: _prompt, minLines: 3, maxLines: 6),
      const SizedBox(height: 10),
      _field('Lyrics', hint: 'Write lyrics or leave blank for a lyric-led creation workflow...', controller: _lyrics, minLines: 4, maxLines: 9),
      const SizedBox(height: 18),
      _heading(context, 'Music direction', 'Choose language, genre and emotional character.'),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _select('Language', _language, _languages, (v) => setState(() => _language = v ?? _language))),
        const SizedBox(width: 10),
        Expanded(child: _select('Genre', _genre, _genres, (v) => setState(() => _genre = v ?? _genre))),
      ]),
      const SizedBox(height: 10),
      _select('Mood', _mood, _moods, (v) => setState(() => _mood = v ?? _mood)),
      const SizedBox(height: 10),
      _select('Open-source AI model', _model, const ['acestep-v15-turbo'], (v) => setState(() => _model = v ?? _model)),
      const SizedBox(height: 18),
      _heading(context, 'Vocal direction', 'Select an original style profile or an authorized voice.'),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        initialValue: _voiceId,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Vocal profile'),
        items: [
          const DropdownMenuItem(value: '', child: Text('Original default voice')),
          ..._voices.map((voice) => DropdownMenuItem(
            value: voice.id,
            child: Text(voice.displayName, overflow: TextOverflow.ellipsis),
          )),
        ],
        onChanged: (value) => setState(() => _voiceId = value ?? ''),
      ),
      const SizedBox(height: 10),
      _select('Vocal range', _gender, const ['any','male','female','duet'], (v) => setState(() => _gender = v ?? _gender)),
      SwitchListTile(
        contentPadding: EdgeInsets.zero, value: _instrumental,
        onChanged: (v) => setState(() => _instrumental = v),
        title: const Text('Instrumental only'), subtitle: const Text('Create music without lead vocals'),
      ),
      const SizedBox(height: 12),
      _heading(context, 'Advanced controls', 'Creative direction saved with this project.'),
      const SizedBox(height: 8),
      _slider('Song length', _duration.toDouble(), 30, 480, (v) => setState(() => _duration = v.round()),
        trailing: _duration >= 60 ? (_duration ~/ 60).toString() + 'm ' + (_duration % 60).toString() + 's' : _duration.toString() + 's'),
      _slider('Weirdness', _weirdness, 0, 1, (v) => setState(() => _weirdness = v), trailing: (_weirdness * 100).round().toString() + '%'),
      _slider('Style influence', _styleInfluence, 0, 1, (v) => setState(() => _styleInfluence = v), trailing: (_styleInfluence * 100).round().toString() + '%'),
      const SizedBox(height: 8),
      _field('Exclude styles / sounds', hint: 'e.g. trap drums, heavy autotune, distorted guitars', controller: _excluded),
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: _saving ? null : _saveDraft,
        icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
        label: Text(_saving ? 'Saving...' : 'Save song project'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _preparingModel || _generating ? null : _prepareModel,
        icon: _preparingModel ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_rounded),
        label: Text(_preparingModel ? 'Preparing model...' : 'Download / prepare AI model'),
      ),
      if (_engineProgress.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(_engineProgress, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
      ],
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _saving || _generating || _preparingModel ? null : _openOnlineGenerator,
        icon: const Icon(Icons.cloud_outlined),
        label: const Text('Generate online — no model download'),
      ),
      const SizedBox(height: 5),
      Text('Opens the hosted ACE-Step 1.5 XL generator. Download the finished audio there, then import it from your Library to create its Content ID fingerprint.',
        style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.4)),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: _generating || _saving || _preparingModel ? null : _generateSong,
        icon: _generating ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome_rounded),
        label: Text(_generating ? 'Generating song...' : 'Generate offline on this phone'),
      ),
      const SizedBox(height: 8),
      Text('Offline generation requires downloading the ACE-Step model pack once. After setup, supported phones can generate without an internet connection.',
        style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.4)),
    ]);
  }

  Widget _slider(String label, double value, double min, double max, ValueChanged<double> changed, {required String trailing}) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))), Text(trailing, style: const TextStyle(fontWeight: FontWeight.w800))]),
      Slider(value: value, min: min, max: max, onChanged: changed),
    ]);

  Widget _heading(BuildContext context, String title, String subtitle) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
    const SizedBox(height: 3),
    Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
  ]);

  Widget _studioTab(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    _heading(context, 'Production workspace', "Professional editing modules are organized for the phone's native audio engine."),
    const SizedBox(height: 12),
    _toolCard(Icons.multitrack_audio_rounded, 'Multitrack timeline', 'Arrange vocals, drums, bass, instruments and generated stems.'),
    _toolCard(Icons.piano_rounded, 'MIDI & piano roll', 'MIDI clips, note editing, chord tools and musical typing.'),
    _toolCard(Icons.graphic_eq_rounded, 'Synth & sound design', 'Wavetable synthesis, oscillators, filters, envelopes and modulation.'),
    _toolCard(Icons.tune_rounded, 'Effects & automation', 'EQ, compressor, gate, delay, distortion, convolution and reverb.'),
    _toolCard(Icons.call_split_rounded, 'Stem separation', 'Separate vocals, drums, bass and instrumental stems.'),
    _toolCard(Icons.content_cut_rounded, 'Song editor', 'Replace sections, extend, cover, remix and arrange song sections.'),
    _toolCard(Icons.file_download_outlined, 'Export & mastering', 'Full mix, selected range, multitrack WAV and individual stems.'),
    const SizedBox(height: 8),
    const Text('These production controls are shown as the planned workspace; These controls will become active as the on-device generation and DSP engines are integrated.',
      style: TextStyle(fontSize: 12, height: 1.4)),
  ]);

  Widget _toolCard(IconData icon, String title, String description) => Card(
    child: ListTile(leading: CircleAvatar(child: Icon(icon)), title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(description), trailing: const Icon(Icons.lock_outline_rounded, size: 18)),
  );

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
      title: const Text('Originality report'),
      content: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Status: ' + (result['overall_risk']?.toString() ?? 'not checked').replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text('Audio fingerprint matches: ' + audioMatches.length.toString()),
        Text('Exact lyric duplicates: ' + lyricMatches.length.toString()),
        Text('Compared audio files: ' + (report['comparedAudioCount']?.toString() ?? '0')),
        const SizedBox(height: 12),
        Text(report['scopeNote']?.toString() ?? 'No analysis scope details are available.', style: const TextStyle(fontSize: 12)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }

  Widget _libraryTab(BuildContext context) {
    if (_projects.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.library_music_outlined, size: 48), const SizedBox(height: 12),
      const Text('Your song projects will appear here.'),
      const SizedBox(height: 10), FilledButton(onPressed: () => _tabs.animateTo(0), child: const Text('Create a song')),
    ])));
    return ListView(padding: const EdgeInsets.all(16), children: [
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
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: _importing ? null : () => _importFinalAudio(project),
            icon: const Icon(Icons.fingerprint_rounded),
            label: Text(_importing ? 'Importing final master...' : 'Import final audio & create Content ID fingerprint'),
          )),
          SizedBox(width: double.infinity, child: TextButton.icon(
            onPressed: () => _showOriginalityReport(project),
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('View originality report'),
          )),
        ]),
      ))),
    ]);
  }

  Widget _voicesTab(BuildContext context) {
    final builtIn = _voices.where((v) => v.isBuiltIn).toList();
    final custom = _voices.where((v) => !v.isBuiltIn).toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Expanded(child: _heading(context, 'Vocal profiles', 'Original Pakistani and Saraiki style profiles, plus consented custom voices.')),
        IconButton(onPressed: _addVoiceProfile, icon: const Icon(Icons.add_circle_outline_rounded), tooltip: 'Add authorized voice'),
      ]),
      const SizedBox(height: 10),
      Text('PAKISTANI & SARAIKI STYLE LIBRARY', style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: .7)),
      const SizedBox(height: 8),
      ...builtIn.map((v) => _voiceCard(v)),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: Text('AUTHORIZED CUSTOM VOICES', style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: .7))),
        TextButton.icon(onPressed: _addVoiceProfile, icon: const Icon(Icons.add, size: 17), label: const Text('Add')),
      ]),
      if (custom.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No custom voice profiles yet. Add a voice only when you own it or have explicit permission from its owner.'))),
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
    return DesignSystem.wrap(context, child: Scaffold(
      appBar: AppBar(
        title: const Text('AI Music'),
        actions: [IconButton(onPressed: _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh_rounded))],
        bottom: TabBar(controller: _tabs, isScrollable: true, tabs: const [
          Tab(icon: Icon(Icons.auto_awesome_rounded), text: 'Create'),
          Tab(icon: Icon(Icons.multitrack_audio_rounded), text: 'Studio'),
          Tab(icon: Icon(Icons.library_music_outlined), text: 'Library'),
          Tab(icon: Icon(Icons.record_voice_over_outlined), text: 'Voices'),
        ]),
      ),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline_rounded, size: 42), const SizedBox(height: 10),
          Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _load, child: const Text('Retry')),
        ])))
        : TabBarView(controller: _tabs, children: [
          _createTab(context), _studioTab(context), _libraryTab(context), _voicesTab(context),
        ]),
    ));
  }
}