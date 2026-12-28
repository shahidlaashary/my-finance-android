import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/navigation/space_navigation.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/rights/screens/claims_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/rights/screens/license_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/rights/screens/ownership_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/rights/screens/reports_screen.dart' as rights_reports;
import 'package:my_finance/modules/space/rights/screens/rights_holder_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/rights/screens/territories_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

/// Rights overview entry point. Record actions live in dedicated Rights screens.
/// Rights module root that hosts ownership, holders, licenses, claims and reports.
class RightsScreen extends StatelessWidget {
  const RightsScreen({super.key});

  Widget _pageForKey(String key) => switch (key) {
    'rights_holders' => const rights_pages.RightsHolderScreen(),
    'ownerships' => const rights_pages.OwnershipScreen(),
    'licenses' => const rights_pages.LicenseScreen(),
    'claims' => const rights_pages.ClaimsScreen(),
    'territories' => const rights_pages.TerritoriesScreen(),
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
      appBar: SpaceAppBar(title: Text(appText(context, 'Rights', 'Rights'))),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 24),
        itemCount: _recordTypes.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) {
          if (index == _recordTypes.length) {
            return Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.analytics_outlined),
                title: Text(appText(context, 'Rights Reports', 'Rights Reports')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => pushSpacePage(context, rights_reports.RightsReportsScreen(title: appText(context, 'Rights Reports', 'Rights Reports'))),
              ),
            );
          }
          final record = _recordTypes[index];
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(record.icon, color: Theme.of(context).colorScheme.primary),
              title: Text(appText(context, record.title, record.title)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => pushSpacePage(context, _pageForKey(record.key)),
            ),
          );
        },
      ),
    );
  }
}
