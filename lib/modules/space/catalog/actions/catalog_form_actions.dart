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

import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/space/catalog/screens/distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_state.dart';
import 'package:my_finance/modules/space/catalog/screens/artists_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/stores_platforms_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/releases_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/compositions_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/tracks_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/contributors_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalties_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/companies_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/labels_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/publishers_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/distributors_screen.dart';

extension CatalogFormActions on CatalogSectionState {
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
      case 'Label':
        return labelFormValues(existing);
      case 'Company':
        return companyFormValues(existing);
      case 'Publisher':
        return publisherFormValues(existing);
      case 'Distributor':
        return distributorFormValues(existing);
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
      case 'Label':
        await saveLabelEntry(kind, data, existing: existing);
        break;
      case 'Company':
        await saveCompanyEntry(kind, data, existing: existing);
        break;
      case 'Publisher':
        await savePublisherEntry(kind, data, existing: existing);
        break;
      case 'Distributor':
        await saveDistributorEntry(kind, data, existing: existing);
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
    await refreshRecords();
    if (mounted) showMessage('$kind ${existing == null ? 'added' : 'updated'} successfully.');
  }

Future<void> openForm(String kind, {Map<String,Object?>? existing, bool emptyEntry = false}) async {
    if (kind == 'Royalty') {
      await openRoyaltyForm(existing: existing);
      return;
    }
    final editing = existing != null;
    final formKind = kind;
    final initialValues = await formInitialValues(kind, existing);
    final territories = kind == 'Release'
        ? await RightsManagementService().territories()
        : <Map<String, Object?>>[];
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
                  title: '${editing ? 'Edit' : 'Add'} $kind',
                  onClose: () => Navigator.pop(sheet),
                  padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                  titleStyle: Theme.of(sheet).textTheme.titleLarge,
                ),
                const Divider(height: 1),
                Expanded(child: CatalogForms(
                  kind: formKind, artists: artists, labels: labels, companies: companies,
                  publishers: publishers, distributors: distributors, releases: releases,
                  platforms: platforms, territories: territories, audioFiles: audioFiles,
                  initialValues: initialValues, isEditing: editing,
                  onGenerateIsrc: service.nextReleaseTrackIsrc,
                  onCreateArtist: (name) async {
                    await service.createArtist(name);
                    final updated = await service.artists();
                    if (mounted) updateView(() => artists = updated);
                    return updated;
                  },
                  onCreateCompany: (name) async {
                    await industryPartnersService.createCompany(name);
                    final updated = await industryPartnersService.companies();
                    if (mounted) updateView(() => companies = updated);
                    return updated;
                  },
                  onCreatePublisher: (name) async {
                    await industryPartnersService.createPublisher(name);
                    final updated = await industryPartnersService.publishers();
                    if (mounted) updateView(() => publishers = updated);
                    return updated;
                  },
                  onSave: (values) async {
                    await saveEntry(kind, values, existing: existing);
                    if (mounted) Navigator.pop(sheet);
                  },
                )),
              ]);
      },
    );
  }

Future<void> openEmptyEntry(String kind) async {
    if (kind == 'Contributor') {
      await openContributorProfileEditor();
      return;
    }
    if (kind == 'Royalty') {
      await openRoyaltyForm();
      return;
    }
    await openForm(kind, emptyEntry: true);
  }

}
