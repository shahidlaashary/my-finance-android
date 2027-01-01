import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import '../services/catalog_reports_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

/// Presents Catalog completeness and activity reports from saved Catalog records.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late Future<CatalogReportSummary> _future;

  @override
  void initState() {
    super.initState();
    _future = CatalogReportsService().load();
  }

  Future<void> _refresh() async {
    final next = CatalogReportsService().load();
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
          Text(count.toString(),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
  );

  String _amount(Object? value) {
    final amount = (value as num?)?.toDouble() ?? 0;
    return amount.toStringAsFixed(2);
  }

  Widget _currencyRows(
    BuildContext context,
    List<Map<String, Object?>> rows, {
    required bool received,
  }) {
    if (rows.isEmpty) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Text(appText(context, 'No royalty records available yet.', 'No royalty records available yet.')),
        ),
      );
    }
    return Column(
      children: rows.map((row) {
        final currency = row['currency_code']?.toString() ?? '';
        final count = (row['record_count'] as num?)?.toInt() ?? 0;
        final primary = received
            ? 'Net received: $currency ${_amount(row['net_total'])}'
            : 'Paid: $currency ${_amount(row['paid_total'])}';
        final detail = received
            ? 'Gross: $currency ${_amount(row['gross_total'])} • Deductions: $currency ${_amount(row['deductions_total'])}'
            : 'Paid transactions recorded';
        return Card(
          margin: const EdgeInsets.only(bottom: 7),
          child: ListTile(
            dense: true,
            title: Text(primary),
            subtitle: Text('$count records • $detail'),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(appText(context, 'Catalog Reports', 'Catalog Reports')),
      actions: [
        IconButton(
          tooltip: appText(context, 'Refresh reports', 'Refresh reports'),
          onPressed: _refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: FutureBuilder<CatalogReportSummary>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(appText(context, 'Unable to load reports. Retry', 'Unable to load reports. Retry')),
            ),
          );
        }
        final data = snapshot.data ?? CatalogReportSummary(generatedAt: DateTime.fromMillisecondsSinceEpoch(0), creators: 0, releases: 0, tracks: 0, compositions: 0, platforms: 0, activePlatforms: 0, missingUpc: 0, missingArtwork: 0, missingIsrc: 0, releasesWithoutTracks: 0, receivedRoyaltyCount: 0, paidRoyaltyCount: 0, receivedByCurrency: const [], paidByCurrency: const [], recentReleases: const []);
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
            children: [
              _sectionTitle(context, 'Catalog overview'),
              _metric(context, 'Creators', data.creators, Icons.people_outline_rounded),
              const SizedBox(height: 7),
              _metric(context, 'Releases', data.releases, Icons.album_outlined),
              const SizedBox(height: 7),
              _metric(context, 'Tracks', data.tracks, Icons.audiotrack_outlined),
              const SizedBox(height: 7),
              _metric(context, 'Compositions', data.compositions, Icons.library_music_outlined),
              const SizedBox(height: 7),
              _metric(context, 'Stores / Platforms', data.platforms, Icons.public_outlined),
              const SizedBox(height: 7),
              _metric(context, 'Active platforms', data.activePlatforms, Icons.check_circle_outline_rounded),
              const SizedBox(height: 18),
              _sectionTitle(context, 'Catalog quality report'),
              _metric(context, 'Releases missing UPC', data.missingUpc, Icons.qr_code_2_rounded),
              const SizedBox(height: 7),
              _metric(context, 'Releases missing artwork', data.missingArtwork, Icons.image_not_supported_outlined),
              const SizedBox(height: 7),
              _metric(context, 'Tracks missing ISRC', data.missingIsrc, Icons.confirmation_number_outlined),
              const SizedBox(height: 7),
              _metric(context, 'Releases without tracks', data.releasesWithoutTracks, Icons.library_music_outlined),
              const SizedBox(height: 18),
              _sectionTitle(context, 'Royalty received report'),
              _metric(context, 'Received royalty records', data.receivedRoyaltyCount, Icons.south_west_rounded),
              const SizedBox(height: 7),
              _currencyRows(context, data.receivedByCurrency, received: true),
              const SizedBox(height: 18),
              _sectionTitle(context, 'Royalty paid report'),
              _metric(context, 'Paid royalty records', data.paidRoyaltyCount, Icons.north_east_rounded),
              const SizedBox(height: 7),
              _currencyRows(context, data.paidByCurrency, received: false),
              const SizedBox(height: 18),
              _sectionTitle(context, 'Recent catalog releases'),
              if (data.recentReleases.isEmpty)
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(appText(context, 'No catalog releases have been added yet.', 'No catalog releases have been added yet.')),
                  ),
                )
              else
                ...data.recentReleases.map((row) => Card(
                  margin: const EdgeInsets.only(bottom: 7),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.album_outlined),
                    title: Text(row['title']?.toString() ?? appText(context, 'Untitled release', 'Untitled release'),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${row['release_type'] ?? 'Release'} • ${row['artist_name'] ?? 'No main artist'} • ${row['track_count'] ?? 0} tracks',
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(row['upc']?.toString().isNotEmpty == true ? 'UPC' : appText(context, 'No UPC', 'No UPC')),
                  ),
                )),
              const SizedBox(height: 8),
              Text(
                'Updated ${data.generatedAt.toLocal().toString().split('.').first}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    ),
  );
}
