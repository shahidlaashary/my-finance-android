part of 'catalog_data_screen.dart';

extension _CatalogFormActions on CatalogDataScreenState {
  Future<Map<String, Object?>> _formInitialValues(
    String kind,
    Map<String, Object?>? existing,
  ) async {
    switch (kind) {
      case 'Artist':
        return _artistFormValues(existing);
      case 'Platform':
        return _platformFormValues(existing);
      case 'Release':
        return _releaseFormValues(existing);
      case 'Composition':
        return _compositionFormValues(existing);
      case 'Label':
        return _labelFormValues(existing);
      case 'Company':
        return _companyFormValues(existing);
      case 'Publisher':
        return _publisherFormValues(existing);
      case 'Distributor':
        return _distributorFormValues(existing);
      default:
        return <String, Object?>{};
    }
  }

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
    final initialValues = await _formInitialValues(kind, existing);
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
