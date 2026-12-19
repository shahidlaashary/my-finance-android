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


extension _CompositionsRead on CatalogDataScreenState {
  Widget _compositionsPage() => _catalogList(_visibleRows(_compositions, 'Compositions'), (composition) => _namedEntityListTile(row: composition, kind: 'Composition', title: composition['title'].toString(), subtitle: 'ISWC: ${composition['iswc'] ?? 'Not assigned'} • Publisher: ${composition['publisher_name'] ?? '—'}', icon: Icons.library_music_outlined, onTap: () => _showComposition(composition), onEdit: () => _openForm('Composition', existing: composition)), 'No compositions yet', 'Register compositions, composers, lyricists, ISWC and publishing details.', Icons.library_music_outlined, tabName: 'Compositions', listLayout: true);
}

/// Dedicated entry page for Compositions records.
class CompositionsScreen extends StatelessWidget {
  const CompositionsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Compositions', showAppBar: true);
}
