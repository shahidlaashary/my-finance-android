import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/modules/space/work/screens/agreement_modes_screen.dart';
import 'package:my_finance/modules/space/work/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/work/screens/manage_vendors_screen.dart';
import 'package:my_finance/modules/space/documents/screens/import_export_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partners_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalties_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/artists_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/compositions_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/contributors_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/releases_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/tracks_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/stores_platforms_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/reports_screen.dart';
import 'package:my_finance/modules/space/rights/screens/rights_holder_screen.dart';
import 'package:my_finance/modules/space/rights/screens/ownership_screen.dart';
import 'package:my_finance/modules/space/rights/screens/license_screen.dart';
import 'package:my_finance/modules/space/rights/screens/claims_screen.dart';
import 'package:my_finance/modules/space/rights/screens/territories_screen.dart';
import 'package:my_finance/modules/space/rights/screens/reports_screen.dart';

/// Main entry point for My Space operational tools.
class OperationsCenterScreen extends StatefulWidget {
  const OperationsCenterScreen({super.key});

  @override
  State<OperationsCenterScreen> createState() => _OperationsCenterScreenState();
}

class _OperationsCenterScreenState extends State<OperationsCenterScreen> {
  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Widget _catalogScreen() => const CatalogScreen();

  Widget _industryPartnersScreen() => const IndustryPartnersScreen();

  Widget _entry(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Theme.of(context).colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(title: const Text('Operations Center')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _entry(
              context,
              icon: Icons.business_center_rounded,
              title: 'Industry Partners',
              subtitle: 'Manage companies and labels',
              onTap: () => _open(context, _industryPartnersScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.library_music_rounded,
              title: 'Catalog',
              subtitle: 'Manage catalog records and related details.',
              onTap: () => _open(context, _catalogScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.payments_outlined,
              title: 'Royalties',
              subtitle: 'Manage royalty records and payments',
              onTap: () => _open(context, const RoyaltiesScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.gavel_rounded,
              title: 'Rights',
              subtitle: 'Manage rights and licences',
              onTap: () => _open(context, const RightsScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.import_export_rounded,
              title: 'Import & Export',
              subtitle: 'Import or export your data.',
              onTap: () => _open(context, const ImportExportScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.handshake_rounded,
              title: 'Work',
              subtitle: 'Manage formats and templates',
              onTap: () => _open(context, const WorkSectionScreen()),
            ),
          ],
        ),
      );
}

/// Work section entry point for agreement modes and reusable templates.
class WorkSectionScreen extends StatelessWidget {
  const WorkSectionScreen({super.key});

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Widget _entry(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Theme.of(context).colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(title: const Text('Work')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _entry(
              context,
              icon: Icons.description_outlined,
              title: 'Agreement Modes',
              subtitle: 'Edit agreement modes',
              onTap: () => _open(context, const AgreementModesScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.library_books_outlined,
              title: 'Agreement Templates',
              subtitle: 'Manage agreement templates',
              onTap: () => _open(context, const AgreementTemplatesScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.storefront_outlined,
              title: 'Manage Vendors',
              subtitle: 'Manage E-Stamp vendors',
              onTap: () => _open(context, const ManageVendorsScreen()),
            ),
          ],
        ),
      );
}

/// Catalog overview entry point. Each item opens its catalog list and CRUD flow.
class CatalogScreen extends StatelessWidget {
  const CatalogScreen({super.key});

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
    _ => throw ArgumentError.value(key, 'key', 'Unknown catalog page'),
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
      appBar: SpaceAppBar(title: const Text('Catalog')),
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

/// Rights overview entry point. Record actions live in dedicated Rights screens.
class RightsScreen extends StatelessWidget {
  const RightsScreen({super.key});

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Widget _pageForKey(String key) => switch (key) {
    'rights_holders' => const RightsHolderScreen(),
    'ownerships' => const OwnershipScreen(),
    'licenses' => const LicenseScreen(),
    'claims' => const ClaimsScreen(),
    'territories' => const TerritoriesScreen(),
    _ => throw ArgumentError.value(key, 'key', 'Unknown rights page'),
  };

  static const _recordTypes = <({String title, String key, IconData icon})>[
    (title: 'Rights Holders', key: 'rights_holders', icon: Icons.people_outline_rounded),
    (title: 'Ownerships', key: 'ownerships', icon: Icons.verified_user_outlined),
    (title: 'Licenses', key: 'licenses', icon: Icons.description_outlined),
    (title: 'Claims', key: 'claims', icon: Icons.gavel_rounded),
    (title: 'Territories', key: 'territories', icon: Icons.public_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SpaceAppBar(title: const Text('Rights')),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _recordTypes.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) {
          if (index == _recordTypes.length) {
            return Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.analytics_outlined),
                title: const Text('Reports'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _open(context, const RightsReportsScreen(title: 'Rights Reports')),
              ),
            );
          }
          final record = _recordTypes[index];
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(record.icon, color: Theme.of(context).colorScheme.primary),
              title: Text(record.title),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _open(context, _pageForKey(record.key)),
            ),
          );
        },
      ),
    );
  }
}
