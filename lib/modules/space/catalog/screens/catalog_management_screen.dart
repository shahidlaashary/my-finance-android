part of 'catalog_data_screen.dart';

extension _CatalogManagementPages on CatalogDataScreenState {
  Widget? _catalogManagementPage(String page) {
    return switch (page) {
      'Artists' => _catalogueList(
        _visibleRows(_artists, 'Artists'),
        (artist) => _artistListTile(artist),
        'No artists yet',
        'Add artists once and reuse them in composition credits.',
        Icons.people_outline,
        tabName: 'Artists',
        listLayout: true,
      ),
      'Stores / Platforms' => _catalogueList(
        _visibleRows(_platforms, 'Stores / Platforms'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Platform', title: row['name'].toString(),
          subtitle: '${switch (row['platform_type']) {
            'streaming' => 'Streaming',
            'download_store' => 'Download Store',
            'video_platform' => 'Video Platform',
            _ => 'Platform',
          }} • ${row['is_active'] == 1 ? 'Active' : 'Inactive'}',
          icon: Icons.public_outlined,
          onTap: () {},
          onEdit: () => _openForm('Platform', existing: row),
        ),
        'No stores / platforms yet',
        'Manage streaming services, download stores and video platforms.',
        Icons.public_outlined, tabName: 'Stores / Platforms', listLayout: true,
      ),
      'Releases' => _catalogueList(
        _visibleRows(_releases, 'Releases'),
        (release) => _namedEntityListTile(
          row: release,
          kind: 'Release',
          title: release['title'].toString(),
          subtitle: '${release['release_type']} • ${release['track_count']} tracks • UPC: ${release['upc']?.toString() ?? 'Not assigned'}',
          icon: Icons.album_outlined,
          onTap: () => _showRelease(release),
          onEdit: () => _editRelease(release),
        ),
        'No releases yet',
        'Add a Single, EP or Album to start your music catalogue.',
        Icons.album_outlined,
        tabName: 'Releases',
        listLayout: true,
      ),
      'Tracks' => _catalogueList(
        _visibleRows(_releaseTracks, 'Tracks'),
        (track) {
          final matchingReleases = _releases.where((row) => row['id']?.toString() == track['release_id']?.toString()).toList();
          final release = matchingReleases.isEmpty ? null : matchingReleases.first;
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              dense: true,
              leading: const CircleAvatar(child: Icon(Icons.audiotrack_outlined)),
              title: Text(track['title']?.toString() ?? 'Untitled track'),
              subtitle: Text('${track['release_title'] ?? 'Release'} • ISRC: ${track['isrc'] ?? 'Not assigned'}'),
              trailing: const Icon(Icons.edit_outlined, size: 19),
              onTap: release == null ? null : () => _editRelease(release),
            ),
          );
        },
        'No tracks yet',
        'Tracks are created and edited inside their existing Release form.',
        Icons.audiotrack_outlined,
        tabName: 'Tracks',
        listLayout: true,
      ),
      'Contributors' => _catalogueList(
        _visibleRows(_contributors, 'Contributors'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Contributor',
          title: row['display_name']?.toString() ?? '',
          subtitle: (row['contributor_roles']?.toString() ?? '').isEmpty ? 'No roles assigned' : row['contributor_roles'].toString(),
          icon: Icons.groups_outlined,
          onTap: () => _openContributorProfileEditor(existing: row),
          onEdit: () => _openContributorProfileEditor(existing: row),
          onDelete: () => _deleteContributor(row),
        ),
        'No contributors yet',
        'Add contributor profiles, then assign their professional roles.',
        Icons.groups_outlined,
        tabName: 'Contributors',
        listLayout: true,
      ),
      'Compositions' => _catalogueList(
        _visibleRows(_compositions, 'Compositions'),
        (composition) => _namedEntityListTile(
          row: composition,
          kind: 'Composition',
          title: composition['title'].toString(),
          subtitle: 'ISWC: ${composition['iswc'] ?? 'Not assigned'} • Publisher: ${composition['publisher_name'] ?? '—'}',
          icon: Icons.library_music_outlined,
          onTap: () => _showComposition(composition),
          onEdit: () => _openForm('Composition', existing: composition),
        ),
        'No compositions yet',
        'Register compositions, composers, lyricists, ISWC and publishing details.',
        Icons.library_music_outlined,
        tabName: 'Compositions',
        listLayout: true,
      ),
      'Royalties' => _catalogueList(
        _visibleRows(_royalties, 'Royalties'),
        (royalty) => _namedEntityListTile(
          row: royalty,
          kind: 'Royalty',
          title: ((royalty['type'] == 'publisher' ? royalty['publisher'] : royalty['distributor']) ?? royalty['rights_holder_name'] ?? royalty['payee_name'] ?? 'Royalty').toString(),
          subtitle: royalty['record_type'] == 'received'
              ? 'Received • ${royalty['currency_code']} ${royalty['net_amount']} • ${royalty['received_date']}'
              : '${royalty['asset_name']} • ${royalty['currency_code']} ${royalty['remaining_amount']} remaining • ${royalty['status']}',
          icon: Icons.payments_outlined,
          onTap: () => _editRoyalty(royalty),
          onEdit: () => _editRoyalty(royalty),
        ),
        'No royalty records yet',
        'Record royalty periods, gross earnings, deductions and payments.',
        Icons.payments_outlined,
        tabName: 'Royalties',
        listLayout: true,
      ),
      _ => null,
    };
  }
}


/// Record page owned by the Catalog Management card.
class CatalogManagementRecordsScreen extends StatelessWidget {
  const CatalogManagementRecordsScreen({
    super.key,
    required this.host,
    required this.pageName,
  });

  final CatalogDataScreenState host;
  final String pageName;

  static const pageNames = <String>{
    'Artists', 'Stores / Platforms', 'Releases', 'Tracks',
    'Contributors', 'Compositions', 'Royalties',
  };

  @override
  Widget build(BuildContext context) =>
      host._catalogManagementPage(pageName) ?? const SizedBox.shrink();
}
