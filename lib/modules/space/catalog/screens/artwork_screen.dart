import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide BottomSheet;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ArtworkScreen extends StatefulWidget {
  const ArtworkScreen({super.key});

  @override
  State<ArtworkScreen> createState() => _ArtworkScreenState();
}

class _ArtworkScreenState extends State<ArtworkScreen> {
  final _catalog = CatalogService();
  final _picker = ImagePicker();
  final _title = TextEditingController();
  final _artist = TextEditingController();
  final _additionalText = TextEditingController();
  final _prompt = TextEditingController();
  List<Map<String, Object?>> _releases = [];
  List<Map<String, Object?>> _creators = [];
  Map<String, Object?>? _selectedRelease;
  XFile? _artworkImage;
  XFile? _referenceImage;
  String _source = 'ai';
  String _artStyle = 'Photographic';
  String _mood = 'Cinematic';
  String _colors = 'Automatic';
  String _background = 'Automatic';
  String _effects = 'None';
  String _placement = 'Bottom';
  String _fontStyle = 'Modern';
  String _fontSize = 'Medium';
  String _fontWeight = 'Bold';
  String _fontColor = 'White';
  String _exportFormat = 'PNG';
  List<File> _savedArtworks = [];
  bool _saving = false;
  bool _generatingArtwork = false;
  double _generationProgress = 0;
  String _generationMessage = '';
  StreamSubscription<dynamic>? _aiProgressSubscription;
  static const MethodChannel _aiMusicMethods = MethodChannel('my_finance/ai_music');
  static const EventChannel _aiMusicEvents = EventChannel('my_finance/ai_music_events');

  @override
  void initState() {
    super.initState();
    _loadOptions();
    _loadGallery();
    _aiProgressSubscription = _aiMusicEvents.receiveBroadcastStream().listen((event) {
      if (!mounted || event is! Map || !_generatingArtwork) return;
      final stage = event['stage']?.toString() ?? '';
      if (!stage.startsWith('image_') && stage != 'complete') return;
      final percent = (event['percent'] as num?)?.toDouble() ?? 0;
      setState(() {
        _generationProgress = (percent / 100).clamp(0.0, 1.0);
        _generationMessage = event['message']?.toString() ?? 'Generating artwork on this phone...';
      });
    }, onError: (_) {});
  }

