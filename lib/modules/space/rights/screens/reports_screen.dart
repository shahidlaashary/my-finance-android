import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/rights/services/rights_reports_service.dart';

/// Presents summary reports for rights holders, ownership, licenses, claims and evidence.
class RightsReportsScreen extends StatefulWidget {
  const RightsReportsScreen({super.key, required this.title});

  final String title;
  @override
  State<RightsReportsScreen> createState() => _RightsReportsScreenState();
}

class _RightsReportsScreenState extends State<RightsReportsScreen> {
  late Future<RightsReportSummary> _future;
  @override
  void initState() {
    super.initState();
    _future = RightsReportsService().load();
  }

  Future<void> _refresh() async {
    final next = RightsReportsService().load();
    setState(() => _future = next);
    await next;
  }

  Widget _metric(BuildContext context, String title, int count, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Icon(icon, color: colors.primary, size: 21),
          const SizedBox(width: 9),
          Expanded(child: Text(title, style: Theme.of(context).textTheme.bodySmall)),
          Text(count.toString(), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(title: Text(widget.title), actions: [
      IconButton(tooltip: appText(context, 'Refresh reports', 'رپورٹس تازہ کریں'), onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
    ]),
    body: FutureBuilder<RightsReportSummary>(
      future: _future,
      builder: (context, snapshot) {
        // Preserve the last report while a refresh is running to avoid
        // flashing the loading state over the report or empty sections.
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: TextButton.icon(onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded), label: Text(appText(context, 'Unable to load reports. Retry', 'رپورٹس لوڈ نہیں ہو سکیں۔ دوبارہ کوشش کریں'))));
        }
        final data = snapshot.data!;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24), children: [
            Text(appText(context, 'Rights overview', 'حقوق کا جائزہ'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 9),
            _metric(context, 'Rights holders', data.holders, Icons.people_outline_rounded),
            const SizedBox(height: 7),
            _metric(context, 'Ownership records', data.ownerships, Icons.verified_user_outlined),
            const SizedBox(height: 7),
            _metric(context, 'Licences', data.licenses, Icons.description_outlined),
            const SizedBox(height: 7),
            _metric(context, 'All claims', data.totalClaims, Icons.gavel_rounded),
            const SizedBox(height: 7),
            _metric(context, 'Open claims', data.openClaims, Icons.pending_actions_rounded),
            const SizedBox(height: 7),
            _metric(context, 'Closed claims', data.resolvedClaims, Icons.task_alt_rounded),
            const SizedBox(height: 7),
            _metric(context, 'Evidence records', data.evidenceItems, Icons.attach_file_rounded),
            const SizedBox(height: 18),
            Text(appText(context, 'Recent claim evidence', 'حالیہ دعووں کے ثبوت'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (data.recentEvidence.isEmpty)
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(appText(context, 'No claim evidence has been attached yet.', 'ابھی کسی دعوے کے ساتھ ثبوت منسلک نہیں کیا گیا۔'))))
            else
              ...data.recentEvidence.map((item) => Card(
                margin: const EdgeInsets.only(bottom: 7),
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.attach_file_rounded),
                  title: Text(item['title']?.toString() ?? appText(context, 'Untitled evidence', 'بلا عنوان ثبوت'), maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${appText(context, 'Evidence type', 'ثبوت کی قسم')}: ${item['evidence_type']} • ${appText(context, 'Claim', 'دعویٰ')}: ${item['claim_title']} • ${item['claim_status']}',
                    maxLines: 3, overflow: TextOverflow.ellipsis),
                ),
              )),
            const SizedBox(height: 8),
            Text('${appText(context, 'Updated', 'اپ ڈیٹ کیا گیا')} ${data.generatedAt.toLocal().toString().split('.').first}',
              style: Theme.of(context).textTheme.bodySmall),
          ]),
        );
      },
    ),
  );
}
