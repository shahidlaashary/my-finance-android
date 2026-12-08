import 'package:flutter/material.dart';
import '../widgets/catalogue_rights_form.dart';
import 'rights_reports_screen.dart';

class RightsManagementScreen extends StatelessWidget {
  const RightsManagementScreen({super.key});

  static const _sections = <({String title, String subtitle, String kind, IconData icon})>[
    (title: 'Holder', subtitle: 'Manage rights holders', kind: 'Holder', icon: Icons.people_outline_rounded),
    (title: 'Ownership', subtitle: 'Manage asset ownership shares', kind: 'Ownership', icon: Icons.verified_user_outlined),
    (title: 'License', subtitle: 'Manage licences and permissions', kind: 'License', icon: Icons.description_outlined),
    (title: 'Claim', subtitle: 'Manage rights claims and evidence', kind: 'Claim', icon: Icons.gavel_rounded),
  ];

  Future<void> _open(BuildContext context, String kind) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _RightsSectionScreen(kind: kind),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget card(String title, String subtitle, IconData icon, VoidCallback onTap) => Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            ])),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Rights Management')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final section in _sections) ...[
            card(section.title, section.subtitle, section.icon, () => _open(context, section.kind)),
            const SizedBox(height: 9),
          ],
          card('Reports', 'Rights overview, claim status and evidence history',
            Icons.analytics_outlined, () {
              Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const RightsReportsScreen(),
              ));
            }),
        ],
      ),
    );
  }
}

class _RightsSectionScreen extends StatelessWidget {
  const _RightsSectionScreen({required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(kind)),
    body: SafeArea(child: CatalogueRightsForm(initialKind: kind)),
  );
}
