part of 'catalog_data_screen.dart';

extension _ContributorCrud on CatalogDataScreenState {
Future<void> _openContributorProfileEditor({Map<String, Object?>? existing}) async {
      final name = TextEditingController(text: existing?['display_name']?.toString() ?? '');
      final legalName = TextEditingController(text: existing?['legal_name']?.toString() ?? '');
      final email = TextEditingController(text: existing?['email']?.toString() ?? '');
      final phone = TextEditingController(text: existing?['phone']?.toString() ?? '');
      final notes = TextEditingController(text: existing?['notes']?.toString() ?? '');
      final formKey = GlobalKey<FormState>();
      final selectedRoles = <String>{
        ...(existing?['contributor_roles']?.toString() ?? '')
            .split(',').map((value) => value.trim()).where(_contributorRoleOptions.contains),
      };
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
              const Divider(height: 1),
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
                  Text('Contributor Roles', style: Theme.of(sheetContext).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  for (final role in _contributorRoleOptions)
                    CheckboxListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      title: Text(role), value: selectedRoles.contains(role),
                      onChanged: (checked) => setSheetState(() {
                        if (checked == true) {
                          selectedRoles.add(role);
                        } else {
                          selectedRoles.remove(role);
                        }
                      }),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () async {
                      if (!formKey.currentState!.validate()) return;
                      try {
                        await _service.saveContributor(
                          id: existing?['id']?.toString(), displayName: name.text,
                          legalName: legalName.text, email: email.text,
                          phone: phone.text, notes: notes.text,
                        );
                        await _refreshRecords();
                        final contributorId = existing?['id']?.toString() ??
                            _contributors.firstWhere((row) =>
                              row['display_name']?.toString().trim() == name.text.trim()
                            )['id'].toString();
                        await _service.setContributorRoles(contributorId, selectedRoles.toList());
                        await _refreshRecords();
                        if (sheet.mounted) Navigator.pop(sheet);
                        if (mounted) _showMessage(existing == null
                            ? 'Contributor added.' : 'Contributor updated.');
                      } catch (error) {
                        if (mounted) _showMessage('Unable to save contributor: $error');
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
    }
  
  Future<void> _deleteContributor(Map<String, Object?> row) async {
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
      await _service.deleteContributor(row['id'].toString());
      await _refreshRecords();
    }
}

const List<String> _contributorRoleOptions = CatalogService.contributorRoleOptions;


extension _ContributorsRead on CatalogDataScreenState {
  Widget _contributorsPage() => _catalogList(_visibleRows(_contributors, 'Contributors'), (row) => _namedEntityListTile(row: row, kind: 'Contributor', title: row['display_name']?.toString() ?? '', subtitle: (row['contributor_roles']?.toString() ?? '').isEmpty ? 'No roles assigned' : row['contributor_roles'].toString(), icon: Icons.groups_outlined, onTap: () => _openContributorProfileEditor(existing: row), onEdit: () => _openContributorProfileEditor(existing: row), onDelete: () => _deleteContributor(row)), 'No contributors yet', 'Add contributor profiles, then assign their professional roles.', Icons.groups_outlined, tabName: 'Contributors', listLayout: true);
}

/// Dedicated entry page for Contributors records.

class ContributorsScreen extends StatelessWidget {
  const ContributorsScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Contributors',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
