part of 'catalog_data_screen.dart';

extension _CompositionCrud on CatalogDataScreenState {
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

/// Dedicated entry page for Compositions records.
class CompositionsScreen extends StatelessWidget {
  const CompositionsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Compositions', showAppBar: true);
}
