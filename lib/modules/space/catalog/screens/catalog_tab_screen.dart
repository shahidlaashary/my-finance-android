import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/reports_screen.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/space/navigation/space_navigation.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_service.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';

/// Root Catalog tab that coordinates its section pages and add-record entry point.
class CatalogTabScreen extends StatefulWidget {
  const CatalogTabScreen({super.key, required this.onOpenPage, required this.addRecordControllerKey});
  final ValueChanged<String> onOpenPage;
  final GlobalKey<CatalogAddRecordControllerState> addRecordControllerKey;
  @override
  State<CatalogTabScreen> createState() => CatalogTabScreenState();
}
class CatalogTabScreenState extends State<CatalogTabScreen> {
  final _catalog = CatalogService();
  final _industryPartners = IndustryPartnersService();
  final _compositions = CompositionService();
  final _royalties = RoyaltyService();
  bool _loading = false;
  bool _refreshing = false;
  bool _refreshPending = false;
  String? _error;
  int _artists = 0, _releases = 0, _compositionsCount = 0, _royaltiesCount = 0;
  int _missingUpc = 0, _missingArtwork = 0, _missingIsrc = 0, _releaseCount = 0, _missingTracks = 0;
  List<Map<String, Object?>> _activity = [];
  Future<List<Map<String, Object?>>> searchCatalogRecords(String query) async {
    final values = await Future.wait<dynamic>([
      _catalog.artists(), _industryPartners.labels(), _industryPartners.companies(),
      _industryPartners.distributors(), _catalog.releaseCatalog(),
      _compositions.compositions(), _royalties.allRecords(),
    ]);
    final results = <Map<String, Object?>>[];
    void addRows(List<Map<String, Object?>> rows, String kind, String Function(Map<String, Object?>) title,
        List<String?> Function(Map<String, Object?>) fields, String Function(Map<String, Object?>) subtitle) {
      final terms = query.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
      for (final row in rows) {
        final searchable = fields(row).whereType<String>().join(' ').toLowerCase();
        if (terms.every(searchable.contains)) results.add({'kind': kind, 'title': title(row), 'subtitle': subtitle(row), 'row': row});
      }
    }
    addRows(values[0] as List<Map<String, Object?>>, 'Creator', (r) => r['display_name']?.toString() ?? '',
      (r) => [r['display_name']?.toString(), r['legal_name']?.toString(), r['notes']?.toString()], (r) => r['legal_name']?.toString() ?? 'Creator');
    addRows(values[1] as List<Map<String, Object?>>, 'Label', (r) => r['name']?.toString() ?? '',
      (r) => [r['name']?.toString(), r['notes']?.toString()], (_) => 'Record label');
    addRows(values[2] as List<Map<String, Object?>>, 'Company', (r) => r['name']?.toString() ?? '',
      (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString(), r['notes']?.toString()], (_) => 'Company');
    addRows(values[3] as List<Map<String, Object?>>, 'Distributor', (r) => r['name']?.toString() ?? '',
      (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString(), r['notes']?.toString()], (_) => 'Distributor');
    addRows(values[4] as List<Map<String, Object?>>, 'Release', (r) => r['title']?.toString() ?? '',
      (r) => [r['title']?.toString(), r['release_type']?.toString(), r['upc']?.toString(), r['label_name']?.toString(), r['company_name']?.toString(), r['distributor_name']?.toString(), r['notes']?.toString()],
      (r) => [r['release_type']?.toString(), r['upc']?.toString()].where((v) => (v ?? '').isNotEmpty).join(' • '));
    addRows(values[5] as List<Map<String, Object?>>, 'Composition', (r) => r['title']?.toString() ?? '',
      (r) => [r['title']?.toString(), r['iswc']?.toString(), r['publisher_name']?.toString(), r['composers']?.toString(), r['lyricists']?.toString(), r['notes']?.toString()],
      (r) => 'ISWC: ${r['iswc'] ?? 'Not assigned'}');
    addRows(values[6] as List<Map<String, Object?>>, 'Royalty', (r) => ((r['type'] == 'publisher' ? r['publisher'] : r['distributor']) ?? r['rights_holder_name'] ?? r['payee_name'] ?? '').toString(),
      (r) => [r['rights_holder_name']?.toString(), r['payee_name']?.toString(), r['status']?.toString(), r['reference']?.toString()], (r) => r['status']?.toString() ?? 'Royalty');
    return results;
  }

