part of 'catalog_data_screen.dart';

extension _PlatformCrud on CatalogDataScreenState {
  Future<Map<String, Object?>> _platformFormValues(
    Map<String, Object?>? existing,
  ) async => {
    'name': existing?['name'],
    'platformType': existing?['platform_type'] ?? 'streaming',
    'platformActive': existing?['is_active'] != 0,
    'website': existing?['website'],
    'portalUrl': existing?['portal_url'],
    'notes': existing?['notes'],
    if (existing != null)
      'platformTerritoryIds':
          await _service.platformTerritoryIds(existing['id'].toString()),
  };

  Future<void> _savePlatformEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    await _service.savePlatform(
            id: editing ? existing['id'].toString() : null,
            name: name,
            type: data['platformType']?.toString() ?? 'streaming',
            website: (data['website'] as String? ?? '').trim(),
            active: data['platformActive'] == true,
            territoryIds: (data['platformTerritoryIds'] as List?)
                ?.map((value) => value.toString()).toList() ?? const [],
          );
  }
  Future<void> _deletePlatformRecord(Map<String, Object?> row) async {
    await _service.deletePlatform(row['id'].toString());
  }
}


extension _StoresPlatformsRead on CatalogDataScreenState {
  Widget _storesPlatformsPage() => _catalogList(_visibleRows(_platforms, 'Stores / Platforms'), (row) => _namedEntityListTile(row: row, kind: 'Platform', title: row['name'].toString(), subtitle: '${switch (row['platform_type']) { 'streaming' => 'Streaming', 'download_store' => 'Download Store', 'video_platform' => 'Video Platform', _ => 'Platform' }} • ${row['is_active'] == 1 ? 'Active' : 'Inactive'}', icon: Icons.public_outlined, onTap: () {}, onEdit: () => _openForm('Platform', existing: row)), 'No stores / platforms yet', 'Manage streaming services, download stores and video platforms.', Icons.public_outlined, tabName: 'Stores / Platforms', listLayout: true);
}

/// Dedicated entry page for Stores / Platforms records.

class StoresPlatformsScreen extends StatelessWidget {
  const StoresPlatformsScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Stores / Platforms',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
