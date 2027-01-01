import 'dart:io';

import 'package:flutter/material.dart' hide BottomSheet;
import 'package:image_picker/image_picker.dart';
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
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadOptions();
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
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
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

  Future<void> _saveArtwork() async {
    final image = _artworkImage;
    if (image == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, 'Select an artwork image first.', 'Select an artwork image first.'))),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final directory = await getApplicationDocumentsDirectory();
      final artworkDirectory = Directory(p.join(directory.path, 'catalog', 'artwork'));
      await artworkDirectory.create(recursive: true);
      final extension = p.extension(image.path).toLowerCase();
      final target = p.join(
        artworkDirectory.path,
        'artwork_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}',
      );
      final saved = await File(image.path).copy(target);
      final release = _selectedRelease;
      if (release != null) {
        await _catalog.updateRelease(
          id: release['id'].toString(),
          title: release['title']?.toString() ?? _title.text.trim(),
          releaseType: release['release_type']?.toString() ?? 'single',
          releaseDate: release['release_date']?.toString(),
          upc: release['upc']?.toString(),
          labelId: release['label_id']?.toString(),
          companyId: release['company_id']?.toString(),
          distributorId: release['distributor_id']?.toString(),
          notes: release['notes']?.toString(),
          artworkPath: saved.path,
          mainArtistId: release['main_artist_id']?.toString(),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(release == null
          ? 'Artwork saved on this device: ${saved.path}'
          : 'Artwork saved and linked to ${_title.text.trim()}')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save artwork: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
      body: _loading
        ? const SizedBox.shrink()
        : ListView(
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
                    else if (_source == 'reference')
                      OutlinedButton.icon(onPressed: () => _pickImage(reference: true), icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Choose Reference Image'))
                    else ...[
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
                          onPressed: null,
                          icon: const Icon(Icons.auto_awesome),
                          label: const Text('Generate Artwork'),
                        ),
                      ),
                      Text(
                        'AI image-generation service is not connected yet.',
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
              TextField(controller: _title, decoration: const InputDecoration(labelText: 'Release Title', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: _artist, decoration: const InputDecoration(labelText: 'Artist Name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: _additionalText, decoration: const InputDecoration(labelText: 'Additional Text (Optional)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              _choice('Text Placement', _placement, const ['Top', 'Center', 'Bottom', 'Custom'], (v) { if (v != null) setState(() => _placement = v); }),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (sheetContext) => SafeArea(child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      _choice('Font Style', 'Modern', const ['Modern', 'Classic', 'Bold', 'Serif', 'Sans Serif'], (_) {}),
                      const SizedBox(height: 10),
                      _choice('Text Size', 'Medium', const ['Small', 'Medium', 'Large', 'Extra Large'], (_) {}),
                      const SizedBox(height: 10),
                      _choice('Text Weight', 'Bold', const ['Regular', 'Medium', 'Bold'], (_) {}),
                      const SizedBox(height: 10),
                      _choice('Text Color', 'White', const ['White', 'Black', 'Gold', 'Custom'], (_) {}),
                    ]),
                  )),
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
                  child: _artworkImage == null
                    ? Container(
                        color: colors.surfaceContainerHighest,
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.image_outlined, size: 48, color: colors.onSurfaceVariant),
                          const SizedBox(height: 8),
                          Text('Artwork Preview', style: TextStyle(color: colors.onSurfaceVariant)),
                        ]),
                      )
                    : Image.file(File(_artworkImage!.path), fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 8),
              Text('Output: 3000 × 3000 px • PNG / JPG', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _saving ? null : _saveArtwork,
                icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Saving...' : 'Save Artwork'),
              ),
            ],
          ),
    );
  }
}
