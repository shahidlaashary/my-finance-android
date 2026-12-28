import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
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
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_list.dart';
import 'package:my_finance/modules/space/catalog/actions/catalog_form_actions.dart';

extension PlatformCrud on CatalogSectionState {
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


extension StoresPlatformsRead on CatalogSectionState {
  Widget storesPlatformsPage() => catalogList(visibleRows(platforms, 'Stores / Platforms'), (row) => namedEntityListTile(row: row, kind: 'Platform', title: row['name'].toString(), subtitle: '${switch (row['platform_type']) { 'streaming' => appText(context, 'Streaming', 'Streaming'), 'download_store' => appText(context, 'Download Store', 'Download Store'), 'video_platform' => appText(context, 'Video Platform', 'Video Platform'), _ => appText(context, 'Platform', 'Platform') }} • ${row['is_active'] == 1 ? appText(context, 'Active', 'Active') : appText(context, 'Inactive', 'Inactive')}', icon: Icons.public_outlined, onTap: () {}, onEdit: () => openForm('Platform', existing: row)), appText(context, 'No stores / platforms yet', 'No stores / platforms yet'), appText(context, 'Manage streaming services, download stores and video platforms.', 'Manage streaming services, download stores and video platforms.'), Icons.public_outlined, tabName: 'Stores / Platforms', listLayout: true);
}

/// Dedicated entry page for Stores / Platforms records.

class StoresPlatformsScreen extends StatefulWidget implements SpaceSectionHost {
  const StoresPlatformsScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Stores / Platforms';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<StoresPlatformsScreen> createState() => _StoresPlatformsScreenState();
}
class _StoresPlatformsScreenState extends CatalogSectionState<StoresPlatformsScreen> {}
