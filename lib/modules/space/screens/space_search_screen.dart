import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_tab_screen.dart';
import 'package:my_finance/modules/space/documents/services/documents_service.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/modules/space/work/screens/e_stamp_scanner_screen.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';

class SpaceSearchScreen extends StatefulWidget {
  const SpaceSearchScreen({
    super.key,
    required this.space,
    required this.onOpenDocument,
    required this.catalogKey,
    required this.onOpenCatalogRecord,
    required this.showEStampScanner,
    required this.onOpenAgreement,
  });
  final MySpaceService space;
  final void Function(SpaceDocumentModel document) onOpenDocument;
  final GlobalKey<CatalogTabScreenState> catalogKey;
  final void Function(Map<String, Object?> record) onOpenCatalogRecord;
  final bool showEStampScanner;
  final Future<void> Function(Map<String, Object?> agreement) onOpenAgreement;
  @override
  State<SpaceSearchScreen> createState() => _SpaceSearchScreenState();
}
class _SpaceSearchScreenState extends State<SpaceSearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<_SpaceSearchResult> _results = [];
  String _type = 'All';
  String _documentCategory = 'All';
  String _documentStatusFilter = 'All';
  bool _loading = false;
  String? _error;
  int _request = 0;
  static const _types = <String, String>{
    'All': 'All Docs',
    'document': 'Docs',
    'agreements': 'Agreement',
    'catalog': 'Catalog',
    'rights': 'Rights',
  };
  static const _categories = [
    'All', 'Personal', 'Vehicle', 'Education', 'Property',
    'Financial', 'Bills & Receipts', 'Business', 'Book', 'Other',
  ];
  static const _documentStatusOptions = ['All', 'Favorites', 'Expiring Soon', 'Expired'];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  String _normalise(String value) => value.toLowerCase()
      .replaceAll(RegExp(r'[\u200c\u200d]'), '')
      .replaceAll(RegExp(r'\s+'), ' ').trim();

  bool _containsAllTerms(String value, String search) {
    final text = _normalise(value);
    return _normalise(search).split(' ').where((term) => term.isNotEmpty).every(text.contains);
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() { _request++; _results = []; _loading = false; _error = null; });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), _runSearch);
  }

  Future<void> _runSearch() async {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    final request = ++_request;
    setState(() { _loading = true; _error = null; });
    try {
      final results = <_SpaceSearchResult>[];
      if (_type == 'All' || _type == 'document') {
        final documents = await DocumentsService.instance.getDocuments(
          category: _documentCategory, filter: _documentStatusFilter,
        );
        for (final document in documents) {
          final searchable = [
            document.title, document.documentNumber, document.category, document.notes,
            ...document.categoryDetails.values,
            document.issueDate?.toIso8601String() ?? '',
            document.expiryDate?.toIso8601String() ?? '',
          ].join(' ');
          if (_containsAllTerms(searchable, q)) results.add(_SpaceSearchResult.document(document));
        }
      }
      if (_type == 'All' || _type == 'agreements') {
        final records = await widget.space.getAgreements();
        for (final record in records) {
          final searchable = [
            record['title'], record['reason'], record['party_one'], record['party_two'],
            record['status'], record['start_date'], record['end_date'],
            record['description'], record['notes'],
          ].whereType<Object>().join(' ');
          if (_containsAllTerms(searchable, q)) results.add(_SpaceSearchResult.record(record, 'agreements'));
        }
      }
      if (_type == 'All' || _type == 'catalog') {
        final catalogRecords = await widget.catalogKey.currentState
            ?.searchCatalogRecords(q) ?? <Map<String, Object?>>[];
        for (final record in catalogRecords) {
          results.add(_SpaceSearchResult.catalog(record));
        }
      }
      if (_type == 'All' || _type == 'rights') {
        final rights = RightsManagementService();
        final groups = <(String, List<Map<String, Object?>>)>[
          ('Rights Holder', await rights.holders()),
          ('Ownership', await rights.ownerships()),
          ('License', await rights.licenses()),
          ('Claim', await rights.claims()),
        ];
        for (final group in groups) {
          for (final record in group.$2) {
            final searchable = record.values.where((value) => value != null).join(' ');
            if (_containsAllTerms(searchable, q)) {
              results.add(_SpaceSearchResult.record(
                Map<String, Object?>.from(record)..['rights_kind'] = group.$1,
                'rights',
              ));
            }
          }
        }
      }
      results.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      if (!mounted || request != _request) return;
      setState(() { _results = results; _loading = false; });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() { _loading = false; _error = appText(context, 'Search could not be completed. Please try again.', 'تلاش مکمل نہیں ہو سکی۔ دوبارہ کوشش کریں۔'); });
    }
  }

  void _changeType(String value) {
    setState(() => _type = value);
    if (_controller.text.trim().isNotEmpty) _runSearch();
  }

  Future<void> _openEStampScanner() async {
    final scanned = await Navigator.push<EStampScanResult>(
      context,
      MaterialPageRoute(builder: (_) => const EStampScannerScreen()),
    );
    if (scanned == null || !mounted) return;

    try {
      if (scanned.isQrCode) {
        final agreement = await widget.space.getAgreementByEStampId(scanned.value);
        if (!mounted) return;
        if (agreement == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(appText(context, 'No matching E-Stamp Agreement found in this application.', 'اس ایپ میں اس ای اسٹیمپ سے مطابقت رکھنے والا معاہدہ نہیں ملا۔'))),
          );
          return;
        }
        final rawAgreementDate = agreement['agreement_date']?.toString().trim() ?? '';
        final parsedAgreementDate = DateTime.tryParse(rawAgreementDate);
        final agreementDate = parsedAgreementDate == null
            ? rawAgreementDate
            : '${parsedAgreementDate.day.toString().padLeft(2, '0')}/${parsedAgreementDate.month.toString().padLeft(2, '0')}/${parsedAgreementDate.year}';
        final fields = <(String, String)>[
          ('Agreement ID', agreement['e_stamp_id']?.toString() ?? scanned.value),
          ('First Party', agreement['party_one']?.toString().trim() ?? ''),
          ('Second Party', agreement['party_two']?.toString().trim() ?? ''),
          ('Release', agreement['release_title']?.toString().trim() ?? ''),
          ('Description', agreement['description']?.toString().trim() ?? ''),
          ('Reason', agreement['reason']?.toString().trim() ?? ''),
          ('Agreement Date', agreementDate),
          ('Status', agreement['status']?.toString().trim() ?? ''),
        ];
        await BottomSheet.show<void>(
          title: appText(context, 'Agreement Information', 'معاہدے کی معلومات'),
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          builder: (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppPagePadding.defaultHorizontal, 8,
                AppPagePadding.defaultHorizontal, 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final field in fields)
                    if (field.$2.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(field.$1, style: Theme.of(sheetContext).textTheme.labelMedium),
                            const SizedBox(height: 3),
                            Text(field.$2),
                          ],
                        ),
                      ),
                  const SizedBox(height: 4),
                  FilledButton.icon(
                    onPressed: () async {
                      Navigator.pop(sheetContext);
                      Navigator.pop(context);
                      await widget.onOpenAgreement(agreement);
                    },
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: Text(appText(context, 'View Agreement / PDF', 'معاہدہ / PDF دیکھیں')),
                  ),
                ],
              ),
            ),
          ),
        );
        return;
      }

      final vendor = await widget.space.getEStampVendorByBarcode(scanned.value);
      if (!mounted) return;
      if (vendor == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appText(context, 'No matching Vendor Information found for this barcode.', 'اس بارکوڈ کے لیے وینڈر کی معلومات نہیں ملیں۔'))),
        );
        return;
      }
      await BottomSheet.show<void>(
      title: appText(context, 'Vendor Information', 'وینڈر کی معلومات'),
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (sheetContext) {
          final fields = <String, String>{
            'Vendor Name': 'vendor_name',
            'City': 'city',
            'Province': 'province',
            'Province Code': 'province_code',
            'City Code': 'city_code',
            'Barcode Serial': 'barcode_value',
          };
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                  for (final field in fields.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(field.key, style: Theme.of(sheetContext).textTheme.labelMedium),
                          const SizedBox(height: 3),
                          Text(vendor[field.value]?.toString() ?? '—'),
                        ],
                      ),
                    ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Unable to process the scanned code:', 'اسکین کیا گیا کوڈ پراسیس نہیں ہو سکا:')} $error')),
      );
    }
  }

  Future<void> _showFilters() async {
    await BottomSheet.show<void>(
      title: appText(context, 'Document filters', 'دستاویز کے فلٹرز'),
      context: context,
      useRootNavigator: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              
              Padding(
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(appText(context, 'Category', 'زمرہ'), style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: _categories.map((value) => ChoiceChip(
                label: Text(appText(context, value, value)), selected: _documentCategory == value,
                onSelected: (_) => setSheetState(() => _documentCategory = value),
              )).toList()),
              const SizedBox(height: 16),
              Text(appText(context, 'Status', 'حیثیت'), style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: _documentStatusOptions.map((value) => ChoiceChip(
                label: Text(appText(context, value, value)), selected: _documentStatusFilter == value,
                onSelected: (_) => setSheetState(() => _documentStatusFilter = value),
              )).toList()),
              const SizedBox(height: 18),
              Row(children: [
                TextButton(onPressed: () => setSheetState(() {
                  _documentCategory = 'All'; _documentStatusFilter = 'All';
                }), child: Text(appText(context, 'Reset', 'ری سیٹ کریں'))),
                const Spacer(),
                FilledButton(onPressed: () {
                  Navigator.pop(sheetContext);
                  if (_controller.text.trim().isNotEmpty) _runSearch();
                  setState(() {});
                }, child: Text(appText(context, 'Apply', 'لاگو کریں'))),
                ]),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResult(_SpaceSearchResult result) {
    if (result.document != null) {
      final document = result.document!;
      final detail = [
        document.category,
        if (document.documentNumber.isNotEmpty) document.documentNumber,
        if (document.isFavorite) appText(context, 'Favorite', 'پسندیدہ'),
      ].join(' • ');
      return ListTile(
        leading: const CircleAvatar(child: Icon(Icons.description_outlined)),
        title: Text(document.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: () => widget.onOpenDocument(document),
      );
    }
    if (result.catalog != null) {
      final record = result.catalog!;
      final kind = record['kind']?.toString() ?? 'Catalog';
      final detail = record['subtitle']?.toString() ?? kind;
      final icon = switch (kind) {
        'Artist' => Icons.person_outline,
        'Label' => Icons.label_outline,
        'Company' => Icons.business_outlined,
        'Distributor' => Icons.local_shipping_outlined,
        'Release' => Icons.album_outlined,
        'Composition' => Icons.library_music_outlined,
        'Royalty' => Icons.payments_outlined,
        _ => Icons.library_music_outlined,
      };
      return ListTile(
        leading: CircleAvatar(child: Icon(icon)),
        title: Text(record['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${appText(context, 'Catalog', 'کیٹلاگ')} • $detail', maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: () => widget.onOpenCatalogRecord(record),
      );
    }
    if (result.page != null) {
      final record = result.record!;
      final isRights = result.page == 'rights';
      final recordTitle = isRights
          ? (record['title'] ?? record['name'] ?? record['asset_id'] ?? record['claimant_name'] ?? record['licensor'] ?? record['id'] ?? '').toString()
          : (record['title']?.toString() ?? '');
      final detail = isRights
          ? [record['rights_kind'], record['status'], record['holder_name'], record['claimant_name'], record['licensee']]
              .whereType<Object>().where((v) => v.toString().trim().isNotEmpty).join(' • ')
          : [record['reason'], record['status'], record['party_one'], record['party_two']]
              .whereType<Object>().where((v) => v.toString().trim().isNotEmpty).join(' • ');
      return ListTile(
        leading: CircleAvatar(child: Icon(isRights ? Icons.verified_user_outlined : Icons.handshake_outlined)),
        title: Text(recordTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${isRights ? record['rights_kind'] ?? 'Rights' : appText(context, 'Agreement', 'معاہدہ')}${detail.isEmpty ? '' : ' • $detail'}',
            maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: () {
          BottomSheet.show<void>(
      title: recordTitle,
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            builder: (ctx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                    for (final field in <String, String>{
                      if (isRights)
                        for (final entry in record.entries) entry.key: entry.key,
                      if (!isRights) ...{
                        'Reason': 'reason', 'Status': 'status',
                        'First Party': 'party_one', 'Second Party': 'party_two',
                        'Start Date': 'start_date', 'End Date': 'end_date',
                        'Description': 'description', 'Notes': 'notes',
                      },
                    }.entries)
                      if ((record[field.value]?.toString() ?? '').trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(appText(ctx, field.key, field.key), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 3),
                            Text(record[field.value].toString()),
                          ]),
                        ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SpaceAppBar(
        title: Text(appText(context, 'Search Workspace', 'میری جگہ میں تلاش کریں')),
        actions: [IconButton(
          tooltip: appText(context, 'Document filters', 'دستاویز کے فلٹرز'), onPressed: _showFilters,
          icon: const Icon(Icons.tune_rounded),
        )],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 10),
          child: TextField(
            controller: _controller, autofocus: true, onChanged: _onQueryChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) { _debounce?.cancel(); _runSearch(); },
            decoration: InputDecoration(
              hintText: appText(context, 'Search Workspace', 'میری جگہ میں تلاش کریں'),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.showEStampScanner)
                    IconButton(
                      tooltip: appText(context, 'Scan E-Stamp Barcode or QR Code', 'ای اسٹیمپ بارکوڈ یا کیو آر کوڈ اسکین کریں'),
                      onPressed: _openEStampScanner,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                    ),
                  if (_controller.text.isNotEmpty)
                    IconButton(
                      tooltip: appText(context, 'Clear search', 'تلاش صاف کریں'),
                      onPressed: () { _controller.clear(); _onQueryChanged(''); },
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
              isDense: true, filled: true,
              fillColor: colors.surfaceContainerHighest.withValues(alpha: .45),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12),
            children: _types.entries.map((entry) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(entry.value), selected: _type == entry.key,
                showCheckmark: false,
                onSelected: (_) => _changeType(entry.key), visualDensity: VisualDensity.compact,
              ),
            )).toList(),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: _loading ? const Center(child: CircularProgressIndicator())
              : _error != null ? Center(child: Text(_error!))
              : _controller.text.trim().isEmpty ? const SizedBox.shrink()
              : _results.isEmpty ? Center(child: Text(appText(context, 'No matching items found.', 'کوئی مماثل آئٹم نہیں ملا۔')))
              : ListView.separated(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: _results.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                  itemBuilder: (_, index) => _buildResult(_results[index]),
                ),
        ),
      ]),
    );
  }
}

class _SpaceSearchResult {
  final SpaceDocumentModel? document;
  final Map<String, Object?>? record;
  final Map<String, Object?>? catalog;
  final String? page;
  const _SpaceSearchResult._({this.document, this.record, this.catalog, this.page});
  factory _SpaceSearchResult.document(SpaceDocumentModel document) => _SpaceSearchResult._(document: document);
  factory _SpaceSearchResult.record(Map<String, Object?> record, String page) =>
      _SpaceSearchResult._(record: record, page: page);
  factory _SpaceSearchResult.catalog(Map<String, Object?> record) =>
      _SpaceSearchResult._(catalog: record);
  String get title => document?.title ??
      catalog?['title']?.toString() ??
      record?['title']?.toString() ??
      record?['name']?.toString() ??
      record?['asset_id']?.toString() ??
      record?['claimant_name']?.toString() ??
      record?['licensor']?.toString() ??
      '';
}
