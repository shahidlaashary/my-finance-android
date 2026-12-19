part of 'catalog_data_screen.dart';

extension _PublishersScreenCrud on CatalogDataScreenState {
  Future<void> _savePublisherEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final website = (data['website'] as String? ?? '').trim();
    final contactPerson = (data['contactPerson'] as String? ?? '').trim();
    final email = (data['email'] as String? ?? '').trim();
    final phone = (data['phone'] as String? ?? '').trim();
    final address = (data['address'] as String? ?? '').trim();
    final country = (data['country'] as String? ?? '').trim();
    if (existing != null) {
      await _service.updatePublisher(existing['id'].toString(), name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    } else {
      await _service.createPublisher(name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    }
  }

  Future<void> _deletePublishersRecord(Map<String, Object?> row) async {
    await _service.deleteCatalogRecord('Publisher', row['id'].toString());
  }
}

class PublishersScreen extends StatelessWidget {
  const PublishersScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Publishers', showAppBar: true);
}
