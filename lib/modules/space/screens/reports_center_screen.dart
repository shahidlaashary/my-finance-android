import 'package:flutter/material.dart';

/// Dedicated hub for My Space reports.
class ReportsCenterScreen extends StatelessWidget {
  const ReportsCenterScreen({
    super.key,
    required this.onOpenRoyaltyReport,
    required this.onOpenContentIdReports,
  });

  final VoidCallback onOpenRoyaltyReport;
  final VoidCallback onOpenContentIdReports;

  Widget _action({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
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
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: colors.primary),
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
                            color: colors.onSurfaceVariant,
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
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reports Center')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _action(
              context: context,
              icon: Icons.payments_outlined,
              title: 'Royalty Report',
              subtitle: 'View royalty reports for your catalog',
              onTap: onOpenRoyaltyReport,
            ),
            const SizedBox(height: 9),
            _action(
              context: context,
              icon: Icons.fingerprint_outlined,
              title: 'Content ID Reports',
              subtitle: 'View Content ID activity, comparisons and export reports',
              onTap: onOpenContentIdReports,
            ),
          ],
        ),
      );
}
