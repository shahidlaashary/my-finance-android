import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../widgets/catalog_plus_sheet.dart';
import '../widgets/catalog_forms.dart';
import '../widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import '../services/catalog_service.dart';
import '../services/catalog_management_data.dart';
import '../services/industry_partners_data.dart';
import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'catalog_screen.dart';
import 'catalog_list.dart';
import 'partners_screen.dart';
import 'catalog_form_actions.dart';
import 'artists_screen.dart';
import 'stores_platforms_screen.dart';
import 'releases_screen.dart';
import 'compositions_screen.dart';
import 'tracks_screen.dart';
import 'contributors_screen.dart';
import 'royalties_screen.dart';
import 'labels_screen.dart';
import 'companies_screen.dart';
import 'publishers_screen.dart';
import 'distributors_screen.dart';
import 'catalog_data_screen.dart';

extension ReleaseCrud on CatalogDataScreenState {
  Future<Map<String, Object?>> releaseFormValues(
    Map<String, Object?>? existing,
  ) async => {
    'name': existing?['title'],
    'notes': existing?['notes'],
    'releaseType': existing?['release_type'] ?? 'single',
    'date': existing?['release_date'],
    'upc': existing?['upc'],
    'status': existing?['status'] ?? 'pending',
    'isrc': existing?['isrc'],
    'labelId': existing?['label_id'],
    'companyId': existing?['company_id'],
    'distributorId': existing?['distributor_id'],
    'artworkPath': existing?['artwork_path'],
    'mainArtistId': existing?['main_artist_id'],
    if (existing != null) ...{
      'tracks': await service.releaseTracks(existing['id'].toString()),
      'platformIds': await service.releasePlatformIds(existing['id'].toString()),
      'releasePlatformTerritories':
          await service.releasePlatformTerritories(existing['id'].toString()),
    },
  };

  Future<void> saveReleaseEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    String? artworkPath;
          final selectedArtwork = data['artworkPath'] as String?;
          final oldArtwork = existing?['artwork_path']?.toString();
          final artworkChanged = selectedArtwork != null && selectedArtwork != oldArtwork;
          if (artworkChanged) {
            final directory = await getApplicationDocumentsDirectory();
            final artworkDirectory = Directory(p.join(directory.path, 'studio', 'release_artwork'));
            await artworkDirectory.create(recursive: true);
            final extension = p.extension(selectedArtwork).toLowerCase();
            final target = p.join(artworkDirectory.path, 'release_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}');
            artworkPath = (await File(selectedArtwork).copy(target)).path;
          }
          final date = data['date'] as String;
          final upc = data['upc'] as String;
          final releaseType = data['releaseType'] as String;
          final labelId = data['labelId'] as String?;
          final companyId = data['companyId'] as String?;
          final distributorId = data['distributorId'] as String?;
          final trackValues = (data['tracks'] as List<Map<String, Object?>>? ?? const <Map<String, Object?>>[])
              .map((track) => Map<String, Object?>.of(track)).toList();
          final platformTerritoryConfig = <String, Map<String, Object?>>{};
          final rawPlatformTerritories = data['releasePlatformTerritories'];
          if (rawPlatformTerritories is Map) {
            for (final entry in rawPlatformTerritories.entries) {
              if (entry.value is Map) {
                platformTerritoryConfig[entry.key.toString()] =
                    Map<String, Object?>.from(entry.value as Map);
              }
            }
          }
          if (editing) {
            await service.updateRelease(id: existing!['id'].toString(), title: name,
              releaseType: releaseType, releaseDate: date.isEmpty ? null : date,
              upc: upc.isEmpty ? null : upc, labelId: labelId, companyId: companyId,
              distributorId: distributorId, notes: notes, artworkPath: artworkPath,
              mainArtistId: data['mainArtistId']?.toString(),
              clearArtwork: data['clearArtwork'] == true);
            await service.replaceReleaseTracks(existing['id'].toString(),
              trackValues);
            await service.replaceReleasePlatforms(existing['id'].toString(),
              (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
              distribution: platformTerritoryConfig);
          } else {
            final releaseId = await service.createRelease(title: name, releaseType: releaseType,
              releaseDate: date.isEmpty ? null : date, upc: upc.isEmpty ? null : upc,
              labelId: labelId, companyId: companyId, distributorId: distributorId, notes: notes,
              artworkPath: artworkPath, mainArtistId: data['mainArtistId']?.toString());
            await service.replaceReleaseTracks(releaseId,
              trackValues);
            await service.replaceReleasePlatforms(releaseId,
              (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
              distribution: platformTerritoryConfig);
          }
  }
  Future<void> deleteReleaseRecord(Map<String, Object?> row) async {
    await service.deleteCatalogRecord('Release', row['id'].toString());
  }
}


extension ReleaseDetails on CatalogDataScreenState {
Future<void> showRelease(Map<String, Object?> release) async {
    final id = release['id'].toString();
    final releaseType = release['release_type']?.toString() ?? '';
    final displayReleaseType = releaseType.isEmpty
        ? releaseType
        : '${releaseType[0].toUpperCase()}${releaseType.substring(1)}';
    final tracks = await service.releaseTracks(id);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .78,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              if ((release['artwork_path']?.toString() ?? '').isNotEmpty)
                ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(release['artwork_path'].toString()), height: 220, width: double.infinity, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
              const SizedBox(height: 10),
              Text(release['title'].toString(), style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text('$displayReleaseType • Release No. ${release['release_number']}'),
              if ((release['upc']?.toString() ?? '').isNotEmpty) Text('UPC/EAN: ${release['upc']}'),
              Text('Label: ${release['label_name'] ?? '—'}'),
              Text('Company: ${release['company_name'] ?? '—'}'),
              Text('Distributor: ${release['distributor_name'] ?? '—'}'),
              const SizedBox(height: 12),
              Text('Tracks', style: Theme.of(sheetContext).textTheme.titleMedium),
              ...tracks.map((track) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.music_note_outlined),
                    title: Text(track['title'].toString()),
                    subtitle: Text('ISRC: ${track['isrc'] ?? 'Not assigned'}'),
                  ),
                ]),
              )),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}


extension ReleasesRead on CatalogDataScreenState {
  Widget releasesPage() => catalogList(visibleRows(releases, 'Releases'), (release) => namedEntityListTile(row: release, kind: 'Release', title: release['title'].toString(), subtitle: '${release['release_type']} • ${release['track_count']} tracks • UPC: ${release['upc']?.toString() ?? 'Not assigned'}', icon: Icons.album_outlined, onTap: () => showRelease(release), onEdit: () => editRelease(release)), 'No releases yet', 'Add a Single, EP or Album to start your music catalog.', Icons.album_outlined, tabName: 'Releases', listLayout: true);
}

/// Dedicated entry page for Releases records.

class ReleasesScreen extends StatelessWidget {
  const ReleasesScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Releases',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
