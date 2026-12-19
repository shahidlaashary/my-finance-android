import 'package:flutter/material.dart';

/// Rights Management card hub. Record CRUD lives in each dedicated Rights screen.
class RightsManagementScreen extends StatelessWidget {
  const RightsManagementScreen({
    super.key,
    required this.onOpenPage,
    required this.onOpenReports,
  });

  final ValueChanged<String> onOpenPage;
  final VoidCallback onOpenReports;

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
      appBar: AppBar(title: const Text('Rights Management')),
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
                onTap: onOpenReports,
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
              onTap: () => onOpenPage(record.key),
            ),
          );
        },
      ),
    );
  }
}
