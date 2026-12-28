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

extension ReleaseCrud on CatalogSectionState {
  Future<Map<String, Object?>> releaseFormValues(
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
      'tracks': await service.releaseTracks(existing['id'].toString()),
      'platformIds': await service.releasePlatformIds(existing['id'].toString()),
      'releasePlatformTerritories':
          await service.releasePlatformTerritories(existing['id'].toString()),
    },
  };

  Future<void> saveReleaseEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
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
            await service.updateRelease(id: existing!['id'].toString(), title: name,
              releaseType: releaseType, releaseDate: date.isEmpty ? null : date,
              upc: upc.isEmpty ? null : upc, labelId: labelId, companyId: companyId,
              distributorId: distributorId, notes: notes, artworkPath: artworkPath,
              mainArtistId: data['mainArtistId']?.toString(),
              clearArtwork: data['clearArtwork'] == true);
            await service.replaceReleaseTracks(existing['id'].toString(),
              trackValues);
            await service.replaceReleasePlatforms(existing['id'].toString(),
              (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
              distribution: platformTerritoryConfig);
          } else {
            final releaseId = await service.createRelease(title: name, releaseType: releaseType,
              releaseDate: date.isEmpty ? null : date, upc: upc.isEmpty ? null : upc,
              labelId: labelId, companyId: companyId, distributorId: distributorId, notes: notes,
              artworkPath: artworkPath, mainArtistId: data['mainArtistId']?.toString());
            await service.replaceReleaseTracks(releaseId,
              trackValues);
            await service.replaceReleasePlatforms(releaseId,
              (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
              distribution: platformTerritoryConfig);
          }
  }
  Future<void> deleteReleaseRecord(Map<String, Object?> row) async {
    await service.deleteCatalogRecord('Release', row['id'].toString());
  }
}


extension ReleaseDetails on CatalogSectionState {
Future<void> showRelease(Map<String, Object?> release) async {
    final id = release['id'].toString();
    final releaseType = release['release_type']?.toString() ?? '';
    final displayReleaseType = releaseType.isEmpty
        ? releaseType
        : '${releaseType[0].toUpperCase()}${releaseType.substring(1)}';
    final tracks = await service.releaseTracks(id);
    if (!mounted) return;
    AppBottomSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBottomSheet.header(
              title: release['title'].toString(),
              onClose: () => Navigator.pop(sheetContext),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                children: [
                  if ((release['artwork_path']?.toString() ?? '').isNotEmpty)
                    ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(release['artwork_path'].toString()), height: 220, width: double.infinity, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
                  const SizedBox(height: 10),
              Text('$displayReleaseType • ${appText(sheetContext, 'Release No.', 'ریلیز نمبر')} ${release['release_number']}'),
              if ((release['upc']?.toString() ?? '').isNotEmpty) Text('UPC/EAN: ${release['upc']}'),
              Text('${appText(sheetContext, 'Label', 'لیبل')}: ${release['label_name'] ?? '—'}'),
              Text('${appText(sheetContext, 'Company', 'کمپنی')}: ${release['company_name'] ?? '—'}'),
              Text('${appText(sheetContext, 'Distributor', 'ڈسٹری بیوٹر')}: ${release['distributor_name'] ?? '—'}'),
              const SizedBox(height: 12),
              Text(appText(sheetContext, 'Tracks', 'Tracks'), style: Theme.of(sheetContext).textTheme.titleMedium),
              ...tracks.map((track) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.music_note_outlined),
                    title: Text(track['title'].toString()),
                    subtitle: Text('ISRC: ${track['isrc'] ?? appText(sheetContext, 'Not assigned', 'مقرر نہیں')}'),
                  ),
                ]),
              )),
              const SizedBox(height: 8),
              if ((release['takedown_status']?.toString() ?? '').isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.remove_circle_outline),
                  title: Text(appText(context, 'Takedown status', 'ہٹانے کی درخواست کی حیثیت')),
                  subtitle: Text(takedownStatusLabel(release['takedown_status'].toString())),
                ),
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  this.showReleaseTakedownHistory(release);
                },
                icon: const Icon(Icons.history),
                label: Text(appText(context, 'Takedown History', 'ہٹانے کی درخواستوں کی تاریخ')),
              ),
            ],
          ),
        ),
          ],
        ),
        ),
      ),
    );
  }
}