  @override
  void initState() {
    super.initState();
    WorkspaceDataNotifier.revision.addListener(_onWorkspaceDataChanged);
    _load();
  }

  void _onWorkspaceDataChanged() {
    if (!mounted) return;
    _load(showLoading: false);
  }

  @override
  void dispose() {
    WorkspaceDataNotifier.revision.removeListener(_onWorkspaceDataChanged);
    super.dispose();
  }

  Future<void> _load({bool showLoading = false}) async {
    if (_refreshing) {
      _refreshPending = true;
      return;
    }
    _refreshing = true;
    if (mounted && showLoading) {
      setState(() { _loading = true; _error = null; });
    }
    try {
      final values = await Future.wait<dynamic>([
        _catalog.artists(), _catalog.releaseCatalog(), _compositions.compositions(),
        _royalties.allRecords(), _catalog.releaseTrackHealthSummary(), _catalog.recentCatalogActivity(),
      ]);
      final releases = values[1] as List<Map<String, Object?>>;
      final health = values[4] as Map<String, Object?>;
      if (!mounted) return;
      setState(() {
        _artists = (values[0] as List).length; _releases = releases.length;
        _compositionsCount = (values[2] as List).length; _royaltiesCount = (values[3] as List).length;
        _releaseCount = (health['total'] as num?)?.toInt() ?? 0;
        _missingUpc = releases.where((r) => (r['upc']?.toString() ?? '').isEmpty).length;
        _missingArtwork = releases.where((r) => (r['artwork_path']?.toString() ?? '').isEmpty).length;
        _missingIsrc = (health['missing_isrc'] as num?)?.toInt() ?? 0;
        _missingTracks = releases.where((r) => ((r['track_count'] as num?)?.toInt() ?? 0) == 0).length;
        _activity = values[5] as List<Map<String, Object?>>; _loading = false;
      });
    } catch (error) {
      if (mounted && showLoading) {
        setState(() { _error = error.toString(); _loading = false; });
      }
      // A silent background refresh must not replace the currently visible
      // dashboard with an error state if a query temporarily fails.
    } finally {
      _refreshing = false;
      if (mounted && _refreshPending) {
        _refreshPending = false;
        _load(showLoading: false);
      }
    }
  }
  Widget _withAddRecordController(Widget child) => Stack(
    children: [
      Positioned.fill(
        child: Offstage(
          offstage: true,
          child: CatalogAddRecordController(key: widget.addRecordControllerKey),
        ),
      ),
      child,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pages = <({String title, String key, int count, IconData icon})>[
      (title: 'Creators', key: 'artists', count: _artists, icon: Icons.person_outline),
      (title: 'Releases', key: 'releases', count: _releases, icon: Icons.album_outlined),
      (title: 'Compositions', key: 'compositions', count: _compositionsCount, icon: Icons.library_music_outlined),
      (title: 'Royalties', key: 'royalties', count: _royaltiesCount, icon: Icons.payments_outlined),
    ];
    if (_loading) return _withAddRecordController(const Center(child: CircularProgressIndicator()));
    if (_error != null) return _withAddRecordController(Center(child: Padding(padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(appText(context, 'Catalog could not be loaded', 'کیٹلاگ لوڈ نہیں ہو سکا')), const SizedBox(height: 8),
        Text(_error!, textAlign: TextAlign.center),
        TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: Text(appText(context, 'Retry', 'Retry'))),
      ]))));
    final issues = _missingUpc + _missingArtwork + _missingIsrc + _missingTracks;
    Widget healthRow(String label, int count, int total, IconData icon) {
      final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0).toDouble();
      final color = count == 0 ? colors.tertiary : colors.error;
      return Padding(padding: const EdgeInsets.only(bottom: 13), child: Column(children: [
        Row(children: [Icon(icon, size: 18, color: colors.primary), const SizedBox(width: 9),
          Expanded(child: Text(label)), Text('$count', style: TextStyle(fontWeight: FontWeight.w800, color: color))]),
        const SizedBox(height: 7),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(
          value: ratio, minHeight: 5, backgroundColor: colors.surfaceContainerHighest, color: color)),
      ]));
    }
    return _withAddRecordController(RefreshIndicator(onRefresh: _load, child: ListView(
      physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 24),
      children: [
        Text(appText(context, 'Catalog at a Glance', 'کیٹلاگ ایک نظر میں'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: pages.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, crossAxisSpacing: 9, mainAxisSpacing: 9, mainAxisExtent: 58),
          itemBuilder: (context, index) {
            final item = pages[index];
            return Card(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, child: InkWell(
              onTap: () => widget.onOpenPage(item.key),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(children: [
                  Container(width: 24, height: 24,
                    decoration: BoxDecoration(color: colors.surfaceContainer, borderRadius: BorderRadius.circular(9)),
                    child: Icon(item.icon, size: 14, color: colors.primary)),
                  const SizedBox(width: 6),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center,
                    children: [Text('${item.count}', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                      Text(appText(context, item.title, item.title), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant))])),
                  Icon(Icons.chevron_right_rounded, size: 15, color: colors.primary),
                ]))));
          }),
        const SizedBox(height: 12),
        Row(children: [Expanded(child: Text(
          issues == 0 ? appText(context, 'No metadata issues detected', 'No metadata issues detected') : '$issues ${appText(context, 'metadata checks need attention', 'metadata checks need attention')}',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          Icon(issues == 0 ? Icons.check_circle_outline : Icons.health_and_safety_outlined,
            color: issues == 0 ? colors.tertiary : colors.error)]),
        const SizedBox(height: 8),
        Card(margin: EdgeInsets.zero, child: Padding(padding: const EdgeInsets.fromLTRB(14, 14, 14, 1),
          child: Column(children: [
            healthRow(appText(context, 'Releases missing UPC', 'Releases missing UPC'), _missingUpc, _releases, Icons.qr_code_2),
            healthRow(appText(context, 'Releases missing artwork', 'Releases missing artwork'), _missingArtwork, _releases, Icons.image_outlined),
            healthRow(appText(context, 'Tracks missing ISRC', 'Tracks missing ISRC'), _missingIsrc, _releaseCount, Icons.fingerprint),
            healthRow(appText(context, 'Releases without tracks', 'Releases without tracks'), _missingTracks, _releases, Icons.queue_music_outlined),
          ]))),
        const SizedBox(height: 12),
        Row(children: [Expanded(child: Text(appText(context, 'Recent Activity', 'حالیہ سرگرمیاں'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          TextButton(onPressed: _load, child: Text(appText(context, 'Refresh', 'Refresh')))]),
        Card(margin: EdgeInsets.zero, child: Padding(padding: const EdgeInsets.all(14),
          child: _activity.isEmpty
            ? Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: Text(appText(context, 'Your latest catalog activity will appear here.', 'آپ کی تازہ کیٹلاگ سرگرمی یہاں نظر آئے گی۔'))))
            : Column(children: _activity.take(6).toList().map((item) {
                final kind = item['kind']?.toString() ?? 'Record';
                final timestamp = item['updated_at'] ?? item['created_at'];
                return Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(children: [
                  CircleAvatar(radius: 17, child: Icon(switch (kind) {
                    'Creator' => Icons.person_outline, 'Release' => Icons.album_outlined,
                    'Composition' => Icons.library_music_outlined, _ => Icons.business_outlined,
                  }, size: 18)),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(item['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('$kind • $timestamp', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                  ])),
                ]));
              }).toList()))),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => pushSpacePage(context, const ReportsScreen()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(children: [
                Icon(Icons.analytics_outlined, color: colors.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(
                  appText(context, 'Catalog Reports', 'کیٹلاگ رپورٹس'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                )),
                Icon(Icons.chevron_right_rounded, color: colors.primary),
              ]),
            ),
          ),
        ),
      ],
    )));
  }
}
