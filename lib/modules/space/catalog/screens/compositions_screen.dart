import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../widgets/catalog_plus_sheet.dart';
import '../widgets/catalog_forms.dart';
import '../widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import '../services/catalog_service.dart';
import '../services/catalog_management_data.dart';

import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_list.dart';
import 'package:my_finance/modules/space/catalog/actions/catalog_form_actions.dart';

extension CompositionCrud on CatalogSectionState {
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
      values['composerId'] = existing['composer_id']?.toString();
      values['lyricistId'] = existing['lyricist_id']?.toString();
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
          final composerId = data['composerId']?.toString() ?? '';
          final lyricistId = data['lyricistId']?.toString() ?? '';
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
              composerId: composerId,
              lyricistId: lyricistId,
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
              composerId: composerId,
              lyricistId: lyricistId,
            );
          }
  }
  Future<void> deleteCompositionRecord(Map<String, Object?> row) async {
    await compositionService.deleteComposition(row['id'].toString());
  }
}


extension CompositionDetails on CatalogSectionState {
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

    AppBottomSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppBottomSheet.header(
            title: composition['title']?.toString() ?? 'Composition',
            onClose: () => Navigator.pop(sheetContext),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
              children: [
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
              Text(appText(sheetContext, 'Credits', 'Credits'), style: Theme.of(sheetContext).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...credits.map((credit) => ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.person_outline),
                title: Text(credit['display_name']?.toString() ?? appText(context, 'Artist', 'Artist')),
                subtitle: Text(credit['credit_role']?.toString() ?? appText(context, 'Credit', 'Credit')),
              )),
            ],
          ],
        ),
      ),
          ],
        ),
    );
  }
}


extension CompositionsRead on CatalogSectionState {
  Widget compositionsPage() {
    const types = ['All', 'Original', 'Adaptation', 'Arrangement', 'Medley'];
    final rows = visibleRows(compositions, 'Compositions');
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 2, vertical: 10),
                ),
                textStyle: const WidgetStatePropertyAll(
                  TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              segments: types.map((type) => ButtonSegment<String>(
                value: type,
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(type, maxLines: 1, softWrap: false),
                ),
              )).toList(),
              selected: {filterModeFor('Compositions')},
              onSelectionChanged: (selection) => updateView(
                () => tabFilterModes['Compositions'] = selection.first,
              ),
            ),
          ),
        ),
        Expanded(
          child: catalogList(
            rows,
            (composition) => namedEntityListTile(
              row: composition,
              kind: 'Composition',
              title: composition['title'].toString(),
              subtitle: 'ISWC: ${composition['iswc'] ?? appText(context, 'Not assigned', 'Not assigned')} • ${appText(context, 'Publisher', 'Publisher')}: ${composition['publisher_name'] ?? '—'}',
              icon: Icons.library_music_outlined,
              onTap: () => showComposition(composition),
              onEdit: () => openForm('Composition', existing: composition),
            ),
            'No compositions yet',
            'Register compositions, composers, lyricists, ISWC and publishing details.',
            Icons.library_music_outlined,
            tabName: 'Compositions',
            listLayout: true,
            listTopPadding: 4,
          ),
        ),
      ],
    );
  }
}

/// Catalog section for musical compositions and their writer credits.
class CompositionsScreen extends StatefulWidget implements SpaceSectionHost {
  const CompositionsScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Compositions';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<CompositionsScreen> createState() => _CompositionsScreenState();
}
class _CompositionsScreenState extends CatalogSectionState<CompositionsScreen> {}