extension ReleasesRead on CatalogSectionState {
  Widget releasesPage() {
    const types = ['All', 'Single', 'EP', 'Album', 'Compilation'];
    final rows = visibleRows(releases, 'Releases');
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
              selected: {filterModeFor('Releases')},
              onSelectionChanged: (selection) => updateView(
                () => tabFilterModes['Releases'] = selection.first,
              ),
            ),
          ),
        ),
        Expanded(
          child: catalogList(
            rows,
            (release) => namedEntityListTile(
              row: release,
              kind: 'Release',
              title: release['title'].toString(),
              subtitle: '${release['release_type']} • ${release['track_count']} tracks • UPC: ${release['upc']?.toString() ?? 'Not assigned'}${(release['takedown_status']?.toString() ?? '').isEmpty ? '' : ' • Takedown: ${takedownStatusLabel(release['takedown_status'].toString())}'}',
              icon: Icons.album_outlined,
              onTap: () => showRelease(release),
              onEdit: () => editRelease(release),
              onTakedown: () => this.requestReleaseTakedown(release),
            ),
            'No releases yet',
            'Add a Single, EP or Album to start your music catalog.',
            Icons.album_outlined,
            tabName: 'Releases',
            listLayout: true,
            listTopPadding: 4,
          ),
        ),
      ],
    );
  }
}

const Map<String, String> _takedownStatusLabels = {
  'requested': 'Takedown Requested',
  'in_progress': 'Takedown In Progress',
  'completed': 'Takedown Completed',
  'rejected': 'Takedown Rejected',
  'cancelled': 'Cancelled',
};

String takedownStatusLabel(String status) =>
    _takedownStatusLabels[status] ?? status;

