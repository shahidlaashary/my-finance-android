import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../widgets/catalog_plus_sheet.dart';
import '../widgets/catalog_forms.dart';
import '../widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import '../services/catalog_service.dart';
import '../services/catalog_management_data.dart';

import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_list.dart';
import 'package:my_finance/modules/space/catalog/actions/catalog_form_actions.dart';

Map<String, Object?> _decodeArtistRoleDetails(Object? raw) {
  if (raw == null || raw.toString().trim().isEmpty) return <String, Object?>{};
  try {
    final decoded = jsonDecode(raw.toString());
    return decoded is Map ? Map<String, Object?>.from(decoded) : <String, Object?>{};
  } catch (_) {
    return <String, Object?>{};
  }
}

extension ArtistCrud on CatalogSectionState {
  Map<String, Object?> artistFormValues(Map<String, Object?>? existing) => {
    'name': existing?['display_name'] ?? existing?['name'],
    'legal': existing?['legal_name'],
    'notes': existing?['notes'],
    'artistPhotoPath': existing?['photo_path'],
    'spotifyProfile': existing?['spotify_profile'],
    'youtubeChannel': existing?['youtube_channel'],
    'phone': existing?['phone'],
    'email': existing?['email'],
    'address': existing?['address'],
    'artistRoles': existing?['role']?.toString().split(',').map((role) => role.trim()).toList() ?? const <String>[],
    'artistRoleDetails': _decodeArtistRoleDetails(existing?['role_details_json']),
  };

  Future<void> saveArtistEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    final selectedPhoto = data['artistPhotoPath']?.toString();
          final oldPhoto = existing?['photo_path']?.toString();
          String? photoPath = oldPhoto;
          if (data['clearArtistPhoto'] == true) {
            photoPath = null;
          } else if (selectedPhoto != null && selectedPhoto.isNotEmpty && selectedPhoto != oldPhoto) {
            final directory = await MySpaceService.instance.filesDirectory;
            final photoDirectory = Directory(p.join(directory.path, 'artist_profiles'));
            await photoDirectory.create(recursive: true);
            final extension = p.extension(selectedPhoto).toLowerCase();
            final target = p.join(photoDirectory.path,
              'artist_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}');
            photoPath = (await File(selectedPhoto).copy(target)).path;
          }
          final legal = (data['legal'] as String? ?? '').trim();
          final phone = (data['phone'] as String? ?? '').trim();
          final address = (data['address'] as String? ?? '').trim();
          final email = (data['email'] as String? ?? '').trim();
          final spotify = (data['spotifyProfile'] as String? ?? '').trim();
          final youtube = (data['youtubeChannel'] as String? ?? '').trim();
          final roleDetails = data['artistRoleDetails'] is Map
              ? Map<String, Object?>.from(data['artistRoleDetails'] as Map)
              : <String, Object?>{};
          final roleDetailsJson = jsonEncode(roleDetails.map((key, value) => MapEntry(key, value.toString().trim())));
          final optional = (String value) => value.isEmpty ? null : value;
          if (editing) {
            await service.updateArtist(existing['id'].toString(), name,
              legalName: optional(legal), photoPath: photoPath, phone: optional(phone),
              address: optional(address), youtubeChannel: optional(youtube), notes: notes, roleDetailsJson: roleDetailsJson);
            await service.setArtistRoles(existing['id'].toString(),
              (data['artistRoles'] as List? ?? const []).map((role) => role.toString()).toList());
          } else {
            await service.createArtist(name,
              legalName: optional(legal), photoPath: photoPath, phone: optional(phone),
              address: optional(address), youtubeChannel: optional(youtube), notes: notes, roleDetailsJson: roleDetailsJson);
            await refreshRecords();
            final createdArtist = artists.firstWhere((row) =>
              row['display_name']?.toString().trim() == name.trim());
            await service.setArtistRoles(createdArtist['id'].toString(),
              (data['artistRoles'] as List? ?? const []).map((role) => role.toString()).toList());
          }
          if (data['clearArtistPhoto'] == true && oldPhoto != null && oldPhoto.isNotEmpty) {
            final photoDirectory = p.join((await MySpaceService.instance.filesDirectory).path, 'artist_profiles');
            if (p.isWithin(photoDirectory, oldPhoto)) {
              final oldFile = File(oldPhoto);
              if (await oldFile.exists()) await oldFile.delete();
            }
          }
  }
  Future<void> deleteArtistRecord(Map<String, Object?> row) async {
    await service.deleteCatalogRecord('Creator', row['id'].toString());
  }
}


