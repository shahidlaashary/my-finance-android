import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

typedef CatalogueFormSave = Future<void> Function(Map<String, Object?> values);
typedef CatalogueArtistCreate = Future<List<Map<String, Object?>>> Function(String name);

class CatalogueForms extends StatefulWidget {
  const CatalogueForms({
    super.key,
    required this.kind,
    required this.artists,
    required this.labels,
    required this.companies,
    required this.distributors,
    required this.releases,
    required this.onSave,
    this.initialValues = const {},
    this.isEditing = false,
    this.audioFiles = const [],
    this.onCreateArtist,
  });

  final String kind;
  final List<Map<String, Object?>> artists;
  final List<Map<String, Object?>> labels;
  final List<Map<String, Object?>> companies;
  final List<Map<String, Object?>> distributors;
  final List<Map<String, Object?>> releases;
  final List<Map<String, Object?>> audioFiles;
  final CatalogueFormSave onSave;
  final Map<String, Object?> initialValues;
  final bool isEditing;
  final CatalogueArtistCreate? onCreateArtist;

  @override
  State<CatalogueForms> createState() => _CatalogueFormsState();
}

class _CatalogueFormsState extends State<CatalogueForms> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _legal = TextEditingController();
  final _notes = TextEditingController();
  final _website = TextEditingController();
  final _contact = TextEditingController();
  final _date = TextEditingController();
  final _upc = TextEditingController();
  final _isrc = TextEditingController();
  final _iswc = TextEditingController();
  final _publisher = TextEditingController();
  final _assetType = TextEditingController(text: 'release_track');
  final _assetId = TextEditingController();
  final _payee = TextEditingController();
  final _periodStart = TextEditingController();
  final _periodEnd = TextEditingController();
  final _gross = TextEditingController();
  final _deductions = TextEditingController(text: '0');
  final _currency = TextEditingController(text: 'USD');
  final _paidAt = TextEditingController();
  final _reference = TextEditingController();
  final List<TextEditingController> _releaseTrackTitles = [TextEditingController()];
  final List<TextEditingController> _releaseTrackIsrcs = [TextEditingController()];
  final List<TextEditingController> _releaseTrackNumbers = [TextEditingController(text: '1')];
  final List<TextEditingController> _releaseTrackDiscNumbers = [TextEditingController(text: '1')];
  final List<TextEditingController> _releaseTrackDurations = [TextEditingController()];
  final List<String?> _releaseTrackMediaIds = [null];
  final List<String?> _releaseTrackIds = [null];
  final List<String?> _releaseTrackArtworkPaths = [null];
  final List<Map<String, Set<String>>> _releaseTrackCredits = [_emptyTrackCredits()];

  static Map<String, Set<String>> _emptyTrackCredits() => {
    'primary': <String>{}, 'featured': <String>{},
    'composer': <String>{}, 'lyricist': <String>{},
  };
  String _releaseType = 'single';
  String _partnerType = 'company';
  String _status = 'pending';
  String? _releaseId;
  String? _mediaFileId;
  String? _labelId;
  String? _companyId;
  String? _distributorId;
  String? _artworkPath;
  bool _clearArtwork = false;
  final Map<String, Set<String>> _credits = {
    'primary': {}, 'featured': {}, 'lyricist': {}, 'composer': {},
  };
  bool _saving = false;
  String? _activeCreateArtistRole;
  String? _activePickerRole;
  OverlayEntry? _creditPickerEntry;
  final Map<String, LayerLink> _creditFieldLinks = {};
  final Map<String, GlobalKey> _creditFieldKeys = {};
  final _creditSearchController = TextEditingController();
  final _createArtistController = TextEditingController();
  bool _creatingArtist = false;
  late List<Map<String, Object?>> _availableArtists;

  @override
  void initState() {
    super.initState();
    _availableArtists = List<Map<String, Object?>>.of(widget.artists);
    final v = widget.initialValues;
    _name.text = v['name']?.toString() ?? '';
    _legal.text = v['legal']?.toString() ?? '';
    _notes.text = v['notes']?.toString() ?? '';
    _website.text = v['website']?.toString() ?? '';
    _contact.text = v['contact']?.toString() ?? '';
    _date.text = v['date'] == null ? '' : (_parseDateValue(v['date'].toString()) == null ? '' : _displayDate(_parseDateValue(v['date'].toString())!));
    _upc.text = v['upc']?.toString() ?? '';
    _isrc.text = v['isrc']?.toString() ?? '';
    _iswc.text = v['iswc']?.toString() ?? '';
    _publisher.text = v['publisher']?.toString() ?? '';
    _assetType.text = v['assetType']?.toString() ?? 'release_track';
    _assetId.text = v['assetId']?.toString() ?? '';
    _payee.text = v['payee']?.toString() ?? '';
    _periodStart.text = v['periodStart'] == null ? '' : (_parseDateValue(v['periodStart'].toString()) == null ? '' : _displayDate(_parseDateValue(v['periodStart'].toString())!));
    _periodEnd.text = v['periodEnd'] == null ? '' : (_parseDateValue(v['periodEnd'].toString()) == null ? '' : _displayDate(_parseDateValue(v['periodEnd'].toString())!));
    _gross.text = v['gross']?.toString() ?? '';
    _deductions.text = v['deductions']?.toString() ?? '0';
    _currency.text = v['currency']?.toString() ?? 'USD';
    _paidAt.text = v['paidAt'] == null ? '' : (_parseDateValue(v['paidAt'].toString()) == null ? '' : _displayDate(_parseDateValue(v['paidAt'].toString())!));
    _reference.text = v['reference']?.toString() ?? '';
    _releaseType = v['releaseType']?.toString() ?? 'single';
    final initialTracks = v['tracks'];
    if (initialTracks is Iterable) {
      for (final item in initialTracks) {
        if (item is! Map) continue;
        final title = item['title']?.toString() ?? '';
        final isrc = item['isrc']?.toString() ?? '';
        if (_releaseTrackTitles.length == 1 && _releaseTrackTitles.first.text.isEmpty) {
          _releaseTrackTitles.first.text = title;
          _releaseTrackIsrcs.first.text = isrc;
          _releaseTrackNumbers.first.text = item['track_number']?.toString() ?? '1';
          _releaseTrackDiscNumbers.first.text = item['disc_number']?.toString() ?? '1';
          final durationMs = int.tryParse(item['duration_ms']?.toString() ?? '');
          _releaseTrackDurations.first.text = durationMs == null ? '' : (durationMs / 1000).toStringAsFixed(0);
          _releaseTrackMediaIds[0] = item['media_file_id']?.toString();
          _releaseTrackIds[0] = item['id']?.toString();
          _releaseTrackArtworkPaths[0] = item['artwork_path']?.toString();
          _releaseTrackCredits[0] = _parseTrackCredits(item['credits']);
        } else {
          _releaseTrackTitles.add(TextEditingController(text: title));
          _releaseTrackIsrcs.add(TextEditingController(text: isrc));
          _releaseTrackNumbers.add(TextEditingController(text: item['track_number']?.toString() ?? '1'));
          _releaseTrackDiscNumbers.add(TextEditingController(text: item['disc_number']?.toString() ?? '1'));
          final durationMs = int.tryParse(item['duration_ms']?.toString() ?? '');
          _releaseTrackDurations.add(TextEditingController(
            text: durationMs == null ? '' : (durationMs / 1000).toStringAsFixed(0)));
          _releaseTrackMediaIds.add(item['media_file_id']?.toString());
          _releaseTrackIds.add(item['id']?.toString());
          _releaseTrackArtworkPaths.add(item['artwork_path']?.toString());
          _releaseTrackCredits.add(_parseTrackCredits(item['credits']));
        }
      }
    }
    _partnerType = v['partnerType']?.toString() ?? 'company';
    _status = v['status']?.toString() ?? 'pending';
    _releaseId = v['releaseId']?.toString();
    _mediaFileId = v['mediaFileId']?.toString();
    _labelId = v['labelId']?.toString();
    _companyId = v['companyId']?.toString();
    _distributorId = v['distributorId']?.toString();
    _artworkPath = v['artworkPath']?.toString();
    final initialCredits = v['credits'];
    if (initialCredits is Map) {
      for (final entry in initialCredits.entries) {
        final role = entry.key.toString();
        final values = entry.value;
        if (_credits.containsKey(role) && values is Iterable) {
          _credits[role]!.addAll(values.map((value) => value.toString()));
        }
      }
    }
  }

  Map<String, Set<String>> _parseTrackCredits(Object? value) {
    final result = _emptyTrackCredits();
    if (value is Map) {
      for (final entry in value.entries) {
        final role = entry.key.toString();
        if (result.containsKey(role) && entry.value is Iterable) {
          result[role]!.addAll((entry.value as Iterable).map((item) => item.toString()));
        }
      }
    }
    return result;
  }

  @override
  void dispose() {
    for (final c in [_name,_legal,_notes,_website,_contact,_date,_upc,_isrc,
      _assetType,_assetId,_payee,_periodStart,_periodEnd,_gross,_deductions,
      _currency,_paidAt,_reference,_iswc,_publisher,_creditSearchController,_createArtistController, ..._releaseTrackTitles, ..._releaseTrackIsrcs,
      ..._releaseTrackNumbers, ..._releaseTrackDiscNumbers, ..._releaseTrackDurations]) { c.dispose(); }
    _closeCreditPicker();
    super.dispose();
  }


  DateTime? _parseDateValue(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text) ??
        (() {
          final parts = text.split('/');
          if (parts.length != 3) return null;
          final month = int.tryParse(parts[0]);
          final day = int.tryParse(parts[1]);
          final year = int.tryParse(parts[2]);
          if (month == null || day == null || year == null) return null;
          return DateTime.tryParse('${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}');
        })();
  }

  String _displayDate(DateTime date) =>
      '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}/${date.year.toString().padLeft(4, '0')}';

  String _storedDate(String value) {
    final date = _parseDateValue(value);
    if (date == null) return '';
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final now = DateTime.now();
    final initial = _parseDateValue(controller.text) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => controller.text = _displayDate(picked));
    }
  }

  Widget _dateField(TextEditingController controller, String label,
      {bool required = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      readOnly: true,
      onTap: () => _pickDate(controller),
      decoration: InputDecoration(
        labelText: label,
        hintText: 'MM/DD/YYYY',
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: 'Choose date',
          onPressed: () => _pickDate(controller),
          icon: const Icon(Icons.calendar_today_outlined),
        ),
      ),
      validator: (value) =>
          required && (value == null || value.trim().isEmpty) ? 'Required' : null,
    ),
  );

  Widget _compositionIswcField() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: _iswc,
      textCapitalization: TextCapitalization.characters,
      decoration: const InputDecoration(
        labelText: 'ISWC (optional)',
        hintText: 'T-XXX.XXX.XXX-X',
        border: OutlineInputBorder(),
      ),
      validator: (value) {
        final code = value?.trim().toUpperCase() ?? '';
        if (code.isEmpty) return null;
        final valid = RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X].hasMatch(code);
        return valid ? null : 'Use the format T-XXX.XXX.XXX-X';
      },
    ),
  );
  Widget _field(TextEditingController c, String label, {bool required = false,
    int lines = 1, TextInputType? keyboard}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c, maxLines: lines, keyboardType: keyboard,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );

  Widget _dropdown<T>(String label, T? value, List<DropdownMenuItem<T>> items,
      ValueChanged<T?> onChanged) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<T>(
      initialValue: value, isExpanded: true,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: items, onChanged: onChanged,
    ),
  );

  Future<void> _pickArtwork() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file != null && mounted) setState(() { _artworkPath = file.path; _clearArtwork = false; });
  }

  Widget _creditField(String role) {
    final selectedIds = _credits[role]!;
    final selectedNames = _availableArtists
        .where((artist) => selectedIds.contains(artist['id']?.toString()))
        .map((artist) => artist['display_name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
    final title = role[0].toUpperCase() + role.substring(1);

    final link = _creditFieldLinks.putIfAbsent(role, () => LayerLink());
    final fieldKey = _creditFieldKeys.putIfAbsent(role, () => GlobalKey());
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CompositedTransformTarget(
        link: link,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: fieldKey,
            borderRadius: BorderRadius.circular(4),
            onTap: () => _toggleCreditPicker(role),
            child: InputDecorator(
              isEmpty: selectedNames.isEmpty,
              decoration: InputDecoration(
                labelText: title,
                hintText: _availableArtists.isEmpty
                    ? 'No artists yet — select to create one'
                    : 'Select artists or create new',
                border: const OutlineInputBorder(),
                enabled: true,
                suffixIcon: const Icon(Icons.arrow_drop_down),
              ),
              child: Text(
                selectedNames.isEmpty ? 'None selected' : selectedNames.join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selectedNames.isEmpty
                      ? Theme.of(context).hintColor
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }


  Widget _inlineCreateArtistField(String role) => Padding(
    padding: const EdgeInsets.only(top: 0, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _createArtistController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'New artist name',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _creatingArtist || widget.onCreateArtist == null
              ? null
              : () async {
                  final name = _createArtistController.text.trim();
                  if (name.isEmpty) return;
                  setState(() => _creatingArtist = true);
                  try {
                    final updated = await widget.onCreateArtist!(name);
                    if (!mounted) return;
                    final created = updated.firstWhere(
                      (artist) => (artist['display_name']?.toString().toLowerCase() ?? '') == name.toLowerCase(),
                    );
                    setState(() {
                      _availableArtists = List<Map<String, Object?>>.of(updated);
                      _credits[role]!.add(created['id'].toString());
                      _createArtistController.clear();
                      _activeCreateArtistRole = null;
                      _creatingArtist = false;
                    });
                  } catch (error) {
                    if (!mounted) return;
                    setState(() => _creatingArtist = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Could not create artist: $error')),
                    );
                  }
                },
          child: _creatingArtist
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Add'),
        ),
      ],
    ),
  );

  void _toggleCreditPicker(String role) {
    if (_activePickerRole == role) {
      _closeCreditPicker();
      setState(() {
        _activePickerRole = null;
        _activeCreateArtistRole = null;
        _creditSearchController.clear();
        _createArtistController.clear();
      });
      return;
    }
    _closeCreditPicker();
    setState(() {
      _activePickerRole = role;
      _activeCreateArtistRole = null;
      _creditSearchController.clear();
      _createArtistController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _showCreditPicker(role));
  }

  void _closeCreditPicker() {
    _creditPickerEntry?.remove();
    _creditPickerEntry?.dispose();
    _creditPickerEntry = null;
  }

  void _showCreditPicker(String role) {
    if (!mounted || _activePickerRole != role) return;
    final box = _creditFieldKeys[role]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final position = box.localToGlobal(Offset.zero);
    final fieldSize = box.size;
    final media = MediaQuery.of(context);
    final bottomLimit = media.size.height - media.viewInsets.bottom - 8;
    const maxPopupHeight = 330.0;
    final spaceBelow = bottomLimit - (position.dy + fieldSize.height) - 6;
    final spaceAbove = position.dy - media.padding.top - 8;
    final openAbove = spaceBelow < maxPopupHeight && spaceAbove > spaceBelow;
    final availableSpace = openAbove ? spaceAbove : spaceBelow;
    final popupHeight = availableSpace.clamp(160.0, maxPopupHeight).toDouble();
    _creditPickerEntry = OverlayEntry(builder: (_) {
      return CompositedTransformFollower(
        link: _creditFieldLinks[role]!,
        showWhenUnlinked: false,
        targetAnchor: Alignment.topLeft,
        followerAnchor: openAbove ? Alignment.bottomLeft : Alignment.topLeft,
        offset: Offset(0, openAbove ? -6 : fieldSize.height + 6),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: fieldSize.width,
            height: popupHeight,
            child: _inlineCreditPicker(role),
          ),
        ),
      );
    });
    Overlay.of(context, rootOverlay: true).insert(_creditPickerEntry!);
  }

  Widget _inlineCreditPicker(String role) {
    final selectedIds = _credits[role]!;
    final query = _creditSearchController.text.trim().toLowerCase();
    final filteredArtists = _availableArtists.where((artist) {
      final name = artist['display_name']?.toString() ?? '';
      return name.toLowerCase().contains(query);
    }).toList(growable: false);

    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 8, bottom: 12),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _creditSearchController,
                onChanged: (_) { setState(() {}); _creditPickerEntry?.markNeedsBuild(); },
                decoration: const InputDecoration(
                  hintText: 'Search artists',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: widget.onCreateArtist == null
                    ? null
                    : () => setState(() {
                          _activeCreateArtistRole = role;
                          _createArtistController.clear();
                        }),
                
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create artist'),
              ),
              if (_activeCreateArtistRole == role) _inlineCreateArtistField(role),
              if (filteredArtists.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('No artists found'),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredArtists.length,
                    itemBuilder: (context, index) {
                      final artist = filteredArtists[index];
                      final id = artist['id'].toString();
                      final name = artist['display_name']?.toString() ?? '';
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(name),
                        value: selectedIds.contains(id),
                        onChanged: (checked) => setState(() {
                          if (checked == true) {
                            selectedIds.add(id);
                          } else {
                            selectedIds.remove(id);
                          }
                        }),
                      );
                      _creditPickerEntry?.markNeedsBuild();
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _creditFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text(
        'Artist credits',
        style: TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    for (final role in _credits.keys) _creditField(role),
  ];

  List<Widget> _compositionCreditFields() => [
    const Padding(padding: EdgeInsets.only(top: 4, bottom: 8), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _pickTrackArtwork(int index) async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 100);
    if (image != null && mounted) setState(() => _releaseTrackArtworkPaths[index] = image.path);
  }


  Widget _trackCreditField(int trackIndex, String role) {
    final selected = _releaseTrackCredits[trackIndex][role]!;
    final names = _availableArtists
        .where((artist) => selected.contains(artist['id']?.toString()))
        .map((artist) => artist['display_name']?.toString() ?? '')
        .where((name) => name.isNotEmpty).toList();
    final label = role[0].toUpperCase() + role.substring(1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () async {
          var query = '';
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => StatefulBuilder(
              builder: (dialogContext, setDialogState) {
                final artists = _availableArtists.where((artist) =>
                  (artist['display_name']?.toString() ?? '').toLowerCase().contains(query.toLowerCase())).toList();
                return AlertDialog(
                  title: Text('$label credits — Track ${trackIndex + 1}'),
                  content: SizedBox(
                    width: 380,
                    height: 360,
                    child: Column(children: [
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Search artists', prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(), isDense: true,
                        ),
                        onChanged: (value) => setDialogState(() => query = value),
                      ),
                      const SizedBox(height: 8),
                      Expanded(child: artists.isEmpty
                        ? const Center(child: Text('No artists found'))
                        : ListView.builder(
                            itemCount: artists.length,
                            itemBuilder: (_, index) {
                              final artist = artists[index];
                              final id = artist['id'].toString();
                              return CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(artist['display_name'].toString()),
                                value: selected.contains(id),
                                onChanged: (checked) {
                                  setDialogState(() {
                                    if (checked == true) { selected.add(id); }
                                    else { selected.remove(id); }
                                  });
                                  setState(() {});
                                },
                              );
                            },
                          )),
                    ]),
                  ),
                  actions: [TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Done'),
                  )],
                );
              },
            ),
          );
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: '$label artist credits',
            hintText: 'Select artists',
            border: const OutlineInputBorder(),
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          child: Text(names.isEmpty ? 'None selected' : names.join(', '),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }

  List<Widget> _releaseTrackFields() => [
    const Padding(padding: EdgeInsets.only(top: 4, bottom: 8), child: Text('Tracks',
      style: TextStyle(fontWeight: FontWeight.w600))),
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _releaseTrackTitles[i],
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: _releaseTrackTitles.length == 1 ? 'Track title' : 'Track ${i + 1}',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _releaseTrackIsrcs[i],
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'ISRC (optional)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextFormField(
              controller: _releaseTrackNumbers[i],
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Track number', border: OutlineInputBorder()),
              validator: (value) => (int.tryParse(value ?? '') ?? 0) < 1 ? 'Use a positive number' : null,
            )),
            const SizedBox(width: 8),
            Expanded(child: TextFormField(
              controller: _releaseTrackDiscNumbers[i],
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Disc number', border: OutlineInputBorder()),
              validator: (value) => (int.tryParse(value ?? '') ?? 0) < 1 ? 'Use a positive number' : null,
            )),
          ]),
          const SizedBox(height: 8),
          TextFormField(
            controller: _releaseTrackDurations[i],
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Duration (seconds, optional)', border: OutlineInputBorder()),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return null;
              final duration = int.tryParse(text);
              return duration == null || duration < 0 ? 'Enter duration in whole seconds' : null;
            },
          ),
          const SizedBox(height: 8),
          if ((_releaseTrackArtworkPaths[i] ?? '').isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(File(_releaseTrackArtworkPaths[i]!), height: 120, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox(height: 60, child: Center(child: Text('Track artwork preview unavailable')))),
            ),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: () => _pickTrackArtwork(i),
              icon: const Icon(Icons.image_outlined),
              label: Text((_releaseTrackArtworkPaths[i] ?? '').isEmpty ? 'Choose track artwork' : 'Change track artwork'),
            )),
            if ((_releaseTrackArtworkPaths[i] ?? '').isNotEmpty)
              IconButton(onPressed: () => setState(() => _releaseTrackArtworkPaths[i] = null),
                icon: const Icon(Icons.delete_outline)),
          ]),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            value: _releaseTrackMediaIds[i],
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Audio file (Media Library)', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('No audio selected')),
              ...widget.audioFiles.map((file) => DropdownMenuItem<String?>(
                value: file['id'].toString(),
                child: Text(file['original_name'].toString(), overflow: TextOverflow.ellipsis),
              )),
            ],
            onChanged: (value) => setState(() => _releaseTrackMediaIds[i] = value),
          ),
          const SizedBox(height: 8),
          _trackCreditField(i, 'primary'),
          _trackCreditField(i, 'featured'),
          _trackCreditField(i, 'composer'),
          _trackCreditField(i, 'lyricist'),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackNumbers.removeAt(i).dispose();
                _releaseTrackDiscNumbers.removeAt(i).dispose();
                _releaseTrackDurations.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackArtworkPaths.removeAt(i);
                _releaseTrackCredits.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () => setState(() {
          _releaseTrackTitles.add(TextEditingController());
          _releaseTrackIsrcs.add(TextEditingController());
          _releaseTrackNumbers.add(TextEditingController(text: '${_releaseTrackNumbers.length + 1}'));
          _releaseTrackDiscNumbers.add(TextEditingController(text: '1'));
          _releaseTrackDurations.add(TextEditingController());
          _releaseTrackMediaIds.add(null);
          _releaseTrackIds.add(null);
          _releaseTrackArtworkPaths.add(null);
          _releaseTrackCredits.add(_emptyTrackCredits());
        }),
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [_field(_name, 'Artist name', required: true),
          _field(_legal, 'Legal name (optional)'), _field(_notes, 'Notes', lines: 3)];
      case 'Label':
        return [_field(_name, 'Label name', required: true), _field(_notes, 'Notes', lines: 3)];
      case 'Partner':
        return [
          if (!widget.isEditing) _dropdown<String>('Partner type', _partnerType, const [
            DropdownMenuItem(value: 'company', child: Text('Company')),
            DropdownMenuItem(value: 'distributor', child: Text('Distributor')),
          ], (v) => setState(() => _partnerType = v ?? 'company')),
          _field(_name, 'Name', required: true),
          if (_partnerType == 'distributor') ...[
            _field(_website, 'Website', required: !widget.isEditing, keyboard: TextInputType.url),
            _field(_contact, 'Contact details', required: !widget.isEditing),
          ],
          _field(_notes, 'Notes', required: !widget.isEditing, lines: 3),
        ];
      case 'Release':
        return [
          _field(_name, 'Release title', required: true),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Release artwork',
            style: TextStyle(fontWeight: FontWeight.w600))),
          if (_artworkPath != null)
            ClipRRect(borderRadius: BorderRadius.circular(12),
              child: Image.file(File(_artworkPath!), height: 170, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox(height: 80,
                  child: Center(child: Text('Artwork preview unavailable'))))),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _pickArtwork,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(_artworkPath == null ? 'Choose artwork' : 'Change artwork'))),
            if (_artworkPath != null) IconButton(onPressed: () => setState(() { _artworkPath = null; _clearArtwork = true; }),
              icon: const Icon(Icons.delete_outline)),
          ]),
          const SizedBox(height: 12),
          _dropdown<String>('Release type', _releaseType, const [
            DropdownMenuItem(value: 'single', child: Text('Single')),
            DropdownMenuItem(value: 'ep', child: Text('EP')),
            DropdownMenuItem(value: 'album', child: Text('Album')),
            DropdownMenuItem(value: 'compilation', child: Text('Compilation')),
            DropdownMenuItem(value: 'other', child: Text('Other')),
          ], (v) => setState(() {
            _releaseType = v ?? 'single';
            if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
              for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackNumbers.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackDiscNumbers.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackDurations.skip(1)) { controller.dispose(); }
              _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
              _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
              _releaseTrackNumbers.removeRange(1, _releaseTrackNumbers.length);
              _releaseTrackDiscNumbers.removeRange(1, _releaseTrackDiscNumbers.length);
              _releaseTrackDurations.removeRange(1, _releaseTrackDurations.length);
              _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
              _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
              _releaseTrackArtworkPaths.removeRange(1, _releaseTrackArtworkPaths.length);
              _releaseTrackCredits.removeRange(1, _releaseTrackCredits.length);
            }
          })),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          _field(_upc, 'UPC / EAN', keyboard: TextInputType.number),
          _dropdown<String?>('Label (optional)', _labelId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No label')),
            ...widget.labels.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _labelId = v)),
          _dropdown<String?>('Company (optional)', _companyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No company')),
            ...widget.companies.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _companyId = v)),
          _dropdown<String?>('Distributor (optional)', _distributorId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No distributor')),
            ...widget.distributors.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _distributorId = v)),
          _field(_notes, 'Notes', lines: 3),
          ..._creditFields(),
        ];
      case 'Composition':
        return [
          _field(_name, 'Composition title', required: true),
          _field(_iswc, 'ISWC (optional)'),
          _field(_publisher, 'Publisher / Publishing company'),
          ..._compositionCreditFields(),
          _field(_notes, 'Notes', lines: 3),
        ];
      case 'Royalty':
        return [
          _field(_assetType, 'Asset type (release_track / release / composition)', required: true),
          _field(_assetId, 'Catalogue asset ID', required: true),
          _field(_payee, 'Payee / rights holder', required: true),
          _dateField(_periodStart, 'Period start'),
          _dateField(_periodEnd, 'Period end'),
          _field(_gross, 'Gross amount', required: true,
            keyboard: const TextInputType.numberWithOptions(decimal: true)),
          _field(_deductions, 'Deductions', required: true,
            keyboard: const TextInputType.numberWithOptions(decimal: true)),
          _field(_currency, 'Currency code', required: true),
          _dropdown<String>('Status', _status, const [
            DropdownMenuItem(value: 'pending', child: Text('Pending')),
            DropdownMenuItem(value: 'approved', child: Text('Approved')),
            DropdownMenuItem(value: 'paid', child: Text('Paid')),
            DropdownMenuItem(value: 'disputed', child: Text('Disputed')),
          ], (v) => setState(() => _status = v ?? 'pending')),
          _dateField(_paidAt, 'Paid date (required when status is Paid)', required: _status == 'paid'),
          _field(_reference, 'Payment reference', required: true), _field(_notes, 'Notes', required: true, lines: 3),
        ];
      default:
        return const [];
    }
  }

  Map<String, Object?> _values() => {
    'name': _name.text.trim(), 'legal': _legal.text.trim(), 'notes': _notes.text.trim(),
    'website': _website.text.trim(), 'contact': _contact.text.trim(),
    'partnerType': _partnerType, 'releaseType': _releaseType,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'companyId': _companyId, 'distributorId': _distributorId, 'artworkPath': _artworkPath,
    'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'artworkPath': _releaseTrackArtworkPaths[i],
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'trackNumber': int.tryParse(_releaseTrackNumbers[i].text.trim()) ?? i + 1,
      'discNumber': int.tryParse(_releaseTrackDiscNumbers[i].text.trim()) ?? 1,
      'durationMs': int.tryParse(_releaseTrackDurations[i].text.trim()) == null
          ? null : int.parse(_releaseTrackDurations[i].text.trim()) * 1000,
      'mediaFileId': _releaseTrackMediaIds[i],
      'credits': _releaseTrackCredits[i].map((role, ids) => MapEntry(role, ids.toList())),
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    'credits': _credits.map((k,v) => MapEntry(k, v.toList())),
    'releaseId': _releaseId, 'mediaFileId': _mediaFileId,
    'isrc': _isrc.text.trim(),

    'iswc': _iswc.text.trim(), 'publisher': _publisher.text.trim(),
    'assetType': _assetType.text.trim(), 'assetId': _assetId.text.trim(),
    'payee': _payee.text.trim(), 'periodStart': _storedDate(_periodStart.text),
    'periodEnd': _storedDate(_periodEnd.text), 'gross': _gross.text.trim(),
    'deductions': _deductions.text.trim(), 'currency': _currency.text.trim(),
    'status': _status, 'paidAt': _storedDate(_paidAt.text),
    'reference': _reference.text.trim(),
  };

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
        if (widget.kind == 'Royalty') {
      if (double.tryParse(_gross.text.trim()) == null || double.tryParse(_deductions.text.trim()) == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid royalty amounts.')));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(_values());
      if (!mounted) return;
      _formKey.currentState!.reset();
      for (final c in [_name,_legal,_notes,_website,_contact,_date,_upc,_isrc,_iswc,_publisher,
        _assetId,_payee,_periodStart,_periodEnd,_gross,_paidAt,_reference]) { c.clear(); }
      _deductions.text = '0';
      _releaseId = null; _artworkPath = null;
      for (final controller in _releaseTrackTitles) { controller.clear(); }
      for (final controller in _releaseTrackIsrcs) { controller.clear(); }
      for (var i = 0; i < _releaseTrackNumbers.length; i++) {
        _releaseTrackNumbers[i].text = '${i + 1}';
        _releaseTrackDiscNumbers[i].text = '1';
        _releaseTrackDurations[i].clear();
      }
      for (var i = 0; i < _releaseTrackMediaIds.length; i++) {
        _releaseTrackMediaIds[i] = null;
        _releaseTrackIds[i] = null;
        _releaseTrackArtworkPaths[i] = null;
        _releaseTrackCredits[i] = _emptyTrackCredits();
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackNumbers.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackDiscNumbers.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackDurations.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
        _releaseTrackNumbers.removeRange(1, _releaseTrackNumbers.length);
        _releaseTrackDiscNumbers.removeRange(1, _releaseTrackDiscNumbers.length);
        _releaseTrackDurations.removeRange(1, _releaseTrackDurations.length);
      }
      for (final ids in _credits.values) { ids.clear(); }
      setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _formKey,
    child: Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
        children: _fields())),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : widget.isEditing ? 'Save changes' : 'Save ${widget.kind}'),
        ))),
    ]),
  );
}


