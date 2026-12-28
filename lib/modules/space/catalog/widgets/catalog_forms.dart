import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:image_picker/image_picker.dart';

import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';
import '../services/catalog_service.dart';

typedef CatalogFormSave = Future<void> Function(Map<String, Object?> values);

// Match the shared Royalty form field geometry and vertical rhythm.
const double _catalogFormFieldHeight = 48;
const double _catalogFormFieldVerticalGap = 10;
const double _catalogFormFieldHorizontalGap = 10;
const double _catalogFormFieldRadius = 4;
const EdgeInsets _catalogFormFieldContentPadding = EdgeInsets.symmetric(
  horizontal: 12,
  vertical: 8,
);
typedef CatalogArtistCreate = Future<List<Map<String, Object?>>> Function(String name);
typedef CatalogCompanyCreate = Future<List<Map<String, Object?>>> Function(String name);
typedef CatalogPublisherCreate = Future<List<Map<String, Object?>>> Function(String name);
typedef CatalogFormOptionsLoader = Future<Map<String, List<Map<String, Object?>>>> Function();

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
    this.onCreateArtist,
    this.onCreateCompany,
    this.onCreatePublisher,
    this.onRefreshOptions,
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
  final CatalogArtistCreate? onCreateArtist;
  final CatalogCompanyCreate? onCreateCompany;
  final CatalogPublisherCreate? onCreatePublisher;
  final CatalogFormOptionsLoader? onRefreshOptions;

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
  final _artistInstruments = TextEditingController();
  final _artistGenres = TextEditingController();
  final _artistWritingLanguage = TextEditingController();
  final _artistWritingStyle = TextEditingController();
  final _artistDaw = TextEditingController();
  final _artistStudioName = TextEditingController();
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
  final Set<String> _selectedPlatformIds = {};
  final Set<String> _selectedPlatformTerritoryIds = {};
  final Map<String, String> _releasePlatformTerritoryScopes = {};
  final Map<String, Set<String>> _releasePlatformTerritoryIds = {};
  String _platformType = 'streaming';
  bool _platformActive = true;
  String? _artworkPath;
  bool _clearArtwork = false;
  String? _compositionComposerId;
  String? _compositionLyricistId;
  bool _saving = false;
  bool _releaseTitleRequiredError = false;
  bool _showValidationErrors = false;
  late List<Map<String, Object?>> _availableContributors;
  late List<Map<String, Object?>> _availableArtists;
  late List<Map<String, Object?>> _availableCompanies;
  late List<Map<String, Object?>> _availablePublishers;
  late List<Map<String, Object?>> _availableLabels;
  late List<Map<String, Object?>> _availableDistributors;
  late List<Map<String, Object?>> _availablePlatforms;
  late List<Map<String, Object?>> _availableAudioFiles;
  late List<Map<String, Object?>> _availableTerritories;
  bool _refreshingOptions = false;
  bool _refreshPending = false;

  @override
  void didUpdateWidget(covariant CatalogForms oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.artists, widget.artists) ||
        !identical(oldWidget.contributors, widget.contributors)) {
      final creatorRows = <String, Map<String, Object?>>{};
      for (final creator in [...widget.artists, ...widget.contributors]) {
        final id = creator['id']?.toString();
        if (id != null && id.isNotEmpty) creatorRows[id] = creator;
      }
      _availableContributors = creatorRows.values.toList(growable: false);
      _availableArtists = widget.artists.where((creator) =>
        (creator['creator_role'] ?? creator['role'])?.toString().trim().toLowerCase() == 'artist'
      ).toList(growable: false);
    }
    if (!identical(oldWidget.companies, widget.companies)) _availableCompanies = List.of(widget.companies);
    if (!identical(oldWidget.publishers, widget.publishers)) _availablePublishers = List.of(widget.publishers);
    if (!identical(oldWidget.labels, widget.labels)) _availableLabels = List.of(widget.labels);
    if (!identical(oldWidget.distributors, widget.distributors)) _availableDistributors = List.of(widget.distributors);
    if (!identical(oldWidget.platforms, widget.platforms)) _availablePlatforms = List.of(widget.platforms);
    if (!identical(oldWidget.audioFiles, widget.audioFiles)) _availableAudioFiles = List.of(widget.audioFiles);
    if (!identical(oldWidget.territories, widget.territories)) _availableTerritories = List.of(widget.territories);
  }

  void _onWorkspaceDataChanged() async {
    final loader = widget.onRefreshOptions;
    if (!mounted || loader == null) return;
    if (_refreshingOptions) { _refreshPending = true; return; }
    _refreshingOptions = true;
    try {
      final options = await loader();
      if (!mounted) return;
      setState(() {
        final creators = <String, Map<String, Object?>>{};
        for (final creator in [...?options['artists'], ...?options['contributors']]) {
          final id = creator['id']?.toString();
          if (id != null && id.isNotEmpty) creators[id] = creator;
        }
        _availableContributors = creators.values.toList(growable: false);
        _availableArtists = (options['artists'] ?? const <Map<String, Object?>>[]).where((creator) =>
          (creator['creator_role'] ?? creator['role'])?.toString().trim().toLowerCase() == 'artist'
        ).toList(growable: false);
        _availableCompanies = List.of(options['companies'] ?? const <Map<String, Object?>>[]);
        _availablePublishers = List.of(options['publishers'] ?? const <Map<String, Object?>>[]);
        _availableLabels = List.of(options['labels'] ?? const <Map<String, Object?>>[]);
        _availableDistributors = List.of(options['distributors'] ?? const <Map<String, Object?>>[]);
        _availablePlatforms = List.of(options['platforms'] ?? const <Map<String, Object?>>[]);
        _availableAudioFiles = List.of(options['audioFiles'] ?? const <Map<String, Object?>>[]);
        _availableTerritories = List.of(options['territories'] ?? const <Map<String, Object?>>[]);
      });
    } catch (_) {
      // Keep the current options visible if a background refresh fails.
    } finally {
      _refreshingOptions = false;
      if (_refreshPending && mounted) {
        _refreshPending = false;
        _onWorkspaceDataChanged();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _releaseTrackPlaybackSubscription = _releaseTrackPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingReleaseTrackIndex = null);
    });
    // Use the complete Creator records as the source for role-based
    // Composer/Lyricist options. The contributors list is a filtered subset
    // and can be stale when a Creator's role has just been changed.
    final creatorRows = <String, Map<String, Object?>>{};
    for (final creator in [...widget.artists, ...widget.contributors]) {
      final id = creator['id']?.toString();
      if (id != null && id.isNotEmpty) creatorRows[id] = creator;
    }
    _availableContributors = creatorRows.values.toList(growable: false);
    _availableArtists = widget.artists
        .where((creator) =>
            (creator['creator_role'] ?? creator['role'])
                ?.toString().trim().toLowerCase() == 'artist')
        .toList(growable: false);
    _availableCompanies = List<Map<String, Object?>>.of(widget.companies);
    _availablePublishers = List<Map<String, Object?>>.of(widget.publishers);
    _availableLabels = List<Map<String, Object?>>.of(widget.labels);
    _availableDistributors = List<Map<String, Object?>>.of(widget.distributors);
    _availablePlatforms = List<Map<String, Object?>>.of(widget.platforms);
    _availableAudioFiles = List<Map<String, Object?>>.of(widget.audioFiles);
    _availableTerritories = List<Map<String, Object?>>.of(widget.territories);
    WorkspaceDataNotifier.revision.addListener(_onWorkspaceDataChanged);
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
    final roleDetails = v['artistRoleDetails'];
    if (roleDetails is Map) {
      _artistInstruments.text = roleDetails['instruments']?.toString() ?? '';
      _artistGenres.text = roleDetails['genres']?.toString() ?? '';
      _artistWritingLanguage.text = roleDetails['writingLanguage']?.toString() ?? '';
      _artistWritingStyle.text = roleDetails['writingStyle']?.toString() ?? '';
      _artistDaw.text = roleDetails['daw']?.toString() ?? '';
      _artistStudioName.text = roleDetails['studioName']?.toString() ?? '';
    }
    final initialArtistRoles = v['artistRoles'];
    if (initialArtistRoles is Iterable) {
      _artistRoles.addAll(initialArtistRoles.map((role) => role.toString())
          .where((role) => role == 'Artist' || CatalogService.contributorRoleOptions.contains(role)));
    } else {
      _artistRoles.addAll((v['artistRoles']?.toString() ?? '')
          .split(',').map((role) => role.trim())
          .where(CatalogService.contributorRoleOptions.contains));
    }
    if (_artistRoles.length > 1) {
      final selectedRole = _artistRoles.first;
      _artistRoles
        ..clear()
        ..add(selectedRole);
    }
    if (_artistRoles.isEmpty) _artistRoles.add('Artist');
    _artistPhotoPath = v['artistPhotoPath']?.toString();
    _portalUrl.text = v['portalUrl']?.toString() ?? '';
    _date.text = v['date'] == null ? '' : (_parseDateValue(v['date'].toString()) == null ? '' : _displayDate(_parseDateValue(v['date'].toString())!));
    _upc.text = v['upc']?.toString() ?? '';
    _isrc.text = v['isrc']?.toString() ?? '';
    _iswc.text = v['iswc']?.toString() ?? '';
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
          _releaseTrackComposerIds[0] = item['composer_id']?.toString();
          _releaseTrackLyricistIds[0] = item['lyricist_id']?.toString();
          _releaseTrackFeatureArtistIds[0] = item['feature_artist_id']?.toString();
        } else {
          _releaseTrackTitles.add(TextEditingController(text: title));
          _releaseTrackIsrcs.add(TextEditingController(text: isrc));
          _releaseTrackMediaIds.add(item['media_file_id']?.toString());
          _releaseTrackIds.add(item['id']?.toString());
          _releaseTrackAiGenerated.add(_aiGeneratedValue(item['ai_generated']));
          _releaseTrackArtistModes.add(item['artist_source']?.toString() == 'other' ? 'other' : 'release');
          _releaseTrackArtistIds.add(item['artist_id']?.toString());
          _releaseTrackComposerIds.add(item['composer_id']?.toString());
          _releaseTrackLyricistIds.add(item['lyricist_id']?.toString());
          _releaseTrackFeatureArtistIds.add(item['feature_artist_id']?.toString());
        }
      }
    }
    _status = v['status']?.toString() ?? 'pending';
    _releaseId = v['releaseId']?.toString();
    _mediaFileId = v['mediaFileId']?.toString();
    _labelId = v['labelId']?.toString();
    _companyId = v['companyId']?.toString();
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
      _compositionComposerId = v['composerId']?.toString();
      _compositionLyricistId = v['lyricistId']?.toString();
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
    WorkspaceDataNotifier.revision.removeListener(_onWorkspaceDataChanged);
    for (final c in [_name,_legal,_notes,_website,_contactPerson,_email,_phone,_address,_country,_city,_spotifyProfile,_youtubeChannel,_artistInstruments,_artistGenres,_artistWritingLanguage,_artistWritingStyle,_artistDaw,_artistStudioName,_portalUrl,_date,_upc,_isrc,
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
      borderRadius: BorderRadius.all(Radius.circular(4)),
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
          labelText: _releaseTitleRequiredError ? appText(context, 'Required', 'ضروری ہے') : appText(context, 'Release title', 'ریلیز کا عنوان'),
          labelStyle: _releaseTitleRequiredError
              ? TextStyle(color: errorColor)
              : null,
          floatingLabelStyle: _releaseTitleRequiredError
              ? TextStyle(color: errorColor)
              : null,
          border: outline,
          enabledBorder: outline,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(4)),
            borderSide: BorderSide(
              color: _releaseTitleRequiredError
                  ? errorColor
                  : Theme.of(context).colorScheme.primary,
            ),
          ),
          constraints: const BoxConstraints.tightFor(height: 48),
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
    final outline = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color: hasError ? errorColor : Theme.of(context).colorScheme.outline));
    return Padding(
    padding: EdgeInsets.zero,
    child: TextFormField(
      controller: controller,
      readOnly: true,
      onTap: () => _pickDate(controller),
      decoration: InputDecoration(
        labelText: hasError ? appText(context, 'Required', 'ضروری ہے') : appText(context, label, label),
        labelStyle: hasError ? TextStyle(color: errorColor) : null,
        floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
        errorStyle: const TextStyle(height: 0, fontSize: 0),
        border: outline, enabledBorder: outline,
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color: hasError ? errorColor : Theme.of(context).colorScheme.primary)),
        hintText: appText(context, 'MM/DD/YYYY', 'MM/DD/YYYY'),
        constraints: const BoxConstraints.tightFor(height: 48),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20),
        suffixIconConstraints: const BoxConstraints.tightFor(width: 40, height: 48),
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
          labelText: _showValidationErrors && required && c.text.trim().isEmpty ? appText(context, 'Required', 'ضروری ہے') : appText(context, label, label),
          labelStyle: _showValidationErrors && required && c.text.trim().isEmpty ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
          floatingLabelStyle: _showValidationErrors && required && c.text.trim().isEmpty ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
          border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color: _showValidationErrors && required && c.text.trim().isEmpty ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color: _showValidationErrors && required && c.text.trim().isEmpty ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color: _showValidationErrors && required && c.text.trim().isEmpty ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: lines == 1
              ? const BoxConstraints.tightFor(height: _catalogFormFieldHeight)
              : const BoxConstraints(minHeight: _catalogFormFieldHeight),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        onChanged: (_) { if (_showValidationErrors) setState(() {}); },
        validator: validator ?? (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );
  Widget _artistField(
    TextEditingController controller,
    String label, {
    int lines = 1,
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.sentences,
    String? Function(String?)? validator,
  }) {
    final validationMessage = _showValidationErrors ? validator?.call(controller.text) : null;
    final hasError = validationMessage != null;
    final colors = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(_catalogFormFieldRadius),
      borderSide: BorderSide(color: color),
    );
    final outline = border(hasError ? colors.error : colors.outline);
    return TextFormField(
      controller: controller,
      maxLines: lines,
      keyboardType: keyboard,
      textCapitalization: capitalization,
      decoration: InputDecoration(
        labelText: hasError ? (controller.text.trim().isEmpty ? appText(context, 'Required', 'ضروری ہے') : appText(context, 'Invalid', 'غلط')) : appText(context, label, label),
        labelStyle: hasError ? TextStyle(color: colors.error) : null,
        floatingLabelStyle: hasError ? TextStyle(color: colors.error) : null,
        border: outline,
        enabledBorder: outline,
        focusedBorder: border(hasError ? colors.error : colors.primary),
        disabledBorder: outline,
        errorBorder: border(colors.error),
        focusedErrorBorder: border(colors.error),
        errorStyle: const TextStyle(height: 0, fontSize: 0),
        constraints: lines == 1
            ? const BoxConstraints.tightFor(height: _catalogFormFieldHeight)
            : null,
        isDense: true,
        contentPadding: _catalogFormFieldContentPadding,
      ),
      onChanged: (_) {
        if (_showValidationErrors) setState(() {});
      },
      validator: validator,
    );
  }


  Widget _dropdown<T>(String label, T? value, List<DropdownMenuItem<T>> items,
      ValueChanged<T?> onChanged, {bool required = false}) {
    final hasError = _showValidationErrors && required && value == null;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(
      color: hasError ? errorColor : Theme.of(context).colorScheme.outline,
    ));
    return Padding(
      padding: EdgeInsets.zero,
      child: DropdownButtonFormField<T>(
        initialValue: value, isExpanded: true,
        decoration: InputDecoration(
          labelText: hasError ? appText(context, 'Required', 'ضروری ہے') : appText(context, label, label),
          labelStyle: hasError ? TextStyle(color: errorColor) : null,
          floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
          border: outline, enabledBorder: outline,
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(
            color: hasError ? errorColor : Theme.of(context).colorScheme.primary,
          )),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: const BoxConstraints.tightFor(height: 48),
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
        DropdownMenuItem<String?>(value: null, child: Text(appText(context, 'Select artist', 'فنکار منتخب کریں'))),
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
        DropdownMenuItem<String?>(value: null, child: Text(appText(context, 'Select', 'منتخب کریں'))),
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
            SnackBar(content: Text(appText(context, 'Artwork must be square (1:1).', 'آرٹ ورک مربع (1:1) ہونا چاہیے۔'))),
          );
        }
        return;
      }
      if (width < 1400 || height < 1400) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(appText(context, 'Artwork must be at least 1400 × 1400 px. 3000 × 3000 px is recommended.', 'آرٹ ورک کم از کم 1400 × 1400 پکسل ہونا چاہیے۔ 3000 × 3000 پکسل تجویز کیا جاتا ہے۔'))),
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
          SnackBar(content: Text(appText(context, 'Could not read this artwork image. Please choose another image.', 'آرٹ ورک کی تصویر پڑھی نہیں جا سکی۔ براہِ کرم دوسری تصویر منتخب کریں۔'))),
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _pickArtistPhoto,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_catalogFormFieldRadius),
            child: SizedBox(
              width: 100,
              height: 100,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  image: _artistPhotoPath == null
                      ? null
                      : DecorationImage(
                          image: FileImage(File(_artistPhotoPath!)),
                          fit: BoxFit.cover,
                          onError: (_, __) {},
                        ),
                ),
                child: _artistPhotoPath == null
                    ? const Center(
                        child: Icon(Icons.add_a_photo_outlined, size: 28),
                      )
                    : null,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            children: [
              _artistField(
                _name,
                'Artist Name',
                validator: (value) =>
                    value == null || value.trim().isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: _catalogFormFieldVerticalGap),
              _artistField(_legal, 'Legal / Stage Name'),
            ],
          ),
        ),
      ],
    );
  }

  String _creditRoleLabel(String role) => role == 'composer' ? 'Composer' : 'Lyricist';

  List<Map<String, Object?>> _contributorsForRole(String role) {
    final roleLabel = _creditRoleLabel(role).trim().toLowerCase();
    return _availableContributors.where((contributor) {
      final storedRole = contributor['creator_role'] ?? contributor['role'];
      final roles = storedRole is Iterable
          ? storedRole.map((value) => value.toString().trim().toLowerCase())
          : storedRole?.toString().split(',').map(
                (value) => value.trim().toLowerCase(),
              ) ??
              const <String>[];
      return roles.any((value) => value == roleLabel);
    }).toList(growable: false)
      ..sort((a, b) => (a['display_name']?.toString() ?? '')
          .toLowerCase()
          .compareTo((b['display_name']?.toString() ?? '').toLowerCase()));
  }

  Widget _creditField(String role) {
    final selectedId = role == 'composer'
        ? _compositionComposerId
        : _compositionLyricistId;
    return _releaseContributorDropdown(
      role,
      selectedId,
      (value) => setState(() {
        if (role == 'composer') {
          _compositionComposerId = value;
        } else {
          _compositionLyricistId = value;
        }
      }),
    );
  }

  Widget _iswcField() => TextFormField(
    controller: _iswc,
    textCapitalization: TextCapitalization.characters,
    decoration: InputDecoration(
      labelText: appText(context, 'ISWC', 'ISWC'),
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
      constraints: BoxConstraints.tightFor(height: 48),
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
  );

  Widget _publisherField() => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String?>(
      initialValue: _availablePublishers.any((publisher) => publisher['id']?.toString() == _publisherId)
          ? _publisherId : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: appText(context, 'Publisher / Publishing Company', 'پبلشر / اشاعتی کمپنی'),
        border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
        constraints: BoxConstraints.tightFor(height: 48),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      items: [
        DropdownMenuItem<String?>(value: null, child: Text(appText(context, 'No publisher selected', 'کوئی پبلشر منتخب نہیں'))),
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
    final matches = _availableAudioFiles.where((file) => file['id']?.toString() == mediaId).toList();
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, 'The linked audio file is no longer available.', 'منسلک آڈیو فائل اب دستیاب نہیں۔'))),
      );
      return;
    }
    final path = matches.first['storage_path']?.toString();
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, 'The linked audio file path is unavailable.', 'منسلک آڈیو فائل کا راستہ دستیاب نہیں۔'))),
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
          SnackBar(content: Text('${appText(context, 'Could not play audio', 'آڈیو نہیں چلائی جا سکی')}: $error')),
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
                    border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
                    constraints: const BoxConstraints.tightFor(height: 48),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    suffixIconConstraints: const BoxConstraints.tightFor(width: 40, height: 48),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_releaseTrackMediaIds[i] != null)
                          IconButton(
                            tooltip: _playingReleaseTrackIndex == i ? appText(context, 'Pause track audio', 'ٹریک آڈیو روکیں') : appText(context, 'Play track audio', 'ٹریک آڈیو چلائیں'),
                                        onPressed: () => _toggleReleaseTrackPlayback(i),
                            icon: Icon(_playingReleaseTrackIndex == i
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded),
                          ),
                        PopupMenuButton<String?>(
                          tooltip: _releaseTrackMediaIds[i] == null ? appText(context, 'Select audio file', 'آڈیو فائل منتخب کریں') : appText(context, 'Change or unlink audio', 'آڈیو تبدیل کریں یا لنک ختم کریں'),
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
                            ..._availableAudioFiles.map((file) => PopupMenuItem<String?>(
                              value: file['id'].toString(),
                              child: Text(
                                file['original_name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                            if (_releaseTrackMediaIds[i] != null)
                              PopupMenuItem<String?>(
                                value: '__unlink_audio__',
                                child: Row(
                                  children: [
                                    Icon(Icons.link_off_rounded, size: 18),
                                    SizedBox(width: 9),
                                    Text(appText(context, 'Unlink audio', 'آڈیو کا لنک ختم کریں')),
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
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _releaseTrackIsrcs[i],
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: appText(context, 'ISRC', 'ISRC'),
                    border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
                    constraints: const BoxConstraints.tightFor(height: 48),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: _catalogFormFieldVerticalGap),
          InputDecorator(
            decoration: InputDecoration(
              labelText: appText(context, 'AI Content', 'AI مواد'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(4)),
              ),
              constraints: BoxConstraints.tightFor(
                height: _catalogFormFieldHeight,
              ),
              isDense: true,
              contentPadding: _catalogFormFieldContentPadding,
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: Switch(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                value: _releaseTrackAiGenerated[i] == 'Yes',
                onChanged: (value) => setState(
                  () => _releaseTrackAiGenerated[i] = value ? 'Yes' : 'No',
                ),
              ),
            ),
          ),
          const SizedBox(height: _catalogFormFieldVerticalGap),
          if (_releaseType == 'compilation') ...[
            _dropdown<String>('Track Artist', _releaseTrackArtistModes[i], [
              DropdownMenuItem(value: 'release', child: Text(appText(context, 'Release Artist', 'ریلیز کا فنکار'))),
              DropdownMenuItem(value: 'other', child: Text(appText(context, 'Other Artist', 'دوسرا فنکار'))),
            ], (value) => setState(() {
              _releaseTrackArtistModes[i] = value ?? 'release';
              if (_releaseTrackArtistModes[i] == 'release') _releaseTrackArtistIds[i] = null;
            })),
            if (_releaseTrackArtistModes[i] == 'other')
              _releaseArtistDropdown('Other Artist', _releaseTrackArtistIds[i],
                (value) => setState(() => _releaseTrackArtistIds[i] = value)),
          ] else
            InputDecorator(
              decoration: InputDecoration(
                labelText: appText(context, 'Track Artist', 'ٹریک کا فنکار'), border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
                constraints: BoxConstraints.tightFor(height: 48), isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(_artistName(_releaseMainArtistId)),
            ),
          Row(children: [
            Expanded(child: _releaseContributorDropdown('composer', _releaseTrackComposerIds[i],
              (value) => setState(() => _releaseTrackComposerIds[i] = value))),
            const SizedBox(width: 10),
            Expanded(child: _releaseContributorDropdown('lyricist', _releaseTrackLyricistIds[i],
              (value) => setState(() => _releaseTrackLyricistIds[i] = value))),
          ]),
          const SizedBox(height: _catalogFormFieldVerticalGap),
          _releaseArtistDropdown('Feature Artist', _releaseTrackFeatureArtistIds[i],
            (value) => setState(() => _releaseTrackFeatureArtistIds[i] = value)),
          if (_releaseType != 'single' && _releaseTrackTitles.length > 1)
            Align(alignment: Alignment.centerRight, child: IconButton(
              tooltip: appText(context, 'Remove track', 'ٹریک ہٹائیں'),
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
        icon: const Icon(Icons.add), label: Text(appText(context, 'Add track', 'ٹریک شامل کریں')),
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
        segments: [
          ButtonSegment(value: 'original', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text(appText(context, 'Original', 'اصل'), maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'adaptation', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text(appText(context, 'Adaptation', 'ماخوذ تخلیق'), maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'arrangement', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text(appText(context, 'Arrangement', 'ترتیب'), maxLines: 1, softWrap: false))),
          ButtonSegment(value: 'medley', label: FittedBox(
            fit: BoxFit.scaleDown, child: Text(appText(context, 'Medley', 'میڈلے'), maxLines: 1, softWrap: false))),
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
    Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(appText(context, 'Included Compositions', 'شامل کمپوزیشنز'), style: TextStyle(fontWeight: FontWeight.w600)),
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
              border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color:
                _showValidationErrors && _compositionType == 'medley' &&
                _medleyCompositions[i]['title']!.text.trim().isEmpty
                  ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color:
                _showValidationErrors && _compositionType == 'medley' &&
                _medleyCompositions[i]['title']!.text.trim().isEmpty
                  ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color:
                _showValidationErrors && _compositionType == 'medley' &&
                _medleyCompositions[i]['title']!.text.trim().isEmpty
                  ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
              errorStyle: const TextStyle(height: 0, fontSize: 0),
              constraints: const BoxConstraints.tightFor(height: 48),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onChanged: (_) { if (_showValidationErrors) setState(() {}); },
            validator: (value) => _compositionType == 'medley' && (value == null || value.trim().isEmpty)
                ? 'Required' : null,
          )),
          const SizedBox(width: _catalogFormFieldHorizontalGap),
          Expanded(flex: 4, child: TextFormField(
            controller: _medleyCompositions[i]['composer'],
            decoration: InputDecoration(
              labelText: appText(context, 'Composer', 'کمپوزر'),
              border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
              constraints: BoxConstraints.tightFor(height: 48),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          if (_medleyCompositions.length > 2)
            IconButton(
              tooltip: appText(context, 'Remove composition', 'کمپوزیشن ہٹائیں'),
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
        label: Text(appText(context, 'Add composition', 'کمپوزیشن شامل کریں')),
      ),
    ),
  ];


  Widget _artistRoleSelector() => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        multiSelectionEnabled: false,
        emptySelectionAllowed: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: <String>['Artist', ...CatalogService.contributorRoleOptions.where((role) => role != 'Remixer')].map((role) =>
          ButtonSegment<String>(
            value: role,
            label: Text(
              role,
              maxLines: 1,
              softWrap: false,
            ),
          ),
        ).toList(growable: false),
        selected: _artistRoles,
        onSelectionChanged: (selection) => setState(() {
          _artistRoles
            ..clear()
            ..addAll(selection);
        }),
      ),
    ),
  );

  List<Widget> _artistRoleSpecificFields() {
    final role = _artistRoles.isEmpty ? 'Artist' : _artistRoles.first;
    switch (role) {
      case 'Arranger':
      case 'Composer':
        return [
          _artistField(_artistInstruments, 'Instruments'),
          _artistField(_artistGenres, 'Music Genres'),
        ];
      case 'Lyricist':
        return [
          _artistField(_artistWritingLanguage, 'Writing Language'),
          _artistField(_artistGenres, 'Lyrics Genres'),
          _artistField(_artistWritingStyle, 'Writing Style'),
        ];
      case 'Producer':
        return [
          _artistField(_artistGenres, 'Music Genres'),
          _artistField(_artistDaw, 'DAW / Production Software'),
          _artistField(_artistStudioName, 'Studio Name'),
        ];
      default:
        return const [];
    }
  }

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [
          _artistRoleSelector(),
          _artistHeaderFields(),
          Row(
            children: [
              Expanded(
                child: _artistField(_phone, 'Phone Number', keyboard: TextInputType.phone),
              ),
              const SizedBox(width: _catalogFormFieldVerticalGap),
              Expanded(
                child: _artistField(_email, 'Email', keyboard: TextInputType.emailAddress),
              ),
            ],
          ),
          _artistField(_address, 'Address', lines: 2),
          if (_artistRoles.contains('Artist')) ...[
            _artistField(_spotifyProfile, 'Spotify Profile', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
            _artistField(_youtubeChannel, 'YouTube Channel', keyboard: TextInputType.url, capitalization: TextCapitalization.none),
          ],
          ..._artistRoleSpecificFields(),
          _artistField(_notes, 'Notes / Biography', lines: 2),
        ];
      case 'Label':
        return [
          _field(_name, 'Label name', required: true),
          _dropdown<String?>('Company', _labelCompanyId, [
            DropdownMenuItem<String?>(value: null, child: Text(appText(context, 'Select Company', 'کمپنی منتخب کریں'))),
            ..._availableCompanies.map((company) => DropdownMenuItem<String?>(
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
          _dropdown<String>('Platform type', _platformType, [
            DropdownMenuItem(value: 'streaming', child: Text(appText(context, 'Streaming', 'اسٹریمنگ'))),
            DropdownMenuItem(value: 'download_store', child: Text(appText(context, 'Download Store', 'ڈاؤن لوڈ اسٹور'))),
            DropdownMenuItem(value: 'video_platform', child: Text(appText(context, 'Video Platform', 'ویڈیو پلیٹ فارم'))),
          ], (value) => setState(() => _platformType = value ?? 'streaming'), required: true),
          _field(_website, 'Website URL', required: false, keyboard: TextInputType.url),
          _platformTerritorySelectionField(),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(appText(context, 'Active', 'فعال')),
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
                segments: [
                  ButtonSegment(
                    value: 'single',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(appText(context, 'Single', 'سنگل'), maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'ep',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(appText(context, 'EP', 'EP'), maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'album',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(appText(context, 'Album', 'البم'), maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'compilation',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(appText(context, 'Compilation', 'مجموعہ'), maxLines: 1, softWrap: false),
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
              const fieldHeight = 48.0;
              const artworkSize =
                  fieldHeight * 3 + _catalogFormFieldVerticalGap * 2;
              final inputPadding = const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      children: [
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _releaseMainArtistId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: appText(context, 'Main Artist', 'مرکزی فنکار'),
                                border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
                                constraints: BoxConstraints.tightFor(height: fieldHeight),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text(appText(context, 'Select artist', 'فنکار منتخب کریں')),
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
                          const SizedBox(height: _catalogFormFieldVerticalGap),
                          SizedBox(
                            height: fieldHeight,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _distributorId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: appText(context, 'Distributor', 'ڈسٹری بیوٹر'),
                                border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
                                constraints: BoxConstraints.tightFor(
                                  height: fieldHeight,
                                ),
                                isDense: true,
                                contentPadding: inputPadding,
                              ),
                              items: [
                                DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text(appText(context, 'No distributor', 'کوئی ڈسٹری بیوٹر نہیں')),
                                ),
                                ..._availableDistributors.map(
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
                          const SizedBox(height: _catalogFormFieldVerticalGap),
                          SizedBox(
                            height: fieldHeight,
                            child: TextFormField(
                              controller: _upc,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: appText(context, 'UPC', 'UPC'),
                                border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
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
                                  tooltip: appText(context, 'Remove artwork', 'آرٹ ورک ہٹائیں'),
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
          _dropdown<String?>('Label (optional)', _labelId, [
            DropdownMenuItem<String?>(value: null, child: Text(appText(context, 'No label', 'کوئی لیبل نہیں'))),
            ..._availableLabels.map((r) => DropdownMenuItem<String?>(
              value: r['id'].toString(),
              child: Text(r['name'].toString(), overflow: TextOverflow.ellipsis),
            )),
          ], (v) => setState(() => _labelId = v)),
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
    final selectedNames = _availableTerritories
        .where((row) => _selectedPlatformTerritoryIds.contains(row['id']?.toString()))
        .map((row) => row['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);

    return InkWell(
      borderRadius: BorderRadius.all(Radius.circular(4)),
      onTap: _availableTerritories.isEmpty ? null : _selectPlatformTerritories,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: appText(context, 'Territories', 'علاقے'),
          helperText: appText(context, 'Select regions or individual countries.', 'علاقے یا انفرادی ممالک منتخب کریں۔'),
          border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
          constraints: const BoxConstraints.tightFor(height: 48),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          suffixIcon: const Icon(Icons.arrow_drop_down),
          suffixIconConstraints: const BoxConstraints.tightFor(width: 40, height: 48),
        ),
        child: _availableTerritories.isEmpty
            ? Text(appText(context, 'No territories added yet.', 'ابھی کوئی علاقہ شامل نہیں کیا گیا۔'))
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
    final regions = _availableTerritories
        .where((row) => row['territory_type'] == 'region')
        .toList(growable: false);
    final countriesByRegion = <String, List<Map<String, Object?>>>{};
    for (final region in regions) {
      final regionName = region['name']?.toString() ?? '';
      countriesByRegion[regionName] = _availableTerritories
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
              title: Text(appText(context, 'Select Territories', 'علاقے منتخب کریں')),
              content: SizedBox(
                width: 420,
                height: 460,
                child: Column(
                  children: [
                    TextField(
                      controller: searchController,
                      decoration: InputDecoration(
                        hintText: appText(context, 'Search regions or countries', 'علاقے یا ممالک تلاش کریں'),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: appText(context, 'Clear search', 'تلاش صاف کریں'),
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            searchController.clear();
                            setDialogState(() {});
                          },
                        ),
                        border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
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
                  child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, selected),
                  child: Text(appText(context, 'Apply', 'لاگو کریں')),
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
    final active = _availablePlatforms.where((row) =>
      row['is_active'] == 1 ||
      row['is_active'] == true ||
      row['is_active']?.toString() == '1').toList(growable: false);
    final available = <Map<String, Object?>>[
      ...active,
      ..._availablePlatforms.where((row) =>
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
        borderRadius: BorderRadius.all(Radius.circular(4)),
      ),
      child: ExpansionTile(
        key: const PageStorageKey<String>('release-store-platform-picker'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        title: Text(appText(context, 'Stores / Platforms', 'اسٹورز / پلیٹ فارمز')),
        children: [
          if (active.isNotEmpty) ...[
            CheckboxListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: Text(appText(context, 'Select All', 'سب منتخب کریں')),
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
                spacing: _catalogFormFieldVerticalGap,
                runSpacing: _catalogFormFieldVerticalGap,
                children: available.map((platform) {
              final id = platform['id'].toString();
              final selected = _selectedPlatformIds.contains(id);
              final scope = _releasePlatformTerritoryScopes[id] ?? 'worldwide';
              final territoryIds =
                  _releasePlatformTerritoryIds[id] ?? <String>{};
              final territoryNames = _availableTerritories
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
                            decoration: InputDecoration(
                              labelText: appText(context, 'Distribution Territory', 'تقسیم کا علاقہ'),
                              border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
                              constraints: BoxConstraints.tightFor(height: _catalogFormFieldHeight),
                              isDense: true,
                              contentPadding: _catalogFormFieldContentPadding,
                            ),
                            items: [
                              DropdownMenuItem(
                                value: 'worldwide', child: Text(appText(context, 'Worldwide', 'دنیا بھر میں'))),
                              DropdownMenuItem(
                                value: 'regions', child: Text(appText(context, 'Specific Regions', 'مخصوص علاقے'))),
                              DropdownMenuItem(
                                value: 'countries', child: Text(appText(context, 'Specific Countries', 'مخصوص ممالک'))),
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
                            const SizedBox(height: _catalogFormFieldVerticalGap),
                            InkWell(
                              borderRadius: BorderRadius.all(Radius.circular(4)),
                              onTap: _availableTerritories.isEmpty
                                  ? null
                                  : () => _selectPlatformTerritories(
                                      initialSelection:
                                          Set<String>.of(territoryIds),
                                      mode: scope,
                                      onApply: (result) => setState(() {
                                        _releasePlatformTerritoryIds[id] = result;
                                      }),
                                    ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  InputDecorator(
                                decoration: InputDecoration(
                                  labelText: scopeLabel,
                                                                    border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
                                  constraints: const BoxConstraints.tightFor(height: _catalogFormFieldHeight),
                                  isDense: true,
                                  contentPadding: _catalogFormFieldContentPadding,
                                  suffixIcon: const Icon(Icons.arrow_drop_down),
                                  suffixIconConstraints: const BoxConstraints.tightFor(width: 40, height: 48),
                                ),
                                child: Text(
                                  _availableTerritories.isEmpty
                                      ? 'No territories added yet.'
                                      : territoryNames.isEmpty
                                          ? 'Select $scopeLabel'
                                          : territoryNames.join(', '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(left: 12, top: 4),
                                    child: Text(
                                      scope == 'regions'
                                          ? 'Choose one or more regions.'
                                          : 'Choose one or more countries.',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ),
                                ],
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
            Padding(padding: const EdgeInsets.all(12), child: Text(appText(context, 'No active platforms added yet.', 'ابھی کوئی فعال پلیٹ فارم شامل نہیں کیا گیا۔')),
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
    'artistRoleDetails': {
      'instruments': _artistInstruments.text.trim(),
      'genres': _artistGenres.text.trim(),
      'writingLanguage': _artistWritingLanguage.text.trim(),
      'writingStyle': _artistWritingStyle.text.trim(),
      'daw': _artistDaw.text.trim(),
      'studioName': _artistStudioName.text.trim(),
    },
    'city': _city.text.trim(), 'spotifyProfile': _spotifyProfile.text.trim(),
    'youtubeChannel': _youtubeChannel.text.trim(),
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
      'composerId': _releaseTrackComposerIds[i],
      'lyricistId': _releaseTrackLyricistIds[i],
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
      'composerId': _compositionComposerId,
      'lyricistId': _compositionLyricistId,
    },
    'releaseId': _releaseId, 'mediaFileId': _mediaFileId,
    'isrc': _isrc.text.trim(),

    'iswc': _iswc.text.trim(), 'publisher': _publisher.text.trim(),
    'publisherId': _publisherId,
    'assetType': _assetType.text.trim(), 'assetId': _assetId.text.trim(),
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Select a Company for this Label.', 'اس لیبل کے لیے کمپنی منتخب کریں۔'))));
      return;
    }
        if (widget.kind == 'Royalty') {
      if (double.tryParse(_gross.text.trim()) == null || double.tryParse(_deductions.text.trim()) == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Enter valid royalty amounts.', 'رائلٹی کی درست رقم درج کریں۔'))));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(_values());
      if (!mounted) return;
      _formKey.currentState!.reset();
      for (final c in [_name,_legal,_notes,_website,_contactPerson,_email,_phone,_address,_country,_city,_spotifyProfile,_youtubeChannel,_artistInstruments,_artistGenres,_artistWritingLanguage,_artistWritingStyle,_artistDaw,_artistStudioName,_portalUrl,_date,_upc,_isrc,_iswc,_publisher,_originalWorkTitle,_originalComposer,_adaptationDetails,_arrangementDetails,_createCompanyController,_createPublisherController]) { c.clear(); }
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
      _compositionComposerId = null;
      _compositionLyricistId = null;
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Could not save', 'محفوظ نہیں ہو سکا')}: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  OutlineInputBorder _catalogFieldBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(_catalogFormFieldRadius),
    borderSide: BorderSide(color: color),
  );

  @override
  Widget build(BuildContext context) {
    final appTheme = Theme.of(context);
    final colors = appTheme.colorScheme;
    final catalogInputTheme = appTheme.inputDecorationTheme.copyWith(
      constraints: widget.kind == 'Release' || widget.kind == 'Composition'
          ? const BoxConstraints.tightFor(height: _catalogFormFieldHeight)
          : appTheme.inputDecorationTheme.constraints,
      border: _catalogFieldBorder(colors.outline),
      enabledBorder: _catalogFieldBorder(colors.outline),
      focusedBorder: _catalogFieldBorder(colors.primary),
      disabledBorder: _catalogFieldBorder(colors.outline),
      errorBorder: _catalogFieldBorder(colors.error),
      focusedErrorBorder: _catalogFieldBorder(colors.error),
    );
    return Theme(
      data: appTheme.copyWith(inputDecorationTheme: catalogInputTheme),
      child: Form(
    key: _formKey,
    child: Column(children: [
      Expanded(child: widget.kind == 'Artist'
          ? ListView(
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 5, AppPagePadding.defaultHorizontal, 10),
              children: _fields().map((field) => Padding(
                padding: const EdgeInsets.only(bottom: _catalogFormFieldVerticalGap),
                child: field,
              )).toList(),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 5, AppPagePadding.defaultHorizontal, 10),
              children: _fields().map((field) => Padding(
                padding: const EdgeInsets.only(bottom: _catalogFormFieldVerticalGap),
                child: field,
              )).toList(),
            )),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
          label: Text(_saving ? appText(context, 'Saving…', 'محفوظ کیا جا رہا ہے…') : widget.isEditing ? appText(context, 'Save changes', 'تبدیلیاں محفوظ کریں') : '${appText(context, 'Save', 'محفوظ کریں')} ${widget.kind}'),
        ))),
    ]),
      ),
    );
  }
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
    required CatalogFormSave onSave})
      : super(key:key,kind:'Release',artists:artists,labels:labels,companies:companies,publishers:publishers,
          distributors:distributors,releases:releases,platforms:platforms,
          audioFiles:audioFiles,onSave:onSave);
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
          onSave: onSave,
        );
}
