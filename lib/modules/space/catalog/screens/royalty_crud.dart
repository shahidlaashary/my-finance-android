part of 'catalog_data_screen.dart';

extension _RoyaltyCrud on CatalogDataScreenState {
  Future<void> _saveRoyaltyEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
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
              await _royaltyService.updateReceived(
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
              await _royaltyService.createReceived(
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
              await _royaltyService.updatePayable(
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
              await _royaltyService.createPayable(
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

extension _RoyaltyEditActions on CatalogDataScreenState {
  Future<void> _editRoyalty(Map<String, Object?> row) => _openForm('Royalty', existing: row);
  Future<void> _deleteRoyaltyRecord(Map<String, Object?> row) async {
    await _royaltyService.deleteRecord(row);
  }
}
