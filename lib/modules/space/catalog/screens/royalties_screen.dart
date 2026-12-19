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
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_state.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_list.dart';
import 'package:my_finance/modules/space/catalog/actions/catalog_form_actions.dart';

extension RoyaltyCrud on CatalogSectionState {
  Future<void> saveRoyaltyEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    final recordType = data['record_type']?.toString() ?? 'received';
          if (recordType == 'received') {
            final args = {
              'sourceName': (data['type']?.toString() == 'publisher' ? data['publisher'] : data['distributor'])?.toString() ?? '',
              'sourceType': data['type']?.toString() ?? 'company',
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
            if (editing) {
              await royaltyService.updateReceived(
                id: existing['id'].toString(),
                sourceName: args['sourceName'] as String,
                sourceType: args['sourceType'] as String,
                labelName: args['labelName'] as String?,
                periodStart: args['periodStart'] as String,
                periodEnd: args['periodEnd'] as String,
                receivedDate: args['receivedDate'] as String,
                grossAmount: args['grossAmount'] as double,
                deductions: args['deductions'] as double,
                currencyCode: args['currencyCode'] as String,
                walletId: args['walletId'] as int,
                statementPath: args['statementPath'] as String?,
                reference: args['reference'] as String?,
                notes: args['notes'] as String?,
              );
            } else {
              await royaltyService.createReceived(
                sourceName: args['sourceName'] as String,
                sourceType: args['sourceType'] as String,
                labelName: args['labelName'] as String?,
                periodStart: args['periodStart'] as String,
                periodEnd: args['periodEnd'] as String,
                receivedDate: args['receivedDate'] as String,
                grossAmount: args['grossAmount'] as double,
                deductions: args['deductions'] as double,
                currencyCode: args['currencyCode'] as String,            walletId: args['walletId'] as int,
                statementPath: args['statementPath'] as String?,
                reference: args['reference'] as String?,
                notes: args['notes'] as String?,
              );
            }
          } else {
            final args = {
              'receivedId': data['received_id']?.toString(),
              'recipientType': data['recipient_type']?.toString() ?? 'rights_holder',
              'recipientId': data['recipient_id']?.toString() ?? '',
              'recipientName': data['recipient_name']?.toString() ?? '',
              'assetType': data['asset_type']?.toString() ?? 'release',
              'assetId': data['asset_id']?.toString() ?? '',
              'assetName': data['asset_name']?.toString() ?? '',
              'sharePercent': (data['share_percent'] as num?)?.toDouble() ?? 0,
              'payableAmount': (data['payable_amount'] as num?)?.toDouble() ?? 0,
              'currencyCode': data['currency_code']?.toString() ?? '',
              'notes': data['notes']?.toString(),
            };
            if (editing) {
              await royaltyService.updatePayable(
                id: existing['id'].toString(),
                receivedId: args['receivedId'] as String?,
                recipientType: args['recipientType'] as String,
                recipientId: args['recipientId'] as String,
                recipientName: args['recipientName'] as String,
                assetType: args['assetType'] as String,
                assetId: args['assetId'] as String,
                assetName: args['assetName'] as String,
                sharePercent: args['sharePercent'] as double,
                payableAmount: args['payableAmount'] as double,
                currencyCode: args['currencyCode'] as String,
                notes: args['notes'] as String?,
              );
            } else {
              await royaltyService.createPayable(
                receivedId: args['receivedId'] as String?,
                recipientType: args['recipientType'] as String,
                recipientId: args['recipientId'] as String,
                recipientName: args['recipientName'] as String,
                assetType: args['assetType'] as String,
                assetId: args['assetId'] as String,
                assetName: args['assetName'] as String,
                sharePercent: args['sharePercent'] as double,
                payableAmount: args['payableAmount'] as double,
                currencyCode: args['currencyCode'] as String,
                notes: args['notes'] as String?,
              );
            }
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
          final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
          final height = MediaQuery.sizeOf(sheet).height;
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
                    wallets: wallets, receivedRecords: royalties.where((r) => r['record_type'] == 'received').toList(),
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

extension RoyaltyPaymentActions on CatalogSectionState {
Future<void> recordRoyaltyPayment(Map<String, Object?> record) async {
    final amountController = TextEditingController();
    final dateController = TextEditingController(text: DateTime.now().toIso8601String().split('T').first);
    final referenceController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool showValidationErrors = false;
    final remainingAmount = (record['remaining_amount'] as num?)?.toDouble() ?? 0;
    final currency = record['currency_code']?.toString().toUpperCase() ?? '';
    final matchingWallets = wallets.where((wallet) =>
      (wallet['currency'] ?? 'PKR').toString().toUpperCase() == currency).toList();
    int? walletId = matchingWallets.isEmpty ? null : (matchingWallets.first['id'] as num).toInt();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Record Royalty Payout'),
          content: Form(
            key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Remaining: ${remainingAmount.toStringAsFixed(2)} $currency'),
              const SizedBox(height: 12),
              TextFormField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: showValidationErrors && amountController.text.trim().isEmpty ? 'Required' :
                      showValidationErrors && (double.tryParse(amountController.text.trim()) == null ||
                        (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                        (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                        ? 'Invalid amount' : 'Payment amount',
                  labelStyle: showValidationErrors && (amountController.text.trim().isEmpty ||
                    double.tryParse(amountController.text.trim()) == null ||
                    (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                    (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  floatingLabelStyle: showValidationErrors && (amountController.text.trim().isEmpty ||
                    double.tryParse(amountController.text.trim()) == null ||
                    (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                    (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  border: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (amountController.text.trim().isEmpty ||
                      double.tryParse(amountController.text.trim()) == null ||
                      (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                      (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (amountController.text.trim().isEmpty ||
                      double.tryParse(amountController.text.trim()) == null ||
                      (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                      (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (amountController.text.trim().isEmpty ||
                      double.tryParse(amountController.text.trim()) == null ||
                      (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                      (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
                  errorStyle: const TextStyle(height: 0, fontSize: 0),
                  constraints: const BoxConstraints.tightFor(height: 52),
                ),
                onChanged: (_) { if (showValidationErrors) setDialogState(() {}); },
                validator: (value) {
                  final amount = double.tryParse(value?.trim() ?? '');
                  if (amount == null || !amount.isFinite || amount <= 0) return 'Enter a valid payment amount.';
                  if (amount > remainingAmount) return 'Payment exceeds remaining amount.';
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: dateController,
                decoration: InputDecoration(
                  labelText: showValidationErrors && dateController.text.trim().isEmpty ? 'Required' :
                      showValidationErrors && DateTime.tryParse(dateController.text.trim()) == null ? 'Invalid date' :
                      'Payment date (YYYY-MM-DD)',
                  labelStyle: showValidationErrors && (dateController.text.trim().isEmpty ||
                    DateTime.tryParse(dateController.text.trim()) == null)
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  floatingLabelStyle: showValidationErrors && (dateController.text.trim().isEmpty ||
                    DateTime.tryParse(dateController.text.trim()) == null)
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  border: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (dateController.text.trim().isEmpty ||
                      DateTime.tryParse(dateController.text.trim()) == null)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (dateController.text.trim().isEmpty ||
                      DateTime.tryParse(dateController.text.trim()) == null)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (dateController.text.trim().isEmpty ||
                      DateTime.tryParse(dateController.text.trim()) == null)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
                  errorStyle: const TextStyle(height: 0, fontSize: 0),
                  constraints: const BoxConstraints.tightFor(height: 52),
                ),
                onChanged: (_) { if (showValidationErrors) setDialogState(() {}); },
                validator: (value) => DateTime.tryParse(value?.trim() ?? '') == null
                    ? 'Enter a valid payment date.' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: referenceController,
                decoration: const InputDecoration(
                  labelText: 'Payment reference (optional)',
                  border: OutlineInputBorder(),
                  constraints: BoxConstraints.tightFor(height: 52),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: walletId, isExpanded: true,
                decoration: InputDecoration(
                  labelText: showValidationErrors && walletId == null ? 'Required' : 'Payment wallet',
                  labelStyle: showValidationErrors && walletId == null
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  floatingLabelStyle: showValidationErrors && walletId == null
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  border: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && walletId == null
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && walletId == null
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && walletId == null
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
                  errorStyle: const TextStyle(height: 0, fontSize: 0),
                  constraints: const BoxConstraints.tightFor(height: 52),
                ),
                items: matchingWallets.map((wallet) => DropdownMenuItem<int>(
                  value: (wallet['id'] as num).toInt(),
                  child: Text(wallet['name']?.toString() ?? 'Wallet'),
                )).toList(),
                onChanged: (value) => setDialogState(() => walletId = value),
                validator: (value) => value == null ? 'Select a payment wallet.' : null,
              ),
              if (matchingWallets.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 8),
                  child: Text('No wallet with matching currency is available.')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                setDialogState(() => showValidationErrors = true);
                if (!formKey.currentState!.validate()) return;
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Save payout'),            ),
          ],
        ),
      ),
    );
    if (result == true) {
      try {
        await royaltyService.addPayment(
          payableId: record['id'].toString(),
          amount: double.parse(amountController.text.trim()),
          paymentDate: dateController.text.trim(),
          walletId: walletId!,
          reference: referenceController.text.trim(),
        );
        await loadRecords();
        if (mounted) showMessage('Royalty payout recorded successfully.');
      } catch (error) {
        if (mounted) showMessage('Could not record payout: $error');
      }
    }
    amountController.dispose();
    dateController.dispose();
    referenceController.dispose();
  }
}


extension RoyaltiesRead on CatalogSectionState {
  Widget royaltiesPage() {
    final received = royalties.where((r) => r['record_type'] == 'received').toList();
    final payable = royalties.where((r) => r['record_type'] == 'payable').toList();
    final totals = <String, double>{};
    for (final row in received) {
      final currency = (row['currency_code'] ?? '').toString().toUpperCase();
      totals[currency] = (totals[currency] ?? 0) + ((row['net_amount'] as num?)?.toDouble() ?? 0);
    }
    final totalPayable = payable.fold<double>(0, (s, r) => s + ((r['payable_amount'] as num?)?.toDouble() ?? 0));
    final paid = payable.fold<double>(0, (s, r) => s + ((r['paid_amount'] as num?)?.toDouble() ?? 0));
    final pending = payable.fold<double>(0, (s, r) => s + ((r['remaining_amount'] as num?)?.toDouble() ?? 0));
    Widget heading(String title, String subtitle) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
    Widget royaltyRecordTile(Map<String, Object?> row) {
      final receivedRow = row['record_type'] == 'received';
      final title = receivedRow
          ? ((row['type'] == 'publisher' ? row['publisher'] : row['distributor']) ?? 'Royalty').toString()
          : (row['recipient_name'] ?? 'Recipient').toString();
      final amount = receivedRow ? row['net_amount'] : row['remaining_amount'];
      final subtitle = receivedRow
          ? 'Period: ${row['period_start'] ?? '—'} to ${row['period_end'] ?? '—'}'
          : '${row['asset_name'] ?? 'Catalog asset'} • ${row['share_percent'] ?? 0}% share • ${row['status'] ?? 'pending'}';
      return Card(child: ListTile(
        leading: CircleAvatar(child: Icon(receivedRow ? Icons.call_received_rounded : Icons.call_made_rounded)),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('${row['currency_code'] ?? ''} ${(amount as num?)?.toStringAsFixed(2) ?? '0.00'}'),
          PopupMenuButton<String>(
            tooltip: 'Record actions',
            onSelected: (action) async {
              if (action == 'payout') {
                await recordRoyaltyPayment(row);
              } else if (action == 'edit') {
                await editRoyalty(row);
              } else if (action == 'delete') {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Delete royalty record?'),
                    content: const Text('This record will be permanently deleted.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await deleteRoyaltyRecord(row);
                  await loadRecords();
                }
              }
            },
            itemBuilder: (_) => [
              if (!receivedRow && ((row['remaining_amount'] as num?)?.toDouble() ?? 0) > 0)
                const PopupMenuItem(value: 'payout', child: Text('Record payout')),
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ]),
      ));
    }

    Widget rows(List<Map<String, Object?>> data, String empty, IconData icon) {
      if (data.isEmpty) return Center(child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 42, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 12), Text(empty, textAlign: TextAlign.center),
        ]),
      ));
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        itemCount: data.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          return royaltyRecordTile(data[i]);
        },
      );
    }
    switch (royaltyActiveView) {
      case 'splits':
        return Column(children: [heading('Splits & Shares', 'Rights-holder percentages assigned to catalog assets'), Expanded(child: rows(payable, 'No royalty splits or shares recorded yet.', Icons.pie_chart_outline_rounded))]);
      default:
        return ListView(padding: const EdgeInsets.all(16), children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = (constraints.maxWidth - 10) / 2;
              final currencyEntries = totals.entries.toList();
              Widget metricRow(Widget first, Widget second) => Row(
                children: [
                  SizedBox(width: cardWidth, child: first),
                  const SizedBox(width: 10),
                  SizedBox(width: cardWidth, child: second),
                ],
              );
              return Column(children: [
                metricRow(
                  _royaltyMetric(context, 'Received', received.length.toString(), Icons.south_west_rounded),
                  _royaltyMetric(context, 'Payable', payable.length.toString(), Icons.north_east_rounded),
                ),
                const SizedBox(height: 8),
                metricRow(
                  _royaltyMetric(context, 'Paid out', paid.toStringAsFixed(2), Icons.check_circle_outline_rounded),
                  _royaltyMetric(context, 'Outstanding', pending.toStringAsFixed(2), Icons.pending_actions_rounded),
                ),
                const SizedBox(height: 8),
                metricRow(
                  _royaltyMetric(context, 'Total payable', totalPayable.toStringAsFixed(2), Icons.account_balance_outlined),
                  _royaltyMetric(context, 'Statements attached', received.where((r) => (r['statement_path']?.toString().isNotEmpty ?? false)).length.toString(), Icons.description_outlined),
                ),
                if (totals.isNotEmpty) const SizedBox(height: 8),
                for (var i = 0; i < currencyEntries.length; i += 2) ...[
                  const SizedBox(height: 8),
                  metricRow(
                    _royaltyMetric(context, currencyEntries[i].key,
                      currencyEntries[i].value.toStringAsFixed(2),
                      Icons.account_balance_wallet_outlined),
                    i + 1 < currencyEntries.length
                      ? _royaltyMetric(context, currencyEntries[i + 1].key,
                          currencyEntries[i + 1].value.toStringAsFixed(2),
                          Icons.account_balance_wallet_outlined)
                      : const SizedBox.shrink(),
                  ),
                ],
              ]);
            },
          ),
          const SizedBox(height: 18),
          const SizedBox(height: 10),
          Builder(builder: (context) {
            final currencies = royalties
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
              if (royaltyReportType == 'Payable' && kind != 'payable') return false;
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
                'received': 0, 'payable': 0, 'paid': 0, 'remaining': 0,
              });
              if (row['record_type'] == 'received') {
                summary['received'] = summary['received']! +
                    ((row['net_amount'] as num?)?.toDouble() ?? 0);
              } else {
                summary['payable'] = summary['payable']! +
                    ((row['payable_amount'] as num?)?.toDouble() ?? 0);
                summary['paid'] = summary['paid']! +
                    ((row['paid_amount'] as num?)?.toDouble() ?? 0);
                summary['remaining'] = summary['remaining']! +
                    ((row['remaining_amount'] as num?)?.toDouble() ?? 0);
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
                    isDense: true,
                  ),
                  items: options.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                  onChanged: onChanged,
                );
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: reportFilter('Record type', royaltyReportType,
                    const ['All', 'Received', 'Payable'],
                    (v) => setState(() => royaltyReportType = v ?? 'All'))),
                const SizedBox(width: 8),
                Expanded(child: reportFilter('Currency', royaltyReportCurrency,
                    ['All', ...currencies],
                    (v) => setState(() => royaltyReportCurrency = v ?? 'All'))),
              ]),
              const SizedBox(height: 8),
              reportFilter('Period', royaltyReportPeriod,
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
                  }),
              const SizedBox(height: 18),
              Text('Totals by currency', style: Theme.of(context).textTheme.titleMedium),
              if (reportTotals.isEmpty)
                const Card(child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('No royalty records match these filters.'),
                ))
              else
                ...reportTotals.entries.map((entry) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(entry.key, style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: 8),
                      Text('Royalty received: ${entry.value['received']!.toStringAsFixed(2)}'),
                      Text('Artist payable: ${entry.value['payable']!.toStringAsFixed(2)}'),
                      Text('Paid to artists: ${entry.value['paid']!.toStringAsFixed(2)}'),
                      Text('Outstanding: ${entry.value['remaining']!.toStringAsFixed(2)}',
                        style: Theme.of(context).textTheme.titleMedium),
                    ]),
                  ),
                )),
            ]);
          }),
          const SizedBox(height: 18),
          Text('Royalty Records', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => setState(() => royaltyRecordsTab = 'received'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                    decoration: BoxDecoration(
                      color: royaltyRecordsTab == 'received'
                          ? Theme.of(context).colorScheme.surface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      'Royalties Received',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: royaltyRecordsTab == 'received' ? FontWeight.w600 : FontWeight.w400,
                        color: royaltyRecordsTab == 'received'
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => setState(() => royaltyRecordsTab = 'paid'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                    decoration: BoxDecoration(
                      color: royaltyRecordsTab == 'paid'
                          ? Theme.of(context).colorScheme.surface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      'Royalties Paid',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: royaltyRecordsTab == 'paid' ? FontWeight.w600 : FontWeight.w400,
                        color: royaltyRecordsTab == 'paid'
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          if (royaltyRecordsTab == 'received') ...[
            if (received.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('No royalties received yet.')),
              )
            else
              ...received.map(royaltyRecordTile),
          ] else ...[
            FutureBuilder<List<Map<String, Object?>>>(
              future: royaltyService.allPayments(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Could not load paid royalties: ${snapshot.error}'));
                }
                if (!snapshot.hasData) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final payments = snapshot.data!;
                if (payments.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text('No royalties paid yet.')),
                  );
                }
                return Column(
                  children: payments.map((payment) {
                    final recipient = payment['recipient_name']?.toString() ?? 'Recipient';
                    final asset = payment['asset_name']?.toString() ?? 'Catalog asset';
                    final date = payment['payment_date']?.toString() ?? '—';
                    final amount = (payment['amount'] as num?)?.toDouble() ?? 0;
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.payments_outlined),
                        ),
                        title: Text(recipient, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '$asset • $date • Receipt: ${payment['receipt_number'] ?? '—'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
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
                        ]),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ]);
    }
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
