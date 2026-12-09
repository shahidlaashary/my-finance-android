import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

typedef CatalogueFormSave = Future<void> Function(Map<String, Object?> values);
typedef CatalogueArtistCreate = Future<List<Map<String, Object?>>> Function(String name);
typedef CatalogueCompanyCreate = Future<List<Map<String, Object?>>> Function(String name);
typedef CataloguePublisherCreate = Future<List<Map<String, Object?>>> Function(String name);

class CatalogueForms extends StatefulWidget {
  const CatalogueForms({
    super.key,
    required this.kind,
    required this.artists,
    required this.labels,
    required this.companies,
    required this.publishers,
    required this.distributors,
    required this.releases,
    required this.onSave,
    this.initialValues = const {},
    this.isEditing = false,
    this.audioFiles = const [],
    this.onCreateArtist,
    this.onCreateCompany,
    this.onCreatePublisher,
  });

  final String kind;
  final List<Map<String, Object?>> artists;
  final List<Map<String, Object?>> labels;
  final List<Map<String, Object?>> companies;
  final List<Map<String, Object?>> publishers;
  final List<Map<String, Object?>> distributors;
  final List<Map<String, Object?>> releases;
  final List<Map<String, Object?>> audioFiles;
  final CatalogueFormSave onSave;
  final Map<String, Object?> initialValues;
  final bool isEditing;
  final CatalogueArtistCreate? onCreateArtist;
  final CatalogueCompanyCreate? onCreateCompany;
  final CataloguePublisherCreate? onCreatePublisher;

  @override
  State<CatalogueForms> createState() => _CatalogueFormsState();
}