  Future<void> _loadOptions() async {
    try {
      final values = await Future.wait([
        _catalog.releaseCatalog(),
        _catalog.artists(),
      ]);
      if (!mounted) return;
      setState(() {
        _releases = values[0];
        _creators = values[1];
      });
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  Future<Directory> _artworkDirectory() async {
    final root = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(root.path, 'catalog', 'artwork'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<void> _loadGallery() async {
    try {
      final directory = await _artworkDirectory();
      final files = await directory.list().where((entity) => entity is File).cast<File>().toList();
      files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      if (mounted) setState(() => _savedArtworks = files);
    } catch (_) {}
  }

  Future<void> _deleteSavedArtwork(File file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Artwork?'),
        content: const Text('This artwork will be permanently deleted from your Artwork Gallery.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      if (await file.exists()) await file.delete();
      if (_artworkImage?.path == file.path && mounted) {
        setState(() => _artworkImage = null);
      }
      await _loadGallery();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Artwork deleted.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete artwork: $error')),
        );
      }
    }
  }

  Future<void> _selectSavedArtwork(File file) async {
    setState(() {
      _artworkImage = XFile(file.path);
      _source = 'upload';
    });
  }

  String? get _fontFamily => switch (_fontStyle) {
    'Serif' || 'Classic' => 'serif',
    'Sans Serif' || 'Modern' => 'sans-serif',
    'Bold' => 'sans-serif',
    _ => null,
  };

  Color get _selectedTextColor => switch (_fontColor) {
    'Black' => Colors.black,
    'Gold' => const Color(0xFFFFD166),
    'White' => Colors.white,
    _ => Colors.white,
  };

  Future<void> _exportArtwork() async {
    final source = _artworkImage;
    if (source == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose an artwork image first.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final bytes = await File(source.path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final sourceImage = frame.image;
      final side = sourceImage.width < sourceImage.height ? sourceImage.width : sourceImage.height;
      final srcRect = Rect.fromLTWH(
        (sourceImage.width - side) / 2,
        (sourceImage.height - side) / 2,
        side.toDouble(),
        side.toDouble(),
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const outputSize = 3000.0;
      canvas.drawImageRect(
        sourceImage,
        srcRect,
        const Rect.fromLTWH(0, 0, outputSize, outputSize),
        Paint()..filterQuality = FilterQuality.high,
      );

      final title = _title.text.trim();
      final artist = _artist.text.trim();
      final additional = _additionalText.text.trim();
      final textSpans = <InlineSpan>[];
      final baseSize = switch (_fontSize) {
        'Small' => 88.0,
        'Large' => 150.0,
        'Extra Large' => 185.0,
        _ => 120.0,
      };
      final weight = _fontWeight == 'Regular' ? FontWeight.w400
          : _fontWeight == 'Medium' ? FontWeight.w500 : FontWeight.w700;
      final common = TextStyle(
        fontFamily: _fontFamily,
        color: _selectedTextColor,
        fontWeight: weight,
        shadows: const [Shadow(color: Colors.black54, blurRadius: 18, offset: Offset(2, 3))],
      );
      if (title.isNotEmpty) {
        textSpans.add(TextSpan(text: title, style: common.copyWith(fontSize: baseSize)));
      }
      if (artist.isNotEmpty) {
        if (textSpans.isNotEmpty) textSpans.add(const TextSpan(text: '\n'));
        textSpans.add(TextSpan(text: artist, style: common.copyWith(fontSize: baseSize * .56, fontWeight: FontWeight.w500)));
      }
      if (additional.isNotEmpty) {
        if (textSpans.isNotEmpty) textSpans.add(const TextSpan(text: '\n'));
        textSpans.add(TextSpan(text: additional, style: common.copyWith(fontSize: baseSize * .38, fontWeight: FontWeight.w400)));
      }
      if (textSpans.isNotEmpty) {
        final painter = TextPainter(
          text: TextSpan(children: textSpans),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          maxLines: 5,
        )..layout(maxWidth: 2600);
        final y = switch (_placement) {
          'Top' => 220.0,
          'Center' => (outputSize - painter.height) / 2,
          'Custom' => outputSize - painter.height - 220,
          _ => outputSize - painter.height - 220,
        };
        painter.paint(canvas, Offset((outputSize - painter.width) / 2, y));
      }

      final picture = recorder.endRecording();
      final rendered = await picture.toImage(3000, 3000);
      final pngData = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (pngData == null) throw StateError('Could not render artwork.');
      final pngBytes = pngData.buffer.asUint8List();
      final directory = await _artworkDirectory();
      final extension = _exportFormat == 'JPG' ? 'jpg' : 'png';
      final target = p.join(directory.path, 'artwork_${DateTime.now().microsecondsSinceEpoch}.$extension');
      final outputBytes = extension == 'jpg'
          ? Uint8List.fromList(img.encodeJpg(img.decodeImage(pngBytes)!, quality: 95))
          : pngBytes;
      final saved = await File(target).writeAsBytes(outputBytes, flush: true);
      final exportPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Export Music Artwork',
        fileName: 'music_artwork.$extension',
        type: FileType.custom,
        allowedExtensions: [extension],
        bytes: outputBytes,
      );

      sourceImage.dispose();
      rendered.dispose();
      picture.dispose();
      codec.dispose();

      final release = _selectedRelease;
      if (release != null) {
        await _catalog.updateReleaseArtwork(
          id: release['id'].toString(),
          artworkPath: saved.path,
        );
      }
      await _loadGallery();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(exportPath == null
          ? 'Artwork saved in Artwork Gallery. Export cancelled.'
          : 'Artwork exported as $extension (3000 × 3000 px).')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _selectRelease(Map<String, Object?>? release) {
    setState(() {
      _selectedRelease = release;
      _title.text = release?['title']?.toString() ?? '';
      final creatorId = release?['main_artist_id']?.toString();
      final matches = _creators.where((item) => item['id']?.toString() == creatorId).toList();
    final creator = matches.isEmpty ? null : matches.first;
      _artist.text = creator?['display_name']?.toString() ?? '';
    });
  }

  Future<void> _generateArtwork() async {
    final userPrompt = _prompt.text.trim();
    if (userPrompt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Describe the artwork you want first.')),
      );
      return;
    }
    final humanSubjectPattern = RegExp(
      r'\\b(girl|girls|woman|women|lady|female|boy|boys|man|men|male|person|people|human|portrait|face|larki|larkiyan|aurat|khatoon|mard|insan|chehra)\\b',
      caseSensitive: false,
    );
    final requestsHumanSubject = humanSubjectPattern.hasMatch(userPrompt);
    final photographicGuidance = _artStyle == 'Photographic'
        ? [
            'Photorealistic live-action photograph, not a drawing or digital illustration.',
            if (requestsHumanSubject)
              'Depict the requested human subject as a real photographed person with natural facial anatomy, realistic eyes, lifelike skin texture, believable hair strands, natural body proportions and authentic camera lighting.',
            'Natural photographic detail, realistic materials, physically plausible lighting, accurate perspective and coherent composition.',
            'Avoid cartoon, anime, comic, painting, 3D render, plastic skin, exaggerated facial features and artificial-looking eyes.',
          ]
        : <String>[];
    final prompt = [
      'Primary subject and action: $userPrompt.',
      'The user description is the highest priority; depict the requested subject clearly and literally.',
      'Square music artwork composition.',
      'Art direction: $_artStyle.',
      ...photographicGuidance,
      'Mood: $_mood.',
      'Color palette: $_colors.',
      'Background: $_background.',
      if (_effects != 'None') 'Visual effect: $_effects.',
      'Create a clean, polished composition. Do not add text, letters, logos, borders or watermarks.',
    ].join(' ');
    setState(() {
      _generatingArtwork = true;
      _generationProgress = 0;
      _generationMessage = 'Checking phone memory and artwork model...';
    });
    try {
      final response = await _aiMusicMethods.invokeMapMethod<String, dynamic>(
        'generateArtwork',
        {
          'prompt': prompt,
          if (_referenceImage != null) 'referenceImagePath': _referenceImage!.path,
        },
      );
      final bytes = response?['pngBytes'];
      if (bytes is! Uint8List || bytes.isEmpty) {
        throw StateError('The on-device image model returned no image data.');
      }
      final directory = await _artworkDirectory();
      final target = File(p.join(
        directory.path,
        'ai_artwork_${DateTime.now().microsecondsSinceEpoch}.png',
      ));
      await target.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      setState(() {
        _artworkImage = XFile(target.path);
      });
      await _loadGallery();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('AI artwork generated and saved in Artwork Gallery.')),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? 'On-device artwork generation failed.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Artwork generation failed: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _generatingArtwork = false;
          _generationProgress = 0;
          _generationMessage = '';
        });
      }
    }
  }

