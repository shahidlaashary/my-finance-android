part of 'catalog_data_screen.dart';

extension _CatalogFormActions on CatalogDataScreenState {
Future<void> _saveEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    switch (kind) {
      case 'Artist':
        await _saveArtistEntry(kind, data, existing: existing);
        break;
      case 'Platform':
        await _savePlatformEntry(kind, data, existing: existing);
        break;
      case 'Label':
        await _saveLabelEntry(kind, data, existing: existing);
        break;
      case 'Company':
        await _saveCompanyEntry(kind, data, existing: existing);
        break;
      case 'Publisher':
        await _savePublisherEntry(kind, data, existing: existing);
        break;
      case 'Distributor':
        await _saveDistributorEntry(kind, data, existing: existing);
        break;
      case 'Release':
        await _saveReleaseEntry(kind, data, existing: existing);
        break;
      case 'Composition':
        await _saveCompositionEntry(kind, data, existing: existing);
        break;
      case 'Royalty':
        await _saveRoyaltyEntry(kind, data, existing: existing);
        break;
      default:
        throw StateError('Unsupported catalog record type: $kind');
    }
    await _refreshRecords();
    if (mounted) _showMessage('$kind ${existing == null ? 'added' : 'updated'} successfully.');
  }

Future<void> _openForm(String kind, {Map<String,Object?>? existing}) async {
    if (kind == 'Royalty') {
      await _openRoyaltyForm(existing: existing);
      return;
    }
    final editing = existing != null;
    final formKind = kind;
    final initialValues = <String, Object?>{
      'name': existing?[kind == 'Artist' ? 'display_name' : 'title'] ?? existing?['name'],
    'platformType': existing?['platform_type'] ?? 'streaming',
    'platformActive': existing?['is_active'] != 0,
      'legal': existing?['legal_name'], 'notes': existing?['notes'],
      'artistPhotoPath': existing?['photo_path'], 'city': existing?['city'],
      'spotifyProfile': existing?['spotify_profile'], 'youtubeChannel': existing?['youtube_channel'],
      'appleMusicProfile': existing?['apple_music_profile'], 'socialMediaLinks': existing?['social_media_links'],
      'website': existing?['website'], 'contact': existing?['contact'],
      'contactPerson': existing?['contact_person'], 'email': existing?['email'],
      'phone': existing?['phone'], 'address': existing?['address'],
      'country': existing?['country'], 'portalUrl': existing?['portal_url'],
      'releaseType': existing?['release_type'] ?? 'single',
      'date': existing?['release_date'], 'upc': existing?['upc'],
      'labelId': existing?['label_id'], 'companyId': existing?['company_id'],
       'distributorId': existing?['distributor_id'], 'artworkPath': existing?['artwork_path'],
      'releaseId': existing?['release_id'], 'mediaFileId': existing?['media_file_id'],
      'mainArtistId': existing?['main_artist_id'],
      'isrc': existing?['isrc'],
      'iswc': existing?['iswc'], 'publisher': existing?['publisher_name'],
      'compositionType': existing?['composition_type'] ?? 'original',
      'originalWorkTitle': existing?['original_work_title'],
      'originalComposer': existing?['original_composer'],
      'adaptationDetails': existing?['adaptation_details'],
      'arrangementDetails': existing?['arrangement_details'],
      'includedCompositions': existing?['included_compositions_json'] ?? '[]',
      'publisherId': existing?['publisher_id'],
      'labelCompanyId': existing?['company_id'],
      'assetType': existing?['asset_type'], 'assetId': existing?['asset_id'],
      'payee': existing?['payee_name'], 'periodStart': existing?['period_start'],
      'periodEnd': existing?['period_end'], 'gross': existing?['gross_amount']?.toString(),
      'deductions': existing?['deductions']?.toString() ?? '0',
      'currency': existing?['currency_code'], 'status': existing?['status'] ?? 'pending',
      'paidAt': existing?['paid_at'], 'reference': existing?['reference'],
    };
    if (editing && kind == 'Platform') {
      initialValues['platformTerritoryIds'] =
          await _service.platformTerritoryIds(existing['id'].toString());
    } else if (editing && kind == 'Release') {
      initialValues['tracks'] = await _service.releaseTracks(existing['id'].toString());
      initialValues['platformIds'] = await _service.releasePlatformIds(existing['id'].toString());
      initialValues['releasePlatformTerritories'] =
          await _service.releasePlatformTerritories(existing['id'].toString());
    } else if (editing && kind == 'Composition') {
      final creditRows = await _compositionService.creditsForComposition(existing['id'].toString());
      final grouped = <String, List<String>>{};
      for (final row in creditRows) {
        grouped.putIfAbsent(row['credit_role'].toString(), () => <String>[])
          .add(row['artist_id'].toString());
      }
      initialValues['credits'] = grouped;
    }
    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, backgroundColor: Colors.transparent,
      manageKeyboardInsets: true,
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
                  kind: formKind, artists: _artists, labels: _labels, companies: _companies,
                  publishers: _publishers, distributors: _distributors, releases: _releases,
                  platforms: _platforms, territories: _territories, audioFiles: _audioFiles,
                  initialValues: initialValues, isEditing: editing,
                  onGenerateIsrc: _service.nextReleaseTrackIsrc,
                  onCreateArtist: (name) async {
                    await _service.createArtist(name);
                    final updated = await _service.artists();
                    if (mounted) _setState(() => _artists = updated);
                    return updated;
                  },
                  onCreateCompany: (name) async {
                    await _service.createCompany(name);
                    final updated = await _service.companies();
                    if (mounted) _setState(() => _companies = updated);
                    return updated;
                  },
                  onCreatePublisher: (name) async {
                    await _service.createPublisher(name);
                    final updated = await _service.publishers();
                    if (mounted) _setState(() => _publishers = updated);
                    return updated;
                  },
                  onSave: (values) async {
                    await _saveEntry(kind, values, existing: existing);
                    if (mounted) Navigator.pop(sheet);
                  },
                )),
              ]);
      },
    );
  }

