import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../widgets/catalog_plus_sheet.dart';
import '../widgets/catalog_forms.dart';
import '../widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import '../services/catalog_service.dart';
import '../services/catalog_management_data.dart';

import '../services/royalty_service.dart';
import '../services/royalty_receipt_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/services/workspace_advanced_settings_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_list.dart';
import 'package:my_finance/modules/space/catalog/actions/catalog_form_actions.dart';

extension RoyaltyCrud on CatalogSectionState {
  Future<void> saveRoyaltyEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    if (data['record_type'] == 'paid') {
      final args = {
        'recipientType': data['recipient_type']?.toString() ?? 'rights_holder',
        'recipientId': data['recipient_id']?.toString() ?? '',
        'recipientName': data['recipient_name']?.toString() ?? '',
        'assetName': data['asset_name']?.toString() ?? '',
        'grossAmount': (data['gross_amount'] as num?)?.toDouble() ?? 0,
        'commissionAmount': (data['commission_amount'] as num?)?.toDouble() ?? 0,
        'paymentDate': data['payment_date']?.toString() ?? '',
        'currencyCode': data['currency_code']?.toString() ?? '',
        'walletId': (data['wallet_id'] as num?)?.toInt() ?? 0,
        'reference': data['reference']?.toString(),
        'notes': data['notes']?.toString(),
      };
      if (existing != null) {
        await royaltyService.updatePaid(
          id: existing['id'].toString(),
          recipientType: args['recipientType'] as String,
          recipientId: args['recipientId'] as String,
          recipientName: args['recipientName'] as String,
          assetName: args['assetName'] as String,
          grossAmount: args['grossAmount'] as double,
          commissionAmount: args['commissionAmount'] as double,
          paymentDate: args['paymentDate'] as String,
          currencyCode: args['currencyCode'] as String,
          walletId: args['walletId'] as int,
          reference: args['reference'] as String?,
          notes: args['notes'] as String?,
        );
      } else {
        await royaltyService.createPaid(
          recipientType: args['recipientType'] as String,
          recipientId: args['recipientId'] as String,
          recipientName: args['recipientName'] as String,
          assetName: args['assetName'] as String,
          grossAmount: args['grossAmount'] as double,
          commissionAmount: args['commissionAmount'] as double,
          paymentDate: args['paymentDate'] as String,
          currencyCode: args['currencyCode'] as String,
          walletId: args['walletId'] as int,
          reference: args['reference'] as String?,
          notes: args['notes'] as String?,
        );
      }
      return;
    }
    final args = {
      'sourceName': (data['type']?.toString() == 'publisher' ? data['publisher'] : data['distributor'])?.toString() ?? '',
      'sourceType': data['type']?.toString() ?? 'distributor',
      'labelName': data['label_name']?.toString(),
      'periodStart': data['period_start']?.toString() ?? '',
      'periodEnd': data['period_end']?.toString() ?? '',
      'receivedDate': data['received_date']?.toString() ?? '',
      'grossAmount': (data['gross_amount'] as num?)?.toDouble() ?? 0,
      'deductions': (data['deductions'] as num?)?.toDouble() ?? 0,
      'currencyCode': data['currency_code']?.toString() ?? '',
      'walletId': (data['wallet_id'] as num?)?.toInt() ?? 0,
      'statementPath': data['statement_path']?.toString(),
      'reference': data['reference']?.toString(),
      'notes': data['notes']?.toString(),
    };
    if (existing != null) {
      await royaltyService.updateReceived(
        id: existing['id'].toString(), sourceName: args['sourceName'] as String,
        sourceType: args['sourceType'] as String, labelName: args['labelName'] as String?,
        periodStart: args['periodStart'] as String, periodEnd: args['periodEnd'] as String,
        receivedDate: args['receivedDate'] as String, grossAmount: args['grossAmount'] as double,
        deductions: args['deductions'] as double, currencyCode: args['currencyCode'] as String,
        walletId: args['walletId'] as int, statementPath: args['statementPath'] as String?,
        reference: args['reference'] as String?, notes: args['notes'] as String?,
      );
    } else {
      await royaltyService.createReceived(
        sourceName: args['sourceName'] as String, sourceType: args['sourceType'] as String,
        labelName: args['labelName'] as String?, periodStart: args['periodStart'] as String,
        periodEnd: args['periodEnd'] as String, receivedDate: args['receivedDate'] as String,
        grossAmount: args['grossAmount'] as double, deductions: args['deductions'] as double,
        currencyCode: args['currencyCode'] as String, walletId: args['walletId'] as int,
        statementPath: args['statementPath'] as String?, reference: args['reference'] as String?,
        notes: args['notes'] as String?,
      );
    }
  }
}

