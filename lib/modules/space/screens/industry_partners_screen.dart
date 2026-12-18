import 'package:flutter/material.dart';

/// Groups the four music-industry partner types under one management screen.
class IndustryPartnersScreen extends StatelessWidget {
  const IndustryPartnersScreen({
    super.key,
    required this.onOpenEntity,
  });

  final ValueChanged<String> onOpenEntity;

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
        appBar: AppBar(title: const Text('Industry Partners')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _entry(
              context,
              icon: Icons.business_outlined,
              title: 'Companies',
              subtitle: 'Manage your own companies',
              onTap: () => onOpenEntity('Company'),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.queue_music_outlined,
              title: 'Distributors',
              subtitle: 'Manage external distribution partners',
              onTap: () => onOpenEntity('Distributor'),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.library_music_outlined,
              title: 'Labels',
              subtitle: 'Manage labels linked to your companies',
              onTap: () => onOpenEntity('Label'),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.account_balance_outlined,
              title: 'Publishers',
              subtitle: 'Manage independent publishing companies',
              onTap: () => onOpenEntity('Publisher'),
            ),
          ],
        ),
      );
}
