import 'package:flutter/material.dart';

/// Entry point for the seven shared Catalog management areas.
/// CRUD remains owned by the existing catalogue and rights forms.
class CatalogManagementScreen extends StatelessWidget {
  const CatalogManagementScreen({super.key, required this.onOpenSection});

  final ValueChanged<String> onOpenSection;

  static const _entries = <({String title, String subtitle, String section, IconData icon})>[
    (title: 'Artists', subtitle: 'Manage existing artist profiles', section: 'Artists', icon: Icons.person_outline_rounded),
    (title: 'Compositions', subtitle: 'Manage compositions and existing credits', section: 'Compositions', icon: Icons.library_music_outlined),
    (title: 'Contributors', subtitle: 'Reuse existing Artist profiles for contributor credits', section: 'Contributors', icon: Icons.groups_outlined),
    (title: 'Releases', subtitle: 'Manage releases and their details', section: 'Releases', icon: Icons.album_outlined),
    (title: 'Tracks', subtitle: 'Manage tracks through their parent release form', section: 'Tracks', icon: Icons.audiotrack_outlined),
    (title: 'Territories', subtitle: 'Manage territories used by Rights Management', section: 'Territories', icon: Icons.public_outlined),
    (title: 'Stores / Platforms', subtitle: 'Manage music streaming, download and video platforms', section: 'Stores / Platforms', icon: Icons.public_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Catalog Management')),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _entries.length,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) {
          final entry = _entries[index];
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onOpenSection(entry.section),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(entry.icon, color: colors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(entry.title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(entry.subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
