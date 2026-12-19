part of 'catalog_data_screen.dart';

extension _ReleaseCrud on CatalogDataScreenState {
  Future<Map<String, Object?>> _releaseFormValues(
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
      'tracks': await _service.releaseTracks(existing['id'].toString()),
      'platformIds': await _service.releasePlatformIds(existing['id'].toString()),
      'releasePlatformTerritories':
          await _service.releasePlatformTerritories(existing['id'].toString()),
    },
  };

  Future<void> _saveReleaseEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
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
            await _service.updateRelease(id: existing!['id'].toString(), title: name,
              releaseType: releaseType, releaseDate: date.isEmpty ? null : date,
              upc: upc.isEmpty ? null : upc, labelId: labelId, companyId: companyId,
              distributorId: distributorId, notes: notes, artworkPath: artworkPath,
              mainArtistId: data['mainArtistId']?.toString(),
              clearArtwork: data['clearArtwork'] == true);
            await _service.replaceReleaseTracks(existing['id'].toString(),
              trackValues);
            await _service.replaceReleasePlatforms(existing['id'].toString(),
              (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
              distribution: platformTerritoryConfig);
          } else {
            final releaseId = await _service.createRelease(title: name, releaseType: releaseType,
              releaseDate: date.isEmpty ? null : date, upc: upc.isEmpty ? null : upc,
              labelId: labelId, companyId: companyId, distributorId: distributorId, notes: notes,
              artworkPath: artworkPath, mainArtistId: data['mainArtistId']?.toString());
            await _service.replaceReleaseTracks(releaseId,
              trackValues);
            await _service.replaceReleasePlatforms(releaseId,
              (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
              distribution: platformTerritoryConfig);
          }
  }
  Future<void> _deleteReleaseRecord(Map<String, Object?> row) async {
    await _service.deleteCatalogRecord('Release', row['id'].toString());
  }
}


extension _ReleasesRead on CatalogDataScreenState {
  Widget _releasesPage() => _catalogList(_visibleRows(_releases, 'Releases'), (release) => _namedEntityListTile(row: release, kind: 'Release', title: release['title'].toString(), subtitle: '${release['release_type']} • ${release['track_count']} tracks • UPC: ${release['upc']?.toString() ?? 'Not assigned'}', icon: Icons.album_outlined, onTap: () => _showRelease(release), onEdit: () => _editRelease(release)), 'No releases yet', 'Add a Single, EP or Album to start your music catalog.', Icons.album_outlined, tabName: 'Releases', listLayout: true);
}

/// Dedicated entry page for Releases records.
class ReleasesScreen extends StatelessWidget {
  const ReleasesScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Releases', showAppBar: true);
}
