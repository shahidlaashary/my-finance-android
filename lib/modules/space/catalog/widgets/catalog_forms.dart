import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import '../services/catalog_service.dart';

typedef CatalogFormSave = Future<void> Function(Map<String, Object?> values);
typedef CatalogArtistCreate = Future<List<Map<String, Object?>>> Function(String name);
typedef CatalogContributorCreate = Future<List<Map<String, Object?>>> Function(String role);
typedef CatalogCompanyCreate = Future<List<Map<String, Object?>>> Function(String name);
typedef CatalogPublisherCreate = Future<List<Map<String, Object?>>> Function(String name);

class CatalogForms extends StatefulWidget {
  const CatalogForms({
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
    this.platforms = const [],
    this.territories = const [],
    this.contributors = const [],
    this.onCreateContributor,
    this.onCreateArtist,
    this.onCreateCompany,
    this.onCreatePublisher,
    this.onGenerateIsrc,
    this.onGenerateUpc,
    this.onGenerateIswc,
  });

  final String kind;
  final List<Map<String, Object?>> artists;
  final List<Map<String, Object?>> labels;
  final List<Map<String, Object?>> companies;
  final List<Map<String, Object?>> publishers;
  final List<Map<String, Object?>> distributors;
  final List<Map<String, Object?>> releases;
  final List<Map<String, Object?>> audioFiles;
  final List<Map<String, Object?>> platforms;
  final List<Map<String, Object?>> territories;
  final List<Map<String, Object?>> contributors;
  final CatalogFormSave onSave;
  final Map<String, Object?> initialValues;
  final bool isEditing;
  final CatalogContributorCreate? onCreateContributor;
  final CatalogArtistCreate? onCreateArtist;
  final CatalogCompanyCreate? onCreateCompany;
  final CatalogPublisherCreate? onCreatePublisher;
  final Future<String> Function()? onGenerateIsrc;
  final Future<String> Function()? onGenerateUpc;
  final Future<String> Function()? onGenerateIswc;

  @override
  State<CatalogForms> createState() => _CatalogFormsState();
}

class _CatalogFormsState extends State<CatalogForms> {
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
  final Set<String> _artistRoles = <String>{};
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
  final Set<int> _isrcGeneratingTrackIndexes = <int>{};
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
  final Set<String> _selectedPlatformIds = {};
  final Set<String> _selectedPlatformTerritoryIds = {};
  final Map<String, String> _releasePlatformTerritoryScopes = {};
  final Map<String, Set<String>> _releasePlatformTerritoryIds = {};
  String _platformType = 'streaming';
  bool _platformActive = true;
  String? _artworkPath;
  bool _clearArtwork = false;
  final Map<String, Set<String>> _compositionCredits = {
    'lyricist': {}, 'composer': {},
  };
  bool _saving = false;
  bool _releaseTitleRequiredError = false;
  bool _showValidationErrors = false;
  late List<Map<String, Object?>> _availableContributors;
  late List<Map<String, Object?>> _availableArtists;
  late List<Map<String, Object?>> _availableCompanies;
  late List<Map<String, Object?>> _availablePublishers;

