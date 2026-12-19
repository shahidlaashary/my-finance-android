part of 'catalog_data_screen.dart';

extension _PlatformCrud on CatalogDataScreenState {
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

/// Dedicated entry page for Stores / Platforms records.
class StoresPlatformsScreen extends StatelessWidget {
  const StoresPlatformsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Stores / Platforms', showAppBar: true);
}
