import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:open_filex/open_filex.dart';
import 'package:flutter_midi_pro/flutter_midi_pro.dart';

import '../../application/services/ai_music_daw_service.dart';
import '../../application/services/ai_music_service.dart';
import '../../application/services/soundfont_manager.dart';
import '../../application/services/stem_separation_service.dart';
import '../../application/services/rvc_voice_conversion_service.dart';

/// Multitrack project editor for arranging audio, processing stems and exporting mixes.
class AiMusicDawScreen extends StatefulWidget {
  const AiMusicDawScreen({
    required this.projectId,
    required this.projectTitle,
    super.key,
  });

  final String projectId;
  final String projectTitle;

  @override
  State<AiMusicDawScreen> createState() => _AiMusicDawScreenState();
}

class _AiMusicDawScreenState extends State<AiMusicDawScreen> {
  String _t(String value) => appText(context, value, value);
  final _daw = AiMusicDawService();
  final _musicService = AiMusicService();
  final _player = AudioPlayer();
  final _midiPro = MidiPro();
  final _soundfontManager = SoundFontManager();
  final _stemService = StemSeparationService();
  final _rvcService = RvcVoiceConversionService();
  StreamSubscription<Map<String, dynamic>>? _rvcProgressSubscription;
  final Map<String, String> _rvcModelPaths = {};
  bool _rvcModelsReady = false;
  bool _rvcBusy = false;
  bool _rvcConsentGranted = false;
  double _rvcProgress = 0;
  String _rvcMessage = 'Import your authorized RVC synthesizer, HuBERT and RMVPE ONNX models.';
  StreamSubscription<Map<String, dynamic>>? _stemProgressSubscription;
  String? _stemSourceTrackId;
  bool _stemBusy = false;
  double _stemProgress = 0;
  String _stemMessage = 'Choose an audio track to extract vocals, drums, bass and other.';
  int? _soundfontId;
  List<SoundfontPreset> _midiPresets = [];
  List<SoundfontPreset> _midiDrumKits = [];
  bool _midiPercussionMode = false;
  int _midiDrumKit = 0;
  bool _soundfontBusy = false;
  double _soundfontDownloadProgress = 0;
  List<Map<String, Object?>> _tracks = [];
  final Map<String, String> _waveforms = {};
  final List<Map<String, int>> _notes = [];
  bool _loading = true;
  bool _exporting = false;
  bool _regeneratingSection = false;
  int _midiPitch = 60;
  int _midiStart = 0;
  int _midiLength = 1;
  int _tempo = 110;
  int _midiInstrument = 0;

  @override
  void initState() {
    super.initState();
    _stemProgressSubscription = _stemService.progress.listen((event) {
      if (!mounted) return;
      setState(() {
        _stemProgress = ((event['percent'] as num?)?.toDouble() ?? 0).clamp(0, 100).toDouble();
        _stemMessage = event['message']?.toString() ?? _stemMessage;
      });
    }, onError: (Object error) {
      if (mounted) setState(() => _stemMessage = 'Stem engine progress unavailable: $error');
    });
    _rvcProgressSubscription = _rvcService.progress.listen((event) {
      if (!mounted) return;
      setState(() {
        _rvcProgress = ((event['percent'] as num?)?.toDouble() ?? 0).clamp(0, 100).toDouble();
        _rvcMessage = event['message']?.toString() ?? _rvcMessage;
      });
    }, onError: (Object error) {
      if (mounted) setState(() => _rvcMessage = 'RVC progress unavailable: $error');
    });
    _refreshRvcModelPaths();
    _load();
  }

