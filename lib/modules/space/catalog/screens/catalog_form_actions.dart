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

extension CatalogFormActions on CatalogDataScreenState {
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
                    if (mounted) setState(() => artists = updated);
                    return updated;
                  },
                  onCreateCompany: (name) async {
                    await service.createCompany(name);
                    final updated = await service.companies();
                    if (mounted) setState(() => companies = updated);
                    return updated;
                  },
                  onCreatePublisher: (name) async {
                    await service.createPublisher(name);
                    final updated = await service.publishers();
                    if (mounted) setState(() => publishers = updated);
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
