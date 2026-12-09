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
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reports Center')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _action(
              icon: Icons.payments_outlined,
              title: 'Royalty Report',
              subtitle: 'View royalty reports for your catalog',
              onTap: onOpenRoyaltyReport,
            ),
            const SizedBox(height: 8),
            _action(
              icon: Icons.fingerprint_outlined,
              title: 'Content ID Reports',
              subtitle: 'View Content ID activity, comparisons and export reports',
              onTap: onOpenContentIdReports,
            ),
          ],
        ),
      );
}