  @override
  void dispose() {
    _player.dispose();
    _stemProgressSubscription?.cancel();
    _rvcProgressSubscription?.cancel();
    if (_midiPro.isInitialized) _midiPro.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final tracks = await _daw.tracks(widget.projectId);
      final notes = await _daw.midiNotes(widget.projectId);
      if (mounted) setState(() {
        _tracks = tracks;
        if (_stemSourceTrackId == null || !tracks.any((row) => row['id'] == _stemSourceTrackId)) {
          _stemSourceTrackId = tracks.isEmpty ? null : tracks.first['id']?.toString();
        }
        _notes..clear()..addAll(notes);
        _loading = false;
      });
      _loadWaveforms(tracks);
    } catch (error) {
      if (mounted) {
        setState(() => _loading = false);
        _message('Could not load tracks: $error');
      }
    }
  }

  Future<void> _loadWaveforms(List<Map<String, Object?>> tracks) async {
    for (final track in tracks) {
      final id = track['id']?.toString() ?? '';
      if (id.isEmpty || _waveforms.containsKey(id)) continue;
      try {
        final file = await _daw.waveformPreview(id);
        if (file != null && mounted) setState(() => _waveforms[id] = file.path);
      } catch (_) {
        // Waveform thumbnails are optional; they must not block track editing.
      }
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _quoteFfmpeg(String value) => "'${value.replaceAll("'", "'\\''")}'";

  Future<void> _separateStems() async {
    if (_stemBusy) return;
    final matches = _tracks.where((row) => row['id']?.toString() == _stemSourceTrackId);
    final source = matches.isEmpty ? null : matches.first;
    if (source == null) {
      _message('Add an audio track and select it before stem separation.');
      return;
    }
    final sourcePath = source['file_path']?.toString() ?? '';
    if (sourcePath.isEmpty || !await File(sourcePath).exists()) {
      _message('The selected audio track file is missing.');
      return;
    }
    final runDirectory = Directory('${Directory.systemTemp.path}/ai_music_stems_${DateTime.now().microsecondsSinceEpoch}');
    setState(() { _stemBusy = true; _stemProgress = 0; _stemMessage = 'Checking the offline Demucs model...'; });
    try {
      final status = await _stemService.modelStatus();
      if (status['downloaded'] != true) {
        _message('Downloading the 55 MB Demucs model. It will be kept in Documents/MyFinance/AIModels.');
        await _stemService.downloadModel();
      }
      await runDirectory.create(recursive: true);
      final rawInput = File('${runDirectory.path}/input_48000_stereo.f32le');
      final decode = await FFmpegKit.execute(
        '-y -i ${_quoteFfmpeg(sourcePath)} -vn -ac 2 -ar 48000 -f f32le -acodec pcm_f32le ${_quoteFfmpeg(rawInput.path)}',
      );
      if (!ReturnCode.isSuccess(await decode.getReturnCode()) ||
          !await rawInput.exists() || await rawInput.length() == 0) {
        throw StateError('Could not decode the selected track for stem separation.');
      }
      final separated = await _stemService.separate(
        inputPath: rawInput.path,
        outputDirectory: runDirectory.path,
        sampleRate: 48000,
        channels: 2,
        selectedSources: const ['vocals', 'drums', 'bass', 'other'],
      );
      final rawPaths = separated['paths'];
      if (rawPaths is! Map) throw StateError('Demucs returned no stem file list.');
      const names = ['vocals', 'drums', 'bass', 'other'];
      for (final name in names) {
        final path = rawPaths[name]?.toString() ?? '';
        if (path.isEmpty || !await File(path).exists()) {
          throw FileSystemException('The $name stem was not created.', path);
        }
        final label = name[0].toUpperCase() + name.substring(1);
        await _daw.addAudioTrack(
          projectId: widget.projectId,
          sourcePath: path,
          displayName: '${source['display_name'] ?? 'Audio'} • $label',
        );
      }
      await _load();
      _message('Four AI stems were added to the DAW tracks. ${separated['computeInfo'] ?? ''}');
    } catch (error) {
      _message('Stem separation failed: $error');
    } finally {
      try { if (await runDirectory.exists()) await runDirectory.delete(recursive: true); } catch (_) {}
      if (mounted) setState(() { _stemBusy = false; _stemProgress = 0; });
    }
  }

  Future<void> _cancelStemSeparation() async {
    try {
      await _stemService.cancel();
      if (mounted) _message('Stem separation cancellation requested.');
    } catch (error) {
      _message('Could not cancel stem separation: $error');
    }
  }

  Directory get _rvcModelDirectory =>
      Directory('/storage/emulated/0/Documents/MyFinance/AIModels/RVC');

  Future<void> _refreshRvcModelPaths() async {
    final directory = _rvcModelDirectory;
    if (!await directory.exists()) return;
    const names = ['synthesizer', 'hubert', 'rmvpe'];
    final found = <String, String>{};
    for (final name in names) {
      final file = File('${directory.path}/$name.onnx');
      if (await file.exists() && await file.length() > 0) found[name] = file.path;
    }
    if (mounted) setState(() {
      _rvcModelPaths..clear()..addAll(found);
      _rvcModelsReady = false;
    });
  }

  Future<void> _importRvcModel(String slot) async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: const ['onnx'], withData: false,
      );
      if (picked == null || picked.files.single.path == null) return;
      final source = File(picked.files.single.path!);
      final size = await source.length();
      if (size <= 0 || size > 2 * 1024 * 1024 * 1024) {
        throw StateError('Each RVC ONNX model must be non-empty and smaller than 2 GB.');
      }
      final directory = _rvcModelDirectory;
      await directory.create(recursive: true);
      final target = File('${directory.path}/$slot.onnx');
      if (source.absolute.path == target.absolute.path) {
        if (mounted) setState(() { _rvcModelPaths[slot] = target.path; _rvcModelsReady = false; });
        return;
      }
      if (await target.exists()) {
        final backup = File('${target.path}.previous.${DateTime.now().microsecondsSinceEpoch}');
        await target.rename(backup.path);
      }
      await source.copy(target.path);
      if (mounted) setState(() {
        _rvcModelPaths[slot] = target.path;
        _rvcModelsReady = false;
        _rvcMessage = '$slot ONNX model imported and stored outside the APK.';
      });
    } catch (error) {
      _message('RVC model import failed: $error');
    }
  }

  Future<void> _loadRvcModels() async {
    if (_rvcBusy) return;
    final synth = _rvcModelPaths['synthesizer'];
    final hubert = _rvcModelPaths['hubert'];
    final rmvpe = _rvcModelPaths['rmvpe'];
    if (synth == null || hubert == null || rmvpe == null) {
      _message('Import all three RVC ONNX files first: synthesizer, HuBERT and RMVPE.');
      return;
    }
    setState(() { _rvcBusy = true; _rvcProgress = 0; _rvcMessage = 'Loading RVC model sessions...'; });
    try {
      final result = await _rvcService.loadModels(
        synthesizerPath: synth, hubertPath: hubert, rmvpePath: rmvpe,
      );
      if (mounted) setState(() {
        _rvcModelsReady = result['loaded'] == true;
        _rvcMessage = _rvcModelsReady
            ? 'RVC model loaded • ${result['sampleRate']} Hz • ${result['usesPitch'] == true ? 'F0 enabled' : 'F0 disabled'}'
            : 'RVC model did not load.';
      });
    } catch (error) {
      _message('RVC model load failed: $error');
    } finally {
      if (mounted) setState(() => _rvcBusy = false);
    }
  }

  Future<void> _convertRvcVoice() async {
    if (_rvcBusy) return;
    if (!_rvcConsentGranted) {
      _message('Confirm that you have permission to use this voice model first.');
      return;
    }
    if (!_rvcModelsReady) {
      _message('Load the RVC ONNX model pack first.');
      return;
    }
    final matches = _tracks.where((row) => row['id']?.toString() == _stemSourceTrackId);
    final source = matches.isEmpty ? null : matches.first;
    if (source == null) {
      _message('Select a vocal or audio track for RVC conversion.');
      return;
    }
    final sourcePath = source['file_path']?.toString() ?? '';
    if (sourcePath.isEmpty || !await File(sourcePath).exists()) {
      _message('The selected RVC source audio file is missing.');
      return;
    }
    final runDirectory = Directory('${Directory.systemTemp.path}/ai_music_rvc_${DateTime.now().microsecondsSinceEpoch}');
    setState(() { _rvcBusy = true; _rvcProgress = 0; _rvcMessage = 'Preparing 16 kHz vocal audio...'; });
    try {
      await runDirectory.create(recursive: true);
      final rawInput = File('${runDirectory.path}/input_16k_mono.f32le');
      final decode = await FFmpegKit.execute(
        '-y -i ${_quoteFfmpeg(sourcePath)} -vn -ac 1 -ar 16000 -f f32le -acodec pcm_f32le ${_quoteFfmpeg(rawInput.path)}',
      );
      if (!ReturnCode.isSuccess(await decode.getReturnCode()) ||
          !await rawInput.exists() || await rawInput.length() == 0) {
        throw StateError('Could not decode the selected track for RVC conversion.');
      }
      final output = File('${runDirectory.path}/rvc_converted_voice.wav');
      final converted = await _rvcService.convert(inputPath: rawInput.path, outputPath: output.path);
      if (!await output.exists() || await output.length() <= 44) {
        throw StateError('RVC engine did not create a converted audio file.');
      }
      await _daw.addAudioTrack(
        projectId: widget.projectId,
        sourcePath: output.path,
        displayName: '${source['display_name'] ?? 'Vocal'} • RVC voice',
      );
      await _load();
      _message('RVC voice conversion completed offline. ${converted['durationMs'] ?? ''} ms');
    } catch (error) {
      _message('RVC voice conversion failed: $error');
    } finally {
      try { if (await runDirectory.exists()) await runDirectory.delete(recursive: true); } catch (_) {}
      if (mounted) setState(() { _rvcBusy = false; _rvcProgress = 0; _rvcModelsReady = false; });
    }
  }

  Future<void> _cancelRvcConversion() async {
    try {
      await _rvcService.cancel();
      if (mounted) _message('RVC conversion cancellation requested.');
    } catch (error) {
      _message('Could not cancel RVC conversion: $error');
    }
  }

  Future<void> _addTrack() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio, allowMultiple: true, withData: false,
    );
    if (!mounted || result == null) return;
    for (final file in result.files) {
      final path = file.path;
      if (path == null || path.isEmpty) continue;
      try {
        await _daw.addAudioTrack(
          projectId: widget.projectId,
          sourcePath: path,
          displayName: file.name,
        );
      } catch (error) {
        _message('${file.name}: $error');
      }
    }
    await _load();
  }

  Future<void> _toggle(int index, String key) async {
    final row = _tracks[index];
    final next = row[key] == 1 ? 0 : 1;
    await _daw.updateTrack(row['id'].toString(), {key: next});
    await _load();
  }

  Future<void> _effects(int index) async {
    final row = _tracks[index];
    final raw = row['effects_json']?.toString() ?? '{}';
    final values = <String, dynamic>{};
    try {
      final match = RegExp(r'"(highpass|lowpass|delay|reverb)"\s*:\s*(\d+)|"compressor"\s*:\s*(true|false)')
          .allMatches(raw);
      for (final item in match) {
        if (item.group(1) != null) values[item.group(1)!] = int.parse(item.group(2)!);
        if (item.group(3) != null) values['compressor'] = item.group(3) == 'true';
      }
    } catch (_) {}
    final high = TextEditingController(text: '${values['highpass'] ?? 0}');
    final low = TextEditingController(text: '${values['lowpass'] ?? 0}');
    final delay = TextEditingController(text: '${values['delay'] ?? 0}');
    final reverb = TextEditingController(text: '${values['reverb'] ?? 0}');
    var compressor = values['compressor'] == true;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${appText(context, 'Effects', 'اثرات')} • ${row['display_name']}'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: high, keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: appText(context, 'High-pass Hz (0 = off)', 'ہائی پاس Hz (0 = بند)'))),
            TextField(controller: low, keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: appText(context, 'Low-pass Hz (0 = off)', 'لو پاس Hz (0 = بند)'))),
            TextField(controller: delay, keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: appText(context, 'Delay milliseconds (0 = off)', 'تاخیر ملی سیکنڈ (0 = بند)'))),
            TextField(controller: reverb, keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: appText(context, 'Reverb amount 0–100', 'ریورب کی مقدار 0–100'))),
            SwitchListTile(
              contentPadding: EdgeInsets.zero, value: compressor,
              title: Text(appText(context, 'Compressor', 'کمپریسر')),
              onChanged: (value) => setDialogState(() => compressor=value),
            ),
            Text(appText(context, 'Effects are rendered destructively into the exported mix; source tracks remain unchanged.', 'اثرات برآمد شدہ مکس میں شامل کیے جائیں گے؛ اصل ٹریکس تبدیل نہیں ہوں گے۔'),
              style: const TextStyle(fontSize: 12)),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Apply', 'لاگو کریں'))),
          ],
        ),
      ),
    );
    if (save == true) {
      int number(TextEditingController c, int max) =>
          (int.tryParse(c.text) ?? 0).clamp(0, max);
      final automation = await _daw.volumeAutomation(row['id'].toString());
      await _daw.updateTrack(row['id'].toString(), {
        'effects_json': jsonEncode({
          'highpass': number(high, 20000),
          'lowpass': number(low, 20000),
          'delay': number(delay, 2000),
          'reverb': number(reverb, 100),
          'compressor': compressor,
          if (automation.isNotEmpty) 'volumeAutomation': automation,
        }),
      });
      await _load();
      _message('Track effects saved.');
    }
    high.dispose(); low.dispose(); delay.dispose(); reverb.dispose();
  }

  Future<void> _automation(int index) async {
    final row = _tracks[index];
    final trackId = row['id'].toString();
    final existing = await _daw.volumeAutomation(trackId);
    final controller = TextEditingController(
      text: existing.isEmpty
          ? '0,1.0\\n10,1.0'
          : existing.map((point) => '${point['time']},${point['gain']}').join('\\n'),
    );
    final save = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text('${appText(context, 'Volume automation', 'آواز کی خودکار ترتیب')} • ${row['display_name']}'),
      content: SizedBox(width: 360, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(appText(context, 'One time,gain pair per line. Gain: 0 = silent, 1 = normal, 2 = double. The first point must start at 0 seconds.', 'ہر سطر میں ایک وقت اور گین کی جوڑی درج کریں۔ گین: 0 = خاموش، 1 = معمول، 2 = دوگنا۔ پہلا نقطہ 0 سیکنڈ سے شروع ہونا چاہیے۔')),
        const SizedBox(height: 10),
        TextField(controller: controller, minLines: 3, maxLines: 8,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: false),
          decoration: InputDecoration(border: OutlineInputBorder(), hintText: appText(context, 'Enter time,gain pairs', 'وقت اور گین کی جوڑیاں درج کریں'))),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Save automation', 'خودکار ترتیب محفوظ کریں'))),
      ],
    ));
    if (save == true) {
      try {
        final points = <Map<String, double>>[];
        for (final line in controller.text.split(RegExp(r'\\r?\\n'))) {
          if (line.trim().isEmpty) continue;
          final pair = line.split(',');
          if (pair.length != 2) throw const FormatException('Use time,gain on each line.');
          final time = double.tryParse(pair[0].trim());
          final gain = double.tryParse(pair[1].trim());
          if (time == null || gain == null) throw const FormatException('Time and gain must be numbers.');
          points.add({'time': time, 'gain': gain});
        }
        await _daw.setVolumeAutomation(trackId, points);
        await _load();
        _message('Volume automation saved and will be rendered in the WAV mix.');
      } catch (error) {
        _message('Automation was not saved: $error');
      }
    }
    controller.dispose();
  }

  Future<void> _trimTrack(int index) async {
    final row = _tracks[index];
    final start = TextEditingController(text: '${row['trim_start_ms'] ?? 0}');
    final end = TextEditingController(text: '${row['trim_end_ms'] ?? 0}');
    final save = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text('${appText(context, 'Trim', 'تراشیں')} • ${row['display_name']}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: start, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: appText(context, 'Start (milliseconds)', 'آغاز (ملی سیکنڈ)'))),
        TextField(controller: end, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: appText(context, 'End (milliseconds, 0 = full tail)', 'اختتام (ملی سیکنڈ، 0 = مکمل باقی حصہ)'))),
        const SizedBox(height: 8),
        Text(appText(context, 'Non-destructive: original audio remains unchanged.', 'اصل آڈیو تبدیل نہیں ہوگی۔'), style: TextStyle(fontSize: 12)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Save trim', 'تراش محفوظ کریں'))),
      ],
    ));
    if (save == true) {
      try {
        await _daw.setTrackTrim(id: row['id'].toString(),
          startMs: int.tryParse(start.text) ?? 0, endMs: int.tryParse(end.text) ?? 0);
        await _load();
        _message('Trim range saved for mixdown.');
      } catch (error) { _message('Trim failed: $error'); }
    }
    start.dispose(); end.dispose();
  }

  Future<void> _splitTrack(int index) async {
    final row = _tracks[index];
    final controller = TextEditingController(text: '30000');
    final split = await showDialog<int>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text('${appText(context, 'Split', 'تقسیم کریں')} • ${row['display_name']}'),
      content: TextField(controller: controller, keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: appText(context, 'Split position (milliseconds)', 'تقسیم کی جگہ (ملی سیکنڈ)'))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, int.tryParse(controller.text)),
          child: Text(appText(context, 'Split track', 'ٹریک تقسیم کریں'))),
      ],
    ));
    controller.dispose();
    if (split == null) return;
    try {
      await _daw.splitTrack(id: row['id'].toString(), splitAtMs: split);
      await _load();
      _message('Track split into two editable WAV tracks.');
    } catch (error) { _message('Split failed: $error'); }
  }

  Future<void> _moveTrack(int index, int direction) async {
    final row = _tracks[index];
    await _daw.moveTrack(widget.projectId, row['id'].toString(), direction);
    await _load();
  }

  Future<void> _regenerateSection() async {
    final title = TextEditingController(text: 'Chorus');
    final lyrics = TextEditingController();
    final direction = TextEditingController(text: 'Keep the same genre and mood; create a fresh melodic take.');
    var duration = 30;
    final request = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(appText(context, 'Generate replacement section', 'متبادل حصہ تیار کریں')),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, decoration: InputDecoration(labelText: appText(context, 'Section name', 'حصے کا نام'))),
          TextField(controller: lyrics, minLines: 3, maxLines: 6,
            decoration: InputDecoration(labelText: appText(context, 'Section lyrics (required for vocal projects)', 'حصے کے بول (آواز والے پروجیکٹس کے لیے ضروری)'))),
          TextField(controller: direction, minLines: 2, maxLines: 4,
            decoration: InputDecoration(labelText: appText(context, 'Musical direction', 'موسیقی کی سمت'))),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text(appText(context, 'Clip duration', 'کلپ کا دورانیہ'))),
            DropdownButton<int>(value: duration,
              items: [15, 20, 30, 45, 60, 90, 120].map((v) => DropdownMenuItem(value: v, child: Text('${v}s'))).toList(),
              onChanged: (value) => setDialogState(() => duration = value ?? 30)),
          ]),
          Text(appText(context, 'A new editable clip is added to the timeline. Your original master and existing tracks stay untouched.', 'ٹائم لائن میں ایک نیا قابلِ ترمیم کلپ شامل ہوگا۔ اصل ماسٹر اور موجودہ ٹریکس تبدیل نہیں ہوں گے۔'),
            style: TextStyle(fontSize: 12)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Generate clip', 'کلپ تیار کریں'))),
        ],
      ),
    ));
    if (request != true) {
      title.dispose(); lyrics.dispose(); direction.dispose();
      return;
    }
    setState(() => _regeneratingSection = true);
    try {
      final result = await _musicService.regenerateSectionClip(
        projectId: widget.projectId,
        sectionTitle: title.text,
        lyrics: lyrics.text,
        direction: direction.text,
        durationSeconds: duration,
      );
      await _load();
      _message('New section take added to the timeline: ${result['sectionTitle']}');
    } catch (error) {
      _message('Section generation failed: $error');
    } finally {
      title.dispose(); lyrics.dispose(); direction.dispose();
      if (mounted) setState(() => _regeneratingSection = false);
    }
  }

  Future<void> _cancelSectionGeneration() async {
    try {
      await _musicService.cancelGeneration();
      _message('Section generation cancellation requested.');
    } catch (error) {
      _message('Could not cancel section generation: $error');
    }
  }

  Future<void> _exportMix() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final file = await _daw.mixdown(widget.projectId);
      if (!mounted) return;
      _message('Mix exported as WAV: ${file.path}');
      await OpenFilex.open(file.path);
    } catch (error) {
      _message('Mix export failed: $error');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<bool> _prepareSoundfont() async {
    if (_soundfontBusy) return false;
    setState(() { _soundfontBusy = true; _soundfontDownloadProgress = 0; });
    try {
      final soundfont = await _soundfontManager.ensureGeneralUser(
        onProgress: (received, total) {
          if (mounted && total > 0) {
            setState(() => _soundfontDownloadProgress = received / total);
          }
        },
      );
      if (!_midiPro.isInitialized) {
        await _midiPro.init(sampleRate: 44100, bufferSize: 128, polyphony: 48);
      }
      if (_soundfontId == null) {
        _soundfontId = await _midiPro.loadSoundfontFile(filePath: soundfont.path);
        final allPresets = await _midiPro.getPresets(_soundfontId!);
        _midiPresets = allPresets
            .where((preset) => preset.bank == 0)
            .toList(growable: false);
        // GeneralUser GS percussion kits are stored in SF2 bank 128 and are
        // addressed on MIDI channel 10 (zero-based channel 9).
        _midiDrumKits = allPresets
            .where((preset) => preset.bank == 128)
            .toList(growable: false);
        await _midiPro.setReverb(enabled: true, roomSize: 0.45, damping: 0.35, width: 0.8, level: 0.55);
        await _midiPro.setChorus(enabled: true, voiceCount: 3, level: 1.4, speed: 0.3, depth: 7);
      }
      if (mounted) setState(() {});
      _message('General MIDI SoundFont ready • ${_midiPresets.length} instruments • ${_midiDrumKits.length} drum kits');
      return true;
    } catch (error) {
      _message('SoundFont could not be prepared: $error');
      return false;
    } finally {
      if (mounted) setState(() => _soundfontBusy = false);
    }
  }

  int get _activeMidiProgram => _midiPercussionMode ? _midiDrumKit : _midiInstrument;
  int get _activeMidiChannel => _midiPercussionMode ? 9 : 0;
  int get _activeMidiBank => _midiPercussionMode ? 128 : 0;

  Future<void> _previewMidi() async {
    try {
      if (_soundfontId == null && !await _prepareSoundfont()) return;
      final midiFile = await _daw.exportMidi(
        notes: _notes,
        tempoBpm: _tempo,
        instrumentProgram: _activeMidiProgram,
        midiChannel: _activeMidiChannel,
        bank: _activeMidiBank,
      );
      try {
        await _player.stop();
        await _midiPro.loadMidiFile(filePath: midiFile.path, sfId: _soundfontId!);
        await _midiPro.playMidi();
      } finally {
        try { if (await midiFile.exists()) await midiFile.delete(); } catch (_) {}
      }
    } catch (error) {
      _message('SoundFont MIDI preview failed: $error');
    }
  }

  Future<void> _exportMidi() async {
    try {
      final file = await _daw.exportMidi(
        notes: _notes,
        tempoBpm: _tempo,
        instrumentProgram: _activeMidiProgram,
        midiChannel: _activeMidiChannel,
        bank: _activeMidiBank,
      );
      if (!mounted) return;
      _message('MIDI file exported: ${file.path}');
      await OpenFilex.open(file.path);
    } catch (error) {
      _message('MIDI export failed: $error');
    }
  }

  Future<void> _addMidiNote() async {
    setState(() {
      _notes.add({
        'pitch': _midiPitch,
        'start': _midiStart,
        'length': _midiLength,
        'velocity': 90,
      });
    });
    await _daw.saveMidiNotes(widget.projectId, _notes);
  }

  Widget _trackCard(Map<String, Object?> row, int index) {
    final gain = (row['gain'] as num?)?.toDouble() ?? 1;
    final pan = (row['pan'] as num?)?.toDouble() ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(child: Text('${index + 1}')),
            const SizedBox(width: 10),
            Expanded(child: Text(row['display_name']?.toString() ?? appText(context, 'Audio track', 'آڈیو ٹریک'),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800))),
            IconButton(tooltip: appText(context, 'Preview track', 'Preview track'), onPressed: () async {
              await _player.stop();
              await _player.play(DeviceFileSource(row['file_path'].toString()));
            }, icon: const Icon(Icons.play_arrow_rounded)),
            PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'effects') await _effects(index);
                if (value == 'automation') await _automation(index);
                if (value == 'trim') await _trimTrack(index);
                if (value == 'split') await _splitTrack(index);
                if (value == 'up') await _moveTrack(index, -1);
                if (value == 'down') await _moveTrack(index, 1);
                if (value == 'delete') {
                  await _daw.removeTrack(row['id'].toString());
                  await _load();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'effects', child: Text('Track effects')),
                PopupMenuItem(value: 'automation', child: Text('Volume automation')),
                PopupMenuItem(value: 'trim', child: Text('Trim region')),
                PopupMenuItem(value: 'split', child: Text('Split at position')),
                PopupMenuItem(value: 'up', child: Text('Move up')),
                PopupMenuItem(value: 'down', child: Text('Move down')),
                PopupMenuItem(value: 'delete', child: Text('Remove track')),
              ],
            ),
          ]),
          Container(
            height: 52,
            width: double.infinity,
            margin: const EdgeInsets.only(top: 4, bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: _waveforms[row['id']?.toString()] != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.file(File(_waveforms[row['id']!.toString()]!),
                      fit: BoxFit.fill, gaplessPlayback: true),
                  )
                : const Center(child: Text('Waveform preview loading...', style: TextStyle(fontSize: 11))),
          ),
          Row(children: [
            Expanded(child: Text('Volume ${(gain * 100).round()}%',
              style: const TextStyle(fontSize: 12))),
            IconButton(tooltip: appText(context, 'Mute', 'Mute'), onPressed: () => _toggle(index, 'muted'),
              icon: Icon(Icons.volume_off, color: row['muted'] == 1 ? Theme.of(context).colorScheme.tertiary : null)),
            IconButton(tooltip: appText(context, 'Solo', 'Solo'), onPressed: () => _toggle(index, 'solo'),
              icon: Icon(Icons.headphones, color: row['solo'] == 1 ? Theme.of(context).colorScheme.primary : null)),
          ]),
          Slider(value: gain.clamp(0, 2).toDouble(), min: 0, max: 2,
            onChanged: (value) => setState(() => _tracks[index]['gain'] = value),
            onChangeEnd: (value) async {
              await _daw.updateTrack(row['id'].toString(), {'gain': value});
              await _load();
            }),
          Row(children: [
            const Text('L', style: TextStyle(fontSize: 11)),
            Expanded(child: Slider(value: pan.clamp(-1, 1).toDouble(), min: -1, max: 1,
              onChanged: (value) => setState(() => _tracks[index]['pan'] = value),
              onChangeEnd: (value) async {
                await _daw.updateTrack(row['id'].toString(), {'pan': value});
                await _load();
              })),
            const Text('R', style: TextStyle(fontSize: 11)),
          ]),
          Text('Offset: ${row['offset_ms'] ?? 0} ms',
            style: const TextStyle(fontSize: 11)),
          Slider(value: ((row['offset_ms'] as num?)?.toDouble() ?? 0).clamp(0, 10000).toDouble(),
            min: 0, max: 10000,
            onChanged: (value) => setState(() => _tracks[index]['offset_ms'] = value.round()),
            onChangeEnd: (value) async {
              await _daw.updateTrack(row['id'].toString(), {'offset_ms': value.round()});
              await _load();
            }),
        ]),
      ),
    );
  }

  Widget _midiEditor() => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('MIDI piano roll', style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        const Text('General MIDI SoundFont instruments and percussion kits. Reed Organ is a harmonium-like approximation; this SoundFont does not provide verified Tabla or Dholak presets.', style: TextStyle(fontSize: 11)),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(
          onPressed: _soundfontBusy ? null : _prepareSoundfont,
          icon: _soundfontBusy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.library_music_outlined),
          label: Text(_soundfontBusy
              ? 'Downloading SoundFont ${(_soundfontDownloadProgress * 100).round()}%'
              : _soundfontId == null ? 'Download / load full instrument library' : 'SoundFont loaded • ${_midiPresets.length} instruments'),
        )),
        Wrap(spacing: 8, runSpacing: 8, children: [
          DropdownButton<bool>(
            value: _midiPercussionMode,
            items: const [
              DropdownMenuItem(value: false, child: Text('Melodic instrument')),
              DropdownMenuItem(value: true, child: Text('Drum kit / percussion')),
            ],
            onChanged: (v) => setState(() {
              _midiPercussionMode = v ?? false;
              _midiPitch = _midiPercussionMode ? 36 : 60;
            }),
          ),
          DropdownButton<int>(value: _midiPitch,
            items: (_midiPercussionMode
                ? List.generate(48, (i) => 35 + i)
                : List.generate(25, (i) => 48 + i)).map((n) =>
              DropdownMenuItem(value: n, child: Text(_midiPercussionMode
                  ? switch (n) {
                      35 => '35 Acoustic Bass Drum',
                      36 => '36 Bass Drum 1',
                      38 => '38 Acoustic Snare',
                      40 => '40 Electric Snare',
                      42 => '42 Closed Hi-Hat',
                      46 => '46 Open Hi-Hat',
                      49 => '49 Crash Cymbal',
                      51 => '51 Ride Cymbal',
                      _ => 'Drum note $n',
                    }
                  : 'Note $n'))).toList(),
            onChanged: (v) => setState(() => _midiPitch = v ?? (_midiPercussionMode ? 36 : 60))),
          DropdownButton<int>(value: _midiStart,
            items: List.generate(16, (i) => i).map((n) =>
              DropdownMenuItem(value: n, child: Text('Beat $n'))).toList(),
            onChanged: (v) => setState(() => _midiStart = v ?? 0)),
          DropdownButton<int>(value: _midiLength,
            items: [1, 2, 3, 4, 6, 8].map((n) =>
              DropdownMenuItem(value: n, child: Text('$n beat'))).toList(),
            onChanged: (v) => setState(() => _midiLength = v ?? 1)),
          DropdownButton<int>(value: _tempo,
            items: [70, 80, 90, 100, 110, 120, 130, 140, 150, 160].map((n) =>
              DropdownMenuItem(value: n, child: Text('$n BPM'))).toList(),
            onChanged: (v) => setState(() => _tempo = v ?? 110)),
          if (_midiPercussionMode)
            DropdownButton<int>(
              value: _midiDrumKits.any((kit) => kit.program == _midiDrumKit)
                  ? _midiDrumKit : (_midiDrumKits.isEmpty ? 0 : _midiDrumKits.first.program),
              hint: const Text('Load SoundFont for drum kits'),
              items: _midiDrumKits.isEmpty
                  ? const [DropdownMenuItem(value: 0, child: Text('Standard drum kit'))]
                  : _midiDrumKits.map((kit) => DropdownMenuItem(
                      value: kit.program, child: Text(kit.name, overflow: TextOverflow.ellipsis),
                    )).toList(),
              onChanged: (v) => setState(() => _midiDrumKit = v ?? 0))
          else
            DropdownButton<int>(
              value: _midiPresets.any((preset) => preset.program == _midiInstrument)
                  ? _midiInstrument : 0,
              hint: const Text('Load SoundFont for instruments'),
              items: _midiPresets.isEmpty
                  ? List.generate(6, (i) => DropdownMenuItem(value: i, child: Text(const ['Piano','Bright Piano','Electric Piano','Honky-Tonk','Electric Piano 2','Harpsichord'][i])))
                  : _midiPresets.map((preset) => DropdownMenuItem(
                      value: preset.program,
                      child: Text(preset.program == 20 ? 'Reed Organ (harmonium-like)' : preset.name,
                        overflow: TextOverflow.ellipsis),
                    )).toList(),
              onChanged: (v) => setState(() => _midiInstrument = v ?? 0)),
        ]),
        FilledButton.icon(onPressed: _addMidiNote,
          icon: const Icon(Icons.add), label: const Text('Add note')),
        if (_notes.isEmpty) const Text('Choose pitch, beat and length, then add notes.'),
        ..._notes.asMap().entries.map((entry) => ListTile(
          dense: true,
          title: Text('Pitch ${entry.value['pitch']} • Beat ${entry.value['start']} • ${entry.value['length']} beat'),
          trailing: IconButton(icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              setState(() => _notes.removeAt(entry.key));
              await _daw.saveMidiNotes(widget.projectId, _notes);
            }),
        )),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _notes.isEmpty ? null : _previewMidi,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Play sample-based SoundFont preview'),
        )),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(
          onPressed: _notes.isEmpty ? null : _exportMidi,
          icon: const Icon(Icons.file_download_outlined),
          label: const Text('Export Standard MIDI (.mid)'),
        )),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(title: Text(widget.projectTitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16), children: [
            Row(children: [
              const Expanded(child: Text('Multitrack timeline',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
              FilledButton.icon(onPressed: _addTrack,
                icon: const Icon(Icons.add), label: const Text('Add track')),
            ]),
            const SizedBox(height: 4),
            const Text('Import audio, drag tracks to reorder, shape volume automation, then export a stereo WAV mix.',
              style: TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: _regeneratingSection ? _cancelSectionGeneration : _regenerateSection,
              icon: _regeneratingSection
                  ? const Icon(Icons.stop_circle_outlined)
                  : const Icon(Icons.auto_awesome_motion_rounded),
              label: Text(_regeneratingSection ? 'Cancel section generation' : 'Generate replacement section clip'),
            )),
            const SizedBox(height: 12),
            if (_tracks.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(20),
                child: Text('No tracks yet. Add vocals, drums, bass or instruments to begin.'))),
            if (_tracks.isNotEmpty)
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: true,
                itemCount: _tracks.length,
                onReorder: (oldIndex, newIndex) async {
                  await _daw.reorderTracks(widget.projectId, oldIndex, newIndex);
                  await _load();
                },
                itemBuilder: (context, index) => KeyedSubtree(
                  key: ValueKey(_tracks[index]['id']),
                  child: _trackCard(_tracks[index], index),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: _tracks.isEmpty || _exporting ? null : _exportMix,
              icon: _exporting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.library_music),
              label: Text(_exporting ? 'Mixing audio...' : 'Export full mix (WAV)'),
            )),
            const SizedBox(height: 20),
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('RVC voice conversion', style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                const Text('Import an authorized RVC ONNX voice pack to convert a vocal track offline. Files are stored in Documents/MyFinance/AIModels/RVC; each model is limited to 2 GB and is not bundled into the APK. This is inference, not on-device model training.', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton(onPressed: _rvcBusy ? null : () => _importRvcModel('synthesizer'), child: Text(_rvcModelPaths.containsKey('synthesizer') ? 'Replace Synth ONNX' : 'Import Synth ONNX')),
                  OutlinedButton(onPressed: _rvcBusy ? null : () => _importRvcModel('hubert'), child: Text(_rvcModelPaths.containsKey('hubert') ? 'Replace HuBERT' : 'Import HuBERT')),
                  OutlinedButton(onPressed: _rvcBusy ? null : () => _importRvcModel('rmvpe'), child: Text(_rvcModelPaths.containsKey('rmvpe') ? 'Replace RMVPE' : 'Import RMVPE')),
                ]),
                const SizedBox(height: 6),
                Text('Models imported: ${_rvcModelPaths.length}/3', style: const TextStyle(fontSize: 11)),
                SizedBox(width: double.infinity, child: OutlinedButton.icon(
                  onPressed: _rvcBusy || _rvcModelPaths.length != 3 ? null : _loadRvcModels,
                  icon: const Icon(Icons.memory_rounded),
                  label: Text(_rvcModelsReady ? 'RVC model loaded' : 'Load RVC model pack'),
                )),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _rvcConsentGranted,
                  onChanged: _rvcBusy ? null : (value) => setState(() => _rvcConsentGranted = value ?? false),
                  title: const Text('I own this voice or have explicit permission to use it', style: TextStyle(fontSize: 12)),
                ),
                if (_rvcBusy) LinearProgressIndicator(value: _rvcProgress > 0 ? _rvcProgress / 100 : null),
                Text(_rvcMessage, style: const TextStyle(fontSize: 11)),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: FilledButton.icon(
                  onPressed: _rvcBusy ? _cancelRvcConversion :
                      (_rvcModelsReady && _rvcConsentGranted && _tracks.isNotEmpty ? _convertRvcVoice : null),
                  icon: _rvcBusy ? const Icon(Icons.stop_circle_outlined) : const Icon(Icons.record_voice_over_rounded),
                  label: Text(_rvcBusy ? 'Cancel RVC conversion' : 'Convert selected vocal track'),
                )),
              ],
            ))),
            const SizedBox(height: 20),
            _midiEditor(),
            const SizedBox(height: 20),
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(appText(context, 'AI stem separation • Demucs v4.1', 'AI اسٹیم علیحدگی • Demucs v4.1'), style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text(appText(context, 'Separates a selected recording into real vocals, drums, bass and other stems entirely on this phone. First use downloads a verified 55 MB model; it stays in Documents/MyFinance/AIModels and is not bundled into the APK.', 'منتخب ریکارڈنگ کو اسی فون پر آواز، ڈرمز، باس اور دیگر حصوں میں الگ کرتا ہے۔ پہلی بار استعمال پر تصدیق شدہ 55 MB ماڈل ڈاؤن لوڈ ہوگا؛ یہ Documents/MyFinance/AIModels میں محفوظ رہے گا اور APK میں شامل نہیں ہوگا۔'), style: TextStyle(fontSize: 12)),
                const SizedBox(height: 10),
                DropdownButton<String>(
                  isExpanded: true,
                  value: _tracks.any((row) => row['id']?.toString() == _stemSourceTrackId)
                      ? _stemSourceTrackId : null,
                  hint: Text(appText(context, 'Select source audio track', 'اصل آڈیو ٹریک منتخب کریں')),
                  items: _tracks.map((row) => DropdownMenuItem<String>(
                    value: row['id']?.toString(),
                    child: Text(row['display_name']?.toString() ?? appText(context, 'Audio track', 'آڈیو ٹریک'), overflow: TextOverflow.ellipsis),
                  )).toList(),
                  onChanged: _stemBusy ? null : (value) => setState(() => _stemSourceTrackId = value),
                ),
                if (_stemBusy) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: _stemProgress > 0 ? _stemProgress / 100 : null),
                ],
                const SizedBox(height: 6),
                Text(_stemMessage, style: const TextStyle(fontSize: 11)),
                const SizedBox(height: 10),
                SizedBox(width: double.infinity, child: FilledButton.icon(
                  onPressed: _tracks.isEmpty ? null : (_stemBusy ? _cancelStemSeparation : _separateStems),
                  icon: _stemBusy ? const Icon(Icons.stop_circle_outlined) : const Icon(Icons.call_split_rounded),
                  label: Text(_stemBusy ? 'Cancel stem separation' : 'Separate vocals / drums / bass / other'),
                )),
              ],
            ))),
          ]),
  );
}
