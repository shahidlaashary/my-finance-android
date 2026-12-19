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

extension PlatformCrud on CatalogDataScreenState {
  Future<Map<String, Object?>> platformFormValues(
    Map<String, Object?>? existing,
  ) async => {
    'name': existing?['name'],
    'platformType': existing?['platform_type'] ?? 'streaming',
    'platformActive': existing?['is_active'] != 0,
    'website': existing?['website'],
    'portalUrl': existing?['portal_url'],
    'notes': existing?['notes'],
    if (existing != null)
      'platformTerritoryIds':
          await service.platformTerritoryIds(existing['id'].toString()),
  };

  Future<void> savePlatformEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    await service.savePlatform(
            id: editing ? existing['id'].toString() : null,
            name: name,
            type: data['platformType']?.toString() ?? 'streaming',
            website: (data['website'] as String? ?? '').trim(),
            active: data['platformActive'] == true,
            territoryIds: (data['platformTerritoryIds'] as List?)
                ?.map((value) => value.toString()).toList() ?? const [],
          );
  }
  Future<void> deletePlatformRecord(Map<String, Object?> row) async {
    await service.deletePlatform(row['id'].toString());
  }
}


extension StoresPlatformsRead on CatalogDataScreenState {
  Widget storesPlatformsPage() => catalogList(visibleRows(platforms, 'Stores / Platforms'), (row) => namedEntityListTile(row: row, kind: 'Platform', title: row['name'].toString(), subtitle: '${switch (row['platform_type']) { 'streaming' => 'Streaming', 'download_store' => 'Download Store', 'video_platform' => 'Video Platform', _ => 'Platform' }} • ${row['is_active'] == 1 ? 'Active' : 'Inactive'}', icon: Icons.public_outlined, onTap: () {}, onEdit: () => openForm('Platform', existing: row)), 'No stores / platforms yet', 'Manage streaming services, download stores and video platforms.', Icons.public_outlined, tabName: 'Stores / Platforms', listLayout: true);
}

/// Dedicated entry page for Stores / Platforms records.

class StoresPlatformsScreen extends StatelessWidget {
  const StoresPlatformsScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Stores / Platforms',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
