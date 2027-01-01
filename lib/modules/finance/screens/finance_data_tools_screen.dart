import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/screens/finance_import_export_screen.dart';

class FinanceDataToolsScreen extends StatelessWidget {
  const FinanceDataToolsScreen({super.key});

  void _open(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FinanceImportExportScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('My Finance Import & Export')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 24),
        children: [
          _DataActionCard(
            icon: Icons.file_download_outlined,
            title: 'Import My Finance Records',
            subtitle: 'Restore records exported from My Finance on another device.',
            color: colors.primary,
            onTap: () => _open(context),
          ),
          const SizedBox(height: 12),
          _DataActionCard(
            icon: Icons.file_upload_outlined,
            title: 'Export My Finance Records',
            subtitle: 'Export your own finance records to CSV or Excel for another device.',
            color: colors.tertiary,
            onTap: () => _open(context),
          ),
          const SizedBox(height: 12),
          Text(
            'Use this option only for files exported by My Finance. For Money Manager and other apps, use “Import from Other Apps”.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _DataActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  const _DataActionCard({required this.icon, required this.title, required this.subtitle, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(width: 46, height: 46, decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color, size: 24)),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ])),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );
  }
}