extension RoyaltyFormActions on CatalogSectionState {
  Future<void> openRoyaltyForm({Map<String, Object?>? existing}) async {
      final editing = existing != null;
      await AppFormSheet.show<void>(
        context: context,
        useRootNavigator: true, isScrollControlled: true, useSafeArea: true,
        showDragHandle: true, backgroundColor: Colors.transparent,
        maxHeightFactor: .98, manageKeyboardInsets: false,
        builder: (sheet) {
          return Column(children: [
                  AppFormSheetHeader(
                    title: editing ? 'Edit Royalty' : 'Add Royalty',
                    onClose: () => Navigator.pop(sheet),
                    padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                    titleStyle: Theme.of(sheet).textTheme.titleLarge,
                  ),
                  Expanded(child: RoyaltyForms(
                    artists: artists, labels: labels, publishers: publishers,
                    distributors: distributors, releases: releases, releaseTracks: releaseTracks,
                    wallets: wallets,
                    initialValues: existing ?? const {}, isEditing: editing,
                    onSave: (values) async {
                      await saveEntry('Royalty', values, existing: existing);
                      if (sheet.mounted) Navigator.pop(sheet);
                    },
                  )),
                ]);
        },
      );
    }
}

extension RoyaltyEditActions on CatalogSectionState {
  Future<void> editRoyalty(Map<String, Object?> row) => openForm('Royalty', existing: row);
  Future<void> deleteRoyaltyRecord(Map<String, Object?> row) async {
    await royaltyService.deleteRecord(row);
  }
}

