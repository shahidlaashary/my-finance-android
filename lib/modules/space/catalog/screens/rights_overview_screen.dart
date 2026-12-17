import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import '../widgets/rights_forms.dart';
import '../services/rights_management_service.dart';
import 'rights_reports_screen.dart';
import 'rights_management_screen.dart';

class RightsOverviewScreen extends StatefulWidget {
  const RightsOverviewScreen({super.key, this.onOpenSection});

  final ValueChanged<String>? onOpenSection;
  

  static const _sections = <({String title, String kind, IconData icon})>[
    (title: 'Rights Holders', kind: 'Rights Holder', icon: Icons.people_outline_rounded),
    (title: 'Ownerships', kind: 'Ownership', icon: Icons.verified_user_outlined),
    (title: 'Licenses', kind: 'License', icon: Icons.description_outlined),
    (title: 'Claims', kind: 'Claim', icon: Icons.gavel_rounded),
  ];

    @override
  State<RightsOverviewScreen> createState() => _RightsOverviewScreenState();
}

class _RightsOverviewScreenState extends State<RightsOverviewScreen> {
  static const _sections = <({String title, String kind, IconData icon})>[
    (title: 'Rights Holders', kind: 'Rights Holder', icon: Icons.people_outline_rounded),
    (title: 'Ownerships', kind: 'Ownership', icon: Icons.verified_user_outlined),
    (title: 'Licenses', kind: 'License', icon: Icons.description_outlined),
    (title: 'Claims', kind: 'Claim', icon: Icons.gavel_rounded),
  ];

  final _service = RightsManagementService();
  List<int> _counts = const [0, 0, 0, 0];
  Map<String, Object?> _claimIssues = const {};
  List<Map<String, Object?>> _recentActivity = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  int _number(Object? value) => (value as num?)?.toInt() ?? 0;

