import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_plus_sheet.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_forms.dart';
import 'package:my_finance/modules/space/catalog/widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_management_data.dart';

import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/space/catalog/screens/distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/actions/catalog_form_actions.dart';
import 'package:my_finance/modules/space/catalog/screens/artists_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/stores_platforms_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/releases_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/compositions_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/tracks_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalties_screen.dart';

extension CatalogSharedLists on CatalogSectionState {
  Widget empty(
    String title,
    String description,
    IconData icon, {
    required String addLabel,
    required VoidCallback onAdd,
  }) => LayoutBuilder(
    builder: (context, constraints) => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: constraints.maxHeight,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 42, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(appText(context, title, title), textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(appText(context, description, description), textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onAdd,
                    style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.add),
                    label: Text(appText(context, addLabel, addLabel)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget noSearchMatches() => Center(
    child: Padding(padding: const EdgeInsets.all(28), child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.search_off, size: 42, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(appText(context, 'No matching records', 'No matching records'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(appText(context, 'Try a different search or filter.', 'Try a different search or filter.'), textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    )),
  );

  List<String> tabFilterOptions(String tab) => switch (tab) {
    'Royalties' => ['All', 'Received', 'Paid'],
    _ => [],
  };

  String filterModeFor(String tab) => tabFilterModes[tab] ?? 'All';

  List<Map<String, Object?>> visibleRows(List<Map<String, Object?>> rows, String tab) {
    final query = (tabSearchQueries[tab] ?? '').trim().toLowerCase();
    final filterMode = filterModeFor(tab);
    return rows.where((row) {
      if (filterMode != 'All') {
        if (tab == 'Releases' &&
            row['release_type']?.toString().toLowerCase() != filterMode.toLowerCase()) return false;
        if (tab == 'Compositions' &&
            row['composition_type']?.toString().toLowerCase() != filterMode.toLowerCase()) return false;
        if (tab == 'Royalties' && filterMode == 'Received' && row['record_type'] != 'received') return false;
        if (tab == 'Royalties' && filterMode == 'Paid' && row['record_type'] != 'paid') return false;
      }
      if (query.isEmpty) return true;
      final fields = switch (tab) {
        'Creators' || 'Artists' => [row['display_name'], row['legal_name'], row['role']],
        'Stores / Platforms' => [row['name'], row['platform_type'], row['website']],
        'Labels' => [row['name']],
        'Releases' => [row['title'], row['release_type'], row['upc'], row['label_name'], row['company_name'], row['distributor_name']],
        'Tracks' => [row['title'], row['isrc'], row['release_title']],
        'Compositions' => [row['title'], row['iswc'], row['publisher_name'], row['composers'], row['lyricists']],
        'Royalties' => [row['distributor'], row['publisher'], row['recipient_name'], row['rights_holder_name'], row['currency_code'], row['status'], row['reference'], row['receipt_number']],
        _ => [row['title'], row['isrc'], row['release_titles']],
      };
      return fields.any((value) => value?.toString().toLowerCase().contains(query) ?? false);
    }).toList();
  }

  Widget tabSearchControls(String tab) {
    final options = tabFilterOptions(tab);
    final query = tabSearchQueries[tab] ?? '';
    final filterMode = filterModeFor(tab);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: searchController,
            autofocus: true,
            decoration: InputDecoration(
              hintText: '${appText(context, 'Search', 'Search')} ${appText(context, tab, tab)}',
              prefixIcon: Icon(Icons.search, color: Theme.of(context).colorScheme.primary),
              suffixIcon: query.isEmpty ? null : IconButton(
                tooltip: appText(context, 'Clear search', 'Clear search'),
                onPressed: () {
                  searchController.clear();
                  updateView(() => tabSearchQueries.remove(tab));
                },
                icon: const Icon(Icons.clear),
              ),
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => updateView(() => tabSearchQueries[tab] = value),
          ),
          if (options.isNotEmpty) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: options.map((option) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(appText(context, option, option)),
                    selected: filterMode == option,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => updateView(() => tabFilterModes[tab] = option),
                  ),
                )).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget namedEntityListTile({
    required Map<String, Object?> row,
    required String kind,
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
    VoidCallback? onTakedown,
  }) {
    final selected = selectedRecords[kind]?.contains(row['id'].toString()) ?? false;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: CircleAvatar(
          radius: 20,
          backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .16),
          child: Icon(icon, color: Theme.of(context).colorScheme.primary),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: selectionMode ? () => toggleRecordSelection(kind, row) : onTap,
        onLongPress: () {
          if (!selectionMode) {
            updateView(() {
              selectionMode = true;
              selectedRecords.clear();
            });
          }
          toggleRecordSelection(kind, row);
        },
        trailing: selectionMode
            ? Checkbox(
                visualDensity: VisualDensity.compact,
                value: selected,
                onChanged: (_) => toggleRecordSelection(kind, row),
              )
            : PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 36),
                iconSize: 20,
                tooltip: appText(context, 'Record actions', 'Record actions'),
                onSelected: (action) {
                  if (action == 'edit') {
                    if (onEdit != null) { onEdit(); } else { editNamedRecord(kind, row); }
                  } else if (action == 'takedown' && onTakedown != null) {
                    onTakedown();
                  } else if (action == 'delete') {
                    if (onDelete != null) { onDelete(); } else { deleteCatalogRecord(kind, row); }
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(appText(context, 'Edit', 'Edit'))),
                  if (onTakedown != null)
                    PopupMenuItem(value: 'takedown', child: Text(appText(context, 'Takedown', 'Takedown'))),
                  PopupMenuItem(value: 'delete', child: Text(appText(context, 'Delete', 'Delete'))),
                ],
              ),
      ),
    );
  }

