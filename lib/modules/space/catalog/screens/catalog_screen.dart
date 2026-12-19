part of 'catalog_data_screen.dart';

extension _CatalogPages on CatalogDataScreenState {
  Widget? _catalogPage(String page) {
    return switch (page) {
      'Artists' => _artistsPage(),
      'Stores / Platforms' => _storesPlatformsPage(),
      'Releases' => _releasesPage(),
      'Tracks' => _tracksPage(),
      'Contributors' => _contributorsPage(),
      'Compositions' => _compositionsPage(),
      'Royalties' => _royaltiesPage(),
      _ => null,
    };
  }
}


/// Record page owned by the Catalog card.
class CatalogRecordsScreen extends StatelessWidget {
  const CatalogRecordsScreen({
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
      host._catalogPage(pageName) ?? const SizedBox.shrink();
}


extension _CatalogDetails on CatalogDataScreenState {
Future<void> _showLinkedReleases(String name, List<Map<String,Object?>> releases, VoidCallback onEdit) async {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, showDragHandle: true,
      builder: (sheet) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .72,
        child: Column(children: [
          ListTile(title: Text(name, style: Theme.of(sheet).textTheme.titleLarge),
            trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () { Navigator.pop(sheet); onEdit(); })),
          const Divider(height: 1),
          Expanded(child: releases.isEmpty
            ? const Center(child: Text('No linked releases yet'))
            : ListView.builder(itemCount: releases.length, itemBuilder: (_, i) {
                final release = releases[i];
                return ListTile(
                  leading: CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .16), child: Text(release['release_number'].toString(), style: TextStyle(color: Theme.of(context).colorScheme.primary))),
                  title: Text(release['title'].toString()),
                  subtitle: Text('${release['release_type']} • ${release['track_count']} tracks'),
                  onTap: () { Navigator.pop(sheet); _showRelease(release); },
                );
              })),
        ]),
      )),
    );
  }

Future<void> _showArtist(Map<String,Object?> artist) async {
    final details = <(String, String)>[
      ('Legal / Stage Name', 'legal_name'),
      ('Phone Number', 'phone'),
      ('Email', 'email'),
      ('Address', 'address'),
      ('City', 'city'),
      ('Country', 'country'),
      ('Spotify Profile', 'spotify_profile'),
      ('YouTube Channel', 'youtube_channel'),
      ('Apple Music Profile', 'apple_music_profile'),
      ('Social Media Links', 'social_media_links'),
      ('Notes / Biography', 'notes'),
    ].where((field) => (artist[field.$2]?.toString().trim() ?? '').isNotEmpty)
      .toList(growable: false);
    final photoPath = artist['photo_path']?.toString();
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, showDragHandle: true,
      builder: (sheet) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .82,
        child: Column(children: [
          ListTile(
            leading: CircleAvatar(
              radius: 26,
              backgroundImage: photoPath == null || photoPath.isEmpty ? null : FileImage(File(photoPath)),
              child: photoPath == null || photoPath.isEmpty ? const Icon(Icons.person_outline) : null,
            ),
            title: Text(artist['display_name'].toString(), style: Theme.of(sheet).textTheme.titleLarge),
            trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () {
              Navigator.pop(sheet);
              _editNamedRecord('Artist', artist);
            }),
          ),
          const Divider(height: 1),
          Expanded(child: ListView(children: [
            if (details.isEmpty)
              const Padding(padding: EdgeInsets.all(18), child: Text('No additional artist details'))
            else ...[
              const Padding(padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Text('Artist Details', style: TextStyle(fontWeight: FontWeight.w700))),
              ...details.map((field) => ListTile(
                dense: true, title: Text(field.$1),
                subtitle: Text(artist[field.$2].toString()),
              )),
            ],
          ])),
        ]),
      )),
    );
  }

Future<void> _showComposition(Map<String, Object?> composition) async {
    final credits = await _compositionService.creditsForComposition(
      composition['id'].toString(),
    );
    if (!mounted) return;

    final details = <(String, String)>[
      ('Composition Type', composition['composition_type']?.toString() ?? ''),
      ('ISWC', composition['iswc']?.toString() ?? ''),
      ('Publisher', composition['publisher_name']?.toString() ?? ''),
      ('Original Work Title', composition['original_work_title']?.toString() ?? ''),
      ('Original Composer', composition['original_composer']?.toString() ?? ''),
      ('Adaptation Details', composition['adaptation_details']?.toString() ?? ''),
      ('Arrangement Details', composition['arrangement_details']?.toString() ?? ''),
      ('Notes', composition['notes']?.toString() ?? ''),
    ];

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.of(sheetContext).size.height * .78,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text(
              composition['title']?.toString() ?? 'Composition',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            ...details.where((field) => field.$2.trim().isNotEmpty).map((field) =>
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      field.$1,
                      style: Theme.of(sheetContext).textTheme.labelMedium?.copyWith(
                        color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    SelectableText(
                      field.$2,
                      style: Theme.of(sheetContext).textTheme.bodyLarge,
                    ),
                  ],
                ),
              ),
            ),
            if (credits.isNotEmpty) ...[
              const Divider(height: 24),
              Text('Credits', style: Theme.of(sheetContext).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...credits.map((credit) => ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.person_outline),
                title: Text(credit['display_name']?.toString() ?? 'Artist'),
                subtitle: Text(credit['credit_role']?.toString() ?? 'Credit'),
              )),
            ],
          ],
        ),
      ),
    );
  }

Future<void> _showRelease(Map<String, Object?> release) async {
    final id = release['id'].toString();
    final releaseType = release['release_type']?.toString() ?? '';
    final displayReleaseType = releaseType.isEmpty
        ? releaseType
        : '${releaseType[0].toUpperCase()}${releaseType.substring(1)}';
    final tracks = await _service.releaseTracks(id);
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


extension _CatalogAddActions on CatalogDataScreenState {
Future<void> _openPlusSheet({int initialIndex = 2}) async {
    final actions = <String, IconData>{
      'Artist': Icons.person_outline,
      'Composition': Icons.library_music_outlined,
      'Release': Icons.album_outlined,
      'Royalty': Icons.payments_outlined,
    };
    await showCatalogPlusSheet(
      context: context,
      title: 'Add to Catalog',
      initialIndex: initialIndex,
      actions: actions.entries.map((entry) => CatalogPlusAction(
        label: entry.key,
        title: 'Add ${entry.key}',
        icon: entry.value,
        formBuilder: (formContext) {
          final save = (Map<String, Object?> values) async {
            await _saveEntry(entry.key, values);
            if (formContext.mounted) Navigator.pop(formContext);
          };
          return switch (entry.key) {
            'Artist' => ArtistForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Release' => ReleaseForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases,
              platforms: _platforms,
              audioFiles: _audioFiles, onSave: save),
            'Composition' => CompositionForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Royalty' => RoyaltyForms(artists: _artists, labels: _labels, publishers: _publishers,
              distributors: _distributors, releases: _releases, releaseTracks: _releaseTracks,
              wallets: _wallets, rightsHolders: _rightsHolders, ownerships: _ownerships,
              receivedRecords: _royalties.where((r) => r['record_type'] == 'received').toList(),
              onSave: save),
            _ => throw StateError('Unsupported catalog form.'),
          };
        },
      )).toList(),
    );
  }

}
