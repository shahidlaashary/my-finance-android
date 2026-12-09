import 'package:flutter/material.dart';

/// Groups the four music-industry partner types under one management screen.
class IndustryPartnersScreen extends StatelessWidget {
  const IndustryPartnersScreen({
    super.key,
    required this.onOpenEntity,
  });

  final ValueChanged<String> onOpenEntity;

  Widget _entry({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Industry Partners')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _entry(
              icon: Icons.business_outlined,
              title: 'Companies',
              subtitle: 'Manage your own companies',
              onTap: () => onOpenEntity('Company'),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.queue_music_outlined,
              title: 'Distributors',
              subtitle: 'Manage external distribution partners',
              onTap: () => onOpenEntity('Distributor'),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.library_music_outlined,
              title: 'Labels',
              subtitle: 'Manage labels linked to your companies',
              onTap: () => onOpenEntity('Label'),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.account_balance_outlined,
              title: 'Publishers',
              subtitle: 'Manage independent publishing companies',
              onTap: () => onOpenEntity('Publisher'),
            ),
          ],
        ),
      );
}