  Widget artistListTile(Map<String, Object?> artist) {
    final selected = selectedRecords['Artist']?.contains(artist['id'].toString()) ?? false;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: CircleAvatar(radius: 20, backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .16), child: Icon(Icons.person_outline, color: Theme.of(context).colorScheme.primary)),
        title: Text(artist['display_name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          (artist['legal_name']?.toString() ?? '').isEmpty
              ? appText(context, 'Creator', 'Creator')
              : '${appText(context, 'Legal name:', 'Legal name:')} ${artist['legal_name']}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: selectionMode
            ? () => toggleRecordSelection('Artist', artist)
            : () => showArtist(artist),
        onLongPress: () {
          if (!selectionMode) {
            updateView(() {
              selectionMode = true;
              selectedRecords.clear();
            });
          }
          toggleRecordSelection('Artist', artist);
        },
        trailing: selectionMode
            ? Checkbox(
                visualDensity: VisualDensity.compact,
                value: selected,
                onChanged: (_) => toggleRecordSelection('Artist', artist),
              )
            : PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 36),
                iconSize: 20,
                tooltip: appText(context, 'Record actions', 'Record actions'),
                onSelected: (action) {
                  if (action == 'edit') {
                    editNamedRecord('Artist', artist);
                  } else if (action == 'delete') {
                    deleteCatalogRecord('Artist', artist);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(appText(context, 'Edit', 'Edit'))),
                  PopupMenuItem(value: 'delete', child: Text(appText(context, 'Delete', 'Delete'))),
                ],
              ),
      ),
    );
  }

  Widget catalogList(
    List<Map<String, Object?>> rows,
    Widget Function(Map<String, Object?>) itemBuilder,
    String emptyTitle,
    String emptyText,
    IconData icon, {
    required String tabName,
    bool listLayout = false,
    double listTopPadding = 10,
  }) {
    final controls = openTabSearches.contains(tabName)
        ? tabSearchControls(tabName)
        : null;
    if (rows.isEmpty) {
      final searching = (tabSearchQueries[tabName] ?? '').trim().isNotEmpty ||
          filterModeFor(tabName) != 'All';
      if (searching) {
        final scheme = Theme.of(context).colorScheme;
        return Column(
          children: [
            if (controls != null) controls,
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.search_off_rounded, size: 48, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 12),                      Text(appText(context, 'No matching records', 'No matching records'),
                        style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text(appText(context, 'Try another search or filter.', 'Try another search or filter.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      }

      if (tabName == 'Tracks') {
        return Column(
          children: [
            if (controls != null) controls,
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: constraints.maxHeight,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 42, color: Theme.of(context).colorScheme.primary),
                              const SizedBox(height: 12),
                              Text(appText(context, emptyTitle, emptyTitle), textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 6),
                              Text(appText(context, 'Tracks added within Releases will appear here.', 'Tracks added within Releases will appear here.'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }

      final addKind = switch (tabName) {
        'Creators' => 'Creator',
        'Artists' => 'Creator',
        'Labels' => 'Label',
        'Companies' => 'Company',
        'Publishers' => 'Publisher',
        'Distributors' => 'Distributor',
        'Stores / Platforms' => 'Platform',
        'Releases' => 'Release',
        'Compositions' => 'Composition',
        'Royalties' => 'Royalty',
        _ => tabName,
      };
      return Column(
        children: [
          if (controls != null) controls,
          Expanded(
            child: empty(
              emptyTitle,
              emptyText,
              icon,
              addLabel: tabName == 'Artists' ? 'Add $creatorRoleTab' : 'Add $addKind',
              onAdd: () => tabName == 'Artists'
                  ? openForm('Artist', emptyEntry: true, initialValuesOverride: {'artistRoles': [creatorRoleTab]})
                  : openEmptyEntry(addKind),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        if (controls != null) controls,
        Expanded(
          child: RefreshIndicator(
            onRefresh: loadRecords,
            child: listLayout
                ? ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, listTopPadding, AppPagePadding.defaultHorizontal, 20),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) => itemBuilder(rows[index]),
                  )
                : GridView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 20),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1.18,
                    ),
                    itemCount: rows.length,
                    itemBuilder: (context, index) => itemBuilder(rows[index]),
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> deleteCatalogRecord(String kind, Map<String, Object?> row) async {
    final name = (row['display_name'] ?? row['title'] ?? row['name'] ?? row['distributor'] ?? row['publisher'] ?? row['rights_holder_name'] ?? row['payee_name'] ?? kind).toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${appText(context, 'Delete', 'Delete')} ${appText(context, kind, kind)}?'),
        content: Text('${appText(context, 'Delete', 'Delete')} "$name"? ${appText(context, 'This action cannot be undone.', 'This action cannot be undone.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Delete', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      switch (kind) {
        case 'Artist':
          await this.deleteArtistRecord(row);
          break;
        case 'Release':
          await this.deleteReleaseRecord(row);
          break;
        case 'Composition':
          await this.deleteCompositionRecord(row);
          break;
        case 'Royalty':
          await this.deleteRoyaltyRecord(row);
          break;
        case 'Platform':
          await this.deletePlatformRecord(row);
          break;
        case 'Track':
          await this.deleteTrackRecord(row);
          break;
        default:
          throw StateError('Unsupported Catalog record type: $kind');
      }
      WorkspaceDataNotifier.notifyChanged();
      await loadRecords();
      if (mounted) showMessage('$kind deleted successfully.');
    } catch (error) {
      if (mounted) showMessage('${appText(context, 'Could not delete this record. It may be linked to other catalog records.', 'Could not delete this record. It may be linked to other catalog records.')} $error');
    }
  }

  void toggleRecordSelection(String kind, Map<String, Object?> row) {
    final id = row['id'].toString();
    updateView(() {
      final ids = selectedRecords.putIfAbsent(kind, () => <String>{});
      if (!ids.add(id)) ids.remove(id);
      if (ids.isEmpty) selectedRecords.remove(kind);
    });
  }

  Widget recordCard({required Map<String, Object?> row, required String kind, required Widget leading, required String title, String? subtitle, required VoidCallback onTap}) {
    final selected = selectedRecords[kind]?.contains(row['id'].toString()) ?? false;
    return Card(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, child: InkWell(
      onTap: selectionMode ? () => toggleRecordSelection(kind, row) : onTap,
      onLongPress: () { if (!selectionMode) updateView(() { selectionMode = true; selectedRecords.clear(); }); toggleRecordSelection(kind, row); },
      child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [SizedBox(width: 34, height: 34, child: FittedBox(child: leading)), const Spacer(),
          if (selectionMode) Checkbox(visualDensity: VisualDensity.compact, value: selected, onChanged: (_) => toggleRecordSelection(kind, row))
          else PopupMenuButton<String>(padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 42, minHeight: 36), iconSize: 20, tooltip: appText(context, 'Record actions', 'Record actions'),
            onSelected: (action) { if (action == 'edit') { switch (kind) {
              case 'Artist': editNamedRecord('Artist', row); break;
              case 'Release': editRelease(row); break; case 'Royalty': editRoyalty(row); break;
              case 'Composition': openForm('Composition', existing: row); break;
            }} else if (action == 'delete') { deleteCatalogRecord(kind, row); } },
            itemBuilder: (_) => [PopupMenuItem(value: 'edit', child: Text(appText(context, 'Edit', 'Edit'))), PopupMenuItem(value: 'delete', child: Text(appText(context, 'Delete', 'Delete')))],
          ),
        ]), const SizedBox(height: 8),
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        if (subtitle != null && subtitle.isNotEmpty) ...[const SizedBox(height: 3), Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))],
      ]))),
    );
  }

}
