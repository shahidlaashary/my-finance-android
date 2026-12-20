import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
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

import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_list.dart';
import 'package:my_finance/modules/space/catalog/actions/catalog_form_actions.dart';

extension ContributorCrud on CatalogSectionState {
Future<Map<String, Object?>?> openContributorProfileEditor({Map<String, Object?>? existing, String? initialRole}) async {
      final name = TextEditingController(text: existing?['display_name']?.toString() ?? '');
      final legalName = TextEditingController(text: existing?['legal_name']?.toString() ?? '');
      final email = TextEditingController(text: existing?['email']?.toString() ?? '');
      final phone = TextEditingController(text: existing?['phone']?.toString() ?? '');
      final notes = TextEditingController(text: existing?['notes']?.toString() ?? '');
      final formKey = GlobalKey<FormState>();
      final selectedRoles = <String>{
        ...(existing?['contributor_roles']?.toString() ?? '')
            .split(',').map((value) => value.trim()).where(contributorRoleOptions.contains),
        if (initialRole != null) (initialRole == 'composer' ? 'Composer' : 'Lyricist'),
      };
      Map<String, Object?>? savedContributor;
      try {
        await AppFormSheet.show<void>(
          context: context, useRootNavigator: true, isScrollControlled: true,
          useSafeArea: true, showDragHandle: true,
          backgroundColor: Colors.transparent, manageKeyboardInsets: true,
          builder: (sheet) => StatefulBuilder(
            builder: (sheetContext, setSheetState) => Column(children: [
              AppFormSheetHeader(
                title: existing == null ? 'Add Contributor' : 'Edit Contributor',
                onClose: () => Navigator.pop(sheet),
                padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                titleStyle: Theme.of(sheet).textTheme.titleLarge,
              ),
              Expanded(child: Form(key: formKey, child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                children: [
                  TextFormField(controller: name, autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Contributor Name', border: OutlineInputBorder()),
                    validator: (value) => value == null || value.trim().isEmpty ? 'Contributor name is required.' : null),
                  const SizedBox(height: 12),
                  TextFormField(controller: legalName, textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Legal Name', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: email, keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: phone, keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: notes, minLines: 3, maxLines: 5,
                    decoration: const InputDecoration(labelText: 'Notes / Biography', alignLabelWithHint: true, border: OutlineInputBorder())),
                  const SizedBox(height: 18),
                  Text('Roles', style: Theme.of(sheetContext).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      multiSelectionEnabled: true,
                      emptySelectionAllowed: true,
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        textStyle: const WidgetStatePropertyAll(
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      segments: contributorRoleOptions.map((role) =>
                        ButtonSegment<String>(
                          value: role,
                          label: Text(role, maxLines: 1, softWrap: false),
                        ),
                      ).toList(growable: false),
                      selected: selectedRoles,
                      onSelectionChanged: (selection) => setSheetState(() {
                        selectedRoles
                          ..clear()
                          ..addAll(selection);
                      }),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () async {
                      if (!formKey.currentState!.validate()) return;
                      try {
                        await service.saveContributor(
                          id: existing?['id']?.toString(), displayName: name.text,
                          legalName: legalName.text, email: email.text,
                          phone: phone.text, notes: notes.text,
                        );
                        await refreshRecords();
                        final contributorId = existing?['id']?.toString() ??
                            contributors.firstWhere((row) =>
                              row['display_name']?.toString().trim() == name.text.trim()
                            )['id'].toString();
                        await service.setContributorRoles(contributorId, selectedRoles.toList());
                        await refreshRecords();
                        savedContributor = contributors.firstWhere((row) => row['id']?.toString() == contributorId);
                        if (sheet.mounted) Navigator.pop(sheet);
                        if (mounted) showMessage(existing == null
                            ? 'Contributor added.' : 'Contributor updated.');
                      } catch (error) {
                        if (mounted) showMessage('Unable to save contributor: $error');
                      }
                    },
                    icon: const Icon(Icons.save_outlined),
                    label: Text(existing == null ? 'Add Contributor' : 'Save Changes'),
                  ),
                ],
              ))),
            ]),
          ),
        );
      } finally {
        name.dispose(); legalName.dispose(); email.dispose(); phone.dispose(); notes.dispose();
      }
      return savedContributor;
    }
  
  Future<void> deleteContributor(Map<String, Object?> row) async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Delete Contributor?'),
          content: Text('Delete ${row['display_name']} and all assigned roles?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
          ],
        ),
      );
      if (confirmed != true) return;
      await service.deleteContributor(row['id'].toString());
      await refreshRecords();
    }
}

const List<String> contributorRoleOptions = CatalogService.contributorRoleOptions;


extension ContributorsRead on CatalogSectionState {
  Widget contributorsPage() => catalogList(visibleRows(contributors, 'Contributors'), (row) => namedEntityListTile(row: row, kind: 'Contributor', title: row['display_name']?.toString() ?? '', subtitle: (row['contributor_roles']?.toString() ?? '').isEmpty ? 'No roles assigned' : row['contributor_roles'].toString(), icon: Icons.groups_outlined, onTap: () => openContributorProfileEditor(existing: row), onEdit: () => openContributorProfileEditor(existing: row), onDelete: () => deleteContributor(row)), 'No contributors yet', 'Add contributor profiles, then assign their professional roles.', Icons.groups_outlined, tabName: 'Contributors', listLayout: true);
}

/// Dedicated entry page for Contributors records.

class ContributorsScreen extends StatefulWidget implements SpaceSectionHost {
  const ContributorsScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Contributors';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<ContributorsScreen> createState() => _ContributorsScreenState();
}
class _ContributorsScreenState extends CatalogSectionState<ContributorsScreen> {}
