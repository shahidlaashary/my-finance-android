part of 'catalog_data_screen.dart';

extension _PartnersPages on CatalogDataScreenState {
  Widget? _partnersPage(String page) {
    return switch (page) {
      'Labels' => _labelsPage(),
      'Companies' => _companiesPage(),
      'Publishers' => _publishersPage(),
      'Distributors' => _distributorsPage(),
      _ => null,
    };
  }
}


/// Record page owned by the Partners card.
class PartnersRecordsScreen extends StatelessWidget {
  const PartnersRecordsScreen({
    super.key,
    required this.host,
    required this.pageName,
  });

  final CatalogDataScreenState host;
  final String pageName;

  static const pageNames = <String>{
    'Labels', 'Companies', 'Publishers', 'Distributors',
  };

  @override
  Widget build(BuildContext context) =>
      host._partnersPage(pageName) ?? const SizedBox.shrink();
}


extension _PartnerDetails on CatalogDataScreenState {
Future<void> _showLabel(Map<String,Object?> label) async {
    final releases = await _service.releasesForLabel(label['id'].toString());
    if (!mounted) return;
    _showNamedRecord('Label', label, linkedReleases: releases);
  }

Future<void> _showNamedRecord(
    String kind,
    Map<String, Object?> row, {
    List<Map<String, Object?>> linkedReleases = const [],
  }) async {
    final fields = switch (kind) {
      'Label' => <(String, String)>[
        ('Company', 'company_name'),
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Notes', 'notes'),
      ],
      'Company' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Address', 'address'),        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      'Publisher' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Address', 'address'),
        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      'Distributor' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Distribution Portal', 'portal_url'),
        ('Address', 'address'),
        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      _ => <(String, String)>[],
    };
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .72,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text(
                row['name']?.toString() ?? kind,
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
                    Text(field.$1,
                      style: Theme.of(sheet).textTheme.labelMedium?.copyWith(
                        color: Theme.of(sheet).colorScheme.onSurfaceVariant,
                      )),
                    const SizedBox(height: 3),
                    SelectableText(row[field.$2].toString(),
                      style: Theme.of(sheet).textTheme.bodyLarge),
                  ],
                ),
              )),
              if (linkedReleases.isNotEmpty) ...[
                const Divider(height: 24),
                Text('Linked Releases',
                  style: Theme.of(sheet).textTheme.titleMedium),
                ...linkedReleases.map((release) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Text(release['release_number'].toString()),
                  ),
                  title: Text(release['title'].toString()),
                  subtitle: Text(
                    '${release['release_type']} • ${release['track_count']} tracks',
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    _showRelease(release);
                  },
                )),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