  @override
  void initState() {
    super.initState();
    _releaseTrackPlaybackSubscription = _releaseTrackPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
    });
    _availableContributors = List<Map<String, Object?>>.of(widget.contributors);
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
    final initialArtistRoles = v['artistRoles'];
    if (initialArtistRoles is Iterable) {
      _artistRoles.addAll(initialArtistRoles.map((role) => role.toString())
          .where(CatalogService.contributorRoleOptions.contains));
    } else {
      _artistRoles.addAll((v['artistRoles']?.toString() ?? '')
          .split(',').map((role) => role.trim())
          .where(CatalogService.contributorRoleOptions.contains));
    }
    _artistPhotoPath = v['artistPhotoPath']?.toString();
    _portalUrl.text = v['portalUrl']?.toString() ?? '';
    _date.text = v['date'] == null ? '' : (_parseDateValue(v['date'].toString()) == null ? '' : _displayDate(_parseDateValue(v['date'].toString())!));
    _upc.text = v['upc']?.toString() ?? '';
    _isrc.text = v['isrc']?.toString() ?? '';
    _iswc.text = v['iswc']?.toString() ?? '';
    if (widget.kind == 'Composition' && _iswc.text.trim().isEmpty) {
      _generateCompositionIswc(showMessage: false);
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
          _releaseTrackComposerIds[0] = item['composer_contributor_id']?.toString();
          _releaseTrackLyricistIds[0] = item['lyricist_contributor_id']?.toString();
          _releaseTrackFeatureArtistIds[0] = item['feature_artist_id']?.toString();
        } else {
          _releaseTrackTitles.add(TextEditingController(text: title));
          _releaseTrackIsrcs.add(TextEditingController(text: isrc));
          _releaseTrackMediaIds.add(item['media_file_id']?.toString());
          _releaseTrackIds.add(item['id']?.toString());
          _releaseTrackAiGenerated.add(_aiGeneratedValue(item['ai_generated']));
          _releaseTrackArtistModes.add(item['artist_source']?.toString() == 'other' ? 'other' : 'release');
          _releaseTrackArtistIds.add(item['artist_id']?.toString());
          _releaseTrackComposerIds.add(item['composer_contributor_id']?.toString());
          _releaseTrackLyricistIds.add(item['lyricist_contributor_id']?.toString());
          _releaseTrackFeatureArtistIds.add(item['feature_artist_id']?.toString());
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
    final selectedPlatforms = v['platformIds'];
    if (selectedPlatforms is Iterable) {
      _selectedPlatformIds.addAll(selectedPlatforms.map((value) => value.toString()));
    }
    _platformType = v['platformType']?.toString() ?? 'streaming';
    final selectedTerritories = v['platformTerritoryIds'];
    if (selectedTerritories is Iterable) {
      _selectedPlatformTerritoryIds.addAll(selectedTerritories.map((value) => value.toString()));
    }
    final releasePlatformTerritories = v['releasePlatformTerritories'];
    if (releasePlatformTerritories is Map) {
      for (final entry in releasePlatformTerritories.entries) {
        final platformId = entry.key.toString();
        final config = entry.value;
        if (config is! Map) continue;
        final scope = config['scope']?.toString() ?? 'worldwide';
        _releasePlatformTerritoryScopes[platformId] =
            const {'worldwide', 'regions', 'countries'}.contains(scope)
                ? scope
                : 'worldwide';
        final ids = config['territoryIds'];
        if (ids is Iterable) {
          _releasePlatformTerritoryIds[platformId] =
              ids.map((value) => value.toString()).toSet();
        }
      }
    }
    for (final platformId in _selectedPlatformIds) {
      _releasePlatformTerritoryScopes.putIfAbsent(platformId, () => 'worldwide');
    }
    _platformActive = v['platformActive'] != false && v['platformActive']?.toString() != '0';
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
      _currency,_paidAt,_reference,_iswc,_publisher,_originalWorkTitle,_originalComposer,_adaptationDetails,_arrangementDetails,_createCompanyController,_createPublisherController, ..._releaseTrackTitles, ..._releaseTrackIsrcs]) {
      c.dispose();
    }
    for (final row in _medleyCompositions) {
      row['title']!.dispose();
      row['composer']!.dispose();
    }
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

  Widget _releaseContributorDropdown(
    String role,
    String? value,
    ValueChanged<String?> onChanged,
  ) {
    final contributors = _contributorsForRole(role);
    final validValue = contributors.any((row) => row['id']?.toString() == value)
        ? value
        : null;
    return _dropdown<String?>(
      role == 'composer' ? 'Composer' : 'Lyricist',
      validValue,
      [
        const DropdownMenuItem<String?>(value: null, child: Text('Select Contributor')),
        ...contributors.map((contributor) => DropdownMenuItem<String?>(
          value: contributor['id']?.toString(),
          child: Text(
            contributor['display_name']?.toString() ?? '',
            overflow: TextOverflow.ellipsis,
          ),
        )),
      ],
      onChanged,
    );
  }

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

  Widget _artistHeaderFields() {
    const fieldHeight = 52.0;
    const fieldGap = 8.0;
    const photoSize = fieldHeight * 2 + fieldGap;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _pickArtistPhoto,
          child: SizedBox(
            width: photoSize,
            height: photoSize,
            child: ClipOval(
              child: Material(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: _artistPhotoPath == null
                    ? const Center(
                        child: Icon(Icons.person_add_alt_1_outlined, size: 36),
                      )
                    : Image.file(
                        File(_artistPhotoPath!),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Center(
                          child: Icon(Icons.person_outline, size: 36),
                        ),
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            children: [
              _field(_name, 'Artist Name', required: true),
              const SizedBox(height: fieldGap),
              _field(_legal, 'Legal / Stage Name'),
            ],
          ),
        ),
      ],
    );
  }

  String _creditRoleLabel(String role) => role == 'composer' ? 'Composer' : 'Lyricist';

  List<Map<String, Object?>> _contributorsForRole(String role) {
    final roleLabel = _creditRoleLabel(role).toLowerCase();
    return _availableContributors.where((contributor) {
      final roles = (contributor['contributor_roles']?.toString() ?? '').split(',').map((value) => value.trim().toLowerCase());
      return roles.contains(roleLabel);
    }).toList(growable: false);
  }

  Widget _creditField(String role) {
    final selectedIds = _compositionCredits[role]!;
    final selectedNames = _contributorsForRole(role).where((row) => selectedIds.contains(row['id']?.toString())).map((row) => row['display_name']?.toString() ?? '').where((name) => name.isNotEmpty).toList(growable: false);
    return Padding(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () => _openCreditPicker(role),
        child: InputDecorator(
          isEmpty: selectedNames.isEmpty,
          decoration: InputDecoration(
            labelText: _creditRoleLabel(role),
            hintText: 'Select Contributor',
            border: const OutlineInputBorder(),
            constraints: const BoxConstraints.tightFor(height: 52),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          child: Text(
            selectedNames.join(', '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  Future<void> _openCreditPicker(String role) async {
    final roleContributors = _contributorsForRole(role);
    final selectedIds = Set<String>.of(_compositionCredits[role]!);
    final searchController = TextEditingController();
    await showModalBottomSheet<void>(
      context: context, useRootNavigator: true, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      builder: (sheetContext) {
        var query = '';
        return StatefulBuilder(builder: (sheetContext, setSheetState) {
          final filtered = roleContributors.where((row) => (row['display_name']?.toString() ?? '').toLowerCase().contains(query.toLowerCase())).toList(growable: false);
          return SizedBox(height: MediaQuery.of(sheetContext).size.height * .68, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text('Select ${_creditRoleLabel(role)}', style: Theme.of(sheetContext).textTheme.titleMedium)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: TextField(controller: searchController, onChanged: (value) => setSheetState(() => query = value.trim()), decoration: const InputDecoration(hintText: 'Search contributors', prefixIcon: Icon(Icons.search), border: OutlineInputBorder(), isDense: true))),
            Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 4), child: Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: widget.onCreateContributor == null ? null : () async {
                setState(() { _compositionCredits[role]!..clear()..addAll(selectedIds); });
                Navigator.pop(sheetContext);
                final updated = await widget.onCreateContributor!(role);
                if (!mounted) return;
                final roleLabel = _creditRoleLabel(role).toLowerCase();
                final created = updated.where((row) => (row['contributor_roles']?.toString() ?? '').split(',').map((value) => value.trim().toLowerCase()).contains(roleLabel)).toList();
                setState(() { _availableContributors = List<Map<String, Object?>>.of(updated); if (created.isNotEmpty) _compositionCredits[role]!.add(created.last['id'].toString()); });
              }, icon: const Icon(Icons.add, size: 18), label: const Text('Create Contributor')))),
            const Divider(height: 1),
            Expanded(child: filtered.isEmpty ? Center(child: Text(roleContributors.isEmpty ? 'No ${_creditRoleLabel(role).toLowerCase()} contributors yet.' : 'No contributors found.')) : ListView.builder(
              itemCount: filtered.length, itemBuilder: (context, index) { final row = filtered[index]; final id = row['id'].toString(); return CheckboxListTile(dense: true, value: selectedIds.contains(id), title: Text(row['display_name']?.toString() ?? ''), onChanged: (checked) => setSheetState(() { if (checked == true) { selectedIds.add(id); } else { selectedIds.remove(id); } })); })),
            Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: FilledButton(onPressed: () { setState(() { _compositionCredits[role]!..clear()..addAll(selectedIds); }); Navigator.pop(sheetContext); }, child: const Text('Done'))),
          ]));
        });
      },
    );
    searchController.dispose();
  }
  Future<void> _generateUpc() async {
    final generate = widget.onGenerateUpc;
    if (generate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('UPC generator is unavailable.')),
      );
      return;
    }
    try {
      final code = (await generate()).trim();
      if (!RegExp(r'^[0-9]{12}$').hasMatch(code)) {
        throw StateError('Generated UPC-A must contain 12 digits.');
      }
      if (!mounted) return;
      setState(() => _upc.text = code);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not generate UPC: $error')),
        );
      }
    }
  }

  Future<void> _generateReleaseTrackIsrc(int index) async {
    if (index < 0 || index >= _releaseTrackIsrcs.length || _isrcGeneratingTrackIndexes.contains(index)) return;
    final generate = widget.onGenerateIsrc;
    if (generate == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ISRC generator is unavailable.')));
      return;
    }
    setState(() => _isrcGeneratingTrackIndexes.add(index));
    try {
      final code = (await generate()).trim().toUpperCase();
      if (code.length != 12 || !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(code)) {
        throw StateError('Generated ISRC is not a valid 12-character code.');
      }
      if (!mounted || index >= _releaseTrackIsrcs.length) return;
      setState(() => _releaseTrackIsrcs[index].text = code);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not generate ISRC: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isrcGeneratingTrackIndexes.remove(index));
    }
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

  Future<void> _generateCompositionIswc({bool showMessage = true}) async {
    final generate = widget.onGenerateIswc;
    if (generate == null) return;
    try {
      final code = (await generate()).trim().toUpperCase();
      if (!RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]
    final code = _iswc.text.trim().toUpperCase();
    final invalid = _showValidationErrors && code.isNotEmpty &&
        !RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]$').hasMatch(code);
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(
      color: invalid ? errorColor : Theme.of(context).colorScheme.outline,
    ));
    return Padding(
      padding: EdgeInsets.zero,
      child: TextFormField(
        controller: _iswc,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
          labelText: invalid ? 'Invalid format' : 'ISWC',
          labelStyle: invalid ? TextStyle(color: errorColor) : null,
          floatingLabelStyle: invalid ? TextStyle(color: errorColor) : null,
          border: outline,
          enabledBorder: outline,
          focusedBorder: OutlineInputBorder(borderSide: BorderSide(
            color: invalid ? errorColor : Theme.of(context).colorScheme.primary,
          )),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: const BoxConstraints.tightFor(height: 52),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        onChanged: (_) { if (_showValidationErrors) setState(() {}); },
        validator: (value) {
          final entered = value?.trim().toUpperCase() ?? '';
          if (entered.isEmpty) return null;
          return RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]$').hasMatch(entered)
              ? null : 'Use the format T-XXX.XXX.XXX-X';
        },
      ),
    );
  }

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
                  decoration: InputDecoration(
                    labelText: 'ISRC',
                    border: const OutlineInputBorder(),
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: IconButton(
                      tooltip: _isrcGeneratingTrackIndexes.contains(i) ? 'Generating ISRC' : 'Generate ISRC',
                      icon: _isrcGeneratingTrackIndexes.contains(i)
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.auto_awesome),
                      onPressed: _isrcGeneratingTrackIndexes.contains(i) ? null : () => _generateReleaseTrackIsrc(i),
                    ),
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
            Expanded(child: _releaseContributorDropdown('composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseContributorDropdown('lyricist', _releaseTrackLyricistIds[i],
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
        onPressed: () => setState(() {
          _releaseTrackTitles.add(TextEditingController());
          _releaseTrackIsrcs.add(TextEditingController());
          _releaseTrackMediaIds.add(null);
          _releaseTrackIds.add(null);
          _releaseTrackAiGenerated.add(null);
          _releaseTrackArtistModes.add('release');
          _releaseTrackArtistIds.add(null);
          _releaseTrackComposerIds.add(null);
          _releaseTrackLyricistIds.add(null);
          _releaseTrackFeatureArtistIds.add(null);
        }),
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


  Widget _artistRoleSelector() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Roles', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          multiSelectionEnabled: true,
          emptySelectionAllowed: true,
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          segments: CatalogService.contributorRoleOptions.map((role) =>
            ButtonSegment<String>(value: role, label: Text(role, maxLines: 1, softWrap: false))
          ).toList(growable: false),
          selected: _artistRoles,
          onSelectionChanged: (selection) => setState(() {
            _artistRoles
              ..clear()
              ..addAll(selection);
          }),
        ),
      ),
    ],
  );

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistHeaderFields(),
          _artistRoleSelector(),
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
      case 'Platform':
        return [
          _field(_name, 'Platform name', required: true),
          _dropdown<String>('Platform type', _platformType, const [
            DropdownMenuItem(value: 'streaming', child: Text('Streaming')),
            DropdownMenuItem(value: 'download_store', child: Text('Download Store')),
            DropdownMenuItem(value: 'video_platform', child: Text('Video Platform')),
          ], (value) => setState(() => _platformType = value ?? 'streaming'), required: true),
          _field(_website, 'Website URL', required: false, keyboard: TextInputType.url),
          _platformTerritorySelectionField(),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Active'),
            value: _platformActive, onChanged: (value) => setState(() => _platformActive = value)),
        ];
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
                                          SizedBox(height: 4),
                                          Text(
                                            'Minimum 1400 × 1400 px',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 9),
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
          _platformSelectionField(),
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

  Widget _platformTerritorySelectionField() {
    final selectedNames = widget.territories
        .where((row) => _selectedPlatformTerritoryIds.contains(row['id']?.toString()))
        .map((row) => row['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);

    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: widget.territories.isEmpty ? null : _selectPlatformTerritories,
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Territories',
          helperText: 'Select regions or individual countries.',
          border: OutlineInputBorder(),
          constraints: BoxConstraints(minHeight: 52),
          contentPadding: EdgeInsets.fromLTRB(12, 10, 12, 10),
          suffixIcon: Icon(Icons.arrow_drop_down),
        ),
        child: widget.territories.isEmpty
            ? const Text('No territories added yet.')
            : Text(
                selectedNames.isEmpty
                    ? 'Select regions and countries'
                    : selectedNames.join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
      ),
    );
  }

  Future<void> _selectPlatformTerritories({
    Set<String>? initialSelection,
    String mode = 'all',
    ValueChanged<Set<String>>? onApply,
  }) async {
    final searchController = TextEditingController();
    final regions = widget.territories
        .where((row) => row['territory_type'] == 'region')
        .toList(growable: false);
    final countriesByRegion = <String, List<Map<String, Object?>>>{};
    for (final region in regions) {
      final regionName = region['name']?.toString() ?? '';
      countriesByRegion[regionName] = widget.territories
          .where((row) => row['territory_type'] == 'country' &&
              row['parent_region']?.toString() == regionName)
          .toList(growable: false);
    }
    final selected = Set<String>.of(
      initialSelection ?? _selectedPlatformTerritoryIds,
    );

    try {
      final result = await showDialog<Set<String>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final query = searchController.text.trim().toLowerCase();
            final visibleRegions = regions.where((region) {
              final name = region['name']?.toString() ?? '';
              final countries = countriesByRegion[name] ?? const <Map<String, Object?>>[];
              return query.isEmpty ||
                  name.toLowerCase().contains(query) ||
                  countries.any((country) =>
                      (country['name']?.toString() ?? '').toLowerCase().contains(query));
            }).toList(growable: false);

            void toggleRegion(
              Map<String, Object?> region,
              bool checked,
            ) {
              final regionId = region['id'].toString();
              final regionName = region['name']?.toString() ?? '';
              final countryIds = (countriesByRegion[regionName] ?? const <Map<String, Object?>>[])
                  .map((country) => country['id'].toString());
              setDialogState(() {
                if (checked) {
                  selected
                    ..removeAll(countryIds)
                    ..add(regionId);
                } else {
                  selected
                    ..remove(regionId)
                    ..removeAll(countryIds);
                }
              });
            }

            void toggleCountry(
              Map<String, Object?> region,
              Map<String, Object?> country,
              bool checked,
            ) {
              final regionId = region['id'].toString();
              final regionName = region['name']?.toString() ?? '';
              final countryRows = countriesByRegion[regionName] ?? const <Map<String, Object?>>[];
              final countryId = country['id'].toString();
              setDialogState(() {
                if (selected.remove(regionId)) {
                  selected.addAll(countryRows
                      .map((row) => row['id'].toString())
                      .where((id) => id != countryId));
                }
                if (checked) {
                  selected.add(countryId);
                } else {
                  selected.remove(countryId);
                }
              });
            }

            return AlertDialog(
              title: const Text('Select Territories'),
              content: SizedBox(
                width: 420,
                height: 460,
                child: Column(
                  children: [
                    TextField(
                      controller: searchController,
                      decoration: InputDecoration(
                        hintText: 'Search regions or countries',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            searchController.clear();
                            setDialogState(() {});
                          },
                        ),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(
                        children: visibleRegions.map((region) {
                          final regionName = region['name']?.toString() ?? '';
                          final regionId = region['id'].toString();
                          final allCountries = countriesByRegion[regionName] ??
                              const <Map<String, Object?>>[];
                          final visibleCountries = allCountries.where((country) {
                            return query.isEmpty ||
                                regionName.toLowerCase().contains(query) ||
                                (country['name']?.toString() ?? '')
                                    .toLowerCase().contains(query);
                          }).toList(growable: false);
                          final allSelected = selected.contains(regionId) ||
                              (allCountries.isNotEmpty &&
                                  allCountries.every((country) =>
                                      selected.contains(country['id'].toString())));
                          final someSelected = selected.contains(regionId) ||
                              allCountries.any((country) =>
                                  selected.contains(country['id'].toString()));

                          return ExpansionTile(
                            key: PageStorageKey<String>('store-territory-$regionId'),
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: const EdgeInsets.only(left: 12),
                            initiallyExpanded: query.isNotEmpty,
                            leading: mode == 'countries'
                                ? const SizedBox(width: 40)
                                : Checkbox(
                                    tristate: true,
                                    value: allSelected
                                        ? true
                                        : (someSelected ? null : false),
                                    onChanged: (value) =>
                                        toggleRegion(region, value == true),
                                  ),
                            title: Text(
                              regionName,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            children: mode == 'regions'
                                ? const <Widget>[]
                                : visibleCountries.map((country) {
                                    final countryId = country['id'].toString();
                                    return CheckboxListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(country['name']?.toString() ?? ''),
                                      value: mode == 'all'
                                          ? selected.contains(regionId) ||
                                              selected.contains(countryId)
                                          : selected.contains(countryId),
                                      onChanged: (value) => toggleCountry(
                                        region,
                                        country,
                                        value == true,
                                      ),
                                    );
                                  }).toList(),
                          );
                        }).toList(),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${selected.length} selected',
                        style: Theme.of(dialogContext).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, selected),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        ),
      );

      if (result != null && mounted) {
        if (onApply != null) {
          onApply(result);
        } else {
          setState(() {
            _selectedPlatformTerritoryIds
              ..clear()
              ..addAll(result);
          });
        }
      }
    } finally {
      searchController.dispose();
    }
  }

  Widget _platformSelectionField() {
    final active = widget.platforms.where((row) =>
      row['is_active'] == 1 ||
      row['is_active'] == true ||
      row['is_active']?.toString() == '1').toList(growable: false);
    final available = <Map<String, Object?>>[
      ...active,
      ...widget.platforms.where((row) =>
          _selectedPlatformIds.contains(row['id'].toString()) &&
          !active.any((item) => item['id'] == row['id'])),
    ];
    final activeIds = active.map((row) => row['id'].toString()).toSet();
    final allSelected = activeIds.isNotEmpty &&
        activeIds.every(_selectedPlatformIds.contains);
    final hasActiveSelection = activeIds.any(_selectedPlatformIds.contains);

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: BorderRadius.circular(4),
      ),
      child: ExpansionTile(
        key: const PageStorageKey<String>('release-store-platform-picker'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        title: const Text('Stores / Platforms'),
        children: [
          if (active.isNotEmpty) ...[
            CheckboxListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: const Text('Select All'),
              value: allSelected ? true : (hasActiveSelection ? null : false),
              tristate: true,
              onChanged: (checked) => setState(() {
                if (checked == true) {
                  _selectedPlatformIds.addAll(activeIds);
                  for (final id in activeIds) {
                    _releasePlatformTerritoryScopes.putIfAbsent(
                      id, () => 'worldwide');
                  }
                } else {
                  _selectedPlatformIds.removeAll(activeIds);
                  for (final id in activeIds) {
                    _releasePlatformTerritoryScopes.remove(id);
                    _releasePlatformTerritoryIds.remove(id);
                  }
                }
              }),
            ),
            const Divider(height: 1),
            LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: 8,
                runSpacing: 4,
                children: available.map((platform) {
              final id = platform['id'].toString();
              final selected = _selectedPlatformIds.contains(id);
              final scope = _releasePlatformTerritoryScopes[id] ?? 'worldwide';
              final territoryIds =
                  _releasePlatformTerritoryIds[id] ?? <String>{};
              final territoryNames = widget.territories
                  .where((row) => territoryIds.contains(row['id']?.toString()))
                  .map((row) => row['name']?.toString() ?? '')
                  .where((name) => name.isNotEmpty)
                  .toList(growable: false);
              final scopeLabel = switch (scope) {
                'regions' => 'Specific Regions',
                'countries' => 'Specific Countries',
                _ => 'Worldwide',
              };
              return SizedBox(
                width: (constraints.maxWidth - 8) / 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CheckboxListTile(
                      key: ValueKey<String>('release-platform-$id'),
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(platform['name']?.toString() ?? ''),
                      value: selected,
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selectedPlatformIds.add(id);
                          _releasePlatformTerritoryScopes.putIfAbsent(
                            id, () => 'worldwide');
                        } else {
                          _selectedPlatformIds.remove(id);
                          _releasePlatformTerritoryScopes.remove(id);
                          _releasePlatformTerritoryIds.remove(id);
                        }
                      }),
                    ),
                  if (selected)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: scope,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Distribution Territory',
                              border: OutlineInputBorder(),
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'worldwide', child: Text('Worldwide')),
                              DropdownMenuItem(
                                value: 'regions', child: Text('Specific Regions')),
                              DropdownMenuItem(
                                value: 'countries', child: Text('Specific Countries')),
                            ],
                            onChanged: (value) => setState(() {
                              final nextScope = value ?? 'worldwide';
                              _releasePlatformTerritoryScopes[id] = nextScope;
                              if (nextScope == 'worldwide') {
                                _releasePlatformTerritoryIds.remove(id);
                              } else if (nextScope != scope) {
                                _releasePlatformTerritoryIds[id] = <String>{};
                              }
                            }),
                          ),
                          if (scope != 'worldwide') ...[
                            const SizedBox(height: 8),
                            InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: widget.territories.isEmpty
                                  ? null
                                  : () => _selectPlatformTerritories(
                                      initialSelection:
                                          Set<String>.of(territoryIds),
                                      mode: scope,
                                      onApply: (result) => setState(() {
                                        _releasePlatformTerritoryIds[id] = result;
                                      }),
                                    ),
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: scopeLabel,
                                  helperText: scope == 'regions'
                                      ? 'Choose one or more regions.'
                                      : 'Choose one or more countries.',
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    12, 10, 12, 10),
                                  suffixIcon: const Icon(Icons.arrow_drop_down),
                                ),
                                child: Text(
                                  widget.territories.isEmpty
                                      ? 'No territories added yet.'
                                      : territoryNames.isEmpty
                                          ? 'Select $scopeLabel'
                                          : territoryNames.join(', '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
                }).toList(),
              ),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('No active platforms added yet.'),
            ),
        ],
      ),
    );
  }

  Map<String, Object?> _values() => {
    'name': _name.text.trim(),
    'platformType': _platformType,
    'platformActive': _platformActive,
    'platformTerritoryIds': _selectedPlatformTerritoryIds.toList(),
    'platformIds': _selectedPlatformIds.toList(),
    'releasePlatformTerritories': {
      for (final platformId in _selectedPlatformIds)
        platformId: {
          'scope': _releasePlatformTerritoryScopes[platformId] ?? 'worldwide',
          'territoryIds': (_releasePlatformTerritoryIds[platformId] ?? <String>{}).toList(),
        },
    }, 'legal': _legal.text.trim(), 'notes': _notes.text.trim(),
    'artistPhotoPath': _artistPhotoPath, 'clearArtistPhoto': _clearArtistPhoto,
    'artistRoles': _artistRoles.toList(),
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
      'composerContributorId': _releaseTrackComposerIds[i],
      'lyricistContributorId': _releaseTrackLyricistIds[i],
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 5, 16, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : widget.isEditing ? 'Save changes' : 'Save ${widget.kind}'),
        ))),
    ]),
  );
}


