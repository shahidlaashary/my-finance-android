import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';

/// Shared detail-sheet and list actions for Industry Partner section records.
extension IndustryPartnerLists on IndustryPartnersSectionState {
  Future<void> showIndustryPartnerDetails(
    Map<String, Object?> row, {
    required String appText(context, fallbackTitle, fallbackTitle),
    required List<(String, String)> fields,
  }) async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .72,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
            children: [
              Text(
                row['name']?.toString() ?? fallbackTitle,
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              ...fields.where((field) =>
                (row[field.$2]?.toString().trim() ?? '').isNotEmpty
              ).map((field) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appText(sheet, field.$1, field.$1),
                      style: Theme.of(sheet).textTheme.labelMedium?.copyWith(
                        color: Theme.of(sheet).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    SelectableText(
                      row[field.$2].toString(),
                      style: Theme.of(sheet).textTheme.bodyLarge,
                    ),
                  ],
                ),
              )),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, Object?>> visibleRows(List<Map<String, Object?>> rows, String tab) {
    final query = (tabSearchQueries[tab] ?? '').trim().toLowerCase();
    return rows.where((row) => query.isEmpty ||
      row.values.any((value) => value?.toString().toLowerCase().contains(query) ?? false)
    ).toList();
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
        onLongPress: () => toggleRecordSelection(kind, row),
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
                if (action == 'edit') onEdit?.call();
                if (action == 'delete') onDelete?.call();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text(appText(context, 'Edit', 'Edit'))),
                PopupMenuItem(value: 'delete', child: Text(appText(context, 'Delete', 'Delete'))),
              ],
            ),
      ),
    );
  }

  void toggleRecordSelection(String kind, Map<String, Object?> row) {
    final id = row['id'].toString();
    updateView(() {
      selectionMode = true;
      final ids = selectedRecords.putIfAbsent(kind, () => <String>{});
      if (!ids.add(id)) ids.remove(id);
      if (selectedRecords.values.every((values) => values.isEmpty)) {
        selectionMode = false;
        selectedRecords.clear();
      }
    });
  }

  Widget catalogList(
    List<Map<String, Object?>> rows,
    Widget Function(Map<String, Object?>) itemBuilder,
    String emptyTitle,
    String emptyText,
    IconData icon, {
    required String tabName,
    bool listLayout = false,
  }) {
    final searching = openTabSearches.contains(tabName);
    final query = tabSearchQueries[tabName] ?? '';
    final search = searching ? Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: TextField(
        controller: searchController,
        autofocus: true,
        decoration: InputDecoration(
          hintText: '${appText(context, 'Search', 'Search')} ${appText(context, tabName, tabName)}',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: query.isEmpty ? null : IconButton(
            onPressed: () {
              searchController.clear();
              updateView(() => tabSearchQueries.remove(tabName));
            },
            icon: const Icon(Icons.clear),
          ),
          border: const OutlineInputBorder(),
        ),
        onChanged: (value) => updateView(() => tabSearchQueries[tabName] = value),
      ),
    ) : null;
    if (rows.isEmpty) {
      return Column(children: [
        if (search != null) search,
        Expanded(child: Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 42, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(appText(context, emptyTitle, emptyTitle), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(appText(context, emptyText, emptyText), textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => openIndustryPartnerForm(switch (tabName) {
                'Companies' => 'Company',
                'Labels' => 'Label',
                'Publishers' => 'Publisher',
                _ => 'Distributor',
              }),
              icon: const Icon(Icons.add),
              label: Text('${appText(context, 'Add', 'Add')} ${appText(context, switch (tabName) {
                'Companies' => 'Company',
                'Labels' => 'Label',
                'Publishers' => 'Publisher',
                _ => 'Distributor',
              }, switch (tabName) {
                'Companies' => 'Company',
                'Labels' => 'Label',
                'Publishers' => 'Publisher',
                _ => 'Distributor',
              })}'),
            ),
          ]),
        ))),
      ]);
    }
    return Column(children: [
      if (search != null) search,
      Expanded(child: RefreshIndicator(
        onRefresh: refreshRecords,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
          itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 6),
          itemBuilder: (context, index) => itemBuilder(rows[index]),
        ),
      )),
    ]);
  }
}
