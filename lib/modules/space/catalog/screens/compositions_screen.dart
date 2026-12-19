part of 'catalog_data_screen.dart';

extension _CompositionCrud on CatalogDataScreenState {
  Future<Map<String, Object?>> _compositionFormValues(
    Map<String, Object?>? existing,
  ) async {
    final values = <String, Object?>{
      'name': existing?['title'],
      'notes': existing?['notes'],
      'iswc': existing?['iswc'],
      'publisher': existing?['publisher_name'],
      'compositionType': existing?['composition_type'] ?? 'original',
      'originalWorkTitle': existing?['original_work_title'],
      'originalComposer': existing?['original_composer'],
      'adaptationDetails': existing?['adaptation_details'],
      'arrangementDetails': existing?['arrangement_details'],
      'includedCompositions': existing?['included_compositions_json'] ?? '[]',
      'publisherId': existing?['publisher_id'],
    };
    if (existing != null) {
      final creditRows = await _compositionService
          .creditsForComposition(existing['id'].toString());
      final grouped = <String, List<String>>{};
      for (final row in creditRows) {
        grouped.putIfAbsent(row['credit_role'].toString(), () => <String>[])
            .add(row['artist_id'].toString());
      }
      values['credits'] = grouped;
    }
    return values;
  }

  Future<void> _saveCompositionEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    final iswc = (data['iswc'] as String? ?? '').trim();
          final publisher = (data['publisher'] as String? ?? '').trim();
          final publisherId = data['publisherId']?.toString();
          final credits = data['credits'] as Map<String, List<String>>? ?? <String, List<String>>{};
          final compositionType = data['compositionType']?.toString() ?? 'original';
          final originalWorkTitle = data['originalWorkTitle']?.toString();
          final originalComposer = data['originalComposer']?.toString();
          final adaptationDetails = data['adaptationDetails']?.toString();
          final arrangementDetails = data['arrangementDetails']?.toString();
          final includedCompositionsJson = data['includedCompositions']?.toString() ?? '[]';
          if (editing) {
            await _compositionService.updateComposition(
              id: existing['id'].toString(), title: name,
              iswc: iswc.isEmpty ? null : iswc,
              publisherName: publisher.isEmpty ? null : publisher,
              publisherId: publisherId,
              notes: notes,
              compositionType: compositionType,
              originalWorkTitle: originalWorkTitle,
              originalComposer: originalComposer,
              adaptationDetails: adaptationDetails,
              arrangementDetails: arrangementDetails,
              includedCompositionsJson: includedCompositionsJson,
              credits: credits,
            );
          } else {
            await _compositionService.createComposition(
              title: name, iswc: iswc.isEmpty ? null : iswc,
              publisherName: publisher.isEmpty ? null : publisher,
              publisherId: publisherId,
              notes: notes,
              compositionType: compositionType,
              originalWorkTitle: originalWorkTitle,
              originalComposer: originalComposer,
              adaptationDetails: adaptationDetails,
              arrangementDetails: arrangementDetails,
              includedCompositionsJson: includedCompositionsJson,
              credits: credits,
            );
          }
  }
  Future<void> _deleteCompositionRecord(Map<String, Object?> row) async {
    await _compositionService.deleteComposition(row['id'].toString());
  }
}


extension _CompositionDetails on CatalogDataScreenState {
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
}


extension _CompositionsRead on CatalogDataScreenState {
  Widget _compositionsPage() => _catalogList(_visibleRows(_compositions, 'Compositions'), (composition) => _namedEntityListTile(row: composition, kind: 'Composition', title: composition['title'].toString(), subtitle: 'ISWC: ${composition['iswc'] ?? 'Not assigned'} • Publisher: ${composition['publisher_name'] ?? '—'}', icon: Icons.library_music_outlined, onTap: () => _showComposition(composition), onEdit: () => _openForm('Composition', existing: composition)), 'No compositions yet', 'Register compositions, composers, lyricists, ISWC and publishing details.', Icons.library_music_outlined, tabName: 'Compositions', listLayout: true);
}

/// Dedicated entry page for Compositions records.

class CompositionsScreen extends StatelessWidget {
  const CompositionsScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Compositions',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