extension ReleaseTakedown on CatalogSectionState {
  Future<void> requestReleaseTakedown(Map<String, Object?> release) async {
    final releaseId = release['id']?.toString() ?? '';
    if (releaseId.isEmpty) return;

    final history = await service.releaseTakedownRequests(releaseId);
    if (!mounted) return;
    final active = history.where((request) =>
        request['status'] == 'requested' || request['status'] == 'in_progress');
    if (active.isNotEmpty) {
      await this.showReleaseTakedownHistory(release);
      return;
    }

    final availablePlatforms = await service.releasePlatforms(releaseId);
    if (!mounted) return;
    if (availablePlatforms.isEmpty) {
      showMessage('Assign at least one Store / Platform to this release before requesting a takedown.');
      return;
    }

    const reasons = [
      'Copyright issue',
      'Rights dispute',
      'Duplicate release',
      'Incorrect metadata',
      'Other',
    ];
    var selectedReason = reasons.first;
    final selectedPlatformIds =
        availablePlatforms.map((platform) => platform['id'].toString()).toSet();
    final detailsController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(appText(context, 'Request Release Takedown', 'ریلیز ہٹانے کی درخواست دیں')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(appText(context, 'Reason', 'وجہ')),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: selectedReason,
                    isExpanded: true,
                    items: reasons.map((reason) => DropdownMenuItem(
                      value: reason,
                      child: Text(reason),
                    )).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => selectedReason = value);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: detailsController,
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: appText(context, 'Additional details', 'مزید تفصیلات'),
                      hintText: appText(context, 'Optional details about this request', 'اس درخواست کے بارے میں اضافی تفصیلات (اختیاری)'),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(appText(context, 'Stores / Platforms', 'اسٹورز / پلیٹ فارمز')),
                  const SizedBox(height: 4),
                  ...availablePlatforms.map((platform) {
                    final id = platform['id'].toString();
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: selectedPlatformIds.contains(id),
                      title: Text(platform['name']?.toString() ?? ''),
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (checked) => setDialogState(() {
                        if (checked == true) {
                          selectedPlatformIds.add(id);
                        } else {
                          selectedPlatformIds.remove(id);
                        }
                      }),
                    );
                  }),
                  const SizedBox(height: 4),
                  Text(
                    'The release record and its tracks will remain in your Catalog.',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
            ),
            FilledButton(
              onPressed: selectedPlatformIds.isEmpty ||
                      (selectedReason == 'Other' &&
                          detailsController.text.trim().isEmpty)
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: Text(appText(context, 'Request Takedown', 'ہٹانے کی درخواست دیں')),
            ),
          ],
        ),
      ),
    );
    final details = detailsController.text.trim();
    detailsController.dispose();
    if (confirmed != true || !mounted) return;

    try {
      final selected = availablePlatforms.where((platform) =>
          selectedPlatformIds.contains(platform['id'].toString())).toList();
      await service.createReleaseTakedownRequest(
        releaseId: releaseId,
        reason: selectedReason,
        reasonDetails: details,
        selectedPlatforms: selected,
      );
      await loadRecords();
      if (mounted) showMessage('Takedown request saved. The release record has been kept.');
    } catch (error) {
      if (mounted) showMessage('Could not save takedown request. $error');
    }
  }

  Future<void> showReleaseTakedownHistory(
    Map<String, Object?> release,
  ) async {
    final releaseId = release['id']?.toString() ?? '';
    if (releaseId.isEmpty) return;
    var requests = await service.releaseTakedownRequests(releaseId);
    if (!mounted) return;

    await AppBottomSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBottomSheet.header(
              title: appText(context, 'Takedown History', 'ہٹانے کی درخواستوں کی تاریخ'),
              onClose: () => Navigator.pop(sheetContext),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                children: [
              Text(release['title']?.toString() ?? 'Release'),
              const SizedBox(height: 14),
              if (requests.isEmpty)
                Text(appText(context, 'No takedown requests yet.', 'ابھی ہٹانے کی کوئی درخواست موجود نہیں۔'))
              else
                ...requests.map((request) {
                  final status = request['status']?.toString() ?? 'requested';
                  final platforms =
                      request['selected_platforms'] as List<Map<String, Object?>>? ??
                          const <Map<String, Object?>>[];
                  final platformNames = platforms
                      .map((platform) => platform['name']?.toString() ?? '')
                      .where((name) => name.isNotEmpty)
                      .join(', ');
                  final date = DateTime.tryParse(
                    request['requested_at']?.toString() ?? '',
                  );
                  final canUpdate =
                      status == 'requested' || status == 'in_progress';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  takedownStatusLabel(status),
                                  style: Theme.of(sheetContext)
                                      .textTheme.titleSmall,
                                ),
                              ),
                              if (canUpdate)
                                PopupMenuButton<String>(
                                  tooltip: appText(context, 'Update request', 'درخواست اپ ڈیٹ کریں'),
                                  onSelected: (action) async {
                                    try {
                                      if (action == 'cancel') {
                                        await service
                                            .cancelReleaseTakedownRequest(
                                                request['id'].toString());
                                      } else {
                                        await service.updateReleaseTakedownStatus(
                                          requestId: request['id'].toString(),
                                          status: action,
                                        );
                                      }
                                      requests = await service
                                          .releaseTakedownRequests(releaseId);
                                      if (mounted) {
                                        await loadRecords();
                                      }
                                      setSheetState(() {});
                                    } catch (error) {
                                      if (mounted) {
                                        showMessage('Could not update takedown request. $error');
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    if (status == 'requested')
                                      PopupMenuItem(
                                        value: 'in_progress',
                                        child: Text(appText(context, 'Mark In Progress', 'زیرِ کارروائی نشان زد کریں')),
                                      ),
                                    PopupMenuItem(
                                      value: 'completed',
                                      child: Text(appText(context, 'Mark Completed', 'مکمل نشان زد کریں')),
                                    ),
                                    PopupMenuItem(
                                      value: 'rejected',
                                      child: Text(appText(context, 'Mark Rejected', 'مسترد نشان زد کریں')),
                                    ),
                                    if (status == 'requested')
                                      PopupMenuItem(
                                        value: 'cancel',
                                        child: Text(appText(context, 'Cancel Request', 'درخواست منسوخ کریں')),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                          Text('${appText(context, 'Reason', 'وجہ')}: ${request['reason'] ?? '—'}'),
                          if ((request['reason_details']?.toString() ?? '')
                              .isNotEmpty)
                            Text('${appText(context, 'Details', 'تفصیلات')}: ${request['reason_details']}'),
                          if (platformNames.isNotEmpty)
                            Text('${appText(context, 'Platforms', 'پلیٹ فارمز')}: $platformNames'),
                          if (date != null)
                            Text('${appText(context, 'Requested', 'درخواست کی تاریخ')}: ${date.toLocal().toString().split(' ').first}'),
                        ],
                      ),
                    ),
                  );
                }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Catalog section for release records and their linked track metadata.
class ReleasesScreen extends StatefulWidget implements SpaceSectionHost {
  const ReleasesScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Releases';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<ReleasesScreen> createState() => _ReleasesScreenState();
}
class _ReleasesScreenState extends CatalogSectionState<ReleasesScreen> {}
