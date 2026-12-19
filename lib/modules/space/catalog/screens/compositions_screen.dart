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

extension CompositionCrud on CatalogDataScreenState {
  Future<Map<String, Object?>> compositionFormValues(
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
      final creditRows = await compositionService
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

  Future<void> saveCompositionEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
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
            await compositionService.updateComposition(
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
            await compositionService.createComposition(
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
  Future<void> deleteCompositionRecord(Map<String, Object?> row) async {
    await compositionService.deleteComposition(row['id'].toString());
  }
}


extension CompositionDetails on CatalogDataScreenState {
Future<void> showComposition(Map<String, Object?> composition) async {
    final credits = await compositionService.creditsForComposition(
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


extension CompositionsRead on CatalogDataScreenState {
  Widget compositionsPage() => catalogList(visibleRows(compositions, 'Compositions'), (composition) => namedEntityListTile(row: composition, kind: 'Composition', title: composition['title'].toString(), subtitle: 'ISWC: ${composition['iswc'] ?? 'Not assigned'} • Publisher: ${composition['publisher_name'] ?? '—'}', icon: Icons.library_music_outlined, onTap: () => showComposition(composition), onEdit: () => openForm('Composition', existing: composition)), 'No compositions yet', 'Register compositions, composers, lyricists, ISWC and publishing details.', Icons.library_music_outlined, tabName: 'Compositions', listLayout: true);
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