  Future<void> _pickImage({required bool reference}) async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 100);
    if (file == null || !mounted) return;
    setState(() {
      if (reference) {
        _referenceImage = file;
      } else {
        _artworkImage = file;
        _source = 'upload';
      }
    });
  }

  Widget _previewText(double width, String title, String artist, String additional) {
    final size = switch (_fontSize) {
      'Small' => width * .035,
      'Large' => width * .065,
      'Extra Large' => width * .078,
      _ => width * .05,
    };
    final weight = _fontWeight == 'Regular' ? FontWeight.w400
        : _fontWeight == 'Medium' ? FontWeight.w500 : FontWeight.w700;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title.isNotEmpty) Text(title, textAlign: TextAlign.center, style: TextStyle(fontFamily: _fontFamily, color: _selectedTextColor, fontSize: size, fontWeight: weight, shadows: const [Shadow(color: Colors.black87, blurRadius: 8)])),
        if (artist.isNotEmpty) Text(artist, textAlign: TextAlign.center, style: TextStyle(fontFamily: _fontFamily, color: _selectedTextColor, fontSize: size * .56, fontWeight: FontWeight.w500, shadows: const [Shadow(color: Colors.black87, blurRadius: 8)])),
        if (additional.isNotEmpty) Text(additional, textAlign: TextAlign.center, style: TextStyle(fontFamily: _fontFamily, color: _selectedTextColor, fontSize: size * .38, shadows: const [Shadow(color: Colors.black87, blurRadius: 8)])),
      ],
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
  );

  Widget _choice(String label, String value, List<String> options, ValueChanged<String?> onChanged) =>
      DropdownButtonFormField<String>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: options.map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(),
        onChanged: onChanged,
      );

  @override
  void dispose() {
    _aiProgressSubscription?.cancel();
    _title.dispose();
    _artist.dispose();
    _additionalText.dispose();
    _prompt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SpaceAppBar(title: Text(appText(context, 'Create Artwork', 'Create Artwork'))),
      body: ListView(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 28),
            children: [
              _sectionTitle('Artwork Design'),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          avatar: const Icon(Icons.auto_awesome, size: 18),
                          label: const Text('Generate with AI'),
                          selected: _source == 'ai',
                          onSelected: (_) => setState(() => _source = 'ai'),
                        ),
                        ChoiceChip(
                          avatar: const Icon(Icons.image_outlined, size: 18),
                          label: const Text('Upload Image'),
                          selected: _source == 'upload',
                          onSelected: (_) => setState(() => _source = 'upload'),
                        ),
                        ChoiceChip(
                          avatar: const Icon(Icons.collections_outlined, size: 18),
                          label: const Text('Reference Image'),
                          selected: _source == 'reference',
                          onSelected: (_) => setState(() => _source = 'reference'),
                        ),
                      ],
                    ),
                    if (_source == 'upload')
                      OutlinedButton.icon(onPressed: () => _pickImage(reference: false), icon: const Icon(Icons.upload_file), label: const Text('Choose Image'))
                    else ...[
                      if (_source == 'reference')
                        OutlinedButton.icon(onPressed: () => _pickImage(reference: true), icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Choose Reference Image')),
                      TextField(
                        controller: _prompt,
                        minLines: 3,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: 'AI Prompt / Instructions',
                          hintText: 'Describe the artwork you want...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _generatingArtwork ? null : _generateArtwork,
                          icon: const Icon(Icons.auto_awesome),
                          label: Text(_generatingArtwork ? 'Generating on this phone...' : 'Generate Artwork'),
                        ),
                      ),
                      if (_generatingArtwork) ...[
                        LinearProgressIndicator(value: _generationProgress == 0 ? null : _generationProgress),
                        const SizedBox(height: 6),
                        Text(
                          _generationMessage.isEmpty ? 'Generating artwork locally. This may take a while on this phone.' : _generationMessage,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ] else
                        Text(
                          'Free on-device generation. The first use downloads the image model into the shared AIModels folder.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                        ),
                    ],
                    if (_referenceImage != null) ...[
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.image_search_outlined),
                        title: Text(p.basename(_referenceImage!.path), maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: IconButton(onPressed: () => setState(() => _referenceImage = null), icon: const Icon(Icons.close)),
                      ),
                    ],
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              _sectionTitle('Select Music Release (Optional)'),
              DropdownButtonFormField<String>(
                value: _selectedRelease?['id']?.toString(),
                isExpanded: true,
                decoration: const InputDecoration(
                  hintText: 'Select Release',
                  border: OutlineInputBorder(),
                ),
                items: _releases.map((release) => DropdownMenuItem(
                  value: release['id']?.toString(),
                  child: Text(release['title']?.toString() ?? '', overflow: TextOverflow.ellipsis),
                )).toList(),
                onChanged: (id) {
                  final matches = _releases.where((release) => release['id']?.toString() == id).toList();
                  _selectRelease(matches.isEmpty ? null : matches.first);
                },
              ),
              const SizedBox(height: 16),
              _sectionTitle('Text & Details'),
              TextField(controller: _title, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Release Title', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: _artist, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Artist Name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: _additionalText, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Additional Text (Optional)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              _choice('Text Placement', _placement, const ['Top', 'Center', 'Bottom', 'Custom'], (v) { if (v != null) setState(() => _placement = v); }),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (sheetContext) => StatefulBuilder(
                    builder: (context, updateSheet) => SafeArea(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          _choice('Font Style', _fontStyle, const ['Modern', 'Classic', 'Bold', 'Serif', 'Sans Serif'], (v) { if (v != null) { setState(() => _fontStyle = v); updateSheet(() {}); } }),
                          const SizedBox(height: 10),
                          _choice('Text Size', _fontSize, const ['Small', 'Medium', 'Large', 'Extra Large'], (v) { if (v != null) { setState(() => _fontSize = v); updateSheet(() {}); } }),
                          const SizedBox(height: 10),
                          _choice('Text Weight', _fontWeight, const ['Regular', 'Medium', 'Bold'], (v) { if (v != null) { setState(() => _fontWeight = v); updateSheet(() {}); } }),
                          const SizedBox(height: 10),
                          _choice('Text Color', _fontColor, const ['White', 'Black', 'Gold'], (v) { if (v != null) { setState(() => _fontColor = v); updateSheet(() {}); } }),
                        ]),
                      ),
                    ),
                  ),
                ),
                icon: const Icon(Icons.text_fields),
                label: const Text('Typography Settings'),
              ),
              const SizedBox(height: 16),
              _sectionTitle('Design Customization'),
              _choice('Art Style', _artStyle, const ['Photographic', 'Abstract', 'Illustrated', 'Surreal', 'Minimalist', 'Vintage', 'Cinematic'], (v) { if (v != null) setState(() => _artStyle = v); }),
              const SizedBox(height: 10),
              _choice('Theme / Mood', _mood, const ['Cinematic', 'Romantic', 'Sad', 'Energetic', 'Dark', 'Dreamy', 'Peaceful'], (v) { if (v != null) setState(() => _mood = v); }),
              const SizedBox(height: 10),
              _choice('Color Selection', _colors, const ['Automatic', 'Dark Cinematic', 'Warm', 'Cool', 'Pastel', 'Vibrant', 'Monochrome'], (v) { if (v != null) setState(() => _colors = v); }),
              const SizedBox(height: 10),
              _choice('Background', _background, const ['Automatic', 'Studio', 'Nature', 'City', 'Gradient', 'Custom'], (v) { if (v != null) setState(() => _background = v); }),
              const SizedBox(height: 10),
              _choice('Image Effects', _effects, const ['None', 'Film Grain', 'Glow', 'Blur', 'Vintage', 'Dramatic Lighting'], (v) { if (v != null) setState(() => _effects = v); }),
              const SizedBox(height: 16),
              _sectionTitle('Preview & Export'),
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final size = constraints.maxWidth;
                      final title = _title.text.trim();
                      final artist = _artist.text.trim();
                      final extra = _additionalText.text.trim();
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_artworkImage != null)
                            Image.file(File(_artworkImage!.path), fit: BoxFit.cover)
                          else
                            Container(
                              color: colors.surfaceContainerHighest,
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(Icons.image_outlined, size: 48, color: colors.onSurfaceVariant),
                                const SizedBox(height: 8),
                                Text('Artwork Preview', style: TextStyle(color: colors.onSurfaceVariant)),
                              ]),
                            ),
                          if (_artworkImage != null && (title.isNotEmpty || artist.isNotEmpty || extra.isNotEmpty))
                            Positioned(
                              left: 16,
                              right: 16,
                              top: _placement == 'Top' ? 18 : null,
                              bottom: _placement == 'Bottom' || _placement == 'Custom' ? 18 : null,
                              child: _placement == 'Center'
                                ? Center(child: _previewText(size, title, artist, extra))
                                : _previewText(size, title, artist, extra),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _choice('Export Format', _exportFormat, const ['PNG', 'JPG'], (v) { if (v != null) setState(() => _exportFormat = v); }),
              const SizedBox(height: 8),
              Text('Output: 3000 × 3000 px', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _saving ? null : _exportArtwork,
                icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_outlined),
                label: Text(_saving ? 'Exporting...' : 'Save Artwork & Export'),
              ),
              const SizedBox(height: 18),
              _sectionTitle('Artwork Gallery'),
              if (_savedArtworks.isEmpty)
                Text('Saved artworks will appear here.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant))
              else
                SizedBox(
                  height: 112,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _savedArtworks.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final file = _savedArtworks[index];
                      return SizedBox(
                        width: 112,
                        height: 112,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Material(
                              borderRadius: BorderRadius.circular(8),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => _selectSavedArtwork(file),
                                child: Image.file(
                                  file,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: colors.surfaceContainerHighest,
                                    child: const Icon(Icons.broken_image_outlined),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 4,
                              right: 4,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                                  padding: EdgeInsets.zero,
                                  tooltip: 'Delete artwork',
                                  onPressed: () => _deleteSavedArtwork(file),
                                  icon: const Icon(Icons.delete_outline, color: Colors.white, size: 18),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
    );
  }
}