class ArtistForm extends CatalogForms {
  const ArtistForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogFormSave onSave})
      : super(key:key,kind:'Artist',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
class LabelForm extends CatalogForms {
  const LabelForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogFormSave onSave})
      : super(key:key,kind:'Label',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
class ReleaseForm extends CatalogForms {
  const ReleaseForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    List<Map<String,Object?>> platforms = const [],
    List<Map<String,Object?>> audioFiles = const [],
    Future<String> Function()? onGenerateIsrc,
    Future<String> Function()? onGenerateUpc,
    required CatalogFormSave onSave})
      : super(key:key,kind:'Release',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,platforms:platforms,
          audioFiles:audioFiles,onGenerateIsrc:onGenerateIsrc,onGenerateUpc:onGenerateUpc,onSave:onSave);
}
class CompositionForm extends CatalogForms {
  const CompositionForm({
    Key? key,
    required List<Map<String, Object?>> artists,
    required List<Map<String, Object?>> labels,
    required List<Map<String, Object?>> companies,
    required List<Map<String, Object?>> publishers,
    required List<Map<String, Object?>> distributors,
    required List<Map<String, Object?>> releases,
    Future<String> Function()? onGenerateIswc,
    required CatalogFormSave onSave,
  }) : super(
          key: key,
          kind: 'Composition',
          artists: artists,
          labels: labels,
          companies: companies,
          publishers: publishers,
          distributors: distributors,
          releases: releases,
          onGenerateIswc: onGenerateIswc,
          onSave: onSave,
        );
}
).hasMatch(code)) {
        throw StateError('Generated ISWC reference has an invalid format.');
      }
      if (!mounted) return;
      setState(() => _iswc.text = code);
    } catch (error) {
      if (mounted && showMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not generate ISWC: $error')),
        );
      }
    }
  }

  Widget _iswcField() {
    final code = _iswc.text.trim().toUpperCase();
    final invalid = _showValidationErrors && code.isNotEmpty &&
        !RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]$').hasMatch(code);
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(
      color: invalid ? errorColor : Theme.of(context).colorScheme.outline,
    ));
    return Padding(
      padding: EdgeInsets.zero,
      child: TextFormField(
        controller: _iswc,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
          labelText: invalid ? 'Invalid format' : 'ISWC',
          labelStyle: invalid ? TextStyle(color: errorColor) : null,
          floatingLabelStyle: invalid ? TextStyle(color: errorColor) : null,
          border: outline,
          enabledBorder: outline,
          focusedBorder: OutlineInputBorder(borderSide: BorderSide(
            color: invalid ? errorColor : Theme.of(context).colorScheme.primary,
          )),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: const BoxConstraints.tightFor(height: 52),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        onChanged: (_) { if (_showValidationErrors) setState(() {}); },
        validator: (value) {
          final entered = value?.trim().toUpperCase() ?? '';
          if (entered.isEmpty) return null;
          return RegExp(r'^T-[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9X]$').hasMatch(entered)
              ? null : 'Use the format T-XXX.XXX.XXX-X';
        },
      ),
    );
  }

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
                  decoration: InputDecoration(
                    labelText: 'ISRC',
                    border: const OutlineInputBorder(),
                    constraints: const BoxConstraints.tightFor(height: 52),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIcon: IconButton(
                      tooltip: _isrcGeneratingTrackIndexes.contains(i) ? 'Generating ISRC' : 'Generate ISRC',
                      icon: _isrcGeneratingTrackIndexes.contains(i)
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.auto_awesome),
                      onPressed: _isrcGeneratingTrackIndexes.contains(i) ? null : () => _generateReleaseTrackIsrc(i),
                    ),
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
            Expanded(child: _releaseContributorDropdown('composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 8),
            Expanded(child: _releaseContributorDropdown('lyricist', _releaseTrackLyricistIds[i],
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
        onPressed: () => setState(() {
          _releaseTrackTitles.add(TextEditingController());
          _releaseTrackIsrcs.add(TextEditingController());
          _releaseTrackMediaIds.add(null);
          _releaseTrackIds.add(null);
          _releaseTrackAiGenerated.add(null);
          _releaseTrackArtistModes.add('release');
          _releaseTrackArtistIds.add(null);
          _releaseTrackComposerIds.add(null);
          _releaseTrackLyricistIds.add(null);
          _releaseTrackFeatureArtistIds.add(null);
        }),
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


  Widget _artistRoleSelector() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Roles', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          multiSelectionEnabled: true,
          emptySelectionAllowed: true,
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          segments: CatalogService.contributorRoleOptions.map((role) =>
            ButtonSegment<String>(value: role, label: Text(role, maxLines: 1, softWrap: false))
          ).toList(growable: false),
          selected: _artistRoles,
          onSelectionChanged: (selection) => setState(() {
            _artistRoles
              ..clear()
              ..addAll(selection);
          }),
        ),
      ),
    ],
  );

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistHeaderFields(),
          _artistRoleSelector(),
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
      case 'Platform':
        return [
          _field(_name, 'Platform name', required: true),
          _dropdown<String>('Platform type', _platformType, const [
            DropdownMenuItem(value: 'streaming', child: Text('Streaming')),
            DropdownMenuItem(value: 'download_store', child: Text('Download Store')),
            DropdownMenuItem(value: 'video_platform', child: Text('Video Platform')),
          ], (value) => setState(() => _platformType = value ?? 'streaming'), required: true),
          _field(_website, 'Website URL', required: false, keyboard: TextInputType.url),
          _platformTerritorySelectionField(),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Active'),
            value: _platformActive, onChanged: (value) => setState(() => _platformActive = value)),
        ];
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
                                          SizedBox(height: 4),
                                          Text(
                                            'Minimum 1400 × 1400 px',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 9),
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
          _platformSelectionField(),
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

  Widget _platformTerritorySelectionField() {
    final selectedNames = widget.territories
        .where((row) => _selectedPlatformTerritoryIds.contains(row['id']?.toString()))
        .map((row) => row['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);

    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: widget.territories.isEmpty ? null : _selectPlatformTerritories,
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Territories',
          helperText: 'Select regions or individual countries.',
          border: OutlineInputBorder(),
          constraints: BoxConstraints(minHeight: 52),
          contentPadding: EdgeInsets.fromLTRB(12, 10, 12, 10),
          suffixIcon: Icon(Icons.arrow_drop_down),
        ),
        child: widget.territories.isEmpty
            ? const Text('No territories added yet.')
            : Text(
                selectedNames.isEmpty
                    ? 'Select regions and countries'
                    : selectedNames.join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
      ),
    );
  }

  Future<void> _selectPlatformTerritories({
    Set<String>? initialSelection,
    String mode = 'all',
    ValueChanged<Set<String>>? onApply,
  }) async {
    final searchController = TextEditingController();
    final regions = widget.territories
        .where((row) => row['territory_type'] == 'region')
        .toList(growable: false);
    final countriesByRegion = <String, List<Map<String, Object?>>>{};
    for (final region in regions) {
      final regionName = region['name']?.toString() ?? '';
      countriesByRegion[regionName] = widget.territories
          .where((row) => row['territory_type'] == 'country' &&
              row['parent_region']?.toString() == regionName)
          .toList(growable: false);
    }
    final selected = Set<String>.of(
      initialSelection ?? _selectedPlatformTerritoryIds,
    );

    try {
      final result = await showDialog<Set<String>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final query = searchController.text.trim().toLowerCase();
            final visibleRegions = regions.where((region) {
              final name = region['name']?.toString() ?? '';
              final countries = countriesByRegion[name] ?? const <Map<String, Object?>>[];
              return query.isEmpty ||
                  name.toLowerCase().contains(query) ||
                  countries.any((country) =>
                      (country['name']?.toString() ?? '').toLowerCase().contains(query));
            }).toList(growable: false);

            void toggleRegion(
              Map<String, Object?> region,
              bool checked,
            ) {
              final regionId = region['id'].toString();
              final regionName = region['name']?.toString() ?? '';
              final countryIds = (countriesByRegion[regionName] ?? const <Map<String, Object?>>[])
                  .map((country) => country['id'].toString());
              setDialogState(() {
                if (checked) {
                  selected
                    ..removeAll(countryIds)
                    ..add(regionId);
                } else {
                  selected
                    ..remove(regionId)
                    ..removeAll(countryIds);
                }
              });
            }

            void toggleCountry(
              Map<String, Object?> region,
              Map<String, Object?> country,
              bool checked,
            ) {
              final regionId = region['id'].toString();
              final regionName = region['name']?.toString() ?? '';
              final countryRows = countriesByRegion[regionName] ?? const <Map<String, Object?>>[];
              final countryId = country['id'].toString();
              setDialogState(() {
                if (selected.remove(regionId)) {
                  selected.addAll(countryRows
                      .map((row) => row['id'].toString())
                      .where((id) => id != countryId));
                }
                if (checked) {
                  selected.add(countryId);
                } else {
                  selected.remove(countryId);
                }
              });
            }

            return AlertDialog(
              title: const Text('Select Territories'),
              content: SizedBox(
                width: 420,
                height: 460,
                child: Column(
                  children: [
                    TextField(
                      controller: searchController,
                      decoration: InputDecoration(
                        hintText: 'Search regions or countries',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            searchController.clear();
                            setDialogState(() {});
                          },
                        ),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(
                        children: visibleRegions.map((region) {
                          final regionName = region['name']?.toString() ?? '';
                          final regionId = region['id'].toString();
                          final allCountries = countriesByRegion[regionName] ??
                              const <Map<String, Object?>>[];
                          final visibleCountries = allCountries.where((country) {
                            return query.isEmpty ||
                                regionName.toLowerCase().contains(query) ||
                                (country['name']?.toString() ?? '')
                                    .toLowerCase().contains(query);
                          }).toList(growable: false);
                          final allSelected = selected.contains(regionId) ||
                              (allCountries.isNotEmpty &&
                                  allCountries.every((country) =>
                                      selected.contains(country['id'].toString())));
                          final someSelected = selected.contains(regionId) ||
                              allCountries.any((country) =>
                                  selected.contains(country['id'].toString()));

                          return ExpansionTile(
                            key: PageStorageKey<String>('store-territory-$regionId'),
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: const EdgeInsets.only(left: 12),
                            initiallyExpanded: query.isNotEmpty,
                            leading: mode == 'countries'
                                ? const SizedBox(width: 40)
                                : Checkbox(
                                    tristate: true,
                                    value: allSelected
                                        ? true
                                        : (someSelected ? null : false),
                                    onChanged: (value) =>
                                        toggleRegion(region, value == true),
                                  ),
                            title: Text(
                              regionName,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            children: mode == 'regions'
                                ? const <Widget>[]
                                : visibleCountries.map((country) {
                                    final countryId = country['id'].toString();
                                    return CheckboxListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(country['name']?.toString() ?? ''),
                                      value: mode == 'all'
                                          ? selected.contains(regionId) ||
                                              selected.contains(countryId)
                                          : selected.contains(countryId),
                                      onChanged: (value) => toggleCountry(
                                        region,
                                        country,
                                        value == true,
                                      ),
                                    );
                                  }).toList(),
                          );
                        }).toList(),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${selected.length} selected',
                        style: Theme.of(dialogContext).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, selected),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        ),
      );

      if (result != null && mounted) {
        if (onApply != null) {
          onApply(result);
        } else {
          setState(() {
            _selectedPlatformTerritoryIds
              ..clear()
              ..addAll(result);
          });
        }
      }
    } finally {
      searchController.dispose();
    }
  }

  Widget _platformSelectionField() {
    final active = widget.platforms.where((row) =>
      row['is_active'] == 1 ||
      row['is_active'] == true ||
      row['is_active']?.toString() == '1').toList(growable: false);
    final available = <Map<String, Object?>>[
      ...active,
      ...widget.platforms.where((row) =>
          _selectedPlatformIds.contains(row['id'].toString()) &&
          !active.any((item) => item['id'] == row['id'])),
    ];
    final activeIds = active.map((row) => row['id'].toString()).toSet();
    final allSelected = activeIds.isNotEmpty &&
        activeIds.every(_selectedPlatformIds.contains);
    final hasActiveSelection = activeIds.any(_selectedPlatformIds.contains);

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: BorderRadius.circular(4),
      ),
      child: ExpansionTile(
        key: const PageStorageKey<String>('release-store-platform-picker'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        title: const Text('Stores / Platforms'),
        children: [
          if (active.isNotEmpty) ...[
            CheckboxListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: const Text('Select All'),
              value: allSelected ? true : (hasActiveSelection ? null : false),
              tristate: true,
              onChanged: (checked) => setState(() {
                if (checked == true) {
                  _selectedPlatformIds.addAll(activeIds);
                  for (final id in activeIds) {
                    _releasePlatformTerritoryScopes.putIfAbsent(
                      id, () => 'worldwide');
                  }
                } else {
                  _selectedPlatformIds.removeAll(activeIds);
                  for (final id in activeIds) {
                    _releasePlatformTerritoryScopes.remove(id);
                    _releasePlatformTerritoryIds.remove(id);
                  }
                }
              }),
            ),
            const Divider(height: 1),
            LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: 8,
                runSpacing: 4,
                children: available.map((platform) {
              final id = platform['id'].toString();
              final selected = _selectedPlatformIds.contains(id);
              final scope = _releasePlatformTerritoryScopes[id] ?? 'worldwide';
              final territoryIds =
                  _releasePlatformTerritoryIds[id] ?? <String>{};
              final territoryNames = widget.territories
                  .where((row) => territoryIds.contains(row['id']?.toString()))
                  .map((row) => row['name']?.toString() ?? '')
                  .where((name) => name.isNotEmpty)
                  .toList(growable: false);
              final scopeLabel = switch (scope) {
                'regions' => 'Specific Regions',
                'countries' => 'Specific Countries',
                _ => 'Worldwide',
              };
              return SizedBox(
                width: (constraints.maxWidth - 8) / 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CheckboxListTile(
                      key: ValueKey<String>('release-platform-$id'),
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(platform['name']?.toString() ?? ''),
                      value: selected,
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selectedPlatformIds.add(id);
                          _releasePlatformTerritoryScopes.putIfAbsent(
                            id, () => 'worldwide');
                        } else {
                          _selectedPlatformIds.remove(id);
                          _releasePlatformTerritoryScopes.remove(id);
                          _releasePlatformTerritoryIds.remove(id);
                        }
                      }),
                    ),
                  if (selected)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: scope,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Distribution Territory',
                              border: OutlineInputBorder(),
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'worldwide', child: Text('Worldwide')),
                              DropdownMenuItem(
                                value: 'regions', child: Text('Specific Regions')),
                              DropdownMenuItem(
                                value: 'countries', child: Text('Specific Countries')),
                            ],
                            onChanged: (value) => setState(() {
                              final nextScope = value ?? 'worldwide';
                              _releasePlatformTerritoryScopes[id] = nextScope;
                              if (nextScope == 'worldwide') {
                                _releasePlatformTerritoryIds.remove(id);
                              } else if (nextScope != scope) {
                                _releasePlatformTerritoryIds[id] = <String>{};
                              }
                            }),
                          ),
                          if (scope != 'worldwide') ...[
                            const SizedBox(height: 8),
                            InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: widget.territories.isEmpty
                                  ? null
                                  : () => _selectPlatformTerritories(
                                      initialSelection:
                                          Set<String>.of(territoryIds),
                                      mode: scope,
                                      onApply: (result) => setState(() {
                                        _releasePlatformTerritoryIds[id] = result;
                                      }),
                                    ),
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: scopeLabel,
                                  helperText: scope == 'regions'
                                      ? 'Choose one or more regions.'
                                      : 'Choose one or more countries.',
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    12, 10, 12, 10),
                                  suffixIcon: const Icon(Icons.arrow_drop_down),
                                ),
                                child: Text(
                                  widget.territories.isEmpty
                                      ? 'No territories added yet.'
                                      : territoryNames.isEmpty
                                          ? 'Select $scopeLabel'
                                          : territoryNames.join(', '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
                }).toList(),
              ),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('No active platforms added yet.'),
            ),
        ],
      ),
    );
  }

  Map<String, Object?> _values() => {
    'name': _name.text.trim(),
    'platformType': _platformType,
    'platformActive': _platformActive,
    'platformTerritoryIds': _selectedPlatformTerritoryIds.toList(),
    'platformIds': _selectedPlatformIds.toList(),
    'releasePlatformTerritories': {
      for (final platformId in _selectedPlatformIds)
        platformId: {
          'scope': _releasePlatformTerritoryScopes[platformId] ?? 'worldwide',
          'territoryIds': (_releasePlatformTerritoryIds[platformId] ?? <String>{}).toList(),
        },
    }, 'legal': _legal.text.trim(), 'notes': _notes.text.trim(),
    'artistPhotoPath': _artistPhotoPath, 'clearArtistPhoto': _clearArtistPhoto,
    'artistRoles': _artistRoles.toList(),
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
      'composerContributorId': _releaseTrackComposerIds[i],
      'lyricistContributorId': _releaseTrackLyricistIds[i],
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
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 5, 16, 10),
        children: _fields().asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry.value,
        )).toList())),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : widget.isEditing ? 'Save changes' : 'Save ${widget.kind}'),
        ))),
    ]),
  );
}


