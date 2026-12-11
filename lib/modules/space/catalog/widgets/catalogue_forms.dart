import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';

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
    this.onGenerateIsrc,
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
  final Future<String> Function()? onGenerateIsrc;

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
  final _originalWorkTitle = TextEditingController();
  final _originalComposer = TextEditingController();
  final _adaptationDetails = TextEditingController();
  final _arrangementDetails = TextEditingController();
  final List<Map<String, TextEditingController>> _medleyCompositions = [];
  String _compositionType = 'original';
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
  final List<String?> _releaseTrackAiGenerated = [null];
  String? _releaseMainArtistId;
  final List<String> _releaseTrackArtistModes = ['release'];
  final List<String?> _releaseTrackArtistIds = [null];
  final List<String?> _releaseTrackComposerIds = [null];
  final List<String?> _releaseTrackLyricistIds = [null];
  final List<String?> _releaseTrackFeatureArtistIds = [null];
  final AudioPlayer _releaseTrackPlayer = AudioPlayer();
  StreamSubscription<void>? _releaseTrackPlaybackSubscription;
  int? _playingReleaseTrackIndex;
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
  bool _releaseTitleRequiredError = false;
  bool _showValidationErrors = false;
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
    _releaseTrackPlaybackSubscription = _releaseTrackPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
    });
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
    _compositionType = const {'original', 'adaptation', 'arrangement', 'medley'}
        .contains(v['compositionType']?.toString().toLowerCase())
        ? v['compositionType']!.toString().toLowerCase()
        : 'original';
    _originalWorkTitle.text = v['originalWorkTitle']?.toString() ?? '';
    _originalComposer.text = v['originalComposer']?.toString() ?? '';
    _adaptationDetails.text = v['adaptationDetails']?.toString() ?? '';
    _arrangementDetails.text = v['arrangementDetails']?.toString() ?? '';
    final initialIncluded = v['includedCompositions'];
    if (initialIncluded is String && initialIncluded.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(initialIncluded);
        if (decoded is Iterable) {
          for (final item in decoded) {
            if (item is Map) _medleyCompositions.add({
              'title': TextEditingController(text: item['title']?.toString() ?? ''),
              'composer': TextEditingController(text: item['composer']?.toString() ?? ''),
            });
          }
        }
      } catch (_) {}
    } else if (initialIncluded is Iterable) {
      for (final item in initialIncluded) {
        if (item is Map) _medleyCompositions.add({
          'title': TextEditingController(text: item['title']?.toString() ?? ''),
          'composer': TextEditingController(text: item['composer']?.toString() ?? ''),
        });
      }
    }
    if (_medleyCompositions.isEmpty) _addMedleyComposition(notify: false);
    if (_compositionType == 'medley' && _medleyCompositions.length == 1) {
      _addMedleyComposition(notify: false);
    }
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
    _releaseMainArtistId = v['mainArtistId']?.toString();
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
          _releaseTrackAiGenerated[0] = _aiGeneratedValue(item['ai_generated']);
          _releaseTrackArtistModes[0] = item['artist_source']?.toString() == 'other' ? 'other' : 'release';
          _releaseTrackArtistIds[0] = item['artist_id']?.toString();
          _releaseTrackComposerIds[0] = item['composer_artist_id']?.toString();
          _releaseTrackLyricistIds[0] = item['lyricist_artist_id']?.toString();
          _releaseTrackFeatureArtistIds[0] = item['feature_artist_id']?.toString();
        } else {
          _releaseTrackTitles.add(TextEditingController(text: title));
          _releaseTrackIsrcs.add(TextEditingController(text: isrc));
          _releaseTrackMediaIds.add(item['media_file_id']?.toString());
          _releaseTrackIds.add(item['id']?.toString());
          _releaseTrackAiGenerated.add(_aiGeneratedValue(item['ai_generated']));
          _releaseTrackArtistModes.add(item['artist_source']?.toString() == 'other' ? 'other' : 'release');
          _releaseTrackArtistIds.add(item['artist_id']?.toString());
          _releaseTrackComposerIds.add(item['composer_artist_id']?.toString());
          _releaseTrackLyricistIds.add(item['lyricist_artist_id']?.toString());
          _releaseTrackFeatureArtistIds.add(item['feature_artist_id']?.toString());
        }
      }
    }
    if (widget.kind == 'Release') {
      _assignMissingReleaseTrackIsrcs();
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


  String? _aiGeneratedValue(Object? value) {
    if (value == null) return null;
    if (value == true || value.toString() == '1' || value.toString().toLowerCase() == 'true') return 'Yes';
    if (value == false || value.toString() == '0' || value.toString().toLowerCase() == 'false') return 'No';
    return null;
  }

  @override
  void dispose() {
    for (final c in [_name,_legal,_notes,_website,_contactPerson,_email,_phone,_address,_country,_city,_spotifyProfile,_youtubeChannel,_appleMusicProfile,_socialMediaLinks,_portalUrl,_date,_upc,_isrc,
      _assetType,_assetId,_payee,_periodStart,_periodEnd,_gross,_deductions,
      _currency,_paidAt,_reference,_iswc,_publisher,_originalWorkTitle,_originalComposer,_adaptationDetails,_arrangementDetails,_creditSearchController,_createArtistController,_createCompanyController,_createPublisherController, ..._releaseTrackTitles, ..._releaseTrackIsrcs]) {
      c.dispose();
    }
    for (final row in _medleyCompositions) {
      row['title']!.dispose();
      row['composer']!.dispose();
    }
    _closeCreditPicker();
    _releaseTrackPlaybackSubscription?.cancel();
    _releaseTrackPlayer.dispose();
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

  Widget _releaseTitleField() {
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(
      borderSide: BorderSide(
        color: _releaseTitleRequiredError ? errorColor : Theme.of(context).colorScheme.outline,
      ),
    );
    return Padding(
      padding: EdgeInsets.zero,
      child: TextFormField(
        controller: _name,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: _releaseTitleRequiredError ? 'Required' : 'Release title',
          labelStyle: _releaseTitleRequiredError
              ? TextStyle(color: errorColor)
              : null,
          floatingLabelStyle: _releaseTitleRequiredError
              ? TextStyle(color: errorColor)
              : null,
          border: outline,
          enabledBorder: outline,
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(
              color: _releaseTitleRequiredError
                  ? errorColor
                  : Theme.of(context).colorScheme.primary,
            ),
          ),
          constraints: const BoxConstraints.tightFor(height: 52),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        onChanged: (value) {
          if (_releaseTitleRequiredError && value.trim().isNotEmpty) {
            setState(() => _releaseTitleRequiredError = false);
          }
        },
      ),
    );
  }

  Widget _dateField(TextEditingController controller, String label,
      {bool required = false}) {
    final hasError = _showValidationErrors && required && controller.text.trim().isEmpty;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(color: hasError ? errorColor : Theme.of(context).colorScheme.outline));
    return Padding(
    padding: EdgeInsets.zero,
    child: TextFormField(
      controller: controller,
      readOnly: true,
      onTap: () => _pickDate(controller),
      decoration: InputDecoration(
        labelText: hasError ? 'Required' : label,
        labelStyle: hasError ? TextStyle(color: errorColor) : null,
        floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
        errorStyle: const TextStyle(height: 0, fontSize: 0),
        border: outline, enabledBorder: outline,
        focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: hasError ? errorColor : Theme.of(context).colorScheme.primary)),
        hintText: 'MM/DD/YYYY',
        constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
  }

  Widget _field(TextEditingController c, String label, {bool required = false,
    int lines = 1, TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.sentences,
    String? Function(String?)? validator}) => Padding(
      padding: EdgeInsets.zero,
      child: TextFormField(
        controller: c, maxLines: lines, keyboardType: keyboard,
        textCapitalization: capitalization,
        decoration: InputDecoration(
          labelText: _showValidationErrors && required && c.text.trim().isEmpty ? 'Required' : label,
          labelStyle: _showValidationErrors && required && c.text.trim().isEmpty ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
          floatingLabelStyle: _showValidationErrors && required && c.text.trim().isEmpty ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
          border: OutlineInputBorder(borderSide: BorderSide(color: _showValidationErrors && required && c.text.trim().isEmpty ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: _showValidationErrors && required && c.text.trim().isEmpty ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
          focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: _showValidationErrors && required && c.text.trim().isEmpty ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: lines == 1 ? const BoxConstraints.tightFor(height: 52) : null,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        onChanged: (_) { if (_showValidationErrors) setState(() {}); },
        validator: validator ?? (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );

  Widget _dropdown<T>(String label, T? value, List<DropdownMenuItem<T>> items,
      ValueChanged<T?> onChanged, {bool required = false}) {
    final hasError = _showValidationErrors && required && value == null;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(
      color: hasError ? errorColor : Theme.of(context).colorScheme.outline,
    ));
    return Padding(
      padding: EdgeInsets.zero,
      child: DropdownButtonFormField<T>(
        initialValue: value, isExpanded: true,
        decoration: InputDecoration(
          labelText: hasError ? 'Required' : label,
          labelStyle: hasError ? TextStyle(color: errorColor) : null,
          floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
          border: outline, enabledBorder: outline,
          focusedBorder: OutlineInputBorder(borderSide: BorderSide(
            color: hasError ? errorColor : Theme.of(context).colorScheme.primary,
          )),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: const BoxConstraints.tightFor(height: 52),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        items: items,
        onChanged: (next) {
          onChanged(next);
          if (_showValidationErrors) setState(() {});
        },
        validator: (v) => required && v == null ? 'Required' : null,
      ),
    );
  }

  Widget _releaseArtistDropdown(String label, String? value, ValueChanged<String?> onChanged) =>
      _dropdown<String?>(label, value, [
        const DropdownMenuItem<String?>(value: null, child: Text('Select artist')),
        ..._availableArtists.map((artist) => DropdownMenuItem<String?>(
          value: artist['id']?.toString(),
          child: Text(artist['display_name']?.toString() ?? '', overflow: TextOverflow.ellipsis),
        )),
      ], onChanged);

  String _artistName(String? id) {
    if (id == null || id.isEmpty) return 'Not selected';
    for (final artist in _availableArtists) {
      if (artist['id']?.toString() == id) return artist['display_name']?.toString() ?? 'Not selected';
    }
    return 'Not selected';
  }

  Future<void> _pickArtwork() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;

    try {
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      final decoded = frame.image;
      final width = decoded.width;
      final height = decoded.height;
      decoded.dispose();
      codec.dispose();

      if (width != height) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Artwork must be square (1:1).')),
          );
        }
        return;
      }
      if (width < 1400 || height < 1400) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Artwork must be at least 1400 × 1400 px. 3000 × 3000 px is recommended.')),
          );
        }
        return;
      }

      if (mounted) {
        setState(() { _artworkPath = file.path; _clearArtwork = false; });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read this artwork image. Please choose another image.')),
        );
      }
    }
  }

  Future<void> _pickArtistPhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88);
    if (file != null && mounted) {
      setState(() { _artistPhotoPath = file.path; _clearArtistPhoto = false; });
    }
  }

  Widget _artistPhotoField() => Padding(
    padding: EdgeInsets.zero,
    child: Align(
      alignment: Alignment.center,
      child: GestureDetector(
        onTap: _pickArtistPhoto,
        child: CircleAvatar(
          radius: 38,
          backgroundImage: _artistPhotoPath == null
              ? null
              : FileImage(File(_artistPhotoPath!)),
          child: _artistPhotoPath == null
              ? const Icon(Icons.person_add_alt_1_outlined, size: 32)
              : null,
        ),
      ),
    ),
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
      padding: EdgeInsets.zero,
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
                constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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


  Future<void> _assignMissingReleaseTrackIsrcs() async {
    for (final controller in _releaseTrackIsrcs) {
      if (controller.text.trim().isNotEmpty) continue;
      final code = widget.onGenerateIsrc == null
          ? _generateInternalIsrcReference()
          : await widget.onGenerateIsrc!();
      if (!mounted) return;
      if (controller.text.trim().isEmpty) controller.text = code;
    }
    if (mounted) setState(() {});
  }

  String _generateInternalIsrcReference() {
    // ISRC layout: country (UK) + registrant (J8H) + year + designation.
    // Keep the code contiguous, matching the requested UKJ8H2602466 format.
    final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
    final designation = Random.secure().nextInt(100000).toString().padLeft(5, '0');
    return 'UKJ8H$year$designation';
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
    padding: EdgeInsets.zero,
    child: TextFormField(
      controller: _iswc,
      textCapitalization: TextCapitalization.characters,
      decoration: InputDecoration(
        labelText: _showValidationErrors && _iswc.text.trim().isNotEmpty &&
            !RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]
    ),
  );

  Widget _publisherField() => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
        constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
    const Padding(padding: EdgeInsets.only(top: 0, bottom: 0), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _toggleReleaseTrackPlayback(int index) async {
    final mediaId = _releaseTrackMediaIds[index];
    if (mediaId == null) return;
    if (_playingReleaseTrackIndex == index) {
      await _releaseTrackPlayer.pause();
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
      return;
    }
    final matches = widget.audioFiles.where((file) => file['id']?.toString() == mediaId).toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file is no longer available.')),
      );
      return;
    }
    final path = matches.first['storage_path']?.toString();
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file path is unavailable.')),
      );
      return;
    }
    try {
      await _releaseTrackPlayer.stop();
      if (!await StorageManager().fileExists(path)) {
        throw StateError('The audio file could not be found.');
      }
      await _releaseTrackPlayer.play(DeviceFileSource(path));
      if (mounted) setState(() => _playingReleaseTrackIndex = index);
    } catch (error) {
      if (mounted) {
        setState(() => _playingReleaseTrackIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play audio: $error')),
        );
      }
    }
  }

  Future<void> _stopReleaseTrackPlayback(int index) async {
    if (_playingReleaseTrackIndex != index) return;
    await _releaseTrackPlayer.stop();
    if (mounted) setState(() => _playingReleaseTrackIndex = null);
  }

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: EdgeInsets.zero,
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
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_releaseTrackMediaIds[i] != null)
                          IconButton(
                            tooltip: _playingReleaseTrackIndex == i ? 'Pause track audio' : 'Play track audio',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _toggleReleaseTrackPlayback(i),
                            icon: Icon(_playingReleaseTrackIndex == i
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded),
                          ),
                        PopupMenuButton<String?>(
                          tooltip: _releaseTrackMediaIds[i] == null ? 'Select audio file' : 'Change or unlink audio',
                          icon: Icon(
                            Icons.audio_file_outlined,
                            color: _releaseTrackMediaIds[i] == null
                                ? null
                                : Theme.of(context).colorScheme.primary,
                          ),
                          onSelected: (value) async {
                            if (value == '__unlink_audio__') {
                              await _stopReleaseTrackPlayback(i);
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = null);
                            } else {
                              if (_releaseTrackMediaIds[i] != value) {
                                await _stopReleaseTrackPlayback(i);
                              }
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = value);
                            }
                          },
                          itemBuilder: (context) => [
                            ...widget.audioFiles.map((file) => PopupMenuItem<String?>(
                              value: file['id'].toString(),
                              child: Text(
                                file['original_name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                            if (_releaseTrackMediaIds[i] != null)
                              const PopupMenuItem<String?>(
                                value: '__unlink_audio__',
                                child: Row(
                                  children: [
                                    Icon(Icons.link_off_rounded, size: 18),
                                    SizedBox(width: 9),
                                    Text('Unlink audio'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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
                    labelText: 'ISRC',
                    border: OutlineInputBorder(),
                    constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI Content',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              Switch(
                value: _releaseTrackAiGenerated[i] == 'Yes',
                onChanged: (value) => setState(
                  () => _releaseTrackAiGenerated[i] = value ? 'Yes' : 'No',
                ),
              ),
            ],
          ),
          if (_releaseType == 'compilation') ...[
            _dropdown<String>('Track Artist', _releaseTrackArtistModes[i], const [
              DropdownMenuItem(value: 'release', child: Text('Release Artist')),
              DropdownMenuItem(value: 'other', child: Text('Other Artist')),
            ], (value) => setState(() {
              _releaseTrackArtistModes[i] = value ?? 'release';
              if (_releaseTrackArtistModes[i] == 'release') _releaseTrackArtistIds[i] = null;
            })),
            if (_releaseTrackArtistModes[i] == 'other')
              _releaseArtistDropdown('Other Artist', _releaseTrackArtistIds[i],
                (value) => setState(() => _releaseTrackArtistIds[i] = value)),
          ] else
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Track Artist', border: OutlineInputBorder(),
                constraints: BoxConstraints.tightFor(height: 52), isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(_artistName(_releaseMainArtistId)),
            ),
          Row(children: [
            Expanded(child: _releaseArtistDropdown('Composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseArtistDropdown('Lyricist', _releaseTrackLyricistIds[i],
              (value) => setState(() => _releaseTrackLyricistIds[i] = value))),
          ]),
          _releaseArtistDropdown('Feature Artist', _releaseTrackFeatureArtistIds[i],
            (value) => setState(() => _releaseTrackFeatureArtistIds[i] = value)),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackAiGenerated.removeAt(i);
                _releaseTrackArtistModes.removeAt(i);
                _releaseTrackArtistIds.removeAt(i);
                _releaseTrackComposerIds.removeAt(i);
                _releaseTrackLyricistIds.removeAt(i);
                _releaseTrackFeatureArtistIds.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () async {
          final isrcController = TextEditingController();
          setState(() {
            _releaseTrackTitles.add(TextEditingController());
            _releaseTrackIsrcs.add(isrcController);
            _releaseTrackMediaIds.add(null);
            _releaseTrackIds.add(null);
            _releaseTrackAiGenerated.add(null);
            _releaseTrackArtistModes.add('release');
            _releaseTrackArtistIds.add(null);
            _releaseTrackComposerIds.add(null);
            _releaseTrackLyricistIds.add(null);
            _releaseTrackFeatureArtistIds.add(null);
          });
          try {
            final code = widget.onGenerateIsrc == null
                ? _generateInternalIsrcReference()
                : await widget.onGenerateIsrc!();
            if (mounted && isrcController.text.trim().isEmpty) {
              setState(() => isrcController.text = code);
            }
          } catch (error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not generate ISRC: $error')),
              );
            }
          }
        },
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  void _addMedleyComposition({bool notify = true}) {
    void add() => _medleyCompositions.add({
      'title': TextEditingController(),
      'composer': TextEditingController(),
    });
    if (notify && mounted) {
      setState(add);
    } else {
      add();
    }
  }

  Widget _compositionTypeSelector() => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: const [
          ButtonSegment(value: 'original', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Original', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'adaptation', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Adaptation', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'arrangement', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Arrangement', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'medley', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Medley', maxLines: 1, softWrap: false))),
        ],
        selected: {_compositionType},
        onSelectionChanged: (selection) => setState(() {
          _compositionType = selection.first;
          if (_compositionType == 'medley' && _medleyCompositions.length < 2) {
            _addMedleyComposition(notify: false);
          }
        }),
      ),
    ),
  );

  List<Widget> _medleyCompositionFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text('Included Compositions', style: TextStyle(fontWeight: FontWeight.w600)),
    ),
    for (var i = 0; i < _medleyCompositions.length; i++)
      Padding(
        padding: EdgeInsets.zero,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 6, child: TextFormField(
            controller: _medleyCompositions[i]['title'],
            decoration: InputDecoration(
              labelText: _showValidationErrors && _compositionType == 'medley' &&
                  _medleyCompositions[i]['title']!.text.trim().isEmpty
                  ? 'Required' : 'Composition ${i + 1} title',
              labelStyle: _showValidationErrors && _compositionType == 'medley' &&
                  _medleyCompositions[i]['title']!.text.trim().isEmpty
                  ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
              floatingLabelStyle: _showValidationErrors && _compositionType == 'medley' &&
                  _medleyCompositions[i]['title']!.text.trim().isEmpty
                  ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
              border: OutlineInputBorder(borderSide: BorderSide(color:
                _showValidationErrors && _compositionType == 'medley' &&
                _medleyCompositions[i]['title']!.text.trim().isEmpty
                  ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color:
                _showValidationErrors && _compositionType == 'medley' &&
                _medleyCompositions[i]['title']!.text.trim().isEmpty
                  ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
              focusedBorder: OutlineInputBorder(borderSide: BorderSide(color:
                _showValidationErrors && _compositionType == 'medley' &&
                _medleyCompositions[i]['title']!.text.trim().isEmpty
                  ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
              errorStyle: const TextStyle(height: 0, fontSize: 0),
              constraints: const BoxConstraints.tightFor(height: 52),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onChanged: (_) { if (_showValidationErrors) setState(() {}); },
            validator: (value) => _compositionType == 'medley' && (value == null || value.trim().isEmpty)
                ? 'Required' : null,
          )),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: TextFormField(
            controller: _medleyCompositions[i]['composer'],
            decoration: const InputDecoration(
              labelText: 'Composer',
              border: OutlineInputBorder(),
              constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          if (_medleyCompositions.length > 2)
            IconButton(
              tooltip: 'Remove composition',
              onPressed: () => setState(() {
                final removed = _medleyCompositions.removeAt(i);
                removed['title']!.dispose();
                removed['composer']!.dispose();
              }),
              icon: const Icon(Icons.remove_circle_outline),
            ),
        ]),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _addMedleyComposition(),
        icon: const Icon(Icons.add),
        label: const Text('Add composition'),
      ),
    ),
  ];


  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistPhotoField(),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address'),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', capitalization: TextCapitalization.none),
          _field(_notes, 'Notes / Biography', lines: 2),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value), required: true),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Release':
        return [
          Padding(
            // The parent ListView already provides the same 18px horizontal
            // and 8px top inset used by the Royalty selector.
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  ),
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Single', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'ep',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('EP', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'album',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Album', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'compilation',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Compilation', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_releaseType},
                onSelectionChanged: (selection) => setState(() {
                  _releaseType = selection.first;
                  if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
                    for (final controller in _releaseTrackTitles.skip(1)) {
                      controller.dispose();
                    }
                    for (final controller in _releaseTrackIsrcs.skip(1)) {
                      controller.dispose();
                    }
                    _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
                    _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
                    _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
                    _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
                    _releaseTrackAiGenerated.removeRange(1, _releaseTrackAiGenerated.length);
                    _releaseTrackArtistModes.removeRange(1, _releaseTrackArtistModes.length);
                    _releaseTrackArtistIds.removeRange(1, _releaseTrackArtistIds.length);
                    _releaseTrackComposerIds.removeRange(1, _releaseTrackComposerIds.length);
                    _releaseTrackLyricistIds.removeRange(1, _releaseTrackLyricistIds.length);
                    _releaseTrackFeatureArtistIds.removeRange(1, _releaseTrackFeatureArtistIds.length);
                  }
                }),
              ),
            ),
          ),
          _releaseTitleField(),
          LayoutBuilder(
            builder: (context, constraints) {
              final artworkSize = (constraints.maxWidth - 10) * 0.4;
              final fieldHeight = (artworkSize - 16) / 3;
              final inputPadding = const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: artworkSize,
                      child: Column(
                        children: [
                          SizedBox(
                            height: fieldHeight,
                            child: TextFormField(
                              controller: _upc,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'UPC',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _distributorId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Distributor',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No distributor'),
                                ),
                                ...widget.distributors.map(
                                  (r) => DropdownMenuItem<String?>(
                                    value: r['id'].toString(),
                                    child: Text(
                                      r['name'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _distributorId = value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _releaseMainArtistId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Main Artist',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(height: fieldHeight),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Select artist'),
                                ),
                                ..._availableArtists.map(
                                  (artist) => DropdownMenuItem<String?>(
                                    value: artist['id']?.toString(),
                                    child: Text(
                                      artist['display_name']?.toString() ?? '',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _releaseMainArtistId = value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      width: artworkSize,
                      height: artworkSize,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: _pickArtwork,
                                child: _artworkPath == null
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 30,
                                          ),
                                          SizedBox(height: 6),
                                          Text(
                                            'Add Artwork',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 12),
                                          ),
                                        ],
                                      )
                                    : Image.file(
                                        File(_artworkPath!),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Center(
                                          child: Text(
                                            'Preview unavailable',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (_artworkPath != null)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Remove artwork',
                                  onPressed: () => setState(() {
                                    _artworkPath = null;
                                    _clearArtwork = true;
                                  }),
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Minimum 1400 × 1400 px',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          Padding(
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 1,
                  child: _dropdown<String?>('Label (optional)', _labelId, [
                    const DropdownMenuItem<String?>(value: null, child: Text('No label')),
                    ...widget.labels.map((r) => DropdownMenuItem<String?>(
                      value: r['id'].toString(),
                      child: Text(r['name'].toString(), overflow: TextOverflow.ellipsis),
                    )),
                  ], (v) => setState(() {
                    _labelId = v;
                    final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
                    _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
                  })),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      border: OutlineInputBorder(),
                      constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    child: Text(
                      () {
                        final matches = widget.companies.where(
                          (company) => company['id']?.toString() == _companyId,
                        ).toList();
                        return matches.isEmpty ? '—' : matches.first['name'].toString();
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Composition': {
    final fields = <Widget>[
      _compositionTypeSelector(),
      _field(_name, 'Composition title', required: true),
    ];
    switch (_compositionType) {
      case 'adaptation':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_adaptationDetails, 'Adaptation Details'),
        ]);
        break;
      case 'arrangement':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_arrangementDetails, 'Arrangement Details'),
        ]);
        break;
      case 'medley':
        fields.addAll(_medleyCompositionFields());
        break;
    }
    fields.add(Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _iswcField()),
        const SizedBox(width: 10),
        Expanded(child: _publisherField()),
      ],
    ));
    fields.addAll(_compositionCreditFields());
    fields.add(_field(_notes, 'Notes', lines: 2));
        return fields;
      }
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
    'mainArtistId': _releaseMainArtistId,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'mediaFileId': _releaseTrackMediaIds[i],
      'aiGenerated': _releaseTrackAiGenerated[i] == 'Yes' ? true : _releaseTrackAiGenerated[i] == 'No' ? false : null,
      'artistSource': _releaseType == 'compilation' ? _releaseTrackArtistModes[i] : 'release',
      'artistId': _releaseType == 'compilation' && _releaseTrackArtistModes[i] == 'other' ? _releaseTrackArtistIds[i] : null,
      'composerArtistId': _releaseTrackComposerIds[i],
      'lyricistArtistId': _releaseTrackLyricistIds[i],
      'featureArtistId': _releaseTrackFeatureArtistIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') ...{
      'compositionType': _compositionType,
      'originalWorkTitle': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalWorkTitle.text.trim() : '',
      'originalComposer': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalComposer.text.trim() : '',
      'adaptationDetails': _compositionType == 'adaptation' ? _adaptationDetails.text.trim() : '',
      'arrangementDetails': _compositionType == 'arrangement' ? _arrangementDetails.text.trim() : '',
      'includedCompositions': _compositionType == 'medley'
          ? jsonEncode(_medleyCompositions.map((row) => {
              'title': row['title']!.text.trim(),
              'composer': row['composer']!.text.trim(),
            }).where((row) => (row['title'] as String).isNotEmpty).toList())
          : '[]',
      'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    },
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
    if (widget.kind == 'Release' && _name.text.trim().isEmpty) {
      setState(() => _releaseTitleRequiredError = true);
      return;
    }
    setState(() => _showValidationErrors = true);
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
        _releaseTrackAiGenerated[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
      _compositionType = 'original';
      _originalWorkTitle.clear();
      _originalComposer.clear();
      _adaptationDetails.clear();
      _arrangementDetails.clear();
      for (final row in _medleyCompositions) {
        row['title']!.clear();
        row['composer']!.clear();
      }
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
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
).hasMatch(_iswc.text.trim().toUpperCase())
            ? 'Invalid format' : 'ISWC',
        labelStyle: _showValidationErrors && _iswc.text.trim().isNotEmpty &&
            !RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]
    ),
  );

  Widget _publisherField() => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
        constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
    const Padding(padding: EdgeInsets.only(top: 0, bottom: 0), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _toggleReleaseTrackPlayback(int index) async {
    final mediaId = _releaseTrackMediaIds[index];
    if (mediaId == null) return;
    if (_playingReleaseTrackIndex == index) {
      await _releaseTrackPlayer.pause();
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
      return;
    }
    final matches = widget.audioFiles.where((file) => file['id']?.toString() == mediaId).toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file is no longer available.')),
      );
      return;
    }
    final path = matches.first['storage_path']?.toString();
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file path is unavailable.')),
      );
      return;
    }
    try {
      await _releaseTrackPlayer.stop();
      if (!await StorageManager().fileExists(path)) {
        throw StateError('The audio file could not be found.');
      }
      await _releaseTrackPlayer.play(DeviceFileSource(path));
      if (mounted) setState(() => _playingReleaseTrackIndex = index);
    } catch (error) {
      if (mounted) {
        setState(() => _playingReleaseTrackIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play audio: $error')),
        );
      }
    }
  }

  Future<void> _stopReleaseTrackPlayback(int index) async {
    if (_playingReleaseTrackIndex != index) return;
    await _releaseTrackPlayer.stop();
    if (mounted) setState(() => _playingReleaseTrackIndex = null);
  }

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: EdgeInsets.zero,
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
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_releaseTrackMediaIds[i] != null)
                          IconButton(
                            tooltip: _playingReleaseTrackIndex == i ? 'Pause track audio' : 'Play track audio',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _toggleReleaseTrackPlayback(i),
                            icon: Icon(_playingReleaseTrackIndex == i
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded),
                          ),
                        PopupMenuButton<String?>(
                          tooltip: _releaseTrackMediaIds[i] == null ? 'Select audio file' : 'Change or unlink audio',
                          icon: Icon(
                            Icons.audio_file_outlined,
                            color: _releaseTrackMediaIds[i] == null
                                ? null
                                : Theme.of(context).colorScheme.primary,
                          ),
                          onSelected: (value) async {
                            if (value == '__unlink_audio__') {
                              await _stopReleaseTrackPlayback(i);
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = null);
                            } else {
                              if (_releaseTrackMediaIds[i] != value) {
                                await _stopReleaseTrackPlayback(i);
                              }
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = value);
                            }
                          },
                          itemBuilder: (context) => [
                            ...widget.audioFiles.map((file) => PopupMenuItem<String?>(
                              value: file['id'].toString(),
                              child: Text(
                                file['original_name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                            if (_releaseTrackMediaIds[i] != null)
                              const PopupMenuItem<String?>(
                                value: '__unlink_audio__',
                                child: Row(
                                  children: [
                                    Icon(Icons.link_off_rounded, size: 18),
                                    SizedBox(width: 9),
                                    Text('Unlink audio'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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
                    labelText: 'ISRC',
                    border: OutlineInputBorder(),
                    constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI Content',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              Switch(
                value: _releaseTrackAiGenerated[i] == 'Yes',
                onChanged: (value) => setState(
                  () => _releaseTrackAiGenerated[i] = value ? 'Yes' : 'No',
                ),
              ),
            ],
          ),
          if (_releaseType == 'compilation') ...[
            _dropdown<String>('Track Artist', _releaseTrackArtistModes[i], const [
              DropdownMenuItem(value: 'release', child: Text('Release Artist')),
              DropdownMenuItem(value: 'other', child: Text('Other Artist')),
            ], (value) => setState(() {
              _releaseTrackArtistModes[i] = value ?? 'release';
              if (_releaseTrackArtistModes[i] == 'release') _releaseTrackArtistIds[i] = null;
            })),
            if (_releaseTrackArtistModes[i] == 'other')
              _releaseArtistDropdown('Other Artist', _releaseTrackArtistIds[i],
                (value) => setState(() => _releaseTrackArtistIds[i] = value)),
          ] else
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Track Artist', border: OutlineInputBorder(),
                constraints: BoxConstraints.tightFor(height: 52), isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(_artistName(_releaseMainArtistId)),
            ),
          Row(children: [
            Expanded(child: _releaseArtistDropdown('Composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseArtistDropdown('Lyricist', _releaseTrackLyricistIds[i],
              (value) => setState(() => _releaseTrackLyricistIds[i] = value))),
          ]),
          _releaseArtistDropdown('Feature Artist', _releaseTrackFeatureArtistIds[i],
            (value) => setState(() => _releaseTrackFeatureArtistIds[i] = value)),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackAiGenerated.removeAt(i);
                _releaseTrackArtistModes.removeAt(i);
                _releaseTrackArtistIds.removeAt(i);
                _releaseTrackComposerIds.removeAt(i);
                _releaseTrackLyricistIds.removeAt(i);
                _releaseTrackFeatureArtistIds.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () async {
          final isrcController = TextEditingController();
          setState(() {
            _releaseTrackTitles.add(TextEditingController());
            _releaseTrackIsrcs.add(isrcController);
            _releaseTrackMediaIds.add(null);
            _releaseTrackIds.add(null);
            _releaseTrackAiGenerated.add(null);
            _releaseTrackArtistModes.add('release');
            _releaseTrackArtistIds.add(null);
            _releaseTrackComposerIds.add(null);
            _releaseTrackLyricistIds.add(null);
            _releaseTrackFeatureArtistIds.add(null);
          });
          try {
            final code = widget.onGenerateIsrc == null
                ? _generateInternalIsrcReference()
                : await widget.onGenerateIsrc!();
            if (mounted && isrcController.text.trim().isEmpty) {
              setState(() => isrcController.text = code);
            }
          } catch (error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not generate ISRC: $error')),
              );
            }
          }
        },
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  void _addMedleyComposition({bool notify = true}) {
    void add() => _medleyCompositions.add({
      'title': TextEditingController(),
      'composer': TextEditingController(),
    });
    if (notify && mounted) {
      setState(add);
    } else {
      add();
    }
  }

  Widget _compositionTypeSelector() => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: const [
          ButtonSegment(value: 'original', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Original', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'adaptation', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Adaptation', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'arrangement', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Arrangement', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'medley', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Medley', maxLines: 1, softWrap: false))),
        ],
        selected: {_compositionType},
        onSelectionChanged: (selection) => setState(() {
          _compositionType = selection.first;
          if (_compositionType == 'medley' && _medleyCompositions.length < 2) {
            _addMedleyComposition(notify: false);
          }
        }),
      ),
    ),
  );

  List<Widget> _medleyCompositionFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text('Included Compositions', style: TextStyle(fontWeight: FontWeight.w600)),
    ),
    for (var i = 0; i < _medleyCompositions.length; i++)
      Padding(
        padding: EdgeInsets.zero,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 6, child: TextFormField(
            controller: _medleyCompositions[i]['title'],
            decoration: InputDecoration(
              labelText: 'Composition ${i + 1} title',
              border: const OutlineInputBorder(),
              constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            validator: (value) => _compositionType == 'medley' && (value == null || value.trim().isEmpty)
                ? 'Required' : null,
          )),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: TextFormField(
            controller: _medleyCompositions[i]['composer'],
            decoration: const InputDecoration(
              labelText: 'Composer',
              border: OutlineInputBorder(),
              constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          if (_medleyCompositions.length > 2)
            IconButton(
              tooltip: 'Remove composition',
              onPressed: () => setState(() {
                final removed = _medleyCompositions.removeAt(i);
                removed['title']!.dispose();
                removed['composer']!.dispose();
              }),
              icon: const Icon(Icons.remove_circle_outline),
            ),
        ]),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _addMedleyComposition(),
        icon: const Icon(Icons.add),
        label: const Text('Add composition'),
      ),
    ),
  ];


  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistPhotoField(),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address'),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', capitalization: TextCapitalization.none),
          _field(_notes, 'Notes / Biography', lines: 2),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value), required: true),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Release':
        return [
          Padding(
            // The parent ListView already provides the same 18px horizontal
            // and 8px top inset used by the Royalty selector.
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  ),
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Single', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'ep',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('EP', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'album',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Album', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'compilation',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Compilation', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_releaseType},
                onSelectionChanged: (selection) => setState(() {
                  _releaseType = selection.first;
                  if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
                    for (final controller in _releaseTrackTitles.skip(1)) {
                      controller.dispose();
                    }
                    for (final controller in _releaseTrackIsrcs.skip(1)) {
                      controller.dispose();
                    }
                    _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
                    _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
                    _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
                    _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
                    _releaseTrackAiGenerated.removeRange(1, _releaseTrackAiGenerated.length);
                    _releaseTrackArtistModes.removeRange(1, _releaseTrackArtistModes.length);
                    _releaseTrackArtistIds.removeRange(1, _releaseTrackArtistIds.length);
                    _releaseTrackComposerIds.removeRange(1, _releaseTrackComposerIds.length);
                    _releaseTrackLyricistIds.removeRange(1, _releaseTrackLyricistIds.length);
                    _releaseTrackFeatureArtistIds.removeRange(1, _releaseTrackFeatureArtistIds.length);
                  }
                }),
              ),
            ),
          ),
          _releaseTitleField(),
          LayoutBuilder(
            builder: (context, constraints) {
              final artworkSize = (constraints.maxWidth - 10) * 0.4;
              final fieldHeight = (artworkSize - 16) / 3;
              final inputPadding = const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: artworkSize,
                      child: Column(
                        children: [
                          SizedBox(
                            height: fieldHeight,
                            child: TextFormField(
                              controller: _upc,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'UPC',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _distributorId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Distributor',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No distributor'),
                                ),
                                ...widget.distributors.map(
                                  (r) => DropdownMenuItem<String?>(
                                    value: r['id'].toString(),
                                    child: Text(
                                      r['name'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _distributorId = value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _releaseMainArtistId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Main Artist',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(height: fieldHeight),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Select artist'),
                                ),
                                ..._availableArtists.map(
                                  (artist) => DropdownMenuItem<String?>(
                                    value: artist['id']?.toString(),
                                    child: Text(
                                      artist['display_name']?.toString() ?? '',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _releaseMainArtistId = value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      width: artworkSize,
                      height: artworkSize,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: _pickArtwork,
                                child: _artworkPath == null
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 30,
                                          ),
                                          SizedBox(height: 6),
                                          Text(
                                            'Add Artwork',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 12),
                                          ),
                                        ],
                                      )
                                    : Image.file(
                                        File(_artworkPath!),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Center(
                                          child: Text(
                                            'Preview unavailable',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (_artworkPath != null)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Remove artwork',
                                  onPressed: () => setState(() {
                                    _artworkPath = null;
                                    _clearArtwork = true;
                                  }),
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Minimum 1400 × 1400 px',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          Padding(
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 1,
                  child: _dropdown<String?>('Label (optional)', _labelId, [
                    const DropdownMenuItem<String?>(value: null, child: Text('No label')),
                    ...widget.labels.map((r) => DropdownMenuItem<String?>(
                      value: r['id'].toString(),
                      child: Text(r['name'].toString(), overflow: TextOverflow.ellipsis),
                    )),
                  ], (v) => setState(() {
                    _labelId = v;
                    final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
                    _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
                  })),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      border: OutlineInputBorder(),
                      constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    child: Text(
                      () {
                        final matches = widget.companies.where(
                          (company) => company['id']?.toString() == _companyId,
                        ).toList();
                        return matches.isEmpty ? '—' : matches.first['name'].toString();
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Composition': {
    final fields = <Widget>[
      _compositionTypeSelector(),
      _field(_name, 'Composition title', required: true),
    ];
    switch (_compositionType) {
      case 'adaptation':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_adaptationDetails, 'Adaptation Details'),
        ]);
        break;
      case 'arrangement':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_arrangementDetails, 'Arrangement Details'),
        ]);
        break;
      case 'medley':
        fields.addAll(_medleyCompositionFields());
        break;
    }
    fields.add(Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _iswcField()),
        const SizedBox(width: 10),
        Expanded(child: _publisherField()),
      ],
    ));
    fields.addAll(_compositionCreditFields());
    fields.add(_field(_notes, 'Notes', lines: 2));
        return fields;
      }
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
    'mainArtistId': _releaseMainArtistId,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'mediaFileId': _releaseTrackMediaIds[i],
      'aiGenerated': _releaseTrackAiGenerated[i] == 'Yes' ? true : _releaseTrackAiGenerated[i] == 'No' ? false : null,
      'artistSource': _releaseType == 'compilation' ? _releaseTrackArtistModes[i] : 'release',
      'artistId': _releaseType == 'compilation' && _releaseTrackArtistModes[i] == 'other' ? _releaseTrackArtistIds[i] : null,
      'composerArtistId': _releaseTrackComposerIds[i],
      'lyricistArtistId': _releaseTrackLyricistIds[i],
      'featureArtistId': _releaseTrackFeatureArtistIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') ...{
      'compositionType': _compositionType,
      'originalWorkTitle': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalWorkTitle.text.trim() : '',
      'originalComposer': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalComposer.text.trim() : '',
      'adaptationDetails': _compositionType == 'adaptation' ? _adaptationDetails.text.trim() : '',
      'arrangementDetails': _compositionType == 'arrangement' ? _arrangementDetails.text.trim() : '',
      'includedCompositions': _compositionType == 'medley'
          ? jsonEncode(_medleyCompositions.map((row) => {
              'title': row['title']!.text.trim(),
              'composer': row['composer']!.text.trim(),
            }).where((row) => (row['title'] as String).isNotEmpty).toList())
          : '[]',
      'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    },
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
    if (widget.kind == 'Release' && _name.text.trim().isEmpty) {
      setState(() => _releaseTitleRequiredError = true);
      return;
    }
    setState(() => _showValidationErrors = true);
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
        _releaseTrackAiGenerated[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
      _compositionType = 'original';
      _originalWorkTitle.clear();
      _originalComposer.clear();
      _adaptationDetails.clear();
      _arrangementDetails.clear();
      for (final row in _medleyCompositions) {
        row['title']!.clear();
        row['composer']!.clear();
      }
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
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
).hasMatch(_iswc.text.trim().toUpperCase())
            ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
        floatingLabelStyle: _showValidationErrors && _iswc.text.trim().isNotEmpty &&
            !RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]
    ),
  );

  Widget _publisherField() => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
        constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
    const Padding(padding: EdgeInsets.only(top: 0, bottom: 0), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _toggleReleaseTrackPlayback(int index) async {
    final mediaId = _releaseTrackMediaIds[index];
    if (mediaId == null) return;
    if (_playingReleaseTrackIndex == index) {
      await _releaseTrackPlayer.pause();
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
      return;
    }
    final matches = widget.audioFiles.where((file) => file['id']?.toString() == mediaId).toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file is no longer available.')),
      );
      return;
    }
    final path = matches.first['storage_path']?.toString();
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file path is unavailable.')),
      );
      return;
    }
    try {
      await _releaseTrackPlayer.stop();
      if (!await StorageManager().fileExists(path)) {
        throw StateError('The audio file could not be found.');
      }
      await _releaseTrackPlayer.play(DeviceFileSource(path));
      if (mounted) setState(() => _playingReleaseTrackIndex = index);
    } catch (error) {
      if (mounted) {
        setState(() => _playingReleaseTrackIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play audio: $error')),
        );
      }
    }
  }

  Future<void> _stopReleaseTrackPlayback(int index) async {
    if (_playingReleaseTrackIndex != index) return;
    await _releaseTrackPlayer.stop();
    if (mounted) setState(() => _playingReleaseTrackIndex = null);
  }

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: EdgeInsets.zero,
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
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_releaseTrackMediaIds[i] != null)
                          IconButton(
                            tooltip: _playingReleaseTrackIndex == i ? 'Pause track audio' : 'Play track audio',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _toggleReleaseTrackPlayback(i),
                            icon: Icon(_playingReleaseTrackIndex == i
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded),
                          ),
                        PopupMenuButton<String?>(
                          tooltip: _releaseTrackMediaIds[i] == null ? 'Select audio file' : 'Change or unlink audio',
                          icon: Icon(
                            Icons.audio_file_outlined,
                            color: _releaseTrackMediaIds[i] == null
                                ? null
                                : Theme.of(context).colorScheme.primary,
                          ),
                          onSelected: (value) async {
                            if (value == '__unlink_audio__') {
                              await _stopReleaseTrackPlayback(i);
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = null);
                            } else {
                              if (_releaseTrackMediaIds[i] != value) {
                                await _stopReleaseTrackPlayback(i);
                              }
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = value);
                            }
                          },
                          itemBuilder: (context) => [
                            ...widget.audioFiles.map((file) => PopupMenuItem<String?>(
                              value: file['id'].toString(),
                              child: Text(
                                file['original_name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                            if (_releaseTrackMediaIds[i] != null)
                              const PopupMenuItem<String?>(
                                value: '__unlink_audio__',
                                child: Row(
                                  children: [
                                    Icon(Icons.link_off_rounded, size: 18),
                                    SizedBox(width: 9),
                                    Text('Unlink audio'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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
                    labelText: 'ISRC',
                    border: OutlineInputBorder(),
                    constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI Content',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              Switch(
                value: _releaseTrackAiGenerated[i] == 'Yes',
                onChanged: (value) => setState(
                  () => _releaseTrackAiGenerated[i] = value ? 'Yes' : 'No',
                ),
              ),
            ],
          ),
          if (_releaseType == 'compilation') ...[
            _dropdown<String>('Track Artist', _releaseTrackArtistModes[i], const [
              DropdownMenuItem(value: 'release', child: Text('Release Artist')),
              DropdownMenuItem(value: 'other', child: Text('Other Artist')),
            ], (value) => setState(() {
              _releaseTrackArtistModes[i] = value ?? 'release';
              if (_releaseTrackArtistModes[i] == 'release') _releaseTrackArtistIds[i] = null;
            })),
            if (_releaseTrackArtistModes[i] == 'other')
              _releaseArtistDropdown('Other Artist', _releaseTrackArtistIds[i],
                (value) => setState(() => _releaseTrackArtistIds[i] = value)),
          ] else
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Track Artist', border: OutlineInputBorder(),
                constraints: BoxConstraints.tightFor(height: 52), isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(_artistName(_releaseMainArtistId)),
            ),
          Row(children: [
            Expanded(child: _releaseArtistDropdown('Composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseArtistDropdown('Lyricist', _releaseTrackLyricistIds[i],
              (value) => setState(() => _releaseTrackLyricistIds[i] = value))),
          ]),
          _releaseArtistDropdown('Feature Artist', _releaseTrackFeatureArtistIds[i],
            (value) => setState(() => _releaseTrackFeatureArtistIds[i] = value)),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackAiGenerated.removeAt(i);
                _releaseTrackArtistModes.removeAt(i);
                _releaseTrackArtistIds.removeAt(i);
                _releaseTrackComposerIds.removeAt(i);
                _releaseTrackLyricistIds.removeAt(i);
                _releaseTrackFeatureArtistIds.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () async {
          final isrcController = TextEditingController();
          setState(() {
            _releaseTrackTitles.add(TextEditingController());
            _releaseTrackIsrcs.add(isrcController);
            _releaseTrackMediaIds.add(null);
            _releaseTrackIds.add(null);
            _releaseTrackAiGenerated.add(null);
            _releaseTrackArtistModes.add('release');
            _releaseTrackArtistIds.add(null);
            _releaseTrackComposerIds.add(null);
            _releaseTrackLyricistIds.add(null);
            _releaseTrackFeatureArtistIds.add(null);
          });
          try {
            final code = widget.onGenerateIsrc == null
                ? _generateInternalIsrcReference()
                : await widget.onGenerateIsrc!();
            if (mounted && isrcController.text.trim().isEmpty) {
              setState(() => isrcController.text = code);
            }
          } catch (error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not generate ISRC: $error')),
              );
            }
          }
        },
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  void _addMedleyComposition({bool notify = true}) {
    void add() => _medleyCompositions.add({
      'title': TextEditingController(),
      'composer': TextEditingController(),
    });
    if (notify && mounted) {
      setState(add);
    } else {
      add();
    }
  }

  Widget _compositionTypeSelector() => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: const [
          ButtonSegment(value: 'original', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Original', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'adaptation', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Adaptation', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'arrangement', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Arrangement', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'medley', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Medley', maxLines: 1, softWrap: false))),
        ],
        selected: {_compositionType},
        onSelectionChanged: (selection) => setState(() {
          _compositionType = selection.first;
          if (_compositionType == 'medley' && _medleyCompositions.length < 2) {
            _addMedleyComposition(notify: false);
          }
        }),
      ),
    ),
  );

  List<Widget> _medleyCompositionFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text('Included Compositions', style: TextStyle(fontWeight: FontWeight.w600)),
    ),
    for (var i = 0; i < _medleyCompositions.length; i++)
      Padding(
        padding: EdgeInsets.zero,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 6, child: TextFormField(
            controller: _medleyCompositions[i]['title'],
            decoration: InputDecoration(
              labelText: 'Composition ${i + 1} title',
              border: const OutlineInputBorder(),
              constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            validator: (value) => _compositionType == 'medley' && (value == null || value.trim().isEmpty)
                ? 'Required' : null,
          )),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: TextFormField(
            controller: _medleyCompositions[i]['composer'],
            decoration: const InputDecoration(
              labelText: 'Composer',
              border: OutlineInputBorder(),
              constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          if (_medleyCompositions.length > 2)
            IconButton(
              tooltip: 'Remove composition',
              onPressed: () => setState(() {
                final removed = _medleyCompositions.removeAt(i);
                removed['title']!.dispose();
                removed['composer']!.dispose();
              }),
              icon: const Icon(Icons.remove_circle_outline),
            ),
        ]),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _addMedleyComposition(),
        icon: const Icon(Icons.add),
        label: const Text('Add composition'),
      ),
    ),
  ];


  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistPhotoField(),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address'),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', capitalization: TextCapitalization.none),
          _field(_notes, 'Notes / Biography', lines: 2),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value), required: true),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Release':
        return [
          Padding(
            // The parent ListView already provides the same 18px horizontal
            // and 8px top inset used by the Royalty selector.
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  ),
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Single', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'ep',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('EP', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'album',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Album', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'compilation',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Compilation', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_releaseType},
                onSelectionChanged: (selection) => setState(() {
                  _releaseType = selection.first;
                  if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
                    for (final controller in _releaseTrackTitles.skip(1)) {
                      controller.dispose();
                    }
                    for (final controller in _releaseTrackIsrcs.skip(1)) {
                      controller.dispose();
                    }
                    _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
                    _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
                    _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
                    _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
                    _releaseTrackAiGenerated.removeRange(1, _releaseTrackAiGenerated.length);
                    _releaseTrackArtistModes.removeRange(1, _releaseTrackArtistModes.length);
                    _releaseTrackArtistIds.removeRange(1, _releaseTrackArtistIds.length);
                    _releaseTrackComposerIds.removeRange(1, _releaseTrackComposerIds.length);
                    _releaseTrackLyricistIds.removeRange(1, _releaseTrackLyricistIds.length);
                    _releaseTrackFeatureArtistIds.removeRange(1, _releaseTrackFeatureArtistIds.length);
                  }
                }),
              ),
            ),
          ),
          _releaseTitleField(),
          LayoutBuilder(
            builder: (context, constraints) {
              final artworkSize = (constraints.maxWidth - 10) * 0.4;
              final fieldHeight = (artworkSize - 16) / 3;
              final inputPadding = const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: artworkSize,
                      child: Column(
                        children: [
                          SizedBox(
                            height: fieldHeight,
                            child: TextFormField(
                              controller: _upc,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'UPC',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _distributorId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Distributor',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No distributor'),
                                ),
                                ...widget.distributors.map(
                                  (r) => DropdownMenuItem<String?>(
                                    value: r['id'].toString(),
                                    child: Text(
                                      r['name'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _distributorId = value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _releaseMainArtistId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Main Artist',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(height: fieldHeight),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Select artist'),
                                ),
                                ..._availableArtists.map(
                                  (artist) => DropdownMenuItem<String?>(
                                    value: artist['id']?.toString(),
                                    child: Text(
                                      artist['display_name']?.toString() ?? '',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _releaseMainArtistId = value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      width: artworkSize,
                      height: artworkSize,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: _pickArtwork,
                                child: _artworkPath == null
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 30,
                                          ),
                                          SizedBox(height: 6),
                                          Text(
                                            'Add Artwork',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 12),
                                          ),
                                        ],
                                      )
                                    : Image.file(
                                        File(_artworkPath!),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Center(
                                          child: Text(
                                            'Preview unavailable',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (_artworkPath != null)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Remove artwork',
                                  onPressed: () => setState(() {
                                    _artworkPath = null;
                                    _clearArtwork = true;
                                  }),
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Minimum 1400 × 1400 px',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          Padding(
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 1,
                  child: _dropdown<String?>('Label (optional)', _labelId, [
                    const DropdownMenuItem<String?>(value: null, child: Text('No label')),
                    ...widget.labels.map((r) => DropdownMenuItem<String?>(
                      value: r['id'].toString(),
                      child: Text(r['name'].toString(), overflow: TextOverflow.ellipsis),
                    )),
                  ], (v) => setState(() {
                    _labelId = v;
                    final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
                    _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
                  })),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      border: OutlineInputBorder(),
                      constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    child: Text(
                      () {
                        final matches = widget.companies.where(
                          (company) => company['id']?.toString() == _companyId,
                        ).toList();
                        return matches.isEmpty ? '—' : matches.first['name'].toString();
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Composition': {
    final fields = <Widget>[
      _compositionTypeSelector(),
      _field(_name, 'Composition title', required: true),
    ];
    switch (_compositionType) {
      case 'adaptation':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_adaptationDetails, 'Adaptation Details'),
        ]);
        break;
      case 'arrangement':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_arrangementDetails, 'Arrangement Details'),
        ]);
        break;
      case 'medley':
        fields.addAll(_medleyCompositionFields());
        break;
    }
    fields.add(Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _iswcField()),
        const SizedBox(width: 10),
        Expanded(child: _publisherField()),
      ],
    ));
    fields.addAll(_compositionCreditFields());
    fields.add(_field(_notes, 'Notes', lines: 2));
        return fields;
      }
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
    'mainArtistId': _releaseMainArtistId,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'mediaFileId': _releaseTrackMediaIds[i],
      'aiGenerated': _releaseTrackAiGenerated[i] == 'Yes' ? true : _releaseTrackAiGenerated[i] == 'No' ? false : null,
      'artistSource': _releaseType == 'compilation' ? _releaseTrackArtistModes[i] : 'release',
      'artistId': _releaseType == 'compilation' && _releaseTrackArtistModes[i] == 'other' ? _releaseTrackArtistIds[i] : null,
      'composerArtistId': _releaseTrackComposerIds[i],
      'lyricistArtistId': _releaseTrackLyricistIds[i],
      'featureArtistId': _releaseTrackFeatureArtistIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') ...{
      'compositionType': _compositionType,
      'originalWorkTitle': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalWorkTitle.text.trim() : '',
      'originalComposer': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalComposer.text.trim() : '',
      'adaptationDetails': _compositionType == 'adaptation' ? _adaptationDetails.text.trim() : '',
      'arrangementDetails': _compositionType == 'arrangement' ? _arrangementDetails.text.trim() : '',
      'includedCompositions': _compositionType == 'medley'
          ? jsonEncode(_medleyCompositions.map((row) => {
              'title': row['title']!.text.trim(),
              'composer': row['composer']!.text.trim(),
            }).where((row) => (row['title'] as String).isNotEmpty).toList())
          : '[]',
      'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    },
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
    if (widget.kind == 'Release' && _name.text.trim().isEmpty) {
      setState(() => _releaseTitleRequiredError = true);
      return;
    }
    setState(() => _showValidationErrors = true);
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
        _releaseTrackAiGenerated[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
      _compositionType = 'original';
      _originalWorkTitle.clear();
      _originalComposer.clear();
      _adaptationDetails.clear();
      _arrangementDetails.clear();
      for (final row in _medleyCompositions) {
        row['title']!.clear();
        row['composer']!.clear();
      }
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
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
).hasMatch(_iswc.text.trim().toUpperCase())
            ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
        border: OutlineInputBorder(borderSide: BorderSide(color:
          _showValidationErrors && _iswc.text.trim().isNotEmpty &&
          !RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]
    ),
  );

  Widget _publisherField() => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
        constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
    const Padding(padding: EdgeInsets.only(top: 0, bottom: 0), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _toggleReleaseTrackPlayback(int index) async {
    final mediaId = _releaseTrackMediaIds[index];
    if (mediaId == null) return;
    if (_playingReleaseTrackIndex == index) {
      await _releaseTrackPlayer.pause();
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
      return;
    }
    final matches = widget.audioFiles.where((file) => file['id']?.toString() == mediaId).toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file is no longer available.')),
      );
      return;
    }
    final path = matches.first['storage_path']?.toString();
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file path is unavailable.')),
      );
      return;
    }
    try {
      await _releaseTrackPlayer.stop();
      if (!await StorageManager().fileExists(path)) {
        throw StateError('The audio file could not be found.');
      }
      await _releaseTrackPlayer.play(DeviceFileSource(path));
      if (mounted) setState(() => _playingReleaseTrackIndex = index);
    } catch (error) {
      if (mounted) {
        setState(() => _playingReleaseTrackIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play audio: $error')),
        );
      }
    }
  }

  Future<void> _stopReleaseTrackPlayback(int index) async {
    if (_playingReleaseTrackIndex != index) return;
    await _releaseTrackPlayer.stop();
    if (mounted) setState(() => _playingReleaseTrackIndex = null);
  }

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: EdgeInsets.zero,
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
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_releaseTrackMediaIds[i] != null)
                          IconButton(
                            tooltip: _playingReleaseTrackIndex == i ? 'Pause track audio' : 'Play track audio',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _toggleReleaseTrackPlayback(i),
                            icon: Icon(_playingReleaseTrackIndex == i
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded),
                          ),
                        PopupMenuButton<String?>(
                          tooltip: _releaseTrackMediaIds[i] == null ? 'Select audio file' : 'Change or unlink audio',
                          icon: Icon(
                            Icons.audio_file_outlined,
                            color: _releaseTrackMediaIds[i] == null
                                ? null
                                : Theme.of(context).colorScheme.primary,
                          ),
                          onSelected: (value) async {
                            if (value == '__unlink_audio__') {
                              await _stopReleaseTrackPlayback(i);
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = null);
                            } else {
                              if (_releaseTrackMediaIds[i] != value) {
                                await _stopReleaseTrackPlayback(i);
                              }
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = value);
                            }
                          },
                          itemBuilder: (context) => [
                            ...widget.audioFiles.map((file) => PopupMenuItem<String?>(
                              value: file['id'].toString(),
                              child: Text(
                                file['original_name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                            if (_releaseTrackMediaIds[i] != null)
                              const PopupMenuItem<String?>(
                                value: '__unlink_audio__',
                                child: Row(
                                  children: [
                                    Icon(Icons.link_off_rounded, size: 18),
                                    SizedBox(width: 9),
                                    Text('Unlink audio'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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
                    labelText: 'ISRC',
                    border: OutlineInputBorder(),
                    constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI Content',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              Switch(
                value: _releaseTrackAiGenerated[i] == 'Yes',
                onChanged: (value) => setState(
                  () => _releaseTrackAiGenerated[i] = value ? 'Yes' : 'No',
                ),
              ),
            ],
          ),
          if (_releaseType == 'compilation') ...[
            _dropdown<String>('Track Artist', _releaseTrackArtistModes[i], const [
              DropdownMenuItem(value: 'release', child: Text('Release Artist')),
              DropdownMenuItem(value: 'other', child: Text('Other Artist')),
            ], (value) => setState(() {
              _releaseTrackArtistModes[i] = value ?? 'release';
              if (_releaseTrackArtistModes[i] == 'release') _releaseTrackArtistIds[i] = null;
            })),
            if (_releaseTrackArtistModes[i] == 'other')
              _releaseArtistDropdown('Other Artist', _releaseTrackArtistIds[i],
                (value) => setState(() => _releaseTrackArtistIds[i] = value)),
          ] else
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Track Artist', border: OutlineInputBorder(),
                constraints: BoxConstraints.tightFor(height: 52), isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(_artistName(_releaseMainArtistId)),
            ),
          Row(children: [
            Expanded(child: _releaseArtistDropdown('Composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseArtistDropdown('Lyricist', _releaseTrackLyricistIds[i],
              (value) => setState(() => _releaseTrackLyricistIds[i] = value))),
          ]),
          _releaseArtistDropdown('Feature Artist', _releaseTrackFeatureArtistIds[i],
            (value) => setState(() => _releaseTrackFeatureArtistIds[i] = value)),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackAiGenerated.removeAt(i);
                _releaseTrackArtistModes.removeAt(i);
                _releaseTrackArtistIds.removeAt(i);
                _releaseTrackComposerIds.removeAt(i);
                _releaseTrackLyricistIds.removeAt(i);
                _releaseTrackFeatureArtistIds.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () async {
          final isrcController = TextEditingController();
          setState(() {
            _releaseTrackTitles.add(TextEditingController());
            _releaseTrackIsrcs.add(isrcController);
            _releaseTrackMediaIds.add(null);
            _releaseTrackIds.add(null);
            _releaseTrackAiGenerated.add(null);
            _releaseTrackArtistModes.add('release');
            _releaseTrackArtistIds.add(null);
            _releaseTrackComposerIds.add(null);
            _releaseTrackLyricistIds.add(null);
            _releaseTrackFeatureArtistIds.add(null);
          });
          try {
            final code = widget.onGenerateIsrc == null
                ? _generateInternalIsrcReference()
                : await widget.onGenerateIsrc!();
            if (mounted && isrcController.text.trim().isEmpty) {
              setState(() => isrcController.text = code);
            }
          } catch (error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not generate ISRC: $error')),
              );
            }
          }
        },
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  void _addMedleyComposition({bool notify = true}) {
    void add() => _medleyCompositions.add({
      'title': TextEditingController(),
      'composer': TextEditingController(),
    });
    if (notify && mounted) {
      setState(add);
    } else {
      add();
    }
  }

  Widget _compositionTypeSelector() => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: const [
          ButtonSegment(value: 'original', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Original', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'adaptation', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Adaptation', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'arrangement', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Arrangement', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'medley', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Medley', maxLines: 1, softWrap: false))),
        ],
        selected: {_compositionType},
        onSelectionChanged: (selection) => setState(() {
          _compositionType = selection.first;
          if (_compositionType == 'medley' && _medleyCompositions.length < 2) {
            _addMedleyComposition(notify: false);
          }
        }),
      ),
    ),
  );

  List<Widget> _medleyCompositionFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text('Included Compositions', style: TextStyle(fontWeight: FontWeight.w600)),
    ),
    for (var i = 0; i < _medleyCompositions.length; i++)
      Padding(
        padding: EdgeInsets.zero,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 6, child: TextFormField(
            controller: _medleyCompositions[i]['title'],
            decoration: InputDecoration(
              labelText: 'Composition ${i + 1} title',
              border: const OutlineInputBorder(),
              constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            validator: (value) => _compositionType == 'medley' && (value == null || value.trim().isEmpty)
                ? 'Required' : null,
          )),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: TextFormField(
            controller: _medleyCompositions[i]['composer'],
            decoration: const InputDecoration(
              labelText: 'Composer',
              border: OutlineInputBorder(),
              constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          if (_medleyCompositions.length > 2)
            IconButton(
              tooltip: 'Remove composition',
              onPressed: () => setState(() {
                final removed = _medleyCompositions.removeAt(i);
                removed['title']!.dispose();
                removed['composer']!.dispose();
              }),
              icon: const Icon(Icons.remove_circle_outline),
            ),
        ]),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _addMedleyComposition(),
        icon: const Icon(Icons.add),
        label: const Text('Add composition'),
      ),
    ),
  ];


  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistPhotoField(),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address'),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', capitalization: TextCapitalization.none),
          _field(_notes, 'Notes / Biography', lines: 2),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value), required: true),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Release':
        return [
          Padding(
            // The parent ListView already provides the same 18px horizontal
            // and 8px top inset used by the Royalty selector.
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  ),
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Single', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'ep',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('EP', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'album',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Album', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'compilation',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Compilation', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_releaseType},
                onSelectionChanged: (selection) => setState(() {
                  _releaseType = selection.first;
                  if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
                    for (final controller in _releaseTrackTitles.skip(1)) {
                      controller.dispose();
                    }
                    for (final controller in _releaseTrackIsrcs.skip(1)) {
                      controller.dispose();
                    }
                    _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
                    _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
                    _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
                    _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
                    _releaseTrackAiGenerated.removeRange(1, _releaseTrackAiGenerated.length);
                    _releaseTrackArtistModes.removeRange(1, _releaseTrackArtistModes.length);
                    _releaseTrackArtistIds.removeRange(1, _releaseTrackArtistIds.length);
                    _releaseTrackComposerIds.removeRange(1, _releaseTrackComposerIds.length);
                    _releaseTrackLyricistIds.removeRange(1, _releaseTrackLyricistIds.length);
                    _releaseTrackFeatureArtistIds.removeRange(1, _releaseTrackFeatureArtistIds.length);
                  }
                }),
              ),
            ),
          ),
          _releaseTitleField(),
          LayoutBuilder(
            builder: (context, constraints) {
              final artworkSize = (constraints.maxWidth - 10) * 0.4;
              final fieldHeight = (artworkSize - 16) / 3;
              final inputPadding = const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: artworkSize,
                      child: Column(
                        children: [
                          SizedBox(
                            height: fieldHeight,
                            child: TextFormField(
                              controller: _upc,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'UPC',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _distributorId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Distributor',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No distributor'),
                                ),
                                ...widget.distributors.map(
                                  (r) => DropdownMenuItem<String?>(
                                    value: r['id'].toString(),
                                    child: Text(
                                      r['name'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _distributorId = value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _releaseMainArtistId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Main Artist',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(height: fieldHeight),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Select artist'),
                                ),
                                ..._availableArtists.map(
                                  (artist) => DropdownMenuItem<String?>(
                                    value: artist['id']?.toString(),
                                    child: Text(
                                      artist['display_name']?.toString() ?? '',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _releaseMainArtistId = value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      width: artworkSize,
                      height: artworkSize,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: _pickArtwork,
                                child: _artworkPath == null
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 30,
                                          ),
                                          SizedBox(height: 6),
                                          Text(
                                            'Add Artwork',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 12),
                                          ),
                                        ],
                                      )
                                    : Image.file(
                                        File(_artworkPath!),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Center(
                                          child: Text(
                                            'Preview unavailable',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (_artworkPath != null)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Remove artwork',
                                  onPressed: () => setState(() {
                                    _artworkPath = null;
                                    _clearArtwork = true;
                                  }),
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Minimum 1400 × 1400 px',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          Padding(
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 1,
                  child: _dropdown<String?>('Label (optional)', _labelId, [
                    const DropdownMenuItem<String?>(value: null, child: Text('No label')),
                    ...widget.labels.map((r) => DropdownMenuItem<String?>(
                      value: r['id'].toString(),
                      child: Text(r['name'].toString(), overflow: TextOverflow.ellipsis),
                    )),
                  ], (v) => setState(() {
                    _labelId = v;
                    final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
                    _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
                  })),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      border: OutlineInputBorder(),
                      constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    child: Text(
                      () {
                        final matches = widget.companies.where(
                          (company) => company['id']?.toString() == _companyId,
                        ).toList();
                        return matches.isEmpty ? '—' : matches.first['name'].toString();
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Composition': {
    final fields = <Widget>[
      _compositionTypeSelector(),
      _field(_name, 'Composition title', required: true),
    ];
    switch (_compositionType) {
      case 'adaptation':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_adaptationDetails, 'Adaptation Details'),
        ]);
        break;
      case 'arrangement':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_arrangementDetails, 'Arrangement Details'),
        ]);
        break;
      case 'medley':
        fields.addAll(_medleyCompositionFields());
        break;
    }
    fields.add(Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _iswcField()),
        const SizedBox(width: 10),
        Expanded(child: _publisherField()),
      ],
    ));
    fields.addAll(_compositionCreditFields());
    fields.add(_field(_notes, 'Notes', lines: 2));
        return fields;
      }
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
    'mainArtistId': _releaseMainArtistId,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'mediaFileId': _releaseTrackMediaIds[i],
      'aiGenerated': _releaseTrackAiGenerated[i] == 'Yes' ? true : _releaseTrackAiGenerated[i] == 'No' ? false : null,
      'artistSource': _releaseType == 'compilation' ? _releaseTrackArtistModes[i] : 'release',
      'artistId': _releaseType == 'compilation' && _releaseTrackArtistModes[i] == 'other' ? _releaseTrackArtistIds[i] : null,
      'composerArtistId': _releaseTrackComposerIds[i],
      'lyricistArtistId': _releaseTrackLyricistIds[i],
      'featureArtistId': _releaseTrackFeatureArtistIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') ...{
      'compositionType': _compositionType,
      'originalWorkTitle': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalWorkTitle.text.trim() : '',
      'originalComposer': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalComposer.text.trim() : '',
      'adaptationDetails': _compositionType == 'adaptation' ? _adaptationDetails.text.trim() : '',
      'arrangementDetails': _compositionType == 'arrangement' ? _arrangementDetails.text.trim() : '',
      'includedCompositions': _compositionType == 'medley'
          ? jsonEncode(_medleyCompositions.map((row) => {
              'title': row['title']!.text.trim(),
              'composer': row['composer']!.text.trim(),
            }).where((row) => (row['title'] as String).isNotEmpty).toList())
          : '[]',
      'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    },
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
    if (widget.kind == 'Release' && _name.text.trim().isEmpty) {
      setState(() => _releaseTitleRequiredError = true);
      return;
    }
    setState(() => _showValidationErrors = true);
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
        _releaseTrackAiGenerated[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
      _compositionType = 'original';
      _originalWorkTitle.clear();
      _originalComposer.clear();
      _adaptationDetails.clear();
      _arrangementDetails.clear();
      for (final row in _medleyCompositions) {
        row['title']!.clear();
        row['composer']!.clear();
      }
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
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
).hasMatch(_iswc.text.trim().toUpperCase())
            ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
        enabledBorder: OutlineInputBorder(borderSide: BorderSide(color:
          _showValidationErrors && _iswc.text.trim().isNotEmpty &&
          !RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]
    ),
  );

  Widget _publisherField() => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
        constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
    const Padding(padding: EdgeInsets.only(top: 0, bottom: 0), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _toggleReleaseTrackPlayback(int index) async {
    final mediaId = _releaseTrackMediaIds[index];
    if (mediaId == null) return;
    if (_playingReleaseTrackIndex == index) {
      await _releaseTrackPlayer.pause();
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
      return;
    }
    final matches = widget.audioFiles.where((file) => file['id']?.toString() == mediaId).toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file is no longer available.')),
      );
      return;
    }
    final path = matches.first['storage_path']?.toString();
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file path is unavailable.')),
      );
      return;
    }
    try {
      await _releaseTrackPlayer.stop();
      if (!await StorageManager().fileExists(path)) {
        throw StateError('The audio file could not be found.');
      }
      await _releaseTrackPlayer.play(DeviceFileSource(path));
      if (mounted) setState(() => _playingReleaseTrackIndex = index);
    } catch (error) {
      if (mounted) {
        setState(() => _playingReleaseTrackIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play audio: $error')),
        );
      }
    }
  }

  Future<void> _stopReleaseTrackPlayback(int index) async {
    if (_playingReleaseTrackIndex != index) return;
    await _releaseTrackPlayer.stop();
    if (mounted) setState(() => _playingReleaseTrackIndex = null);
  }

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: EdgeInsets.zero,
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
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_releaseTrackMediaIds[i] != null)
                          IconButton(
                            tooltip: _playingReleaseTrackIndex == i ? 'Pause track audio' : 'Play track audio',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _toggleReleaseTrackPlayback(i),
                            icon: Icon(_playingReleaseTrackIndex == i
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded),
                          ),
                        PopupMenuButton<String?>(
                          tooltip: _releaseTrackMediaIds[i] == null ? 'Select audio file' : 'Change or unlink audio',
                          icon: Icon(
                            Icons.audio_file_outlined,
                            color: _releaseTrackMediaIds[i] == null
                                ? null
                                : Theme.of(context).colorScheme.primary,
                          ),
                          onSelected: (value) async {
                            if (value == '__unlink_audio__') {
                              await _stopReleaseTrackPlayback(i);
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = null);
                            } else {
                              if (_releaseTrackMediaIds[i] != value) {
                                await _stopReleaseTrackPlayback(i);
                              }
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = value);
                            }
                          },
                          itemBuilder: (context) => [
                            ...widget.audioFiles.map((file) => PopupMenuItem<String?>(
                              value: file['id'].toString(),
                              child: Text(
                                file['original_name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                            if (_releaseTrackMediaIds[i] != null)
                              const PopupMenuItem<String?>(
                                value: '__unlink_audio__',
                                child: Row(
                                  children: [
                                    Icon(Icons.link_off_rounded, size: 18),
                                    SizedBox(width: 9),
                                    Text('Unlink audio'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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
                    labelText: 'ISRC',
                    border: OutlineInputBorder(),
                    constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI Content',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              Switch(
                value: _releaseTrackAiGenerated[i] == 'Yes',
                onChanged: (value) => setState(
                  () => _releaseTrackAiGenerated[i] = value ? 'Yes' : 'No',
                ),
              ),
            ],
          ),
          if (_releaseType == 'compilation') ...[
            _dropdown<String>('Track Artist', _releaseTrackArtistModes[i], const [
              DropdownMenuItem(value: 'release', child: Text('Release Artist')),
              DropdownMenuItem(value: 'other', child: Text('Other Artist')),
            ], (value) => setState(() {
              _releaseTrackArtistModes[i] = value ?? 'release';
              if (_releaseTrackArtistModes[i] == 'release') _releaseTrackArtistIds[i] = null;
            })),
            if (_releaseTrackArtistModes[i] == 'other')
              _releaseArtistDropdown('Other Artist', _releaseTrackArtistIds[i],
                (value) => setState(() => _releaseTrackArtistIds[i] = value)),
          ] else
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Track Artist', border: OutlineInputBorder(),
                constraints: BoxConstraints.tightFor(height: 52), isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(_artistName(_releaseMainArtistId)),
            ),
          Row(children: [
            Expanded(child: _releaseArtistDropdown('Composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseArtistDropdown('Lyricist', _releaseTrackLyricistIds[i],
              (value) => setState(() => _releaseTrackLyricistIds[i] = value))),
          ]),
          _releaseArtistDropdown('Feature Artist', _releaseTrackFeatureArtistIds[i],
            (value) => setState(() => _releaseTrackFeatureArtistIds[i] = value)),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackAiGenerated.removeAt(i);
                _releaseTrackArtistModes.removeAt(i);
                _releaseTrackArtistIds.removeAt(i);
                _releaseTrackComposerIds.removeAt(i);
                _releaseTrackLyricistIds.removeAt(i);
                _releaseTrackFeatureArtistIds.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () async {
          final isrcController = TextEditingController();
          setState(() {
            _releaseTrackTitles.add(TextEditingController());
            _releaseTrackIsrcs.add(isrcController);
            _releaseTrackMediaIds.add(null);
            _releaseTrackIds.add(null);
            _releaseTrackAiGenerated.add(null);
            _releaseTrackArtistModes.add('release');
            _releaseTrackArtistIds.add(null);
            _releaseTrackComposerIds.add(null);
            _releaseTrackLyricistIds.add(null);
            _releaseTrackFeatureArtistIds.add(null);
          });
          try {
            final code = widget.onGenerateIsrc == null
                ? _generateInternalIsrcReference()
                : await widget.onGenerateIsrc!();
            if (mounted && isrcController.text.trim().isEmpty) {
              setState(() => isrcController.text = code);
            }
          } catch (error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not generate ISRC: $error')),
              );
            }
          }
        },
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  void _addMedleyComposition({bool notify = true}) {
    void add() => _medleyCompositions.add({
      'title': TextEditingController(),
      'composer': TextEditingController(),
    });
    if (notify && mounted) {
      setState(add);
    } else {
      add();
    }
  }

  Widget _compositionTypeSelector() => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: const [
          ButtonSegment(value: 'original', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Original', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'adaptation', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Adaptation', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'arrangement', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Arrangement', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'medley', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Medley', maxLines: 1, softWrap: false))),
        ],
        selected: {_compositionType},
        onSelectionChanged: (selection) => setState(() {
          _compositionType = selection.first;
          if (_compositionType == 'medley' && _medleyCompositions.length < 2) {
            _addMedleyComposition(notify: false);
          }
        }),
      ),
    ),
  );

  List<Widget> _medleyCompositionFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text('Included Compositions', style: TextStyle(fontWeight: FontWeight.w600)),
    ),
    for (var i = 0; i < _medleyCompositions.length; i++)
      Padding(
        padding: EdgeInsets.zero,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 6, child: TextFormField(
            controller: _medleyCompositions[i]['title'],
            decoration: InputDecoration(
              labelText: 'Composition ${i + 1} title',
              border: const OutlineInputBorder(),
              constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            validator: (value) => _compositionType == 'medley' && (value == null || value.trim().isEmpty)
                ? 'Required' : null,
          )),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: TextFormField(
            controller: _medleyCompositions[i]['composer'],
            decoration: const InputDecoration(
              labelText: 'Composer',
              border: OutlineInputBorder(),
              constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          if (_medleyCompositions.length > 2)
            IconButton(
              tooltip: 'Remove composition',
              onPressed: () => setState(() {
                final removed = _medleyCompositions.removeAt(i);
                removed['title']!.dispose();
                removed['composer']!.dispose();
              }),
              icon: const Icon(Icons.remove_circle_outline),
            ),
        ]),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _addMedleyComposition(),
        icon: const Icon(Icons.add),
        label: const Text('Add composition'),
      ),
    ),
  ];


  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistPhotoField(),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address'),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', capitalization: TextCapitalization.none),
          _field(_notes, 'Notes / Biography', lines: 2),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value), required: true),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Release':
        return [
          Padding(
            // The parent ListView already provides the same 18px horizontal
            // and 8px top inset used by the Royalty selector.
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  ),
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Single', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'ep',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('EP', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'album',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Album', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'compilation',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Compilation', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_releaseType},
                onSelectionChanged: (selection) => setState(() {
                  _releaseType = selection.first;
                  if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
                    for (final controller in _releaseTrackTitles.skip(1)) {
                      controller.dispose();
                    }
                    for (final controller in _releaseTrackIsrcs.skip(1)) {
                      controller.dispose();
                    }
                    _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
                    _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
                    _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
                    _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
                    _releaseTrackAiGenerated.removeRange(1, _releaseTrackAiGenerated.length);
                    _releaseTrackArtistModes.removeRange(1, _releaseTrackArtistModes.length);
                    _releaseTrackArtistIds.removeRange(1, _releaseTrackArtistIds.length);
                    _releaseTrackComposerIds.removeRange(1, _releaseTrackComposerIds.length);
                    _releaseTrackLyricistIds.removeRange(1, _releaseTrackLyricistIds.length);
                    _releaseTrackFeatureArtistIds.removeRange(1, _releaseTrackFeatureArtistIds.length);
                  }
                }),
              ),
            ),
          ),
          _releaseTitleField(),
          LayoutBuilder(
            builder: (context, constraints) {
              final artworkSize = (constraints.maxWidth - 10) * 0.4;
              final fieldHeight = (artworkSize - 16) / 3;
              final inputPadding = const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: artworkSize,
                      child: Column(
                        children: [
                          SizedBox(
                            height: fieldHeight,
                            child: TextFormField(
                              controller: _upc,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'UPC',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _distributorId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Distributor',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No distributor'),
                                ),
                                ...widget.distributors.map(
                                  (r) => DropdownMenuItem<String?>(
                                    value: r['id'].toString(),
                                    child: Text(
                                      r['name'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _distributorId = value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _releaseMainArtistId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Main Artist',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(height: fieldHeight),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Select artist'),
                                ),
                                ..._availableArtists.map(
                                  (artist) => DropdownMenuItem<String?>(
                                    value: artist['id']?.toString(),
                                    child: Text(
                                      artist['display_name']?.toString() ?? '',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _releaseMainArtistId = value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      width: artworkSize,
                      height: artworkSize,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: _pickArtwork,
                                child: _artworkPath == null
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 30,
                                          ),
                                          SizedBox(height: 6),
                                          Text(
                                            'Add Artwork',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 12),
                                          ),
                                        ],
                                      )
                                    : Image.file(
                                        File(_artworkPath!),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Center(
                                          child: Text(
                                            'Preview unavailable',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (_artworkPath != null)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Remove artwork',
                                  onPressed: () => setState(() {
                                    _artworkPath = null;
                                    _clearArtwork = true;
                                  }),
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Minimum 1400 × 1400 px',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          Padding(
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 1,
                  child: _dropdown<String?>('Label (optional)', _labelId, [
                    const DropdownMenuItem<String?>(value: null, child: Text('No label')),
                    ...widget.labels.map((r) => DropdownMenuItem<String?>(
                      value: r['id'].toString(),
                      child: Text(r['name'].toString(), overflow: TextOverflow.ellipsis),
                    )),
                  ], (v) => setState(() {
                    _labelId = v;
                    final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
                    _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
                  })),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      border: OutlineInputBorder(),
                      constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    child: Text(
                      () {
                        final matches = widget.companies.where(
                          (company) => company['id']?.toString() == _companyId,
                        ).toList();
                        return matches.isEmpty ? '—' : matches.first['name'].toString();
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Composition': {
    final fields = <Widget>[
      _compositionTypeSelector(),
      _field(_name, 'Composition title', required: true),
    ];
    switch (_compositionType) {
      case 'adaptation':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_adaptationDetails, 'Adaptation Details'),
        ]);
        break;
      case 'arrangement':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_arrangementDetails, 'Arrangement Details'),
        ]);
        break;
      case 'medley':
        fields.addAll(_medleyCompositionFields());
        break;
    }
    fields.add(Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _iswcField()),
        const SizedBox(width: 10),
        Expanded(child: _publisherField()),
      ],
    ));
    fields.addAll(_compositionCreditFields());
    fields.add(_field(_notes, 'Notes', lines: 2));
        return fields;
      }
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
    'mainArtistId': _releaseMainArtistId,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'mediaFileId': _releaseTrackMediaIds[i],
      'aiGenerated': _releaseTrackAiGenerated[i] == 'Yes' ? true : _releaseTrackAiGenerated[i] == 'No' ? false : null,
      'artistSource': _releaseType == 'compilation' ? _releaseTrackArtistModes[i] : 'release',
      'artistId': _releaseType == 'compilation' && _releaseTrackArtistModes[i] == 'other' ? _releaseTrackArtistIds[i] : null,
      'composerArtistId': _releaseTrackComposerIds[i],
      'lyricistArtistId': _releaseTrackLyricistIds[i],
      'featureArtistId': _releaseTrackFeatureArtistIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') ...{
      'compositionType': _compositionType,
      'originalWorkTitle': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalWorkTitle.text.trim() : '',
      'originalComposer': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalComposer.text.trim() : '',
      'adaptationDetails': _compositionType == 'adaptation' ? _adaptationDetails.text.trim() : '',
      'arrangementDetails': _compositionType == 'arrangement' ? _arrangementDetails.text.trim() : '',
      'includedCompositions': _compositionType == 'medley'
          ? jsonEncode(_medleyCompositions.map((row) => {
              'title': row['title']!.text.trim(),
              'composer': row['composer']!.text.trim(),
            }).where((row) => (row['title'] as String).isNotEmpty).toList())
          : '[]',
      'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    },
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
    if (widget.kind == 'Release' && _name.text.trim().isEmpty) {
      setState(() => _releaseTitleRequiredError = true);
      return;
    }
    setState(() => _showValidationErrors = true);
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
        _releaseTrackAiGenerated[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
      _compositionType = 'original';
      _originalWorkTitle.clear();
      _originalComposer.clear();
      _adaptationDetails.clear();
      _arrangementDetails.clear();
      for (final row in _medleyCompositions) {
        row['title']!.clear();
        row['composer']!.clear();
      }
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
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
).hasMatch(_iswc.text.trim().toUpperCase())
            ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
        focusedBorder: OutlineInputBorder(borderSide: BorderSide(color:
          _showValidationErrors && _iswc.text.trim().isNotEmpty &&
          !RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]
    ),
  );

  Widget _publisherField() => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
        constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
    const Padding(padding: EdgeInsets.only(top: 0, bottom: 0), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _toggleReleaseTrackPlayback(int index) async {
    final mediaId = _releaseTrackMediaIds[index];
    if (mediaId == null) return;
    if (_playingReleaseTrackIndex == index) {
      await _releaseTrackPlayer.pause();
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
      return;
    }
    final matches = widget.audioFiles.where((file) => file['id']?.toString() == mediaId).toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file is no longer available.')),
      );
      return;
    }
    final path = matches.first['storage_path']?.toString();
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file path is unavailable.')),
      );
      return;
    }
    try {
      await _releaseTrackPlayer.stop();
      if (!await StorageManager().fileExists(path)) {
        throw StateError('The audio file could not be found.');
      }
      await _releaseTrackPlayer.play(DeviceFileSource(path));
      if (mounted) setState(() => _playingReleaseTrackIndex = index);
    } catch (error) {
      if (mounted) {
        setState(() => _playingReleaseTrackIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play audio: $error')),
        );
      }
    }
  }

  Future<void> _stopReleaseTrackPlayback(int index) async {
    if (_playingReleaseTrackIndex != index) return;
    await _releaseTrackPlayer.stop();
    if (mounted) setState(() => _playingReleaseTrackIndex = null);
  }

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: EdgeInsets.zero,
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
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_releaseTrackMediaIds[i] != null)
                          IconButton(
                            tooltip: _playingReleaseTrackIndex == i ? 'Pause track audio' : 'Play track audio',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _toggleReleaseTrackPlayback(i),
                            icon: Icon(_playingReleaseTrackIndex == i
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded),
                          ),
                        PopupMenuButton<String?>(
                          tooltip: _releaseTrackMediaIds[i] == null ? 'Select audio file' : 'Change or unlink audio',
                          icon: Icon(
                            Icons.audio_file_outlined,
                            color: _releaseTrackMediaIds[i] == null
                                ? null
                                : Theme.of(context).colorScheme.primary,
                          ),
                          onSelected: (value) async {
                            if (value == '__unlink_audio__') {
                              await _stopReleaseTrackPlayback(i);
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = null);
                            } else {
                              if (_releaseTrackMediaIds[i] != value) {
                                await _stopReleaseTrackPlayback(i);
                              }
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = value);
                            }
                          },
                          itemBuilder: (context) => [
                            ...widget.audioFiles.map((file) => PopupMenuItem<String?>(
                              value: file['id'].toString(),
                              child: Text(
                                file['original_name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                            if (_releaseTrackMediaIds[i] != null)
                              const PopupMenuItem<String?>(
                                value: '__unlink_audio__',
                                child: Row(
                                  children: [
                                    Icon(Icons.link_off_rounded, size: 18),
                                    SizedBox(width: 9),
                                    Text('Unlink audio'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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
                    labelText: 'ISRC',
                    border: OutlineInputBorder(),
                    constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI Content',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              Switch(
                value: _releaseTrackAiGenerated[i] == 'Yes',
                onChanged: (value) => setState(
                  () => _releaseTrackAiGenerated[i] = value ? 'Yes' : 'No',
                ),
              ),
            ],
          ),
          if (_releaseType == 'compilation') ...[
            _dropdown<String>('Track Artist', _releaseTrackArtistModes[i], const [
              DropdownMenuItem(value: 'release', child: Text('Release Artist')),
              DropdownMenuItem(value: 'other', child: Text('Other Artist')),
            ], (value) => setState(() {
              _releaseTrackArtistModes[i] = value ?? 'release';
              if (_releaseTrackArtistModes[i] == 'release') _releaseTrackArtistIds[i] = null;
            })),
            if (_releaseTrackArtistModes[i] == 'other')
              _releaseArtistDropdown('Other Artist', _releaseTrackArtistIds[i],
                (value) => setState(() => _releaseTrackArtistIds[i] = value)),
          ] else
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Track Artist', border: OutlineInputBorder(),
                constraints: BoxConstraints.tightFor(height: 52), isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(_artistName(_releaseMainArtistId)),
            ),
          Row(children: [
            Expanded(child: _releaseArtistDropdown('Composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseArtistDropdown('Lyricist', _releaseTrackLyricistIds[i],
              (value) => setState(() => _releaseTrackLyricistIds[i] = value))),
          ]),
          _releaseArtistDropdown('Feature Artist', _releaseTrackFeatureArtistIds[i],
            (value) => setState(() => _releaseTrackFeatureArtistIds[i] = value)),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackAiGenerated.removeAt(i);
                _releaseTrackArtistModes.removeAt(i);
                _releaseTrackArtistIds.removeAt(i);
                _releaseTrackComposerIds.removeAt(i);
                _releaseTrackLyricistIds.removeAt(i);
                _releaseTrackFeatureArtistIds.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () async {
          final isrcController = TextEditingController();
          setState(() {
            _releaseTrackTitles.add(TextEditingController());
            _releaseTrackIsrcs.add(isrcController);
            _releaseTrackMediaIds.add(null);
            _releaseTrackIds.add(null);
            _releaseTrackAiGenerated.add(null);
            _releaseTrackArtistModes.add('release');
            _releaseTrackArtistIds.add(null);
            _releaseTrackComposerIds.add(null);
            _releaseTrackLyricistIds.add(null);
            _releaseTrackFeatureArtistIds.add(null);
          });
          try {
            final code = widget.onGenerateIsrc == null
                ? _generateInternalIsrcReference()
                : await widget.onGenerateIsrc!();
            if (mounted && isrcController.text.trim().isEmpty) {
              setState(() => isrcController.text = code);
            }
          } catch (error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not generate ISRC: $error')),
              );
            }
          }
        },
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  void _addMedleyComposition({bool notify = true}) {
    void add() => _medleyCompositions.add({
      'title': TextEditingController(),
      'composer': TextEditingController(),
    });
    if (notify && mounted) {
      setState(add);
    } else {
      add();
    }
  }

  Widget _compositionTypeSelector() => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: const [
          ButtonSegment(value: 'original', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Original', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'adaptation', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Adaptation', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'arrangement', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Arrangement', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'medley', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Medley', maxLines: 1, softWrap: false))),
        ],
        selected: {_compositionType},
        onSelectionChanged: (selection) => setState(() {
          _compositionType = selection.first;
          if (_compositionType == 'medley' && _medleyCompositions.length < 2) {
            _addMedleyComposition(notify: false);
          }
        }),
      ),
    ),
  );

  List<Widget> _medleyCompositionFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text('Included Compositions', style: TextStyle(fontWeight: FontWeight.w600)),
    ),
    for (var i = 0; i < _medleyCompositions.length; i++)
      Padding(
        padding: EdgeInsets.zero,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 6, child: TextFormField(
            controller: _medleyCompositions[i]['title'],
            decoration: InputDecoration(
              labelText: 'Composition ${i + 1} title',
              border: const OutlineInputBorder(),
              constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            validator: (value) => _compositionType == 'medley' && (value == null || value.trim().isEmpty)
                ? 'Required' : null,
          )),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: TextFormField(
            controller: _medleyCompositions[i]['composer'],
            decoration: const InputDecoration(
              labelText: 'Composer',
              border: OutlineInputBorder(),
              constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          if (_medleyCompositions.length > 2)
            IconButton(
              tooltip: 'Remove composition',
              onPressed: () => setState(() {
                final removed = _medleyCompositions.removeAt(i);
                removed['title']!.dispose();
                removed['composer']!.dispose();
              }),
              icon: const Icon(Icons.remove_circle_outline),
            ),
        ]),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _addMedleyComposition(),
        icon: const Icon(Icons.add),
        label: const Text('Add composition'),
      ),
    ),
  ];


  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistPhotoField(),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address'),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', capitalization: TextCapitalization.none),
          _field(_notes, 'Notes / Biography', lines: 2),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value), required: true),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Release':
        return [
          Padding(
            // The parent ListView already provides the same 18px horizontal
            // and 8px top inset used by the Royalty selector.
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  ),
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Single', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'ep',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('EP', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'album',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Album', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'compilation',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Compilation', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_releaseType},
                onSelectionChanged: (selection) => setState(() {
                  _releaseType = selection.first;
                  if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
                    for (final controller in _releaseTrackTitles.skip(1)) {
                      controller.dispose();
                    }
                    for (final controller in _releaseTrackIsrcs.skip(1)) {
                      controller.dispose();
                    }
                    _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
                    _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
                    _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
                    _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
                    _releaseTrackAiGenerated.removeRange(1, _releaseTrackAiGenerated.length);
                    _releaseTrackArtistModes.removeRange(1, _releaseTrackArtistModes.length);
                    _releaseTrackArtistIds.removeRange(1, _releaseTrackArtistIds.length);
                    _releaseTrackComposerIds.removeRange(1, _releaseTrackComposerIds.length);
                    _releaseTrackLyricistIds.removeRange(1, _releaseTrackLyricistIds.length);
                    _releaseTrackFeatureArtistIds.removeRange(1, _releaseTrackFeatureArtistIds.length);
                  }
                }),
              ),
            ),
          ),
          _releaseTitleField(),
          LayoutBuilder(
            builder: (context, constraints) {
              final artworkSize = (constraints.maxWidth - 10) * 0.4;
              final fieldHeight = (artworkSize - 16) / 3;
              final inputPadding = const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: artworkSize,
                      child: Column(
                        children: [
                          SizedBox(
                            height: fieldHeight,
                            child: TextFormField(
                              controller: _upc,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'UPC',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _distributorId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Distributor',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No distributor'),
                                ),
                                ...widget.distributors.map(
                                  (r) => DropdownMenuItem<String?>(
                                    value: r['id'].toString(),
                                    child: Text(
                                      r['name'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _distributorId = value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _releaseMainArtistId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Main Artist',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(height: fieldHeight),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Select artist'),
                                ),
                                ..._availableArtists.map(
                                  (artist) => DropdownMenuItem<String?>(
                                    value: artist['id']?.toString(),
                                    child: Text(
                                      artist['display_name']?.toString() ?? '',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _releaseMainArtistId = value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      width: artworkSize,
                      height: artworkSize,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: _pickArtwork,
                                child: _artworkPath == null
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 30,
                                          ),
                                          SizedBox(height: 6),
                                          Text(
                                            'Add Artwork',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 12),
                                          ),
                                        ],
                                      )
                                    : Image.file(
                                        File(_artworkPath!),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Center(
                                          child: Text(
                                            'Preview unavailable',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (_artworkPath != null)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Remove artwork',
                                  onPressed: () => setState(() {
                                    _artworkPath = null;
                                    _clearArtwork = true;
                                  }),
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Minimum 1400 × 1400 px',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          Padding(
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 1,
                  child: _dropdown<String?>('Label (optional)', _labelId, [
                    const DropdownMenuItem<String?>(value: null, child: Text('No label')),
                    ...widget.labels.map((r) => DropdownMenuItem<String?>(
                      value: r['id'].toString(),
                      child: Text(r['name'].toString(), overflow: TextOverflow.ellipsis),
                    )),
                  ], (v) => setState(() {
                    _labelId = v;
                    final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
                    _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
                  })),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      border: OutlineInputBorder(),
                      constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    child: Text(
                      () {
                        final matches = widget.companies.where(
                          (company) => company['id']?.toString() == _companyId,
                        ).toList();
                        return matches.isEmpty ? '—' : matches.first['name'].toString();
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Composition': {
    final fields = <Widget>[
      _compositionTypeSelector(),
      _field(_name, 'Composition title', required: true),
    ];
    switch (_compositionType) {
      case 'adaptation':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_adaptationDetails, 'Adaptation Details'),
        ]);
        break;
      case 'arrangement':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_arrangementDetails, 'Arrangement Details'),
        ]);
        break;
      case 'medley':
        fields.addAll(_medleyCompositionFields());
        break;
    }
    fields.add(Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _iswcField()),
        const SizedBox(width: 10),
        Expanded(child: _publisherField()),
      ],
    ));
    fields.addAll(_compositionCreditFields());
    fields.add(_field(_notes, 'Notes', lines: 2));
        return fields;
      }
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
    'mainArtistId': _releaseMainArtistId,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'mediaFileId': _releaseTrackMediaIds[i],
      'aiGenerated': _releaseTrackAiGenerated[i] == 'Yes' ? true : _releaseTrackAiGenerated[i] == 'No' ? false : null,
      'artistSource': _releaseType == 'compilation' ? _releaseTrackArtistModes[i] : 'release',
      'artistId': _releaseType == 'compilation' && _releaseTrackArtistModes[i] == 'other' ? _releaseTrackArtistIds[i] : null,
      'composerArtistId': _releaseTrackComposerIds[i],
      'lyricistArtistId': _releaseTrackLyricistIds[i],
      'featureArtistId': _releaseTrackFeatureArtistIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') ...{
      'compositionType': _compositionType,
      'originalWorkTitle': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalWorkTitle.text.trim() : '',
      'originalComposer': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalComposer.text.trim() : '',
      'adaptationDetails': _compositionType == 'adaptation' ? _adaptationDetails.text.trim() : '',
      'arrangementDetails': _compositionType == 'arrangement' ? _arrangementDetails.text.trim() : '',
      'includedCompositions': _compositionType == 'medley'
          ? jsonEncode(_medleyCompositions.map((row) => {
              'title': row['title']!.text.trim(),
              'composer': row['composer']!.text.trim(),
            }).where((row) => (row['title'] as String).isNotEmpty).toList())
          : '[]',
      'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    },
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
    if (widget.kind == 'Release' && _name.text.trim().isEmpty) {
      setState(() => _releaseTitleRequiredError = true);
      return;
    }
    setState(() => _showValidationErrors = true);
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
        _releaseTrackAiGenerated[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
      _compositionType = 'original';
      _originalWorkTitle.clear();
      _originalComposer.clear();
      _adaptationDetails.clear();
      _arrangementDetails.clear();
      for (final row in _medleyCompositions) {
        row['title']!.clear();
        row['composer']!.clear();
      }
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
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
).hasMatch(_iswc.text.trim().toUpperCase())
            ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
        errorStyle: const TextStyle(height: 0, fontSize: 0),
        constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      onChanged: (_) { if (_showValidationErrors) setState(() {}); },
      validator: (value) {
        final code = value?.trim().toUpperCase() ?? '';
        if (code.isEmpty) return null;
        return RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]
    ),
  );

  Widget _publisherField() => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
        constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
    const Padding(padding: EdgeInsets.only(top: 0, bottom: 0), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _toggleReleaseTrackPlayback(int index) async {
    final mediaId = _releaseTrackMediaIds[index];
    if (mediaId == null) return;
    if (_playingReleaseTrackIndex == index) {
      await _releaseTrackPlayer.pause();
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
      return;
    }
    final matches = widget.audioFiles.where((file) => file['id']?.toString() == mediaId).toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file is no longer available.')),
      );
      return;
    }
    final path = matches.first['storage_path']?.toString();
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file path is unavailable.')),
      );
      return;
    }
    try {
      await _releaseTrackPlayer.stop();
      if (!await StorageManager().fileExists(path)) {
        throw StateError('The audio file could not be found.');
      }
      await _releaseTrackPlayer.play(DeviceFileSource(path));
      if (mounted) setState(() => _playingReleaseTrackIndex = index);
    } catch (error) {
      if (mounted) {
        setState(() => _playingReleaseTrackIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play audio: $error')),
        );
      }
    }
  }

  Future<void> _stopReleaseTrackPlayback(int index) async {
    if (_playingReleaseTrackIndex != index) return;
    await _releaseTrackPlayer.stop();
    if (mounted) setState(() => _playingReleaseTrackIndex = null);
  }

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: EdgeInsets.zero,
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
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_releaseTrackMediaIds[i] != null)
                          IconButton(
                            tooltip: _playingReleaseTrackIndex == i ? 'Pause track audio' : 'Play track audio',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _toggleReleaseTrackPlayback(i),
                            icon: Icon(_playingReleaseTrackIndex == i
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded),
                          ),
                        PopupMenuButton<String?>(
                          tooltip: _releaseTrackMediaIds[i] == null ? 'Select audio file' : 'Change or unlink audio',
                          icon: Icon(
                            Icons.audio_file_outlined,
                            color: _releaseTrackMediaIds[i] == null
                                ? null
                                : Theme.of(context).colorScheme.primary,
                          ),
                          onSelected: (value) async {
                            if (value == '__unlink_audio__') {
                              await _stopReleaseTrackPlayback(i);
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = null);
                            } else {
                              if (_releaseTrackMediaIds[i] != value) {
                                await _stopReleaseTrackPlayback(i);
                              }
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = value);
                            }
                          },
                          itemBuilder: (context) => [
                            ...widget.audioFiles.map((file) => PopupMenuItem<String?>(
                              value: file['id'].toString(),
                              child: Text(
                                file['original_name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                            if (_releaseTrackMediaIds[i] != null)
                              const PopupMenuItem<String?>(
                                value: '__unlink_audio__',
                                child: Row(
                                  children: [
                                    Icon(Icons.link_off_rounded, size: 18),
                                    SizedBox(width: 9),
                                    Text('Unlink audio'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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
                    labelText: 'ISRC',
                    border: OutlineInputBorder(),
                    constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI Content',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              Switch(
                value: _releaseTrackAiGenerated[i] == 'Yes',
                onChanged: (value) => setState(
                  () => _releaseTrackAiGenerated[i] = value ? 'Yes' : 'No',
                ),
              ),
            ],
          ),
          if (_releaseType == 'compilation') ...[
            _dropdown<String>('Track Artist', _releaseTrackArtistModes[i], const [
              DropdownMenuItem(value: 'release', child: Text('Release Artist')),
              DropdownMenuItem(value: 'other', child: Text('Other Artist')),
            ], (value) => setState(() {
              _releaseTrackArtistModes[i] = value ?? 'release';
              if (_releaseTrackArtistModes[i] == 'release') _releaseTrackArtistIds[i] = null;
            })),
            if (_releaseTrackArtistModes[i] == 'other')
              _releaseArtistDropdown('Other Artist', _releaseTrackArtistIds[i],
                (value) => setState(() => _releaseTrackArtistIds[i] = value)),
          ] else
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Track Artist', border: OutlineInputBorder(),
                constraints: BoxConstraints.tightFor(height: 52), isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(_artistName(_releaseMainArtistId)),
            ),
          Row(children: [
            Expanded(child: _releaseArtistDropdown('Composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseArtistDropdown('Lyricist', _releaseTrackLyricistIds[i],
              (value) => setState(() => _releaseTrackLyricistIds[i] = value))),
          ]),
          _releaseArtistDropdown('Feature Artist', _releaseTrackFeatureArtistIds[i],
            (value) => setState(() => _releaseTrackFeatureArtistIds[i] = value)),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackAiGenerated.removeAt(i);
                _releaseTrackArtistModes.removeAt(i);
                _releaseTrackArtistIds.removeAt(i);
                _releaseTrackComposerIds.removeAt(i);
                _releaseTrackLyricistIds.removeAt(i);
                _releaseTrackFeatureArtistIds.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () async {
          final isrcController = TextEditingController();
          setState(() {
            _releaseTrackTitles.add(TextEditingController());
            _releaseTrackIsrcs.add(isrcController);
            _releaseTrackMediaIds.add(null);
            _releaseTrackIds.add(null);
            _releaseTrackAiGenerated.add(null);
            _releaseTrackArtistModes.add('release');
            _releaseTrackArtistIds.add(null);
            _releaseTrackComposerIds.add(null);
            _releaseTrackLyricistIds.add(null);
            _releaseTrackFeatureArtistIds.add(null);
          });
          try {
            final code = widget.onGenerateIsrc == null
                ? _generateInternalIsrcReference()
                : await widget.onGenerateIsrc!();
            if (mounted && isrcController.text.trim().isEmpty) {
              setState(() => isrcController.text = code);
            }
          } catch (error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not generate ISRC: $error')),
              );
            }
          }
        },
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  void _addMedleyComposition({bool notify = true}) {
    void add() => _medleyCompositions.add({
      'title': TextEditingController(),
      'composer': TextEditingController(),
    });
    if (notify && mounted) {
      setState(add);
    } else {
      add();
    }
  }

  Widget _compositionTypeSelector() => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: const [
          ButtonSegment(value: 'original', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Original', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'adaptation', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Adaptation', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'arrangement', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Arrangement', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'medley', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Medley', maxLines: 1, softWrap: false))),
        ],
        selected: {_compositionType},
        onSelectionChanged: (selection) => setState(() {
          _compositionType = selection.first;
          if (_compositionType == 'medley' && _medleyCompositions.length < 2) {
            _addMedleyComposition(notify: false);
          }
        }),
      ),
    ),
  );

  List<Widget> _medleyCompositionFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text('Included Compositions', style: TextStyle(fontWeight: FontWeight.w600)),
    ),
    for (var i = 0; i < _medleyCompositions.length; i++)
      Padding(
        padding: EdgeInsets.zero,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 6, child: TextFormField(
            controller: _medleyCompositions[i]['title'],
            decoration: InputDecoration(
              labelText: 'Composition ${i + 1} title',
              border: const OutlineInputBorder(),
              constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            validator: (value) => _compositionType == 'medley' && (value == null || value.trim().isEmpty)
                ? 'Required' : null,
          )),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: TextFormField(
            controller: _medleyCompositions[i]['composer'],
            decoration: const InputDecoration(
              labelText: 'Composer',
              border: OutlineInputBorder(),
              constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          if (_medleyCompositions.length > 2)
            IconButton(
              tooltip: 'Remove composition',
              onPressed: () => setState(() {
                final removed = _medleyCompositions.removeAt(i);
                removed['title']!.dispose();
                removed['composer']!.dispose();
              }),
              icon: const Icon(Icons.remove_circle_outline),
            ),
        ]),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _addMedleyComposition(),
        icon: const Icon(Icons.add),
        label: const Text('Add composition'),
      ),
    ),
  ];


  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistPhotoField(),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address'),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', capitalization: TextCapitalization.none),
          _field(_notes, 'Notes / Biography', lines: 2),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value), required: true),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Release':
        return [
          Padding(
            // The parent ListView already provides the same 18px horizontal
            // and 8px top inset used by the Royalty selector.
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  ),
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Single', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'ep',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('EP', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'album',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Album', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'compilation',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Compilation', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_releaseType},
                onSelectionChanged: (selection) => setState(() {
                  _releaseType = selection.first;
                  if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
                    for (final controller in _releaseTrackTitles.skip(1)) {
                      controller.dispose();
                    }
                    for (final controller in _releaseTrackIsrcs.skip(1)) {
                      controller.dispose();
                    }
                    _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
                    _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
                    _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
                    _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
                    _releaseTrackAiGenerated.removeRange(1, _releaseTrackAiGenerated.length);
                    _releaseTrackArtistModes.removeRange(1, _releaseTrackArtistModes.length);
                    _releaseTrackArtistIds.removeRange(1, _releaseTrackArtistIds.length);
                    _releaseTrackComposerIds.removeRange(1, _releaseTrackComposerIds.length);
                    _releaseTrackLyricistIds.removeRange(1, _releaseTrackLyricistIds.length);
                    _releaseTrackFeatureArtistIds.removeRange(1, _releaseTrackFeatureArtistIds.length);
                  }
                }),
              ),
            ),
          ),
          _releaseTitleField(),
          LayoutBuilder(
            builder: (context, constraints) {
              final artworkSize = (constraints.maxWidth - 10) * 0.4;
              final fieldHeight = (artworkSize - 16) / 3;
              final inputPadding = const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: artworkSize,
                      child: Column(
                        children: [
                          SizedBox(
                            height: fieldHeight,
                            child: TextFormField(
                              controller: _upc,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'UPC',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _distributorId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Distributor',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No distributor'),
                                ),
                                ...widget.distributors.map(
                                  (r) => DropdownMenuItem<String?>(
                                    value: r['id'].toString(),
                                    child: Text(
                                      r['name'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _distributorId = value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _releaseMainArtistId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Main Artist',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(height: fieldHeight),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Select artist'),
                                ),
                                ..._availableArtists.map(
                                  (artist) => DropdownMenuItem<String?>(
                                    value: artist['id']?.toString(),
                                    child: Text(
                                      artist['display_name']?.toString() ?? '',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _releaseMainArtistId = value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      width: artworkSize,
                      height: artworkSize,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: _pickArtwork,
                                child: _artworkPath == null
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 30,
                                          ),
                                          SizedBox(height: 6),
                                          Text(
                                            'Add Artwork',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 12),
                                          ),
                                        ],
                                      )
                                    : Image.file(
                                        File(_artworkPath!),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Center(
                                          child: Text(
                                            'Preview unavailable',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (_artworkPath != null)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Remove artwork',
                                  onPressed: () => setState(() {
                                    _artworkPath = null;
                                    _clearArtwork = true;
                                  }),
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Minimum 1400 × 1400 px',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          Padding(
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 1,
                  child: _dropdown<String?>('Label (optional)', _labelId, [
                    const DropdownMenuItem<String?>(value: null, child: Text('No label')),
                    ...widget.labels.map((r) => DropdownMenuItem<String?>(
                      value: r['id'].toString(),
                      child: Text(r['name'].toString(), overflow: TextOverflow.ellipsis),
                    )),
                  ], (v) => setState(() {
                    _labelId = v;
                    final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
                    _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
                  })),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      border: OutlineInputBorder(),
                      constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    child: Text(
                      () {
                        final matches = widget.companies.where(
                          (company) => company['id']?.toString() == _companyId,
                        ).toList();
                        return matches.isEmpty ? '—' : matches.first['name'].toString();
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Composition': {
    final fields = <Widget>[
      _compositionTypeSelector(),
      _field(_name, 'Composition title', required: true),
    ];
    switch (_compositionType) {
      case 'adaptation':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_adaptationDetails, 'Adaptation Details'),
        ]);
        break;
      case 'arrangement':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_arrangementDetails, 'Arrangement Details'),
        ]);
        break;
      case 'medley':
        fields.addAll(_medleyCompositionFields());
        break;
    }
    fields.add(Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _iswcField()),
        const SizedBox(width: 10),
        Expanded(child: _publisherField()),
      ],
    ));
    fields.addAll(_compositionCreditFields());
    fields.add(_field(_notes, 'Notes', lines: 2));
        return fields;
      }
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
    'mainArtistId': _releaseMainArtistId,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'mediaFileId': _releaseTrackMediaIds[i],
      'aiGenerated': _releaseTrackAiGenerated[i] == 'Yes' ? true : _releaseTrackAiGenerated[i] == 'No' ? false : null,
      'artistSource': _releaseType == 'compilation' ? _releaseTrackArtistModes[i] : 'release',
      'artistId': _releaseType == 'compilation' && _releaseTrackArtistModes[i] == 'other' ? _releaseTrackArtistIds[i] : null,
      'composerArtistId': _releaseTrackComposerIds[i],
      'lyricistArtistId': _releaseTrackLyricistIds[i],
      'featureArtistId': _releaseTrackFeatureArtistIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') ...{
      'compositionType': _compositionType,
      'originalWorkTitle': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalWorkTitle.text.trim() : '',
      'originalComposer': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalComposer.text.trim() : '',
      'adaptationDetails': _compositionType == 'adaptation' ? _adaptationDetails.text.trim() : '',
      'arrangementDetails': _compositionType == 'arrangement' ? _arrangementDetails.text.trim() : '',
      'includedCompositions': _compositionType == 'medley'
          ? jsonEncode(_medleyCompositions.map((row) => {
              'title': row['title']!.text.trim(),
              'composer': row['composer']!.text.trim(),
            }).where((row) => (row['title'] as String).isNotEmpty).toList())
          : '[]',
      'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    },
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
    if (widget.kind == 'Release' && _name.text.trim().isEmpty) {
      setState(() => _releaseTitleRequiredError = true);
      return;
    }
    setState(() => _showValidationErrors = true);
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
        _releaseTrackAiGenerated[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
      _compositionType = 'original';
      _originalWorkTitle.clear();
      _originalComposer.clear();
      _adaptationDetails.clear();
      _arrangementDetails.clear();
      for (final row in _medleyCompositions) {
        row['title']!.clear();
        row['composer']!.clear();
      }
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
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
            ? null : 'Use the format T-XXX.XXX.XXX-X';
      },
    ),
  );

  Widget _publisherField() => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Publisher / Publishing Company',
        border: OutlineInputBorder(),
        constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
    const Padding(padding: EdgeInsets.only(top: 0, bottom: 0), child: Text('Composition credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    _creditField('composer'),
    _creditField('lyricist'),
  ];

  Future<void> _toggleReleaseTrackPlayback(int index) async {
    final mediaId = _releaseTrackMediaIds[index];
    if (mediaId == null) return;
    if (_playingReleaseTrackIndex == index) {
      await _releaseTrackPlayer.pause();
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
      return;
    }
    final matches = widget.audioFiles.where((file) => file['id']?.toString() == mediaId).toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file is no longer available.')),
      );
      return;
    }
    final path = matches.first['storage_path']?.toString();
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The linked audio file path is unavailable.')),
      );
      return;
    }
    try {
      await _releaseTrackPlayer.stop();
      if (!await StorageManager().fileExists(path)) {
        throw StateError('The audio file could not be found.');
      }
      await _releaseTrackPlayer.play(DeviceFileSource(path));
      if (mounted) setState(() => _playingReleaseTrackIndex = index);
    } catch (error) {
      if (mounted) {
        setState(() => _playingReleaseTrackIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play audio: $error')),
        );
      }
    }
  }

  Future<void> _stopReleaseTrackPlayback(int index) async {
    if (_playingReleaseTrackIndex != index) return;
    await _releaseTrackPlayer.stop();
    if (mounted) setState(() => _playingReleaseTrackIndex = null);
  }

  List<Widget> _releaseTrackFields() => [
    for (var i = 0; i < _releaseTrackTitles.length; i++)
      Padding(
        padding: EdgeInsets.zero,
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
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_releaseTrackMediaIds[i] != null)
                          IconButton(
                            tooltip: _playingReleaseTrackIndex == i ? 'Pause track audio' : 'Play track audio',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _toggleReleaseTrackPlayback(i),
                            icon: Icon(_playingReleaseTrackIndex == i
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded),
                          ),
                        PopupMenuButton<String?>(
                          tooltip: _releaseTrackMediaIds[i] == null ? 'Select audio file' : 'Change or unlink audio',
                          icon: Icon(
                            Icons.audio_file_outlined,
                            color: _releaseTrackMediaIds[i] == null
                                ? null
                                : Theme.of(context).colorScheme.primary,
                          ),
                          onSelected: (value) async {
                            if (value == '__unlink_audio__') {
                              await _stopReleaseTrackPlayback(i);
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = null);
                            } else {
                              if (_releaseTrackMediaIds[i] != value) {
                                await _stopReleaseTrackPlayback(i);
                              }
                              if (mounted) setState(() => _releaseTrackMediaIds[i] = value);
                            }
                          },
                          itemBuilder: (context) => [
                            ...widget.audioFiles.map((file) => PopupMenuItem<String?>(
                              value: file['id'].toString(),
                              child: Text(
                                file['original_name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                            if (_releaseTrackMediaIds[i] != null)
                              const PopupMenuItem<String?>(
                                value: '__unlink_audio__',
                                child: Row(
                                  children: [
                                    Icon(Icons.link_off_rounded, size: 18),
                                    SizedBox(width: 9),
                                    Text('Unlink audio'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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
                    labelText: 'ISRC',
                    border: OutlineInputBorder(),
                    constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI Content',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              Switch(
                value: _releaseTrackAiGenerated[i] == 'Yes',
                onChanged: (value) => setState(
                  () => _releaseTrackAiGenerated[i] = value ? 'Yes' : 'No',
                ),
              ),
            ],
          ),
          if (_releaseType == 'compilation') ...[
            _dropdown<String>('Track Artist', _releaseTrackArtistModes[i], const [
              DropdownMenuItem(value: 'release', child: Text('Release Artist')),
              DropdownMenuItem(value: 'other', child: Text('Other Artist')),
            ], (value) => setState(() {
              _releaseTrackArtistModes[i] = value ?? 'release';
              if (_releaseTrackArtistModes[i] == 'release') _releaseTrackArtistIds[i] = null;
            })),
            if (_releaseTrackArtistModes[i] == 'other')
              _releaseArtistDropdown('Other Artist', _releaseTrackArtistIds[i],
                (value) => setState(() => _releaseTrackArtistIds[i] = value)),
          ] else
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Track Artist', border: OutlineInputBorder(),
                constraints: BoxConstraints.tightFor(height: 52), isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(_artistName(_releaseMainArtistId)),
            ),
          Row(children: [
            Expanded(child: _releaseArtistDropdown('Composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseArtistDropdown('Lyricist', _releaseTrackLyricistIds[i],
              (value) => setState(() => _releaseTrackLyricistIds[i] = value))),
          ]),
          _releaseArtistDropdown('Feature Artist', _releaseTrackFeatureArtistIds[i],
            (value) => setState(() => _releaseTrackFeatureArtistIds[i] = value)),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: 'Remove track',
              onPressed: () => setState(() {
                _releaseTrackTitles.removeAt(i).dispose();
                _releaseTrackIsrcs.removeAt(i).dispose();
                _releaseTrackMediaIds.removeAt(i);
                _releaseTrackIds.removeAt(i);
                _releaseTrackAiGenerated.removeAt(i);
                _releaseTrackArtistModes.removeAt(i);
                _releaseTrackArtistIds.removeAt(i);
                _releaseTrackComposerIds.removeAt(i);
                _releaseTrackLyricistIds.removeAt(i);
                _releaseTrackFeatureArtistIds.removeAt(i);
              }),
              icon: const Icon(Icons.remove_circle_outline),
            )),
        ]),
      ),
    if (_releaseType != 'single')
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () async {
          final isrcController = TextEditingController();
          setState(() {
            _releaseTrackTitles.add(TextEditingController());
            _releaseTrackIsrcs.add(isrcController);
            _releaseTrackMediaIds.add(null);
            _releaseTrackIds.add(null);
            _releaseTrackAiGenerated.add(null);
            _releaseTrackArtistModes.add('release');
            _releaseTrackArtistIds.add(null);
            _releaseTrackComposerIds.add(null);
            _releaseTrackLyricistIds.add(null);
            _releaseTrackFeatureArtistIds.add(null);
          });
          try {
            final code = widget.onGenerateIsrc == null
                ? _generateInternalIsrcReference()
                : await widget.onGenerateIsrc!();
            if (mounted && isrcController.text.trim().isEmpty) {
              setState(() => isrcController.text = code);
            }
          } catch (error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not generate ISRC: $error')),
              );
            }
          }
        },
        icon: const Icon(Icons.add), label: const Text('Add track'),
      )),
  ];

  void _addMedleyComposition({bool notify = true}) {
    void add() => _medleyCompositions.add({
      'title': TextEditingController(),
      'composer': TextEditingController(),
    });
    if (notify && mounted) {
      setState(add);
    } else {
      add();
    }
  }

  Widget _compositionTypeSelector() => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: const [
          ButtonSegment(value: 'original', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Original', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'adaptation', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Adaptation', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'arrangement', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Arrangement', maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'medley', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text('Medley', maxLines: 1, softWrap: false))),
        ],
        selected: {_compositionType},
        onSelectionChanged: (selection) => setState(() {
          _compositionType = selection.first;
          if (_compositionType == 'medley' && _medleyCompositions.length < 2) {
            _addMedleyComposition(notify: false);
          }
        }),
      ),
    ),
  );

  List<Widget> _medleyCompositionFields() => [
    const Padding(
      padding: EdgeInsets.only(top: 4, bottom: 8),
      child: Text('Included Compositions', style: TextStyle(fontWeight: FontWeight.w600)),
    ),
    for (var i = 0; i < _medleyCompositions.length; i++)
      Padding(
        padding: EdgeInsets.zero,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 6, child: TextFormField(
            controller: _medleyCompositions[i]['title'],
            decoration: InputDecoration(
              labelText: 'Composition ${i + 1} title',
              border: const OutlineInputBorder(),
              constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            validator: (value) => _compositionType == 'medley' && (value == null || value.trim().isEmpty)
                ? 'Required' : null,
          )),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: TextFormField(
            controller: _medleyCompositions[i]['composer'],
            decoration: const InputDecoration(
              labelText: 'Composer',
              border: OutlineInputBorder(),
              constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          if (_medleyCompositions.length > 2)
            IconButton(
              tooltip: 'Remove composition',
              onPressed: () => setState(() {
                final removed = _medleyCompositions.removeAt(i);
                removed['title']!.dispose();
                removed['composer']!.dispose();
              }),
              icon: const Icon(Icons.remove_circle_outline),
            ),
        ]),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _addMedleyComposition(),
        icon: const Icon(Icons.add),
        label: const Text('Add composition'),
      ),
    ),
  ];


  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistPhotoField(),
          _field(_name, 'Artist Name', required: true),
          _field(_legal, 'Legal / Stage Name'),
          _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_address, 'Address'),
          _field(_city, 'City'),
          _field(_country, 'Country'),
          _field(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_appleMusicProfile, 'Apple Music Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          _field(_socialMediaLinks, 'Social Media Links', capitalization: TextCapitalization.none),
          _field(_notes, 'Notes / Biography', lines: 2),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('Select Company')),
            ...widget.companies.map((company) => DropdownMenuItem<String?>(
              value: company['id'].toString(), child: Text(company['name'].toString()))),
          ], (value) => setState(() => _labelCompanyId = value), required: true),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Company':
        return [_field(_name, 'Company name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Publisher':
        return [_field(_name, 'Publisher name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Distributor':
        return [_field(_name, 'Distributor name', required: true),
          _field(_contactPerson, 'Contact Person'),
          _field(_email, 'Email', keyboard: TextInputType.emailAddress),
          _field(_phone, 'Phone', keyboard: TextInputType.phone),
          _field(_website, 'Website', keyboard: TextInputType.url),
          _field(_portalUrl, 'Distribution Portal / Account URL', keyboard: TextInputType.url),
          _field(_address, 'Address', lines: 2),
          _field(_country, 'Country'), _field(_notes, 'Notes', lines: 2)];
      case 'Release':
        return [
          Padding(
            // The parent ListView already provides the same 18px horizontal
            // and 8px top inset used by the Royalty selector.
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  ),
                  textStyle: const WidgetStatePropertyAll(
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Single', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'ep',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('EP', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'album',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Album', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'compilation',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Compilation', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_releaseType},
                onSelectionChanged: (selection) => setState(() {
                  _releaseType = selection.first;
                  if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
                    for (final controller in _releaseTrackTitles.skip(1)) {
                      controller.dispose();
                    }
                    for (final controller in _releaseTrackIsrcs.skip(1)) {
                      controller.dispose();
                    }
                    _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
                    _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
                    _releaseTrackMediaIds.removeRange(1, _releaseTrackMediaIds.length);
                    _releaseTrackIds.removeRange(1, _releaseTrackIds.length);
                    _releaseTrackAiGenerated.removeRange(1, _releaseTrackAiGenerated.length);
                    _releaseTrackArtistModes.removeRange(1, _releaseTrackArtistModes.length);
                    _releaseTrackArtistIds.removeRange(1, _releaseTrackArtistIds.length);
                    _releaseTrackComposerIds.removeRange(1, _releaseTrackComposerIds.length);
                    _releaseTrackLyricistIds.removeRange(1, _releaseTrackLyricistIds.length);
                    _releaseTrackFeatureArtistIds.removeRange(1, _releaseTrackFeatureArtistIds.length);
                  }
                }),
              ),
            ),
          ),
          _releaseTitleField(),
          LayoutBuilder(
            builder: (context, constraints) {
              final artworkSize = (constraints.maxWidth - 10) * 0.4;
              final fieldHeight = (artworkSize - 16) / 3;
              final inputPadding = const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: artworkSize,
                      child: Column(
                        children: [
                          SizedBox(
                            height: fieldHeight,
                            child: TextFormField(
                              controller: _upc,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'UPC',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _distributorId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Distributor',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No distributor'),
                                ),
                                ...widget.distributors.map(
                                  (r) => DropdownMenuItem<String?>(
                                    value: r['id'].toString(),
                                    child: Text(
                                      r['name'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _distributorId = value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _releaseMainArtistId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Main Artist',
                                border: const OutlineInputBorder(),
                                constraints: BoxConstraints.tightFor(height: fieldHeight),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Select artist'),
                                ),
                                ..._availableArtists.map(
                                  (artist) => DropdownMenuItem<String?>(
                                    value: artist['id']?.toString(),
                                    child: Text(
                                      artist['display_name']?.toString() ?? '',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(
                                () => _releaseMainArtistId = value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      width: artworkSize,
                      height: artworkSize,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: _pickArtwork,
                                child: _artworkPath == null
                                    ? const Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 30,
                                          ),
                                          SizedBox(height: 6),
                                          Text(
                                            'Add Artwork',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 12),
                                          ),
                                        ],
                                      )
                                    : Image.file(
                                        File(_artworkPath!),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Center(
                                          child: Text(
                                            'Preview unavailable',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (_artworkPath != null)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Remove artwork',
                                  onPressed: () => setState(() {
                                    _artworkPath = null;
                                    _clearArtwork = true;
                                  }),
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Minimum 1400 × 1400 px',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
          ..._releaseTrackFields(),
          _dateField(_date, 'Release date'),
          Padding(
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 1,
                  child: _dropdown<String?>('Label (optional)', _labelId, [
                    const DropdownMenuItem<String?>(value: null, child: Text('No label')),
                    ...widget.labels.map((r) => DropdownMenuItem<String?>(
                      value: r['id'].toString(),
                      child: Text(r['name'].toString(), overflow: TextOverflow.ellipsis),
                    )),
                  ], (v) => setState(() {
                    _labelId = v;
                    final selected = widget.labels.where((label) => label['id']?.toString() == v).toList();
                    _companyId = selected.isEmpty ? null : selected.first['company_id']?.toString();
                  })),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      border: OutlineInputBorder(),
                      constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    child: Text(
                      () {
                        final matches = widget.companies.where(
                          (company) => company['id']?.toString() == _companyId,
                        ).toList();
                        return matches.isEmpty ? '—' : matches.first['name'].toString();
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _field(_notes, 'Notes', lines: 2),
        ];
      case 'Composition': {
    final fields = <Widget>[
      _compositionTypeSelector(),
      _field(_name, 'Composition title', required: true),
    ];
    switch (_compositionType) {
      case 'adaptation':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_adaptationDetails, 'Adaptation Details'),
        ]);
        break;
      case 'arrangement':
        fields.addAll([
          _field(_originalWorkTitle, 'Original Work Title', required: true),
          _field(_originalComposer, 'Original Composer', required: true),
          _field(_arrangementDetails, 'Arrangement Details'),
        ]);
        break;
      case 'medley':
        fields.addAll(_medleyCompositionFields());
        break;
    }
    fields.add(Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _iswcField()),
        const SizedBox(width: 10),
        Expanded(child: _publisherField()),
      ],
    ));
    fields.addAll(_compositionCreditFields());
    fields.add(_field(_notes, 'Notes', lines: 2));
        return fields;
      }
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
    'mainArtistId': _releaseMainArtistId,
    'labelCompanyId': _labelCompanyId,
    'date': _storedDate(_date.text), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'artworkPath': _artworkPath, 'clearArtwork': _clearArtwork,
    'tracks': List.generate(_releaseTrackTitles.length, (i) => {
      'id': _releaseTrackIds[i],
      'title': _releaseTrackTitles[i].text.trim(),
      'isrc': _releaseTrackIsrcs[i].text.trim(),
      'mediaFileId': _releaseTrackMediaIds[i],
      'aiGenerated': _releaseTrackAiGenerated[i] == 'Yes' ? true : _releaseTrackAiGenerated[i] == 'No' ? false : null,
      'artistSource': _releaseType == 'compilation' ? _releaseTrackArtistModes[i] : 'release',
      'artistId': _releaseType == 'compilation' && _releaseTrackArtistModes[i] == 'other' ? _releaseTrackArtistIds[i] : null,
      'composerArtistId': _releaseTrackComposerIds[i],
      'lyricistArtistId': _releaseTrackLyricistIds[i],
      'featureArtistId': _releaseTrackFeatureArtistIds[i],
    }).where((track) => (track['title'] as String).isNotEmpty).toList(),
    if (widget.kind == 'Composition') ...{
      'compositionType': _compositionType,
      'originalWorkTitle': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalWorkTitle.text.trim() : '',
      'originalComposer': ['adaptation', 'arrangement'].contains(_compositionType) ? _originalComposer.text.trim() : '',
      'adaptationDetails': _compositionType == 'adaptation' ? _adaptationDetails.text.trim() : '',
      'arrangementDetails': _compositionType == 'arrangement' ? _arrangementDetails.text.trim() : '',
      'includedCompositions': _compositionType == 'medley'
          ? jsonEncode(_medleyCompositions.map((row) => {
              'title': row['title']!.text.trim(),
              'composer': row['composer']!.text.trim(),
            }).where((row) => (row['title'] as String).isNotEmpty).toList())
          : '[]',
      'credits': _compositionCredits.map((k,v) => MapEntry(k, v.toList())),
    },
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
    if (widget.kind == 'Release' && _name.text.trim().isEmpty) {
      setState(() => _releaseTitleRequiredError = true);
      return;
    }
    setState(() => _showValidationErrors = true);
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
        _releaseTrackAiGenerated[i] = null;
      }
      if (_releaseType == 'single' && _releaseTrackTitles.length > 1) {
        for (final controller in _releaseTrackTitles.skip(1)) { controller.dispose(); }
        for (final controller in _releaseTrackIsrcs.skip(1)) { controller.dispose(); }
        _releaseTrackTitles.removeRange(1, _releaseTrackTitles.length);
        _releaseTrackIsrcs.removeRange(1, _releaseTrackIsrcs.length);
      }
      for (final ids in _compositionCredits.values) { ids.clear(); }
      _compositionType = 'original';
      _originalWorkTitle.clear();
      _originalComposer.clear();
      _adaptationDetails.clear();
      _arrangementDetails.clear();
      for (final row in _medleyCompositions) {
        row['title']!.clear();
        row['composer']!.clear();
      }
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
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