extension ArtistDetails on CatalogSectionState {
Future<void> showArtist(Map<String,Object?> artist) async {
    final artistId = artist['id']?.toString() ?? '';
    final db = await MySpaceService.instance.database;
    final linkedAgreements = artistId.isEmpty
        ? <Map<String, Object?>>[]
        : await db.rawQuery('''
            SELECT wa.* FROM work_agreements wa
            INNER JOIN releases r ON r.id = wa.release_id
            WHERE r.main_artist_id = ?
            ORDER BY wa.updated_at DESC, wa.id DESC
          ''', [artistId]);
    final details = <(String, String)>[
      ('Role', 'role'),
      ('Legal / Stage Name', 'legal_name'),
      ('Phone Number', 'phone'),
      ('Address', 'address'),
      ('Email', 'email'),
      ('Spotify Profile', 'spotify_profile'),
      ('YouTube Channel', 'youtube_channel'),
      ('Notes / Biography', 'notes'),
    ].where((field) => (artist[field.$2]?.toString().trim() ?? '').isNotEmpty)
      .toList(growable: true);
    final roleDetails = _decodeArtistRoleDetails(artist['role_details_json']);
    final role = artist['role']?.toString().split(',').map((value) => value.trim()).firstWhere(
      (value) => value.isNotEmpty, orElse: () => 'Artist') ?? 'Artist';
    final roleDetailLabels = <String, String>{
      if (role == 'Arranger' || role == 'Composer') ...{
        'instruments': 'Instruments',
        'genres': 'Music Genres',
      },
      if (role == 'Lyricist') ...{
        'writingLanguage': 'Writing Language',
        'genres': 'Lyrics Genres',
        'writingStyle': 'Writing Style',
      },
      if (role == 'Producer') ...{
        'genres': 'Music Genres',
        'daw': 'DAW / Production Software',
        'studioName': 'Studio Name',
      },
    };
    for (final entry in roleDetailLabels.entries) {
      final value = roleDetails[entry.key]?.toString().trim() ?? '';
      if (value.isNotEmpty) details.add((entry.value, entry.key));
    }
    final photoPath = artist['photo_path']?.toString();
    AppBottomSheet.show<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, builder: (sheet) => SafeArea(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppBottomSheet.header(
            title: artist['display_name'].toString(),
            leading: CircleAvatar(
              radius: 14,
              backgroundImage: photoPath == null || photoPath.isEmpty ? null : FileImage(File(photoPath)),
              child: photoPath == null || photoPath.isEmpty ? const Icon(Icons.person_outline, size: 16) : null,
            ),
            actions: [
              IconButton(
                tooltip: appText(sheet, 'Edit Artist', 'Edit Artist'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () {
                  Navigator.pop(sheet);
                  editNamedRecord('Artist', artist);
                },
              ),
            ],
            onClose: () => Navigator.pop(sheet),
          ),
          Flexible(child: ListView(shrinkWrap: true, children: [
            if (details.isEmpty)
              Padding(padding: const EdgeInsets.all(18), child: Text(appText(sheet, 'No additional creator details', 'No additional creator details')))
            else ...[
              Padding(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 14, AppPagePadding.defaultHorizontal, 4),
                child: Text(appText(sheet, 'Creator Details', 'Creator Details'), style: TextStyle(fontWeight: FontWeight.w700))),
              ...details.map((field) => ListTile(
                dense: true, title: Text(field.$1),
                subtitle: Text(roleDetailLabels.containsKey(field.$2)
                    ? roleDetails[field.$2].toString()
                    : artist[field.$2].toString()),
              )),
            ],
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 14, AppPagePadding.defaultHorizontal, 4),
              child: Text(appText(sheet, 'Agreements', 'Agreements'), style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            if (linkedAgreements.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 18),
                child: Text(appText(sheet, 'No agreements linked to this Artist', 'No agreements linked to this Artist')),
              )
            else
              ...linkedAgreements.map((agreement) => ListTile(
                dense: true,
                leading: const Icon(Icons.description_outlined),
                title: Text(
                  agreement['title']?.toString().trim().isNotEmpty == true
                      ? agreement['title'].toString()
                      : 'Untitled Agreement',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text([
                  agreement['category']?.toString() ?? '',
                  agreement['status']?.toString() ?? '',
                ].where((value) => value.trim().isNotEmpty).join(' • ')),
              )),
          ])),
        ],
      )),
    );
  }
}


extension ArtistsRead on CatalogSectionState {
  Widget artistsPage() {
    final rows = visibleRows(artists, 'Artists')
        .where((row) => row['role']?.toString() == creatorRoleTab)
        .toList();
    const roles = ['Artist', 'Arranger', 'Composer', 'Lyricist', 'Producer'];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 2, vertical: 10),
              ),
              textStyle: const WidgetStatePropertyAll(
                TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            segments: roles.map((role) => ButtonSegment<String>(
              value: role,
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(role, maxLines: 1, softWrap: false),
              ),
            )).toList(),
            selected: {creatorRoleTab},
            onSelectionChanged: (selection) =>
                updateView(() => creatorRoleTab = selection.first),
          ),
        ),
      ),
      Expanded(child: catalogList(
        rows, (creator) => artistListTile(creator),
        'No $creatorRoleTab yet',
        'Add $creatorRoleTab to get started.',
        Icons.people_outline, tabName: 'Artists', listLayout: true, listTopPadding: 4,
      )),
    ]);
  }
}

/// Dedicated entry page for Artists records.

class ArtistsScreen extends StatefulWidget implements SpaceSectionHost {
  const ArtistsScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Artists';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<ArtistsScreen> createState() => _ArtistsScreenState();
}
class _ArtistsScreenState extends CatalogSectionState<ArtistsScreen> {}