Future<void> _openRoyaltyForm({Map<String, Object?>? existing}) async {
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
                  artists: _artists, labels: _labels, publishers: _publishers,
                  distributors: _distributors, releases: _releases, releaseTracks: _releaseTracks,
                  wallets: _wallets, rightsHolders: _rightsHolders,
                  ownerships: _ownerships,
                  receivedRecords: _royalties.where((r) => r['record_type'] == 'received').toList(),
                  initialValues: existing ?? const {}, isEditing: editing,
                  onSave: (values) async {
                    await _saveEntry('Royalty', values, existing: existing);
                    if (sheet.mounted) Navigator.pop(sheet);
                  },
                )),
              ]);
      },
    );
  }

Future<void> _openEmptyEntry(String kind) async {
    if (kind == 'Contributor') { await _openContributorProfileEditor(); return; }
    if (kind == 'Royalty') { await _openRoyaltyForm(); return; }
    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      maxHeightFactor: .98, manageKeyboardInsets: false,
      builder: (sheet) {
        final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
        final height = MediaQuery.sizeOf(sheet).height;
        return Column(
                children: [
                  AppFormSheetHeader(
                    title: 'Add $kind',
                    onClose: () => Navigator.pop(sheet),
                    padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                    titleStyle: Theme.of(sheet).textTheme.titleLarge,
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: CatalogForms(
                      kind: kind,
                      artists: _artists,
                      labels: _labels,
                      companies: _companies,
                      publishers: _publishers,
                      distributors: _distributors,
                      releases: _releases,
                      platforms: _platforms,
                      territories: _territories,
                      audioFiles: _audioFiles,
                      onGenerateIsrc: _service.nextReleaseTrackIsrc,
                      onCreateArtist: (name) async {
                    await _service.createArtist(name);
                    final updated = await _service.artists();
                    if (mounted) _setState(() => _artists = updated);
                    return updated;
                  },
                  onCreateCompany: (name) async {
                    await _service.createCompany(name);
                    final updated = await _service.companies();
                    if (mounted) _setState(() => _companies = updated);
                    return updated;
                  },
                      onSave: (values) async {
                        await _saveEntry(kind, values);
                        if (mounted && sheet.mounted) Navigator.pop(sheet);
                      },
                    ),
                  ),
                ],
              );
      },
    );
  }
}
