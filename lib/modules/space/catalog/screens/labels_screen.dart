part of 'catalog_data_screen.dart';

extension _LabelsScreenCrud on CatalogDataScreenState {
  Map<String, Object?> _labelFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'labelCompanyId': existing?['company_id'],
    'website': existing?['website'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
  };

  Future<void> _saveLabelEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final companyId = data['labelCompanyId']?.toString() ?? '';
    final website = (data['website'] as String? ?? '').trim();
    final contactPerson = (data['contactPerson'] as String? ?? '').trim();
    final email = (data['email'] as String? ?? '').trim();
    final phone = (data['phone'] as String? ?? '').trim();
    if (existing != null) {
      await _service.updateLabel(existing['id'].toString(), name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    } else {
      await _service.createLabel(name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    }
  }

  Future<void> _deleteLabelsRecord(Map<String, Object?> row) async {
    await _service.deleteCatalogRecord('Label', row['id'].toString());
  }
}


extension _LabelDetails on CatalogDataScreenState {
Future<void> _showLabel(Map<String,Object?> label) async {
    final releases = await _service.releasesForLabel(label['id'].toString());
    if (!mounted) return;
    _showNamedRecord('Label', label, linkedReleases: releases);
  }
}


extension _LabelsRead on CatalogDataScreenState {
  Widget _labelsPage() => _catalogList(
        _visibleRows(_labels, 'Labels'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Label', title: row['name'].toString(),
          subtitle: 'Company: ${row['company_name'] ?? '—'}',
          icon: Icons.label_outline, onTap: () => _showLabel(row),
        ),
        'No labels yet', 'Add record labels for your releases.',
        Icons.label_outline, tabName: 'Labels', listLayout: true,
      );
}

class LabelsScreen extends StatelessWidget {
  const LabelsScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Labels',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
