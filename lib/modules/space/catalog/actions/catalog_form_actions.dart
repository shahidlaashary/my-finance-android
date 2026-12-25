import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_plus_sheet.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_forms.dart';
import 'package:my_finance/modules/space/catalog/widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_management_data.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';

import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/space/catalog/screens/distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/artists_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/stores_platforms_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/releases_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/compositions_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/tracks_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalties_screen.dart';

/// Shared form-option loading and save actions used by Catalog section screens.
extension CatalogFormActions on CatalogSectionState {
  Future<Map<String, List<Map<String, Object?>>>> loadCatalogFormOptions() async {
    final results = await Future.wait<Map<String, Object?>>([
      catalogManagementData.load(),
      industryPartnersData.load(),
    ]);
    final catalog = results[0];
    final partners = results[1];
    final territories = await RightsManagementService().territories();
    return {
      'artists': catalog['artists'] as List<Map<String, Object?>>,
      'contributors': catalog['contributors'] as List<Map<String, Object?>>,
      'platforms': catalog['platforms'] as List<Map<String, Object?>>,
      'audioFiles': catalog['audioFiles'] as List<Map<String, Object?>>,
      'territories': territories,
      'wallets': (catalog['wallets'] as List<Map<String, dynamic>>)
          .map((wallet) => Map<String, Object?>.from(wallet)).toList(),
      'labels': partners['labels'] as List<Map<String, Object?>>,
      'companies': partners['companies'] as List<Map<String, Object?>>,
      'publishers': partners['publishers'] as List<Map<String, Object?>>,
      'distributors': partners['distributors'] as List<Map<String, Object?>>,
    };
  }

  Future<List<Map<String, Object?>>> createCompanyReference(String name) async {
    await industryPartnersService.createCompany(name);
    final updated = await industryPartnersService.companies();
    if (mounted) updateView(() => companies = updated);
    WorkspaceDataNotifier.notifyChanged();
    return updated;
  }

  Future<List<Map<String, Object?>>> createPublisherReference(String name) async {
    await industryPartnersService.createPublisher(name);
    final updated = await industryPartnersService.publishers();
    if (mounted) updateView(() => publishers = updated);
    WorkspaceDataNotifier.notifyChanged();
    return updated;
  }

  Future<void> editRelease(Map<String, Object?> row) => openForm('Release', existing: row);
  Future<void> editNamedRecord(String kind, Map<String, Object?> row) => openForm(kind, existing: row);

  Future<Map<String, Object?>> formInitialValues(
    String kind,
    Map<String, Object?>? existing,
  ) async {
    switch (kind) {
      case 'Artist':
        return artistFormValues(existing);
      case 'Platform':
        return platformFormValues(existing);
      case 'Release':
        return releaseFormValues(existing);
      case 'Composition':
        return compositionFormValues(existing);
      default:
        throw StateError('Unsupported catalog form: $kind');
    }
  }

Future<void> saveEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    switch (kind) {
      case 'Artist':
        await saveArtistEntry(kind, data, existing: existing);
        break;
      case 'Platform':
        await savePlatformEntry(kind, data, existing: existing);
        break;
      case 'Release':
        await saveReleaseEntry(kind, data, existing: existing);
        break;
      case 'Composition':
        await saveCompositionEntry(kind, data, existing: existing);
        break;
      case 'Royalty':
        await saveRoyaltyEntry(kind, data, existing: existing);
        break;
      default:
        throw StateError('Unsupported catalog record type: $kind');
    }
    WorkspaceDataNotifier.notifyChanged();
    await refreshRecords();
    if (mounted) showMessage('$kind ${existing == null ? 'added' : 'updated'} successfully.');
  }

Future<void> openForm(String kind, {Map<String,Object?>? existing, bool emptyEntry = false, Map<String, Object?>? initialValuesOverride}) async {
    if (kind == 'Royalty') {
      await openRoyaltyForm(existing: existing);
      return;
    }
    final editing = existing != null;
    final formKind = kind;
    final displayKind = kind == 'Artist' ? 'Creator' : kind;
    final initialValues = <String, Object?>{...await formInitialValues(formKind, existing), ...?initialValuesOverride};
    final territories = formKind == 'Release'
        ? await RightsManagementService().territories()
        : <Map<String, Object?>>[];
    final formContributors = formKind == 'Release'
        ? await service.contributors()
        : contributors;
    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, backgroundColor: Colors.transparent,
      maxHeightFactor: emptyEntry ? .98 : .80,
      manageKeyboardInsets: !emptyEntry,
      builder: (sheet) {
        final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
        final height = MediaQuery.sizeOf(sheet).height;
        return Column(children: [
                AppFormSheetHeader(
                  title: '${editing ? 'Edit' : 'Add'} $displayKind',
                  onClose: () => Navigator.pop(sheet),
                  padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                  titleStyle: Theme.of(sheet).textTheme.titleLarge,
                ),
                Expanded(child: CatalogForms(
                  kind: formKind, artists: artists, contributors: formContributors, labels: labels, companies: companies,
                  publishers: publishers, distributors: distributors, releases: releases,
                  platforms: platforms, territories: territories, audioFiles: audioFiles,
                  initialValues: initialValues, isEditing: editing,
                  onCreateArtist: (name) async {
                    await service.createArtist(name);
                    final updated = await service.artists();
                    if (mounted) updateView(() => artists = updated);
                    WorkspaceDataNotifier.notifyChanged();
                    return updated;
                  },
                  onCreateCompany: createCompanyReference,
                  onCreatePublisher: createPublisherReference,
                  onRefreshOptions: loadCatalogFormOptions,
                  onSave: (values) async {
                    await saveEntry(formKind, values, existing: existing);
                    if (mounted) Navigator.pop(sheet);
                  },
                )),
              ]);
      },
    );
  }

Future<void> openEmptyEntry(String kind) async {
    if (kind == 'Royalty') {
      await openRoyaltyForm();
      return;
    }
    await openForm(kind == 'Creator' ? 'Artist' : kind, emptyEntry: true);
  }

}