class _CatalogueFormsState extends State<CatalogueForms> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _legal = TextEditingController();
  final _notes = TextEditingController();
  final _website = TextEditingController();
  final _contactPerson = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _country = TextEditingController();
  final _city = TextEditingController();
  final _spotifyProfile = TextEditingController();
  final _youtubeChannel = TextEditingController();
  final _appleMusicProfile = TextEditingController();
  final _socialMediaLinks = TextEditingController();
  String? _artistPhotoPath;
  bool _clearArtistPhoto = false;
  final _portalUrl = TextEditingController();
  final _date = TextEditingController();
  final _upc = TextEditingController();
  final _isrc = TextEditingController();
  final _iswc = TextEditingController();
  final _publisher = TextEditingController();
  final _createCompanyController = TextEditingController();
  final _createPublisherController = TextEditingController();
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
  final List<String?> _releaseTrackMediaIds = [null];
  final List<String?> _releaseTrackIds = [null];
  String _releaseType = 'single';
  String _status = 'pending';
  String? _releaseId;
  String? _mediaFileId;
  String? _labelId;
  String? _companyId;
  String? _publisherId;
  String? _labelCompanyId;
  String? _distributorId;
  String? _artworkPath;
  bool _clearArtwork = false;
  final Map<String, Set<String>> _compositionCredits = {
    'lyricist': {}, 'composer': {},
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
  late List<Map<String, Object?>> _availableCompanies;
  late List<Map<String, Object?>> _availablePublishers;

  @override
  void initState() {
    super.initState();
    _availableArtists = List<Map<String, Object?>>.of(widget.artists);
    _availableCompanies = List<Map<String, Object?>>.of(widget.companies);
    _availablePublishers = List<Map<String, Object?>>.of(widget.publishers);
    final v = widget.initialValues;
    _name.text = v['name']?.toString() ?? '';
    _legal.text = v['legal']?.toString() ?? '';
    _notes.text = v['notes']?.toString() ?? '';
    _website.text = v['website']?.toString() ?? '';
    _contactPerson.text = v['contactPerson']?.toString() ?? '';
    _email.text = v['email']?.toString() ?? '';
    _phone.text = v['phone']?.toString() ?? '';
    _address.text = v['address']?.toString() ?? '';
    _country.text = v['country']?.toString() ?? '';
    _city.text = v['city']?.toString() ?? '';
    _spotifyProfile.text = v['spotifyProfile']?.toString() ?? '';
    _youtubeChannel.text = v['youtubeChannel']?.toString() ?? '';
    _appleMusicProfile.text = v['appleMusicProfile']?.toString() ?? '';
    _socialMediaLinks.text = v['socialMediaLinks']?.toString() ?? '';
    _artistPhotoPath = v['artistPhotoPath']?.toString();
    _portalUrl.text = v['portalUrl']?.toString() ?? '';
    _date.text = v['date'] == null ? '' : (_parseDateValue(v['date'].toString()) == null ? '' : _displayDate(_parseDateValue(v['date'].toString())!));
    _upc.text = v['upc']?.toString() ?? '';
    _isrc.text = v['isrc']?.toString() ?? '';
    _iswc.text = v['iswc']?.toString() ?? '';
    if (widget.kind == 'Composition' && _iswc.text.trim().isEmpty) {
      _iswc.text = _generateInternalIswcReference();
    }
    _publisher.text = v['publisher']?.toString() ?? '';
    _publisherId = v['publisherId']?.toString();
    _labelCompanyId = v['labelCompanyId']?.toString();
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
    _releaseType = const {'single', 'ep', 'album', 'compilation'}.contains(v['releaseType']?.toString().toLowerCase())
        ? v['releaseType']!.toString().toLowerCase()
        : 'single';
    final initialTracks = v['tracks'];
    if (initialTracks is Iterable) {
      for (final item in initialTracks) {
        if (item is! Map) continue;
        final title = item['title']?.toString() ?? '';
        final isrc = item['isrc']?.toString() ?? '';
        if (_releaseTrackTitles.length == 1 && _releaseTrackTitles.first.text.isEmpty) {
          _releaseTrackTitles.first.text = title;
          _releaseTrackIsrcs.first.text = isrc;
          _releaseTrackMediaIds[0] = item['media_file_id']?.toString();
          _releaseTrackIds[0] = item['id']?.toString();
        } else {
          _releaseTrackTitles.add(TextEditingController(text: title));
          _releaseTrackIsrcs.add(TextEditingController(text: isrc));
          _releaseTrackMediaIds.add(item['media_file_id']?.toString());
          _releaseTrackIds.add(item['id']?.toString());
        }
      }
    }
    _status = v['status']?.toString() ?? 'pending';
    _releaseId = v['releaseId']?.toString();
    _mediaFileId = v['mediaFileId']?.toString();
    _labelId = v['labelId']?.toString();
    _companyId = v['companyId']?.toString();
    final selectedLabel = widget.labels.where((label) => label['id']?.toString() == _labelId).toList();
    if (selectedLabel.isNotEmpty) _companyId = selectedLabel.first['company_id']?.toString();
    _distributorId = v['distributorId']?.toString();
    _artworkPath = v['artworkPath']?.toString();
    if (widget.kind == 'Composition') {
      final initialCredits = v['credits'];
      if (initialCredits is Map) {
        for (final entry in initialCredits.entries) {
          final role = entry.key.toString();
          final values = entry.value;
          if (_compositionCredits.containsKey(role) && values is Iterable) {
            _compositionCredits[role]!.addAll(values.map((value) => value.toString()));
          }
        }
      }
    }
  }


  @override
  void dispose() {
    for (final c in [_name,_legal,_notes,_website,_contactPerson,_email,_phone,_address,_country,_city,_spotifyProfile,_youtubeChannel,_appleMusicProfile,_socialMediaLinks,_portalUrl,_date,_upc,_isrc,
      _assetType,_assetId,_payee,_periodStart,_periodEnd,_gross,_deductions,
      _currency,_paidAt,_reference,_iswc,_publisher,_creditSearchController,_createArtistController,_createCompanyController,_createPublisherController, ..._releaseTrackTitles, ..._releaseTrackIsrcs]) {
      c.dispose();
    }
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

  Widget _field(TextEditingController c, String label, {bool required = false,
    int lines = 1, TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.sentences,
    String? Function(String?)? validator}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c, maxLines: lines, keyboardType: keyboard,
        textCapitalization: capitalization,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: validator ?? (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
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

  Future<void> _pickArtistPhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88);
    if (file != null && mounted) {
      setState(() { _artistPhotoPath = file.path; _clearArtistPhoto = false; });
    }
  }

  Widget _artistPhotoField() => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Profile Photo', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Row(children: [
        CircleAvatar(radius: 34, backgroundImage: _artistPhotoPath == null ? null : FileImage(File(_artistPhotoPath!)),
          child: _artistPhotoPath == null ? const Icon(Icons.person_outline, size: 30) : null),
        const SizedBox(width: 14),
        Expanded(child: OutlinedButton.icon(onPressed: _pickArtistPhoto,
          icon: const Icon(Icons.photo_library_outlined),
          label: Text(_artistPhotoPath == null ? 'Choose photo' : 'Change photo'))),
        if (_artistPhotoPath != null) IconButton(
          tooltip: 'Remove photo',
          onPressed: () => setState(() { _artistPhotoPath = null; _clearArtistPhoto = true; }),
          icon: const Icon(Icons.delete_outline)),
      ]),
    ]),
  );

  Widget _creditField(String role) {
    final selectedIds = _compositionCredits[role]!;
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
                      _compositionCredits[role]!.add(created['id'].toString());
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
    final selectedIds = _compositionCredits[role]!;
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


  String _generateInternalIswcReference() {
    final digits = Random.secure().nextInt(1000000000).toString().padLeft(9, '0');
    var sum = 0;
    for (var i = digits.length - 1; i >= 0; i--) {
      var value = int.parse(digits[i]);
      if ((digits.length - 1 - i).isEven) {
        value *= 2;
        if (value > 9) value -= 9;
      }
      sum += value;
    }
    final checkDigit = (10 - (sum % 10)) % 10;
    return 'T-${digits.substring(0, 3)}.${digits.substring(3, 6)}.${digits.substring(6, 9)}-$checkDigit';
  }

  Widget _iswcField() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: _iswc,
      textCapitalization: TextCapitalization.characters,
      decoration: const InputDecoration(
        labelText: 'ISWC',
        helperText: 'Auto-generated internal reference; not an official ISWC.',
        border: OutlineInputBorder(),
      ),
      validator: (value) {
        final code = value?.trim().toUpperCase() ?? '';
        if (code.isEmpty) return null;
        return RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]$').hasMatch(code)
            ? null
            : 'Use the format T-XXX.XXX.XXX-X';
      },
    ),
  );

  Widget _publisherField() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('No publisher selected')),
        ..._availablePublishers.map((publisher) => DropdownMenuItem<String?>(
          value: publisher['id'].toString(),
          child: Text(publisher['name'].toString(), overflow: TextOverflow.ellipsis),
        )),
      ],
      onChanged: (value) => setState(() {
        _publisherId = value;
        _publisher.text = value == null ? '' : _availablePublishers
            .firstWhere((publisher) => publisher['id'].toString() == value)['name'].toString();
      }),
    ),
  );

  List<Widget> _compositionCreditFields() => [
    const Padding(padding: EdgeInsets.only(top: 4, bottom: 8), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextFormField(
                  controller: _releaseTrackTitles[i],
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: _releaseTrackTitles.length == 1 ? 'Track title' : 'Track ${i + 1}',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _releaseTrackIsrcs[i],
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'ISRC (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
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
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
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
          _releaseTrackMediaIds.add(null);
          _releaseTrackIds.add(null);
        }),
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Basic Information', style: TextStyle(fontWeight: FontWeight.w700))),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _artistPhotoField(),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Contact Information', style: TextStyle(fontWeight: FontWeight.w700))),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address', lines: 2),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Music & Social Profiles', style: TextStyle(fontWeight: FontWeight.w700))),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', lines: 2, keyboard: TextInputType.multiline, capitalization: TextCapitalization.none),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Additional Information', style: TextStyle(fontWeight: FontWeight.w700))),
          _field(_notes, 'Notes / Biography', lines: 3),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value)),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 3),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 3)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 3)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 3)];
      case 'Release':
        return [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: _dropdown<String>('Release type', _releaseType, const [
            DropdownMenuItem(value: 'single', child: Text('Single')),
            DropdownMenuItem(value: 'ep', child: Text('EP')),
            DropdownMenuItem(value: 'album', child: Text('Album')),
            DropdownMenuItem(value: 'compilation', child: Text('Compilation')),
          ], (v) => setState(() {
            _releaseType = v ?? 'single';
            if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
              for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
              _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
              _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
              _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
              _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
            }
          }))),
            const SizedBox(width: 10),
            Expanded(flex: 7, child: _field(_name, 'Release title', required: true)),
          ]),
          if (_artworkPath != null)
            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(_artworkPath!), height: 170, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const SizedBox(height: 80, child: Center(child: Text('Artwork preview unavailable'))))),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _pickArtwork, icon: const Icon(Icons.photo_library_outlined), label: Text(_artworkPath == null ? 'Choose artwork' : 'Change artwork'))),
            if (_artworkPath != null) IconButton(onPressed: () => setState(() { _artworkPath = null; _clearArtwork = true; }), icon: const Icon(Icons.delete_outline)),
          ]),
          const SizedBox(height: 12),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          _field(_upc, 'UPC / EAN', keyboard: TextInputType.number),
          _dropdown<String?>('Label (optional)', _labelId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No label')),
            ...widget.labels.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() {
            _labelId = v;
            final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
            _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
          })),
          if (_labelId != null)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Company', border: OutlineInputBorder()),
              child: Text(() {
                final matches = widget.companies.where((company) => company['id']?.toString() == _companyId).toList();
                return matches.isEmpty ? '—' : matches.first['name'].toString();
              }()),
            )),
          _dropdown<String?>('Distributor (optional)', _distributorId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No distributor')),
            ...widget.distributors.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _distributorId = v)),
          _field(_notes, 'Notes', lines: 3),
        ];
      case 'Composition':
        return [
          _field(_name, 'Composition title', required: true),
          _iswcField(),
          _publisherField(),
          ..._compositionCreditFields(),
          _field(_notes, 'Notes', lines: 3),
        ];
      default:
        return const [];
    }
  }

  Map<String, Object?> _values() => {
    'name': _name.text.trim(), 'legal': _legal.text.trim(), 'notes': _notes.text.trim(),
    'artistPhotoPath': _artistPhotoPath, 'clearArtistPhoto': _clearArtistPhoto,
    'city': _city.text.trim(), 'spotifyProfile': _spotifyProfile.text.trim(),
    'youtubeChannel': _youtubeChannel.text.trim(), 'appleMusicProfile': _appleMusicProfile.text.trim(),
    'socialMediaLinks': _socialMediaLinks.text.trim(),
    'website': _website.text.trim(),
    'contactPerson': _contactPerson.text.trim(), 'email': _email.text.trim(),
    'phone': _phone.text.trim(), 'address': _address.text.trim(),
    'country': _country.text.trim(), 'portalUrl': _portalUrl.text.trim(),
    'releaseType': _releaseType,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
            'mediaFileId': _releaseTrackMediaIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') 'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    'releaseId': _releaseId, 'mediaFileId': _mediaFileId,
    'isrc': _isrc.text.trim(),

    'iswc': _iswc.text.trim(), 'publisher': _publisher.text.trim(),
    'publisherId': _publisherId,
    'assetType': _assetType.text.trim(), 'assetId': _assetId.text.trim(),
    'payee': _payee.text.trim(), 'periodStart': _storedDate(_periodStart.text),
    'periodEnd': _storedDate(_periodEnd.text), 'gross': _gross.text.trim(),
    'deductions': _deductions.text.trim(), 'currency': _currency.text.trim(),
    'status': _status, 'paidAt': _storedDate(_paidAt.text),
    'reference': _reference.text.trim(),
  };

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (widget.kind == 'Label' && (_labelCompanyId == null || _labelCompanyId!.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a Company for this Label.')));
      return;
    }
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
      for (final c in [_name,_legal,_notes,_website,_contactPerson,_email,_phone,_address,_country,_city,_spotifyProfile,_youtubeChannel,_appleMusicProfile,_socialMediaLinks,_portalUrl,_date,_upc,_isrc,_iswc,_publisher,_createCompanyController,
        _assetId,_payee,_periodStart,_periodEnd,_gross,_paidAt,_reference]) { c.clear(); }
      _deductions.text = '0';
      for (final controller in _releaseTrackTitles) { controller.clear(); }
      for (final controller in _releaseTrackIsrcs) { controller.clear(); }
      for (var i = 0; i < _releaseTrackMediaIds.length; i++) {
        _releaseTrackMediaIds[i] = null;
        _releaseTrackIds[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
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
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Artist',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
class LabelForm extends CatalogueForms {
  const LabelForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Label',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
class ReleaseForm extends CatalogueForms {
  const ReleaseForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    List<Map<String,Object?>> audioFiles = const [], required CatalogueFormSave onSave})
      : super(key:key,kind:'Release',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,audioFiles:audioFiles,onSave:onSave);
}
class CompositionForm extends CatalogueForms {
  const CompositionForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Composition',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
).hasMatch(code)
            ? null
            : 'Use the format T-XXX.XXX.XXX-X';
      },
    ),
  );

  Widget _publisherField() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('No publisher selected')),
        ..._availablePublishers.map((publisher) => DropdownMenuItem<String?>(
          value: publisher['id'].toString(),
          child: Text(publisher['name'].toString(), overflow: TextOverflow.ellipsis),
        )),
      ],
      onChanged: (value) => setState(() {
        _publisherId = value;
        _publisher.text = value == null ? '' : _availablePublishers
            .firstWhere((publisher) => publisher['id'].toString() == value)['name'].toString();
      }),
    ),
  );

  List<Widget> _compositionCreditFields() => [
    const Padding(padding: EdgeInsets.only(top: 4, bottom: 8), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextFormField(
                  controller: _releaseTrackTitles[i],
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: _releaseTrackTitles.length == 1 ? 'Track title' : 'Track ${i + 1}',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _releaseTrackIsrcs[i],
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'ISRC (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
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
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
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
          _releaseTrackMediaIds.add(null);
          _releaseTrackIds.add(null);
        }),
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Basic Information', style: TextStyle(fontWeight: FontWeight.w700))),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _artistPhotoField(),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Contact Information', style: TextStyle(fontWeight: FontWeight.w700))),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address', lines: 2),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Music & Social Profiles', style: TextStyle(fontWeight: FontWeight.w700))),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', lines: 2, keyboard: TextInputType.multiline, capitalization: TextCapitalization.none),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Additional Information', style: TextStyle(fontWeight: FontWeight.w700))),
          _field(_notes, 'Notes / Biography', lines: 3),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value)),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 3),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 3)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 3)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 3)];
      case 'Release':
        return [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: _dropdown<String>('Release type', _releaseType, const [
            DropdownMenuItem(value: 'single', child: Text('Single')),
            DropdownMenuItem(value: 'ep', child: Text('EP')),
            DropdownMenuItem(value: 'album', child: Text('Album')),
            DropdownMenuItem(value: 'compilation', child: Text('Compilation')),
          ], (v) => setState(() {
            _releaseType = v ?? 'single';
            if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
              for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
              for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
              _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
              _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
              _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
              _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
            }
          }))),
            const SizedBox(width: 10),
            Expanded(flex: 7, child: _field(_name, 'Release title', required: true)),
          ]),
          if (_artworkPath != null)
            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(_artworkPath!), height: 170, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const SizedBox(height: 80, child: Center(child: Text('Artwork preview unavailable'))))),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _pickArtwork, icon: const Icon(Icons.photo_library_outlined), label: Text(_artworkPath == null ? 'Choose artwork' : 'Change artwork'))),
            if (_artworkPath != null) IconButton(onPressed: () => setState(() { _artworkPath = null; _clearArtwork = true; }), icon: const Icon(Icons.delete_outline)),
          ]),
          const SizedBox(height: 12),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          _field(_upc, 'UPC / EAN', keyboard: TextInputType.number),
          _dropdown<String?>('Label (optional)', _labelId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No label')),
            ...widget.labels.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() {
            _labelId = v;
            final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
            _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
          })),
          if (_labelId != null)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Company', border: OutlineInputBorder()),
              child: Text(() {
                final matches = widget.companies.where((company) => company['id']?.toString() == _companyId).toList();
                return matches.isEmpty ? '—' : matches.first['name'].toString();
              }()),
            )),
          _dropdown<String?>('Distributor (optional)', _distributorId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No distributor')),
            ...widget.distributors.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _distributorId = v)),
          _field(_notes, 'Notes', lines: 3),
        ];
      case 'Composition':
        return [
          _field(_name, 'Composition title', required: true),
          _iswcField(),
          _publisherField(),
          ..._compositionCreditFields(),
          _field(_notes, 'Notes', lines: 3),
        ];
      default:
        return const [];
    }
  }

  Map<String, Object?> _values() => {
    'name': _name.text.trim(), 'legal': _legal.text.trim(), 'notes': _notes.text.trim(),
    'artistPhotoPath': _artistPhotoPath, 'clearArtistPhoto': _clearArtistPhoto,
    'city': _city.text.trim(), 'spotifyProfile': _spotifyProfile.text.trim(),
    'youtubeChannel': _youtubeChannel.text.trim(), 'appleMusicProfile': _appleMusicProfile.text.trim(),
    'socialMediaLinks': _socialMediaLinks.text.trim(),
    'website': _website.text.trim(),
    'contactPerson': _contactPerson.text.trim(), 'email': _email.text.trim(),
    'phone': _phone.text.trim(), 'address': _address.text.trim(),
    'country': _country.text.trim(), 'portalUrl': _portalUrl.text.trim(),
    'releaseType': _releaseType,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
            'mediaFileId': _releaseTrackMediaIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') 'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    'releaseId': _releaseId, 'mediaFileId': _mediaFileId,
    'isrc': _isrc.text.trim(),

    'iswc': _iswc.text.trim(), 'publisher': _publisher.text.trim(),
    'publisherId': _publisherId,
    'assetType': _assetType.text.trim(), 'assetId': _assetId.text.trim(),
    'payee': _payee.text.trim(), 'periodStart': _storedDate(_periodStart.text),
    'periodEnd': _storedDate(_periodEnd.text), 'gross': _gross.text.trim(),
    'deductions': _deductions.text.trim(), 'currency': _currency.text.trim(),
    'status': _status, 'paidAt': _storedDate(_paidAt.text),
    'reference': _reference.text.trim(),
  };

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (widget.kind == 'Label' && (_labelCompanyId == null || _labelCompanyId!.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a Company for this Label.')));
      return;
    }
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
      for (final c in [_name,_legal,_notes,_website,_contactPerson,_email,_phone,_address,_country,_city,_spotifyProfile,_youtubeChannel,_appleMusicProfile,_socialMediaLinks,_portalUrl,_date,_upc,_isrc,_iswc,_publisher,_createCompanyController,
        _assetId,_payee,_periodStart,_periodEnd,_gross,_paidAt,_reference]) { c.clear(); }
      _deductions.text = '0';
      for (final controller in _releaseTrackTitles) { controller.clear(); }
      for (final controller in _releaseTrackIsrcs) { controller.clear(); }
      for (var i = 0; i < _releaseTrackMediaIds.length; i++) {
        _releaseTrackMediaIds[i] = null;
        _releaseTrackIds[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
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
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Artist',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
class LabelForm extends CatalogueForms {
  const LabelForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Label',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
class ReleaseForm extends CatalogueForms {
  const ReleaseForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    List<Map<String,Object?>> audioFiles = const [], required CatalogueFormSave onSave})
      : super(key:key,kind:'Release',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,audioFiles:audioFiles,onSave:onSave);
}
class CompositionForm extends CatalogueForms {
  const CompositionForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogueFormSave onSave})
      : super(key:key,kind:'Composition',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