  Future<void> _loadOverview() async {
    if (mounted && !_loading) setState(() => _loading = true);
    try {
      final results = await Future.wait<dynamic>([
        _service.holders(),
        _service.ownerships(),
        _service.licenses(),
        _service.claims(),
        _service.claimIssueSummary(),
        _service.recentActivity(limit: 6),
      ]);
      if (!mounted) return;
      setState(() {
        _counts = [
          (results[0] as List).length,
          (results[1] as List).length,
          (results[2] as List).length,
          (results[3] as List).length,
        ];
        _claimIssues = results[4] as Map<String, Object?>;
        _recentActivity = results[5] as List<Map<String, Object?>>;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _open(String kind) async {
    final callback = widget.onOpenSection;
    if (callback != null) {
      callback(kind);
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RightsManagementScreen.sectionPage(kind),
    ));
    if (mounted) await _loadOverview();
  }

  String _formatActivityTimestamp(Object? rawValue) {
    final raw = rawValue?.toString() ?? '';
    if (raw.isEmpty) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final date = parsed.toLocal();
    const weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    final weekday = weekdays[date.weekday - 1];
    final month = months[date.month - 1];
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    final second = date.second.toString().padLeft(2, '0');
    return '$weekday, ${date.day} $month ${date.year} $hour:$minute:$second';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totalClaims = _number(_claimIssues['total']);
    final drafts = _number(_claimIssues['drafts']);
    final awaitingReview = _number(_claimIssues['awaiting_review']);
    final underReview = _number(_claimIssues['under_review']);
    final overdue = _number(_claimIssues['overdue']);
    final issueCount = drafts + awaitingReview + underReview + overdue;

    Widget heading(String title, {Widget? trailing, double bottomGap = 10}) => Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Row(children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        if (trailing != null) trailing,
      ]),
    );

    Widget metricCard(({String title, String kind, IconData icon}) item, int count) => Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(item.kind),
        borderRadius: BorderRadius.circular(13),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(item.icon, size: 14, color: scheme.primary),
            ),
            const SizedBox(width: 6),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(count.toString(),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800, height: 1.0,
                  )),
                const SizedBox(height: 2),
                Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  )),
              ],
            )),
            Icon(Icons.chevron_right_rounded, size: 15, color: scheme.primary),
          ]),
        ),
      ),
    );

    Widget issueRow(String label, int count, int total, IconData icon) {
      final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0).toDouble();
      final healthy = count == 0;
      final statusColor = healthy ? scheme.tertiary : scheme.error;
      return Padding(
        padding: const EdgeInsets.only(bottom: 13),
        child: Column(children: [
          Row(children: [
            Icon(icon, size: 18, color: scheme.primary),
            const SizedBox(width: 9),
            Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
            Text(count.toString(), style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800, color: statusColor,
            )),
          ]),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: scheme.surfaceContainerHighest,
              color: statusColor,
            ),
          ),
        ]),
      );
    }

    final issueStatusColor = issueCount == 0 ? scheme.tertiary : scheme.error;

    return Scaffold(
      appBar: null,
      body: RefreshIndicator(
        onRefresh: _loadOverview,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            heading('Rights at a Glance'),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _sections.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 9,
                mainAxisSpacing: 9,
                mainAxisExtent: 58,
              ),
              itemBuilder: (context, index) => metricCard(
                RightsManagementScreen._sections[index],
                _counts[index],
              ),
            ),
            const SizedBox(height: 12),
            heading(
              issueCount == 0 ? 'No Claim Issues' : 'Claim Issues Detected',
              bottomGap: issueCount == 0 ? 8 : 8,
              trailing: issueCount == 0
                  ? null
                  : Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: issueStatusColor.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.health_and_safety_outlined,
                        size: 20,
                        color: issueStatusColor,
                      ),
                    ),
            ),
            if (issueCount > 0)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 1),
                  child: Column(children: [
                    issueRow('Draft claims', drafts, totalClaims, Icons.edit_note_outlined),
                    issueRow('Claims awaiting review', awaitingReview, totalClaims, Icons.hourglass_top_rounded),
                    issueRow('Claims under review', underReview, totalClaims, Icons.rate_review_outlined),
                    issueRow('Overdue claims', overdue, totalClaims, Icons.event_busy_outlined),
                  ]),
                ),
              ),
            const SizedBox(height: 12),
            heading(
              'Recent Activity',
              bottomGap: 6,
              trailing: TextButton(
                onPressed: _loadOverview,
                child: const Text('Refresh'),
              ),
            ),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: _error != null
                    ? Column(children: [
                        Text('Rights overview could not be loaded.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        const SizedBox(height: 6),
                        TextButton.icon(onPressed: _loadOverview, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                      ])
                    : _loading && _recentActivity.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : _recentActivity.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                child: Column(children: [
                                  Icon(Icons.history_rounded, size: 30, color: scheme.primary),
                                  const SizedBox(height: 7),
                                  Text('Your latest rights activity will appear here.',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                                ]),
                              )
                            : Column(children: _recentActivity.asMap().entries.map((entry) {
                                final index = entry.key;
                                final item = entry.value;
                                final kind = item['kind']?.toString() ?? 'Record';
                                final icon = switch (kind) {
                                  'Rights Holder' => Icons.person_outline,
                                  'Ownership' => Icons.verified_user_outlined,
                                  'License' => Icons.description_outlined,
                                  'Claim' => Icons.gavel_rounded,
                                  _ => Icons.history_rounded,
                                };
                                final isLast = index == _recentActivity.length - 1;
                                final activityText = '$kind • ${item['action'] ?? 'Updated'} • ${_formatActivityTimestamp(item['activity_at'])}';
                                return Padding(
                                  padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: scheme.primary.withValues(alpha: .16),
                                        borderRadius: BorderRadius.circular(11),
                                      ),
                                      child: Icon(icon, size: 18, color: scheme.primary),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(item['title']?.toString() ?? '',
                                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                                        const SizedBox(height: 3),
                                        Text(activityText,
                                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                                      ],
                                    )),
                                  ]),
                                );
                              }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const RightsReportsScreen(),
                )),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(children: [
                    Icon(Icons.analytics_outlined),
                    SizedBox(width: 12),
                    Expanded(child: Text('Reports')),
                    Icon(Icons.chevron_right_rounded),
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

