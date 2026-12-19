import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'artists_screen.dart';
import 'compositions_screen.dart';
import 'contributors_screen.dart';
import 'releases_screen.dart';
import 'tracks_screen.dart';
import 'stores_platforms_screen.dart';
import 'reports_screen.dart';

/// Entry point for the existing Catalog management areas.
/// Each item opens its existing catalog list and CRUD flow.
class CatalogManagementScreen extends StatelessWidget {
  const CatalogManagementScreen({super.key});

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Widget _pageForKey(String key) => switch (key) {
    'artists' => const ArtistsScreen(),
    'compositions' => const CompositionsScreen(),
    'contributors' => const ContributorsScreen(),
    'releases' => const ReleasesScreen(),
    'tracks' => const TracksScreen(),
    'stores_platforms' => const StoresPlatformsScreen(),
    _ => throw ArgumentError.value(key, 'key', 'Unknown catalog management page'),
  };

  static const _entries = <({String title, String subtitle, String pageKey, IconData icon})>[
    (title: 'Artists', subtitle: 'Manage existing artist profiles', pageKey: 'artists', icon: Icons.person_outline_rounded),
    (title: 'Compositions', subtitle: 'Manage compositions and credits', pageKey: 'compositions', icon: Icons.library_music_outlined),
    (title: 'Contributors', subtitle: 'Manage contributor profiles and credits', pageKey: 'contributors', icon: Icons.groups_outlined),
    (title: 'Releases', subtitle: 'Manage releases and their details', pageKey: 'releases', icon: Icons.album_outlined),
    (title: 'Tracks', subtitle: 'Manage tracks within releases', pageKey: 'tracks', icon: Icons.audiotrack_outlined),
    (title: 'Stores / Platforms', subtitle: 'Manage music, video and download platforms', pageKey: 'stores_platforms', icon: Icons.public_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SpaceAppBar(title: const Text('Catalog Management')),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _entries.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) {
          if (index == _entries.length) {
            return Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _open(context, const ReportsScreen()),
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
                        child: Icon(Icons.analytics_outlined, color: colors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Reports', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text('Detailed reports for your catalog', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ),
            );
          }
          final entry = _entries[index];
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _open(context, _pageForKey(entry.pageKey)),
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