class ArtistForm extends CatalogueForms {
  const ArtistForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Artist',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class LabelForm extends CatalogueForms {
  const LabelForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Label',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class PartnerForm extends CatalogueForms {
  const PartnerForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Partner',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class ReleaseForm extends CatalogueForms {
  const ReleaseForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    List<Map<String,Object?>> audioFiles = const [], required CatalogueFormSave onSave})
      : super(key:key,kind:'Release',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,audioFiles:audioFiles,onSave:onSave);
}
class CompositionForm extends CatalogueForms {
  const CompositionForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Composition',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class RoyaltyForm extends CatalogueForms {
  const RoyaltyForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Royalty',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
).hasMatch(code);
        return valid ? null : 'Use the format T-XXX.XXX.XXX-X';
      },
    ),
  );
  Widget _field(TextEditingController c, String label, {bool required = false,
    int lines = 1, TextInputType? keyboard}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c, maxLines: lines, keyboardType: keyboard,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );

  Widget _dropdown<T>(String label, T? value, List<DropdownMenuItem<T>> items,
      ValueChanged<T?> onChanged) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<T>(
      initialValue: value, isExpanded: true,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: items, onChanged: onChanged,
    ),
  );

  Future<void> _pickArtwork() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file != null && mounted) setState(() { _artworkPath = file.path; _clearArtwork = false; });
  }

  Widget _creditField(String role) {
    final selectedIds = _credits[role]!;
    final selectedNames = _availableArtists
        .where((artist) => selectedIds.contains(artist['id']?.toString()))
        .map((artist) => artist['display_name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
    final title = role[0].toUpperCase() + role.substring(1);

    final link = _creditFieldLinks.putIfAbsent(role, () => LayerLink());
    final fieldKey = _creditFieldKeys.putIfAbsent(role, () => GlobalKey());
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CompositedTransformTarget(
        link: link,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: fieldKey,
            borderRadius: BorderRadius.circular(4),
            onTap: () => _toggleCreditPicker(role),
            child: InputDecorator(
              isEmpty: selectedNames.isEmpty,
              decoration: InputDecoration(
                labelText: title,
                hintText: _availableArtists.isEmpty
                    ? 'No artists yet — select to create one'
                    : 'Select artists or create new',
                border: const OutlineInputBorder(),
                enabled: true,
                suffixIcon: const Icon(Icons.arrow_drop_down),
              ),
              child: Text(
                selectedNames.isEmpty ? 'None selected' : selectedNames.join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selectedNames.isEmpty
                      ? Theme.of(context).hintColor
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }


  Widget _inlineCreateArtistField(String role) => Padding(
    padding: const EdgeInsets.only(top: 0, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _createArtistController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'New artist name',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _creatingArtist || widget.onCreateArtist == null
              ? null
              : () async {
                  final name = _createArtistController.text.trim();
                  if (name.isEmpty) return;
                  setState(() => _creatingArtist = true);
                  try {
                    final updated = await widget.onCreateArtist!(name);
                    if (!mounted) return;
                    final created = updated.firstWhere(
                      (artist) => (artist['display_name']?.toString().toLowerCase() ?? '') == name.toLowerCase(),
                    );
                    setState(() {
                      _availableArtists = List<Map<String, Object?>>.of(updated);
                      _credits[role]!.add(created['id'].toString());
                      _createArtistController.clear();
                      _activeCreateArtistRole = null;
                      _creatingArtist = false;
                    });
                  } catch (error) {
                    if (!mounted) return;
                    setState(() => _creatingArtist = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Could not create artist: $error')),
                    );
                  }
                },
          child: _creatingArtist
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Add'),
        ),
      ],
    ),
  );

  void _toggleCreditPicker(String role) {
    if (_activePickerRole == role) {
      _closeCreditPicker();
      setState(() {
        _activePickerRole = null;
        _activeCreateArtistRole = null;
        _creditSearchController.clear();
        _createArtistController.clear();
      });
      return;
    }
    _closeCreditPicker();
    setState(() {
      _activePickerRole = role;
      _activeCreateArtistRole = null;
      _creditSearchController.clear();
      _createArtistController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _showCreditPicker(role));
  }

  void _closeCreditPicker() {
    _creditPickerEntry?.remove();
    _creditPickerEntry?.dispose();
    _creditPickerEntry = null;
  }

  void _showCreditPicker(String role) {
    if (!mounted || _activePickerRole != role) return;
    final box = _creditFieldKeys[role]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final position = box.localToGlobal(Offset.zero);
    final fieldSize = box.size;
    final media = MediaQuery.of(context);
    final bottomLimit = media.size.height - media.viewInsets.bottom - 8;
    const maxPopupHeight = 330.0;
    final spaceBelow = bottomLimit - (position.dy + fieldSize.height) - 6;
    final spaceAbove = position.dy - media.padding.top - 8;
    final openAbove = spaceBelow < maxPopupHeight && spaceAbove > spaceBelow;
    final availableSpace = openAbove ? spaceAbove : spaceBelow;
    final popupHeight = availableSpace.clamp(160.0, maxPopupHeight).toDouble();
    _creditPickerEntry = OverlayEntry(builder: (_) {
      return CompositedTransformFollower(
        link: _creditFieldLinks[role]!,
        showWhenUnlinked: false,
        targetAnchor: Alignment.topLeft,
        followerAnchor: openAbove ? Alignment.bottomLeft : Alignment.topLeft,
        offset: Offset(0, openAbove ? -6 : fieldSize.height + 6),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: fieldSize.width,
            height: popupHeight,
            child: _inlineCreditPicker(role),
          ),
        ),
      );
    });
    Overlay.of(context, rootOverlay: true).insert(_creditPickerEntry!);
  }

  Widget _inlineCreditPicker(String role) {
    final selectedIds = _credits[role]!;
    final query = _creditSearchController.text.trim().toLowerCase();
    final filteredArtists = _availableArtists.where((artist) {
      final name = artist['display_name']?.toString() ?? '';
      return name.toLowerCase().contains(query);
    }).toList(growable: false);

    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 8, bottom: 12),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _creditSearchController,
                onChanged: (_) { setState(() {}); _creditPickerEntry?.markNeedsBuild(); },
                decoration: const InputDecoration(
                  hintText: 'Search artists',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: widget.onCreateArtist == null
                    ? null
                    : () => setState(() {
                          _activeCreateArtistRole = role;
                          _createArtistController.clear();
                        }),
                
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create artist'),
              ),
              if (_activeCreateArtistRole == role) _inlineCreateArtistField(role),
              if (filteredArtists.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('No artists found'),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredArtists.length,
                    itemBuilder: (context, index) {
                      final artist = filteredArtists[index];
                      final id = artist['id'].toString();
                      final name = artist['display_name']?.toString() ?? '';
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(name),
                        value: selectedIds.contains(id),
                        onChanged: (checked) => setState(() {
                          if (checked == true) {
                            selectedIds.add(id);
                          } else {
                            selectedIds.remove(id);
                          }
                        }),
                      );
                      _creditPickerEntry?.markNeedsBuild();
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _creditFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text(
        'Artist credits',
        style: TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    for (final role in _credits.keys) _creditField(role),
  ];

  List<Widget> _compositionCreditFields() => [
    const Padding(padding: EdgeInsets.only(top: 4, bottom: 8), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _pickTrackArtwork(int index) async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 100);
    if (image != null && mounted) setState(() => _releaseTrackArtworkPaths[index] = image.path);
  }


  Widget _trackCreditField(int trackIndex, String role) {
    final selected = _releaseTrackCredits[trackIndex][role]!;
    final names = _availableArtists
        .where((artist) => selected.contains(artist['id']?.toString()))
        .map((artist) => artist['display_name']?.toString() ?? '')
        .where((name) => name.isNotEmpty).toList();
    final label = role[0].toUpperCase() + role.substring(1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () async {
          var query = '';
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => StatefulBuilder(
              builder: (dialogContext, setDialogState) {
                final artists = _availableArtists.where((artist) =>
                  (artist['display_name']?.toString() ?? '').toLowerCase().contains(query.toLowerCase())).toList();
                return AlertDialog(
                  title: Text('$label credits — Track ${trackIndex + 1}'),
                  content: SizedBox(
                    width: 380,
                    height: 360,
                    child: Column(children: [
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Search artists', prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(), isDense: true,
                        ),
                        onChanged: (value) => setDialogState(() => query = value),
                      ),
                      const SizedBox(height: 8),
                      Expanded(child: artists.isEmpty
                        ? const Center(child: Text('No artists found'))
                        : ListView.builder(
                            itemCount: artists.length,
                            itemBuilder: (_, index) {
                              final artist = artists[index];
                              final id = artist['id'].toString();
                              return CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(artist['display_name'].toString()),
                                value: selected.contains(id),
                                onChanged: (checked) {
                                  setDialogState(() {
                                    if (checked == true) { selected.add(id); }
                                    else { selected.remove(id); }
                                  });
                                  setState(() {});
                                },
                              );
                            },
                          )),
                    ]),
                  ),
                  actions: [TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Done'),
                  )],
                );
              },
            ),
          );
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: '$label artist credits',
            hintText: 'Select artists',
            border: const OutlineInputBorder(),
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          child: Text(names.isEmpty ? 'None selected' : names.join(', '),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }

  List<Widget> _releaseTrackFields() => [
    const Padding(padding: EdgeInsets.only(top: 4, bottom: 8), child: Text('Tracks',
      style: TextStyle(fontWeight: FontWeight.w600))),
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _releaseTrackTitles[i],
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: _releaseTrackTitles.length == 1 ? 'Track title' : 'Track ${i + 1}',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _releaseTrackIsrcs[i],
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'ISRC (optional)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextFormField(
              controller: _releaseTrackNumbers[i],
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Track number', border: OutlineInputBorder()),
              validator: (value) => (int.tryParse(value ?? '') ?? 0) < 1 ? 'Use a positive number' : null,
            )),
            const SizedBox(width: 8),
            Expanded(child: TextFormField(
              controller: _releaseTrackDiscNumbers[i],
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Disc number', border: OutlineInputBorder()),
              validator: (value) => (int.tryParse(value ?? '') ?? 0) < 1 ? 'Use a positive number' : null,
            )),
          ]),
          const SizedBox(height: 8),
          TextFormField(
            controller: _releaseTrackDurations[i],
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Duration (seconds, optional)', border: OutlineInputBorder()),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return null;
              final duration = int.tryParse(text);
              return duration == null || duration < 0 ? 'Enter duration in whole seconds' : null;
            },
          ),
          const SizedBox(height: 8),
          if ((_releaseTrackArtworkPaths[i] ?? '').isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(File(_releaseTrackArtworkPaths[i]!), height: 120, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox(height: 60, child: Center(child: Text('Track artwork preview unavailable')))),
            ),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: () => _pickTrackArtwork(i),
              icon: const Icon(Icons.image_outlined),
              label: Text((_releaseTrackArtworkPaths[i] ?? '').isEmpty ? 'Choose track artwork' : 'Change track artwork'),
            )),
            if ((_releaseTrackArtworkPaths[i] ?? '').isNotEmpty)
              IconButton(onPressed: () => setState(() => _releaseTrackArtworkPaths[i] = null),
                icon: const Icon(Icons.delete_outline)),
          ]),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            value: _releaseTrackMediaIds[i],
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Audio file (Media Library)', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('No audio selected')),
              ...widget.audioFiles.map((file) => DropdownMenuItem<String?>(
                value: file['id'].toString(),
                child: Text(file['original_name'].toString(), overflow: TextOverflow.ellipsis),
              )),
            ],
            onChanged: (value) => setState(() => _releaseTrackMediaIds[i] = value),
          ),
          const SizedBox(height: 8),
          _trackCreditField(i, 'primary'),
          _trackCreditField(i, 'featured'),
          _trackCreditField(i, 'composer'),
          _trackCreditField(i, 'lyricist'),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackNumbers.removeAt(i).dispose();
                _releaseTrackDiscNumbers.removeAt(i).dispose();
                _releaseTrackDurations.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackArtworkPaths.removeAt(i);
                _releaseTrackCredits.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () => setState(() {
          _releaseTrackTitles.add(TextEditingController());
          _releaseTrackIsrcs.add(TextEditingController());
          _releaseTrackNumbers.add(TextEditingController(text: '${_releaseTrackNumbers.length + 1}'));
          _releaseTrackDiscNumbers.add(TextEditingController(text: '1'));
          _releaseTrackDurations.add(TextEditingController());
          _releaseTrackMediaIds.add(null);
          _releaseTrackIds.add(null);
          _releaseTrackArtworkPaths.add(null);
          _releaseTrackCredits.add(_emptyTrackCredits());
        }),
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [_field(_name, 'Artist name', required: true),
          _field(_legal, 'Legal name (optional)'), _field(_notes, 'Notes', lines: 3)];
      case 'Label':
        return [_field(_name, 'Label name', required: true), _field(_notes, 'Notes', lines: 3)];
      case 'Partner':
        return [
          if (!widget.isEditing) _dropdown<String>('Partner type', _partnerType, const [
            DropdownMenuItem(value: 'company', child: Text('Company')),
            DropdownMenuItem(value: 'distributor', child: Text('Distributor')),
          ], (v) => setState(() => _partnerType = v ?? 'company')),
          _field(_name, 'Name', required: true),
          if (_partnerType == 'distributor') ...[
            _field(_website, 'Website', required: !widget.isEditing, keyboard: TextInputType.url),
            _field(_contact, 'Contact details', required: !widget.isEditing),
          ],
          _field(_notes, 'Notes', required: !widget.isEditing, lines: 3),
        ];
      case 'Release':
        return [
          _field(_name, 'Release title', required: true),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Release artwork',
            style: TextStyle(fontWeight: FontWeight.w600))),
          if (_artworkPath != null)
            ClipRRect(borderRadius: BorderRadius.circular(12),
              child: Image.file(File(_artworkPath!), height: 170, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox(height: 80,
                  child: Center(child: Text('Artwork preview unavailable'))))),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _pickArtwork,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(_artworkPath == null ? 'Choose artwork' : 'Change artwork'))),
            if (_artworkPath != null) IconButton(onPressed: () => setState(() { _artworkPath = null; _clearArtwork = true; }),
              icon: const Icon(Icons.delete_outline)),
          ]),
          const SizedBox(height: 12),
          _dropdown<String>('Release type', _releaseType, const [
            DropdownMenuItem(value: 'single', child: Text('Single')),
            DropdownMenuItem(value: 'ep', child: Text('EP')),
            DropdownMenuItem(value: 'album', child: Text('Album')),
            DropdownMenuItem(value: 'compilation', child: Text('Compilation')),
            DropdownMenuItem(value: 'other', child: Text('Other')),
          ], (v) => setState(() {
            _releaseType = v ?? 'single';
            if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
              for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackNumbers.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackDiscNumbers.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackDurations.skip(1)) { controller.dispose(); }
              _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
              _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
              _releaseTrackNumbers.removeRange(1, _releaseTrackNumbers.length);
              _releaseTrackDiscNumbers.removeRange(1, _releaseTrackDiscNumbers.length);
              _releaseTrackDurations.removeRange(1, _releaseTrackDurations.length);
              _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
              _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
              _releaseTrackArtworkPaths.removeRange(1, _releaseTrackArtworkPaths.length);
              _releaseTrackCredits.removeRange(1, _releaseTrackCredits.length);
            }
          })),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          _field(_upc, 'UPC / EAN', keyboard: TextInputType.number),
          _dropdown<String?>('Label (optional)', _labelId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No label')),
            ...widget.labels.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _labelId = v)),
          _dropdown<String?>('Company (optional)', _companyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No company')),
            ...widget.companies.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _companyId = v)),
          _dropdown<String?>('Distributor (optional)', _distributorId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No distributor')),
            ...widget.distributors.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _distributorId = v)),
          _field(_notes, 'Notes', lines: 3),
          ..._creditFields(),
        ];
      case 'Composition':
        return [
          _field(_name, 'Composition title', required: true),
          _field(_iswc, 'ISWC (optional)'),
          _field(_publisher, 'Publisher / Publishing company'),
          ..._compositionCreditFields(),
          _field(_notes, 'Notes', lines: 3),
        ];
      case 'Royalty':
        return [
          _field(_assetType, 'Asset type (release_track / release / composition)', required: true),
          _field(_assetId, 'Catalogue asset ID', required: true),
          _field(_payee, 'Payee / rights holder', required: true),
          _dateField(_periodStart, 'Period start'),
          _dateField(_periodEnd, 'Period end'),
          _field(_gross, 'Gross amount', required: true,
            keyboard: const TextInputType.numberWithOptions(decimal: true)),
          _field(_deductions, 'Deductions', required: true,
            keyboard: const TextInputType.numberWithOptions(decimal: true)),
          _field(_currency, 'Currency code', required: true),
          _dropdown<String>('Status', _status, const [
            DropdownMenuItem(value: 'pending', child: Text('Pending')),
            DropdownMenuItem(value: 'approved', child: Text('Approved')),
            DropdownMenuItem(value: 'paid', child: Text('Paid')),
            DropdownMenuItem(value: 'disputed', child: Text('Disputed')),
          ], (v) => setState(() => _status = v ?? 'pending')),
          _dateField(_paidAt, 'Paid date (required when status is Paid)', required: _status == 'paid'),
          _field(_reference, 'Payment reference', required: true), _field(_notes, 'Notes', required: true, lines: 3),
        ];
      default:
        return const [];
    }
  }

  Map<String, Object?> _values() => {
    'name': _name.text.trim(), 'legal': _legal.text.trim(), 'notes': _notes.text.trim(),
    'website': _website.text.trim(), 'contact': _contact.text.trim(),
    'partnerType': _partnerType, 'releaseType': _releaseType,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'companyId': _companyId, 'distributorId': _distributorId, 'artworkPath': _artworkPath,
    'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'artworkPath': _releaseTrackArtworkPaths[i],
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'trackNumber': int.tryParse(_releaseTrackNumbers[i].text.trim()) ?? i + 1,
      'discNumber': int.tryParse(_releaseTrackDiscNumbers[i].text.trim()) ?? 1,
      'durationMs': int.tryParse(_releaseTrackDurations[i].text.trim()) == null
          ? null : int.parse(_releaseTrackDurations[i].text.trim()) * 1000,
      'mediaFileId': _releaseTrackMediaIds[i],
      'credits': _releaseTrackCredits[i].map((role, ids) => MapEntry(role, ids.toList())),
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    'credits': _credits.map((k,v) => MapEntry(k, v.toList())),
    'releaseId': _releaseId, 'mediaFileId': _mediaFileId,
    'isrc': _isrc.text.trim(),

    'iswc': _iswc.text.trim(), 'publisher': _publisher.text.trim(),
    'assetType': _assetType.text.trim(), 'assetId': _assetId.text.trim(),
    'payee': _payee.text.trim(), 'periodStart': _storedDate(_periodStart.text),
    'periodEnd': _storedDate(_periodEnd.text), 'gross': _gross.text.trim(),
    'deductions': _deductions.text.trim(), 'currency': _currency.text.trim(),
    'status': _status, 'paidAt': _storedDate(_paidAt.text),
    'reference': _reference.text.trim(),
  };

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
        if (widget.kind == 'Royalty') {
      if (double.tryParse(_gross.text.trim()) == null || double.tryParse(_deductions.text.trim()) == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid royalty amounts.')));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(_values());
      if (!mounted) return;
      _formKey.currentState!.reset();
      for (final c in [_name,_legal,_notes,_website,_contact,_date,_upc,_isrc,_iswc,_publisher,
        _assetId,_payee,_periodStart,_periodEnd,_gross,_paidAt,_reference]) { c.clear(); }
      _deductions.text = '0';
      _releaseId = null; _artworkPath = null;
      for (final controller in _releaseTrackTitles) { controller.clear(); }
      for (final controller in _releaseTrackIsrcs) { controller.clear(); }
      for (var i = 0; i < _releaseTrackNumbers.length; i++) {
        _releaseTrackNumbers[i].text = '${i + 1}';
        _releaseTrackDiscNumbers[i].text = '1';
        _releaseTrackDurations[i].clear();
      }
      for (var i = 0; i < _releaseTrackMediaIds.length; i++) {
        _releaseTrackMediaIds[i] = null;
        _releaseTrackIds[i] = null;
        _releaseTrackArtworkPaths[i] = null;
        _releaseTrackCredits[i] = _emptyTrackCredits();
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackNumbers.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackDiscNumbers.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackDurations.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
        _releaseTrackNumbers.removeRange(1, _releaseTrackNumbers.length);
        _releaseTrackDiscNumbers.removeRange(1, _releaseTrackDiscNumbers.length);
        _releaseTrackDurations.removeRange(1, _releaseTrackDurations.length);
      }
      for (final ids in _credits.values) { ids.clear(); }
      setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _formKey,
    child: Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
        children: _fields())),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : widget.isEditing ? 'Save changes' : 'Save ${widget.kind}'),
        ))),
    ]),
  );
}


class ArtistForm extends CatalogueForms {
  const ArtistForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Artist',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class LabelForm extends CatalogueForms {
  const LabelForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Label',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class PartnerForm extends CatalogueForms {
  const PartnerForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Partner',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class ReleaseForm extends CatalogueForms {
  const ReleaseForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    List<Map<String,Object?>> audioFiles = const [], required CatalogueFormSave onSave})
      : super(key:key,kind:'Release',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,audioFiles:audioFiles,onSave:onSave);
}
class CompositionForm extends CatalogueForms {
  const CompositionForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Composition',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class RoyaltyForm extends CatalogueForms {
  const RoyaltyForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Royalty',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