class ArtistForm extends CatalogForms {
  const ArtistForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogFormSave onSave})
      : super(key:key,kind:'Artist',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
class LabelForm extends CatalogForms {
  const LabelForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required CatalogFormSave onSave})
      : super(key:key,kind:'Label',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,onSave:onSave);
}
class ReleaseForm extends CatalogForms {
  const ReleaseForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> publishers, required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    List<Map<String,Object?>> platforms = const [],
    List<Map<String,Object?>> audioFiles = const [],
    Future<String> Function()? onGenerateIsrc,
    Future<String> Function()? onGenerateUpc,
    required CatalogFormSave onSave})
      : super(key:key,kind:'Release',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,platforms:platforms,
          audioFiles:audioFiles,onGenerateIsrc:onGenerateIsrc,onGenerateUpc:onGenerateUpc,onSave:onSave);
}
class CompositionForm extends CatalogForms {
  const CompositionForm({
    Key? key,
    required List<Map<String, Object?>> artists,
    required List<Map<String, Object?>> labels,
    required List<Map<String, Object?>> companies,
    required List<Map<String, Object?>> publishers,
    required List<Map<String, Object?>> distributors,
    required List<Map<String, Object?>> releases,
    Future<String> Function()? onGenerateIswc,
    required CatalogFormSave onSave,
  }) : super(
          key: key,
          kind: 'Composition',
          artists: artists,
          labels: labels,
          companies: companies,
          publishers: publishers,
          distributors: distributors,
          releases: releases,
          onGenerateIswc: onGenerateIswc,
          onSave: onSave,
        );
}
