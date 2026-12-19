import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
import '../services/industry_partners_data.dart';
import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'catalog_screen.dart';
import 'catalog_list.dart';
import 'partners_screen.dart';
import 'catalog_form_actions.dart';
import 'artists_screen.dart';
import 'stores_platforms_screen.dart';
import 'releases_screen.dart';
import 'compositions_screen.dart';
import 'tracks_screen.dart';
import 'contributors_screen.dart';
import 'royalties_screen.dart';
import 'labels_screen.dart';
import 'companies_screen.dart';
import 'publishers_screen.dart';
import 'distributors_screen.dart';
import 'catalog_data_screen.dart';

extension RoyaltyCrud on CatalogDataScreenState {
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
              'rightsHolderId': data['rights_holder_id']?.toString(),
              'rightsHolderName': data['rights_holder_name']?.toString() ?? '',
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
                rightsHolderId: args['rightsHolderId'] as String?,
                rightsHolderName: args['rightsHolderName'] as String,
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
                rightsHolderId: args['rightsHolderId'] as String?,
                rightsHolderName: args['rightsHolderName'] as String,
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

extension RoyaltyFormActions on CatalogDataScreenState {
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
                  const Divider(height: 1),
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

extension RoyaltyEditActions on CatalogDataScreenState {
  Future<void> editRoyalty(Map<String, Object?> row) => openForm('Royalty', existing: row);
  Future<void> deleteRoyaltyRecord(Map<String, Object?> row) async {
    await royaltyService.deleteRecord(row);
  }
}

extension RoyaltyPaymentActions on CatalogDataScreenState {
Future<void> recordRoyaltyPayment(Map<String, Object?> record) async {
    final amountController = TextEditingController();
    final dateController = TextEditingController(text: DateTime.now().toIso8601String().split('T').first);
    final formKey = GlobalKey<FormState>();
    bool showValidationErrors = false;
    final remainingAmount = (record['remaining_amount'] as num?)?.toDouble() ?? 0;
    final currency = record['currency_code']?.toString().toUpperCase() ?? '';
    final wallets = wallets.where((wallet) =>
      (wallet['currency'] ?? 'PKR').toString().toUpperCase() == currency).toList();
    int? walletId = wallets.isEmpty ? null : (wallets.first['id'] as num).toInt();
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
                items: wallets.map((wallet) => DropdownMenuItem<int>(
                  value: (wallet['id'] as num).toInt(),
                  child: Text(wallet['name']?.toString() ?? 'Wallet'),
                )).toList(),
                onChanged: (value) => setDialogState(() => walletId = value),
                validator: (value) => value == null ? 'Select a payment wallet.' : null,
              ),
              if (wallets.isEmpty)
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
        );
        await loadRecords();
        if (mounted) {
          Navigator.of(context).pop();
          showMessage('Royalty payout recorded successfully.');
        }
      } catch (error) {
        if (mounted) showMessage('Could not record payout: $error');
      }
    }
    amountController.dispose();
    dateController.dispose();
  }
}


extension RoyaltiesRead on CatalogDataScreenState {
  Widget royaltiesPage() => catalogList(visibleRows(royalties, 'Royalties'), (royalty) => namedEntityListTile(row: royalty, kind: 'Royalty', title: ((royalty['type'] == 'publisher' ? royalty['publisher'] : royalty['distributor']) ?? royalty['rights_holder_name'] ?? royalty['payee_name'] ?? 'Royalty').toString(), subtitle: royalty['record_type'] == 'received' ? 'Received • ${royalty['currency_code']} ${royalty['net_amount']} • ${royalty['received_date']}' : '${royalty['asset_name']} • ${royalty['currency_code']} ${royalty['remaining_amount']} remaining • ${royalty['status']}', icon: Icons.payments_outlined, onTap: () => editRoyalty(royalty), onEdit: () => editRoyalty(royalty)), 'No royalty records yet', 'Record royalty periods, gross earnings, deductions and payments.', Icons.payments_outlined, tabName: 'Royalties', listLayout: true);
}

class RoyaltiesScreen extends StatelessWidget {
  const RoyaltiesScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Royalties',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