extension RoyaltiesRead on CatalogSectionState {
  Widget royaltiesPage({bool recordsOnly = false}) {
    final received = royalties.where((r) => r['record_type'] == 'received').toList();
    final recordSearchQuery = (tabSearchQueries['Royalty Records'] ?? '').trim().toLowerCase();
    final visibleReceived = recordSearchQuery.isEmpty
        ? received
        : received.where((row) => row.values.any(
            (value) => value?.toString().toLowerCase().contains(recordSearchQuery) ?? false,
          )).toList();
    final visiblePayments = recordSearchQuery.isEmpty
        ? royaltyPayments
        : royaltyPayments.where((row) => row.values.any(
            (value) => value?.toString().toLowerCase().contains(recordSearchQuery) ?? false,
          )).toList();
    final receivedTotals = <String, double>{};
    for (final row in received) {
      final currency = (row['currency_code'] ?? '').toString().toUpperCase();
      receivedTotals[currency] = (receivedTotals[currency] ?? 0) +
          ((row['net_amount'] as num?)?.toDouble() ?? 0);
    }
    final paidOutTotals = <String, double>{};
    for (final row in royaltyPayments) {
      final currency = (row['currency_code'] ?? '').toString().toUpperCase();
      paidOutTotals[currency] = (paidOutTotals[currency] ?? 0) +
          ((row['amount'] as num?)?.toDouble() ?? 0);
    }
    Future<Map<String, Object?>> loadBaseSummary() async {
      final baseCurrency = await CurrencyService.getBaseCurrency();
      final online = await CurrencyService.isOnline();
      double receivedBase = 0;
      double paidBase = 0;
      final missing = <String>{};
      for (final row in received) {
        final currency = (row['currency_code'] ?? '').toString().toUpperCase();
        final rate = await CurrencyService.getEffectivePairRate(currency, baseCurrency, online: online);
        if (rate == null) {
          missing.add(currency);
        } else {
          receivedBase += ((row['net_amount'] as num?)?.toDouble() ?? 0) * rate;
        }
      }
      for (final row in royaltyPayments) {
        final currency = (row['currency_code'] ?? '').toString().toUpperCase();
        final rate = await CurrencyService.getEffectivePairRate(currency, baseCurrency, online: online);
        if (rate == null) {
          missing.add(currency);
        } else {
          paidBase += ((row['amount'] as num?)?.toDouble() ?? 0) * rate;
        }
      }
      return {
        'currency': baseCurrency,
        'received': missing.isEmpty ? receivedBase : null,
        'paid': missing.isEmpty ? paidBase : null,
        'missing': missing.toList()..sort(),
      };
    }

    Widget royaltyRecordTile(Map<String, Object?> row) {
      final title = ((row['type'] == 'publisher' ? row['publisher'] : row['distributor']) ?? 'Royalty').toString();
      return Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.call_received_rounded)),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('Period: ${row['period_start'] ?? '—'} to ${row['period_end'] ?? '—'}', maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('${row['currency_code'] ?? ''} ${((row['net_amount'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)}'),
          PopupMenuButton<String>(
            tooltip: 'Record actions',
            onSelected: (action) async {
              if (action == 'edit') {
                await editRoyalty(row);
              } else if (action == 'delete') {
                final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
                  title: const Text('Delete royalty record?'),
                  content: const Text('This record will be permanently deleted.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
                  ],
                ));
                if (confirmed == true) { await deleteRoyaltyRecord(row); await loadRecords(); }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ]),
      ));
    }

    return ListView(padding: const EdgeInsets.all(16), children: [
          if (recordsOnly && searchOpen) ...[
            TextField(
              controller: searchController,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search royalties',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          searchController.clear();
                          updateView(() => tabSearchQueries.remove('Royalties'));
                        },
                      ),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (value) => updateView(() {
                if (value.trim().isEmpty) {
                  tabSearchQueries.remove('Royalty Records');
                } else {
                  tabSearchQueries['Royalty Records'] = value;
                }
              }),
            ),
            const SizedBox(height: 10),
          ],
          if (!recordsOnly) const _RoyaltyCommissionControls(),
          if (!recordsOnly) const SizedBox(height: 10),
          if (!recordsOnly) LayoutBuilder(
            builder: (context, constraints) {
              final receivedEntries = receivedTotals.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
              final paidEntries = paidOutTotals.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
              Widget summaryColumn(String label, IconData icon, List<MapEntry<String, double>> entries) {
                return Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 6),
                          Expanded(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
                        ],
                      ),
                      const SizedBox(height: 5),
                      if (entries.isEmpty)
                        Text('—', style: Theme.of(context).textTheme.bodyMedium)
                      else
                        ...entries.map((entry) => Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(entry.key.isEmpty ? '—' : entry.key,
                                style: Theme.of(context).textTheme.labelSmall),
                              Text(entry.value.toStringAsFixed(2),
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium),
                            ],
                          ),
                        )),
                    ],
                  ),
                );
              }
              return Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      summaryColumn('Received', Icons.call_received_rounded, receivedEntries),
                      Container(
                        width: 1,
                        height: 76,
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      summaryColumn('Paid out', Icons.check_circle_outline_rounded, paidEntries),
                    ],
                  ),
                      const SizedBox(height: 6),
                      const Divider(height: 1),
                      const SizedBox(height: 4),
                                FutureBuilder<Map<String, Object?>>(
                                  future: loadBaseSummary(),
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState == ConnectionState.waiting) {
                                      return const Padding(
                                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        child: LinearProgressIndicator(),
                                      );
                                    }
                                    if (snapshot.hasError || !snapshot.hasData) {
                                      return const Padding(
                                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        child: Text('Base currency totals unavailable.'),
                                      );
                                    }
                                    final data = snapshot.data!;
                                    final base = data['currency']?.toString() ?? '';
                                    final missing = data['missing'] as List<String>;
                                    if (missing.isNotEmpty) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        child: Text(
                                          'Base currency ($base): exchange rate missing for ${missing.join(', ')}',
                                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            color: Theme.of(context).colorScheme.error,
                                          ),
                                        ),
                                      );
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                                      child: Row(
                                        children: [
                                          Expanded(child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('Received total ($base)',
                                                style: Theme.of(context).textTheme.labelSmall),
                                              Text((data['received'] as double).toStringAsFixed(2),
                                                style: Theme.of(context).textTheme.titleSmall),
                                            ],
                                          )),
                                          const SizedBox(width: 12),
                                          Expanded(child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('Paid out total ($base)',
                                                style: Theme.of(context).textTheme.labelSmall),
                                              Text((data['paid'] as double).toStringAsFixed(2),
                                                style: Theme.of(context).textTheme.titleSmall),
                                            ],
                                          )),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (!recordsOnly) const SizedBox(height: 18),
          if (!recordsOnly) const SizedBox(height: 10),
          if (!recordsOnly) Builder(builder: (context) {
            final currencies = [...royalties, ...royaltyPayments]
                .map((r) => r['currency_code']?.toString().toUpperCase() ?? '')
                .where((v) => v.isNotEmpty).toSet().toList()..sort();
            final now = DateTime.now();
            final cutoff = royaltyReportPeriod == '30 days'
                ? now.subtract(const Duration(days: 30))
                : royaltyReportPeriod == '90 days'
                    ? now.subtract(const Duration(days: 90))
                    : royaltyReportPeriod == '12 months'
                        ? DateTime(now.year - 1, now.month, now.day)
                        : null;
            final customStart = royaltyReportStartDate == null
                ? null
                : DateTime(royaltyReportStartDate!.year,
                    royaltyReportStartDate!.month, royaltyReportStartDate!.day);
            final customEndExclusive = royaltyReportEndDate == null
                ? null
                : DateTime(royaltyReportEndDate!.year,
                    royaltyReportEndDate!.month, royaltyReportEndDate!.day + 1);
            final reportRows = royalties.where((row) {
              final kind = row['record_type']?.toString() ?? '';
              if (royaltyReportType == 'Received' && kind != 'received') return false;
              if (royaltyReportType == 'Paid' && kind != 'paid') return false;
              if (royaltyReportCurrency != 'All' &&
                  row['currency_code']?.toString().toUpperCase() != royaltyReportCurrency) return false;
              final rawDate = (row['received_date'] ?? row['created_at'])?.toString();
              final date = rawDate == null ? null : DateTime.tryParse(rawDate);
              if (cutoff != null && (date == null || date.isBefore(cutoff))) {
                return false;
              }
              if (royaltyReportPeriod == 'Custom' &&
                  (date == null ||
                      date.isBefore(customStart!) ||
                      !date.isBefore(customEndExclusive!))) {
                return false;
              }
              return true;
            }).toList();
            final reportTotals = <String, Map<String, double>>{};
            for (final row in reportRows) {
              final code = row['currency_code']?.toString().toUpperCase() ?? '???';
              final summary = reportTotals.putIfAbsent(code, () => {
                'received': 0, 'paid': 0,
              });
              if (row['record_type'] == 'received') {
                summary['received'] = summary['received']! +
                    ((row['net_amount'] as num?)?.toDouble() ?? 0);
              } else {
                summary['paid'] = summary['paid']! + ((row['amount'] as num?)?.toDouble() ?? 0);
              }
            }
            Widget reportFilter(String label, String value, List<String> options,
                    ValueChanged<String?> onChanged) =>
                DropdownButtonFormField<String>(
                  value: value,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: label,
                    border: const OutlineInputBorder(),
                    constraints: const BoxConstraints.tightFor(height: 54),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
                  ),
                  items: options.map((v) => DropdownMenuItem(
                    value: v,
                    child: Text(v, maxLines: 1, overflow: TextOverflow.ellipsis),
                  )).toList(),
                  onChanged: onChanged,
                );
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(
                children: [
                  Expanded(child: reportFilter('Record type', royaltyReportType,
                      const ['All', 'Received', 'Paid'],
                      (v) => setState(() => royaltyReportType = v ?? 'All'))),
                  const SizedBox(width: 6),
                  Expanded(child: reportFilter('Currency', royaltyReportCurrency,
                      ['All', ...currencies],
                      (v) => setState(() => royaltyReportCurrency = v ?? 'All'))),
                  const SizedBox(width: 6),
                  Expanded(child: reportFilter('Period', royaltyReportPeriod,
                      const ['All time', '30 days', '90 days', '12 months', 'Custom'],
                      (v) async {
                    if (v == null) return;
                    if (v == 'Custom') {
                      final now = DateTime.now();
                      final range = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(now.year + 1, 12, 31),
                        initialDateRange: royaltyReportStartDate != null &&
                                royaltyReportEndDate != null
                            ? DateTimeRange(
                                start: royaltyReportStartDate!,
                                end: royaltyReportEndDate!,
                              )
                            : null,
                      );
                      if (range == null || !mounted) return;
                      setState(() {
                        royaltyReportPeriod = 'Custom';
                        royaltyReportStartDate = range.start;
                        royaltyReportEndDate = range.end;
                      });
                    } else {
                      setState(() => royaltyReportPeriod = v);
                    }
                  })),
                ],
              ),
              const SizedBox(height: 18),
              Text('Totals by currency', style: Theme.of(context).textTheme.titleMedium),
              if (reportTotals.isEmpty)
                const Card(child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('No royalty records match these filters.'),
                ))
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: reportTotals.entries.map((entry) => SizedBox(
                    width: (MediaQuery.sizeOf(context).width - 42) / 2,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(entry.key, style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(height: 8),
                          Text('Royalty received: ${entry.value['received']!.toStringAsFixed(2)}'),
                          Text('Royalties paid: ${entry.value['paid']!.toStringAsFixed(2)}',
                            style: Theme.of(context).textTheme.titleMedium),
                        ]),
                      ),
                    ),
                  )).toList(),
                ),
            ]);
          }),
          if (recordsOnly) const SizedBox(height: 10),
          if (recordsOnly) Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.55),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _RoyaltyRecordTab(
                    selected: royaltyRecordsTab == 'received',
                    label: 'Royalties Received',
                    onTap: () => setState(() => royaltyRecordsTab = 'received'),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _RoyaltyRecordTab(
                    selected: royaltyRecordsTab == 'paid',
                    label: 'Royalties Paid',
                    onTap: () => setState(() => royaltyRecordsTab = 'paid'),
                  ),
                ),
              ],
            ),
          ),
          if (recordsOnly) const SizedBox(height: 8),
          if (recordsOnly && royaltyRecordsTab == 'received') ...[
            if (received.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('No royalties received yet.')),
              )
            else
              ...visibleReceived.map(royaltyRecordTile),
          ] else if (recordsOnly) ...[
            Builder(builder: (context) {
              final parties = <String, List<Map<String, Object?>>>{};
              for (final payment in visiblePayments) {
                final recipientName = (payment['recipient_name']?.toString().trim().isNotEmpty ?? false)
                    ? payment['recipient_name'].toString().trim()
                    : 'Recipient';
                final recipientId = payment['recipient_id']?.toString() ?? '';
                final recipientType = payment['recipient_type']?.toString() ?? '';
                final key = recipientId.isNotEmpty
                    ? '$recipientType:$recipientId'
                    : recipientName.toLowerCase();
                parties.putIfAbsent(key, () => []).add(payment);
              }
              if (parties.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text('No royalties paid yet.')),
                );
              }
              final partyEntries = parties.entries.toList()
                ..sort((a, b) => a.value.first['recipient_name'].toString()
                    .toLowerCase().compareTo(b.value.first['recipient_name'].toString().toLowerCase()));
              return Column(
                children: partyEntries.map((entry) {
                  final partyPayments = entry.value;
                  final name = partyPayments.first['recipient_name']?.toString() ?? 'Recipient';
                  final totals = <String, double>{};
                  for (final payment in partyPayments) {
                    final currency = payment['currency_code']?.toString().toUpperCase() ?? '';
                    totals[currency] = (totals[currency] ?? 0) +
                        ((payment['amount'] as num?)?.toDouble() ?? 0);
                  }
                  final latestDate = partyPayments
                      .map((p) => p['payment_date']?.toString() ?? '')
                      .toList()..sort((a, b) => b.compareTo(a));
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.business_outlined)),
                      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${partyPayments.length} payment${partyPayments.length == 1 ? '' : 's'} • Last: ${latestDate.isEmpty || latestDate.first.isEmpty ? '—' : latestDate.first}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: totals.entries.take(2).map((e) =>
                          Text('${e.key} ${e.value.toStringAsFixed(2)}',
                            style: Theme.of(context).textTheme.labelMedium),
                        ).toList(),
                      ),
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: Text(name)),
                            body: ListView(
                              padding: const EdgeInsets.all(16),
                              children: partyPayments.map((payment) {
                                final asset = payment['asset_name']?.toString() ?? 'Catalog asset';
                                final date = payment['payment_date']?.toString() ?? '—';
                                final amount = (payment['amount'] as num?)?.toDouble() ?? 0;
                                return Card(
                                  child: ListTile(
                                    title: Text(asset, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    subtitle: Text('$date • Receipt: ${payment['receipt_number'] ?? '—'}'),
                                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                      Text('${payment['currency_code'] ?? ''} ${amount.toStringAsFixed(2)}'),
                                      IconButton(
                                        tooltip: 'Share PDF receipt',
                                        icon: const Icon(Icons.picture_as_pdf_outlined),
                                        onPressed: () async {
                                          try {
                                            await RoyaltyReceiptService.share(payment);
                                          } catch (error) {
                                            if (context.mounted) showMessage('Could not create receipt: $error');
                                          }
                                        },
                                      ),
                                      PopupMenuButton<String>(
                                        tooltip: 'Record actions',
                                        onSelected: (action) async {
                                          if (action == 'edit') {
                                            await openForm('Royalty', existing: <String, Object?>{
                                              ...payment, 'record_type': 'paid',
                                            });
                                            if (mounted) {
                                              await loadRecords();
                                              Navigator.of(context, rootNavigator: true).pop();
                                            }
                                          } else if (action == 'delete') {
                                            final confirmed = await showDialog<bool>(
                                              context: context,
                                              builder: (dialogContext) => AlertDialog(
                                                title: const Text('Delete paid royalty?'),
                                                content: const Text('This payment and its linked finance transaction will be deleted.'),
                                                actions: [
                                                  TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
                                                  FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
                                                ],
                                              ),
                                            );
                                            if (confirmed == true) {
                                              await royaltyService.deletePayment(payment);
                                              await loadRecords();
                                              if (mounted) Navigator.of(context, rootNavigator: true).pop();
                                            }
                                          }
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                                        ],
                                      ),
                                    ]),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ));
                      },
                    ),
                  );
                }).toList(),
              );
            }),
          ],
        ]);
  }

  Widget _royaltyMetric          ],
        ]);
  }

  Widget _royaltyMetric(BuildContext context, String label, String value, IconData icon) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _RoyaltyRecordTab extends StatelessWidget {
  const _RoyaltyRecordTab({
    required this.selected,
    required this.label,
    required this.onTap,
  });

  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: selected ? colors.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: selected
                ? Border.all(color: colors.outlineVariant.withValues(alpha: 0.7))
                : null,
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: colors.shadow.withValues(alpha: 0.07),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? colors.onSurface : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RoyaltiesScreen extends StatefulWidget implements SpaceSectionHost {
  const RoyaltiesScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Royalties';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<RoyaltiesScreen> createState() => _RoyaltiesScreenState();
}
class _RoyaltiesScreenState extends CatalogSectionState<RoyaltiesScreen> {}

class _RoyaltyCommissionControls extends StatefulWidget {
  const _RoyaltyCommissionControls();
  @override
  State<_RoyaltyCommissionControls> createState() => _RoyaltyCommissionControlsState();
}

class _RoyaltyCommissionControlsState extends State<_RoyaltyCommissionControls> {
  final _settings = WorkspaceAdvancedSettingsService();
  bool _loading = true;
  bool _saving = false;
  bool _autoCommission = true;
  double _defaultCommission = 0;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final values = await Future.wait<Object>([_settings.royaltyAutoCommission, _settings.royaltyDefaultCommissionPercent]);
      if (!mounted) return;
      setState(() { _autoCommission = values[0] as bool; _defaultCommission = values[1] as double; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not load commission settings: $error')));
    }
  }
  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _settings.setRoyaltyAutoCommission(_autoCommission);
      await _settings.setRoyaltyDefaultCommissionPercent(_defaultCommission);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Commission settings saved.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save commission settings: $error')));
    } finally { if (mounted) setState(() => _saving = false); }
  }
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: _loading ? const LinearProgressIndicator() : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Commission Settings', style: Theme.of(context).textTheme.titleSmall),
          Text('Default commission: ${_defaultCommission.toStringAsFixed(1)}%'),
          Text('Recipient share: ${(100 - _defaultCommission).toStringAsFixed(1)}%'),
          Slider(
            value: _defaultCommission,
            min: 0,
            max: 30,
            divisions: 60,
            label: '${_defaultCommission.toStringAsFixed(1)}%',
            onChanged: _saving ? null : (value) => setState(() => _defaultCommission = value),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: _saving ? null : _save,
              child: const Text('Save Changes'),
            ),
          ),
        ],
      ),
    ),
  );
}
