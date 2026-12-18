part of 'catalog_data_screen.dart';

extension _CatalogPages on CatalogDataScreenState {
  Widget? _catalogPage(String page) {
    return switch (page) {
      'Artists' => _catalogueList(
        _visibleRows(_artists, 'Artists'),
        (artist) => _artistListTile(artist),
        'No artists yet',
        'Add artists once and reuse them in composition credits.',
        Icons.people_outline,
        tabName: 'Artists',
        listLayout: true,
      ),
      'Stores / Platforms' => _catalogueList(
        _visibleRows(_platforms, 'Stores / Platforms'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Platform', title: row['name'].toString(),
          subtitle: '${switch (row['platform_type']) {
            'streaming' => 'Streaming',
            'download_store' => 'Download Store',
            'video_platform' => 'Video Platform',
            _ => 'Platform',
          }} • ${row['is_active'] == 1 ? 'Active' : 'Inactive'}',
          icon: Icons.public_outlined,
          onTap: () {},
          onEdit: () => _openForm('Platform', existing: row),
        ),
        'No stores / platforms yet',
        'Manage streaming services, download stores and video platforms.',
        Icons.public_outlined, tabName: 'Stores / Platforms', listLayout: true,
      ),
      'Releases' => _catalogueList(
        _visibleRows(_releases, 'Releases'),
        (release) => _namedEntityListTile(
          row: release,
          kind: 'Release',
          title: release['title'].toString(),
          subtitle: '${release['release_type']} • ${release['track_count']} tracks • UPC: ${release['upc']?.toString() ?? 'Not assigned'}',
          icon: Icons.album_outlined,
          onTap: () => _showRelease(release),
          onEdit: () => _editRelease(release),
        ),
        'No releases yet',
        'Add a Single, EP or Album to start your music catalogue.',
        Icons.album_outlined,
        tabName: 'Releases',
        listLayout: true,
      ),
      'Tracks' => _catalogueList(
        _visibleRows(_releaseTracks, 'Tracks'),
        (track) {
          final matchingReleases = _releases.where((row) => row['id']?.toString() == track['release_id']?.toString()).toList();
          final release = matchingReleases.isEmpty ? null : matchingReleases.first;
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              dense: true,
              leading: const CircleAvatar(child: Icon(Icons.audiotrack_outlined)),
              title: Text(track['title']?.toString() ?? 'Untitled track'),
              subtitle: Text('${track['release_title'] ?? 'Release'} • ISRC: ${track['isrc'] ?? 'Not assigned'}'),
              trailing: const Icon(Icons.edit_outlined, size: 19),
              onTap: release == null ? null : () => _openTrackForm(release, existing: track),
            ),
          );
        },
        'No tracks yet',
        'Manage each track independently, including its ISRC, audio file and credits.',
        Icons.audiotrack_outlined,
        tabName: 'Tracks',
        listLayout: true,
      ),
      'Contributors' => _catalogueList(
        _visibleRows(_contributors, 'Contributors'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Contributor',
          title: row['display_name']?.toString() ?? '',
          subtitle: (row['contributor_roles']?.toString() ?? '').isEmpty ? 'No roles assigned' : row['contributor_roles'].toString(),
          icon: Icons.groups_outlined,
          onTap: () => _openContributorProfileEditor(existing: row),
          onEdit: () => _openContributorProfileEditor(existing: row),
          onDelete: () => _deleteContributor(row),
        ),
        'No contributors yet',
        'Add contributor profiles, then assign their professional roles.',
        Icons.groups_outlined,
        tabName: 'Contributors',
        listLayout: true,
      ),
      'Compositions' => _catalogueList(
        _visibleRows(_compositions, 'Compositions'),
        (composition) => _namedEntityListTile(
          row: composition,
          kind: 'Composition',
          title: composition['title'].toString(),
          subtitle: 'ISWC: ${composition['iswc'] ?? 'Not assigned'} • Publisher: ${composition['publisher_name'] ?? '—'}',
          icon: Icons.library_music_outlined,
          onTap: () => _showComposition(composition),
          onEdit: () => _openForm('Composition', existing: composition),
        ),
        'No compositions yet',
        'Register compositions, composers, lyricists, ISWC and publishing details.',
        Icons.library_music_outlined,
        tabName: 'Compositions',
        listLayout: true,
      ),
      'Royalties' => _catalogueList(
        _visibleRows(_royalties, 'Royalties'),
        (royalty) => _namedEntityListTile(
          row: royalty,
          kind: 'Royalty',
          title: ((royalty['type'] == 'publisher' ? royalty['publisher'] : royalty['distributor']) ?? royalty['rights_holder_name'] ?? royalty['payee_name'] ?? 'Royalty').toString(),
          subtitle: royalty['record_type'] == 'received'
              ? 'Received • ${royalty['currency_code']} ${royalty['net_amount']} • ${royalty['received_date']}'
              : '${royalty['asset_name']} • ${royalty['currency_code']} ${royalty['remaining_amount']} remaining • ${royalty['status']}',
          icon: Icons.payments_outlined,
          onTap: () => _editRoyalty(royalty),
          onEdit: () => _editRoyalty(royalty),
        ),
        'No royalty records yet',
        'Record royalty periods, gross earnings, deductions and payments.',
        Icons.payments_outlined,
        tabName: 'Royalties',
        listLayout: true,
      ),
      _ => null,
    };
  }
}


/// Record page owned by the Catalog card.
class CatalogRecordsScreen extends StatelessWidget {
  const CatalogRecordsScreen({
    super.key,
    required this.host,
    required this.pageName,
  });

  final CatalogDataScreenState host;
  final String pageName;

  static const pageNames = <String>{
    'Artists', 'Stores / Platforms', 'Releases', 'Tracks',
    'Contributors', 'Compositions', 'Royalties',
  };

  @override
  Widget build(BuildContext context) =>
      host._catalogPage(pageName) ?? const SizedBox.shrink();
}


extension _CatalogDetails on CatalogDataScreenState {
Future<void> _showLinkedReleases(String name, List<Map<String,Object?>> releases, VoidCallback onEdit) async {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, showDragHandle: true,
      builder: (sheet) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .72,
        child: Column(children: [
          ListTile(title: Text(name, style: Theme.of(sheet).textTheme.titleLarge),
            trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () { Navigator.pop(sheet); onEdit(); })),
          const Divider(height: 1),
          Expanded(child: releases.isEmpty
            ? const Center(child: Text('No linked releases yet'))
            : ListView.builder(itemCount: releases.length, itemBuilder: (_, i) {
                final release = releases[i];
                return ListTile(
                  leading: CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .16), child: Text(release['release_number'].toString(), style: TextStyle(color: Theme.of(context).colorScheme.primary))),
                  title: Text(release['title'].toString()),
                  subtitle: Text('${release['release_type']} • ${release['track_count']} tracks'),
                  onTap: () { Navigator.pop(sheet); _showRelease(release); },
                );
              })),
        ]),
      )),
    );
  }

Future<void> _showArtist(Map<String,Object?> artist) async {
    final details = <(String, String)>[
      ('Legal / Stage Name', 'legal_name'),
      ('Phone Number', 'phone'),
      ('Email', 'email'),
      ('Address', 'address'),
      ('City', 'city'),
      ('Country', 'country'),
      ('Spotify Profile', 'spotify_profile'),
      ('YouTube Channel', 'youtube_channel'),
      ('Apple Music Profile', 'apple_music_profile'),
      ('Social Media Links', 'social_media_links'),
      ('Notes / Biography', 'notes'),
    ].where((field) => (artist[field.$2]?.toString().trim() ?? '').isNotEmpty)
      .toList(growable: false);
    final photoPath = artist['photo_path']?.toString();
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, showDragHandle: true,
      builder: (sheet) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .82,
        child: Column(children: [
          ListTile(
            leading: CircleAvatar(
              radius: 26,
              backgroundImage: photoPath == null || photoPath.isEmpty ? null : FileImage(File(photoPath)),
              child: photoPath == null || photoPath.isEmpty ? const Icon(Icons.person_outline) : null,
            ),
            title: Text(artist['display_name'].toString(), style: Theme.of(sheet).textTheme.titleLarge),
            trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () {
              Navigator.pop(sheet);
              _editNamedRecord('Artist', artist);
            }),
          ),
          const Divider(height: 1),
          Expanded(child: ListView(children: [
            if (details.isEmpty)
              const Padding(padding: EdgeInsets.all(18), child: Text('No additional artist details'))
            else ...[
              const Padding(padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Text('Artist Details', style: TextStyle(fontWeight: FontWeight.w700))),
              ...details.map((field) => ListTile(
                dense: true, title: Text(field.$1),
                subtitle: Text(artist[field.$2].toString()),
              )),
            ],
          ])),
        ]),
      )),
    );
  }

Future<void> _showComposition(Map<String, Object?> composition) async {
    final credits = await _compositionService.creditsForComposition(
      composition['id'].toString(),
    );
    if (!mounted) return;

    final details = <(String, String)>[
      ('Composition Type', composition['composition_type']?.toString() ?? ''),
      ('ISWC', composition['iswc']?.toString() ?? ''),
      ('Publisher', composition['publisher_name']?.toString() ?? ''),
      ('Original Work Title', composition['original_work_title']?.toString() ?? ''),
      ('Original Composer', composition['original_composer']?.toString() ?? ''),
      ('Adaptation Details', composition['adaptation_details']?.toString() ?? ''),
      ('Arrangement Details', composition['arrangement_details']?.toString() ?? ''),
      ('Notes', composition['notes']?.toString() ?? ''),
    ];

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.of(sheetContext).size.height * .78,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text(
              composition['title']?.toString() ?? 'Composition',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            ...details.where((field) => field.$2.trim().isNotEmpty).map((field) =>
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      field.$1,
                      style: Theme.of(sheetContext).textTheme.labelMedium?.copyWith(
                        color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    SelectableText(
                      field.$2,
                      style: Theme.of(sheetContext).textTheme.bodyLarge,
                    ),
                  ],
                ),
              ),
            ),
            if (credits.isNotEmpty) ...[
              const Divider(height: 24),
              Text('Credits', style: Theme.of(sheetContext).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...credits.map((credit) => ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.person_outline),
                title: Text(credit['display_name']?.toString() ?? 'Artist'),
                subtitle: Text(credit['credit_role']?.toString() ?? 'Credit'),
              )),
            ],
          ],
        ),
      ),
    );
  }

Future<void> _showRelease(Map<String, Object?> release) async {
    final id = release['id'].toString();
    final releaseType = release['release_type']?.toString() ?? '';
    final displayReleaseType = releaseType.isEmpty
        ? releaseType
        : '${releaseType[0].toUpperCase()}${releaseType.substring(1)}';
    final tracks = await _service.releaseTracks(id);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .78,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              if ((release['artwork_path']?.toString() ?? '').isNotEmpty)
                ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(release['artwork_path'].toString()), height: 220, width: double.infinity, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
              const SizedBox(height: 10),
              Text(release['title'].toString(), style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text('$displayReleaseType • Release No. ${release['release_number']}'),
              if ((release['upc']?.toString() ?? '').isNotEmpty) Text('UPC/EAN: ${release['upc']}'),
              Text('Label: ${release['label_name'] ?? '—'}'),
              Text('Company: ${release['company_name'] ?? '—'}'),
              Text('Distributor: ${release['distributor_name'] ?? '—'}'),
              const SizedBox(height: 12),
              Text('Tracks', style: Theme.of(sheetContext).textTheme.titleMedium),
              ...tracks.map((track) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.music_note_outlined),
                    title: Text(track['title'].toString()),
                    subtitle: Text('ISRC: ${track['isrc'] ?? 'Not assigned'}'),
                  ),
                ]),
              )),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

Future<void> _recordRoyaltyPayment(Map<String, Object?> record) async {
    final amountController = TextEditingController();
    final dateController = TextEditingController(text: DateTime.now().toIso8601String().split('T').first);
    final formKey = GlobalKey<FormState>();
    bool showValidationErrors = false;
    final remainingAmount = (record['remaining_amount'] as num?)?.toDouble() ?? 0;
    final currency = record['currency_code']?.toString().toUpperCase() ?? '';
    final wallets = _wallets.where((wallet) =>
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
        await _royaltyService.addPayment(
          payableId: record['id'].toString(),
          amount: double.parse(amountController.text.trim()),
          paymentDate: dateController.text.trim(),
          walletId: walletId!,
        );
        await _loadRecords();
        if (mounted) {
          Navigator.of(context).pop();
          _showMessage('Royalty payout recorded successfully.');
        }
      } catch (error) {
        if (mounted) _showMessage('Could not record payout: $error');
      }
    }
    amountController.dispose();
    dateController.dispose();
  }
}


extension _CatalogSaveActions on CatalogDataScreenState {
Future<void> _saveEntry(
    String kind, Map<String, Object?> data, {Map<String, Object?>? existing}
  ) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    if (kind == 'Artist') {
      final selectedPhoto = data['artistPhotoPath']?.toString();
      final oldPhoto = existing?['photo_path']?.toString();
      String? photoPath = oldPhoto;
      if (data['clearArtistPhoto'] == true) {
        photoPath = null;
      } else if (selectedPhoto != null && selectedPhoto.isNotEmpty && selectedPhoto != oldPhoto) {
        final directory = await MySpaceService.instance.filesDirectory;
        final photoDirectory = Directory(p.join(directory.path, 'artist_profiles'));
        await photoDirectory.create(recursive: true);
        final extension = p.extension(selectedPhoto).toLowerCase();
        final target = p.join(photoDirectory.path,
          'artist_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}');
        photoPath = (await File(selectedPhoto).copy(target)).path;
      }
      final legal = (data['legal'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final address = (data['address'] as String? ?? '').trim();
      final city = (data['city'] as String? ?? '').trim();
      final country = (data['country'] as String? ?? '').trim();
      final spotify = (data['spotifyProfile'] as String? ?? '').trim();
      final youtube = (data['youtubeChannel'] as String? ?? '').trim();
      final appleMusic = (data['appleMusicProfile'] as String? ?? '').trim();
      final socialLinks = (data['socialMediaLinks'] as String? ?? '').trim();
      final optional = (String value) => value.isEmpty ? null : value;
      if (editing) {
        await _service.updateArtist(existing['id'].toString(), name,
          legalName: optional(legal), photoPath: photoPath, phone: optional(phone),
          email: optional(email), address: optional(address), city: optional(city),
          country: optional(country), spotifyProfile: optional(spotify),
          youtubeChannel: optional(youtube), appleMusicProfile: optional(appleMusic),
          socialMediaLinks: optional(socialLinks), notes: notes);
      } else {
        await _service.createArtist(name,
          legalName: optional(legal), photoPath: photoPath, phone: optional(phone),
          email: optional(email), address: optional(address), city: optional(city),
          country: optional(country), spotifyProfile: optional(spotify),
          youtubeChannel: optional(youtube), appleMusicProfile: optional(appleMusic),
          socialMediaLinks: optional(socialLinks), notes: notes);
      }
      if (data['clearArtistPhoto'] == true && oldPhoto != null && oldPhoto.isNotEmpty) {
        final photoDirectory = p.join((await MySpaceService.instance.filesDirectory).path, 'artist_profiles');
        if (p.isWithin(photoDirectory, oldPhoto)) {
          final oldFile = File(oldPhoto);
          if (await oldFile.exists()) await oldFile.delete();
        }
      }
    } else if (kind == 'Platform') {
      await _service.savePlatform(
        id: editing ? existing['id'].toString() : null,
        name: name,
        type: data['platformType']?.toString() ?? 'streaming',
        website: (data['website'] as String? ?? '').trim(),
        active: data['platformActive'] == true,
        territoryIds: (data['platformTerritoryIds'] as List?)
            ?.map((value) => value.toString()).toList() ?? const [],
      );
    } else if (kind == 'Label' || kind == 'Publisher' || kind == 'Distributor' || kind == 'Company') {
      await _saveIndustryPartnerEntry(kind, data, existing: existing);
    } else if (kind == 'Release') {
      String? artworkPath;
      final selectedArtwork = data['artworkPath'] as String?;
      final oldArtwork = existing?['artwork_path']?.toString();
      final artworkChanged = selectedArtwork != null && selectedArtwork != oldArtwork;
      if (artworkChanged) {
        final directory = await getApplicationDocumentsDirectory();
        final artworkDirectory = Directory(p.join(directory.path, 'studio', 'release_artwork'));
        await artworkDirectory.create(recursive: true);
        final extension = p.extension(selectedArtwork).toLowerCase();
        final target = p.join(artworkDirectory.path, 'release_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}');
        artworkPath = (await File(selectedArtwork).copy(target)).path;
      }
      final date = data['date'] as String;
      final upc = data['upc'] as String;
      final releaseType = data['releaseType'] as String;
      final labelId = data['labelId'] as String?;
      final companyId = data['companyId'] as String?;
      final distributorId = data['distributorId'] as String?;
      final trackValues = (data['tracks'] as List<Map<String, Object?>>? ?? const <Map<String, Object?>>[])
          .map((track) => Map<String, Object?>.of(track)).toList();
      final platformTerritoryConfig = <String, Map<String, Object?>>{};
      final rawPlatformTerritories = data['releasePlatformTerritories'];
      if (rawPlatformTerritories is Map) {
        for (final entry in rawPlatformTerritories.entries) {
          if (entry.value is Map) {
            platformTerritoryConfig[entry.key.toString()] =
                Map<String, Object?>.from(entry.value as Map);
          }
        }
      }
      if (editing) {
        await _service.updateRelease(id: existing!['id'].toString(), title: name,
          releaseType: releaseType, releaseDate: date.isEmpty ? null : date,
          upc: upc.isEmpty ? null : upc, labelId: labelId, companyId: companyId,
          distributorId: distributorId, notes: notes, artworkPath: artworkPath,
          mainArtistId: data['mainArtistId']?.toString(),
          clearArtwork: data['clearArtwork'] == true);
        await _service.replaceReleaseTracks(existing['id'].toString(),
          trackValues);
        await _service.replaceReleasePlatforms(existing['id'].toString(),
          (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
          distribution: platformTerritoryConfig);
      } else {
        final releaseId = await _service.createRelease(title: name, releaseType: releaseType,
          releaseDate: date.isEmpty ? null : date, upc: upc.isEmpty ? null : upc,
          labelId: labelId, companyId: companyId, distributorId: distributorId, notes: notes,
          artworkPath: artworkPath, mainArtistId: data['mainArtistId']?.toString());
        await _service.replaceReleaseTracks(releaseId,
          trackValues);
        await _service.replaceReleasePlatforms(releaseId,
          (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
          distribution: platformTerritoryConfig);
      }
    } else if (kind == 'Composition') {
      final iswc = (data['iswc'] as String? ?? '').trim();
      final publisher = (data['publisher'] as String? ?? '').trim();
      final publisherId = data['publisherId']?.toString();
      final credits = data['credits'] as Map<String, List<String>>? ?? <String, List<String>>{};
      final compositionType = data['compositionType']?.toString() ?? 'original';
      final originalWorkTitle = data['originalWorkTitle']?.toString();
      final originalComposer = data['originalComposer']?.toString();
      final adaptationDetails = data['adaptationDetails']?.toString();
      final arrangementDetails = data['arrangementDetails']?.toString();
      final includedCompositionsJson = data['includedCompositions']?.toString() ?? '[]';
      if (editing) {
        await _compositionService.updateComposition(
          id: existing['id'].toString(), title: name,
          iswc: iswc.isEmpty ? null : iswc,
          publisherName: publisher.isEmpty ? null : publisher,
          publisherId: publisherId,
          notes: notes,
          compositionType: compositionType,
          originalWorkTitle: originalWorkTitle,
          originalComposer: originalComposer,
          adaptationDetails: adaptationDetails,
          arrangementDetails: arrangementDetails,
          includedCompositionsJson: includedCompositionsJson,
          credits: credits,
        );
      } else {
        await _compositionService.createComposition(
          title: name, iswc: iswc.isEmpty ? null : iswc,
          publisherName: publisher.isEmpty ? null : publisher,
          publisherId: publisherId,
          notes: notes,
          compositionType: compositionType,
          originalWorkTitle: originalWorkTitle,
          originalComposer: originalComposer,
          adaptationDetails: adaptationDetails,
          arrangementDetails: arrangementDetails,
          includedCompositionsJson: includedCompositionsJson,
          credits: credits,
        );
      }
    } else if (kind == 'Royalty') {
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
    await _refreshRecords();
    if (mounted) _showMessage('$kind ${editing ? 'updated' : 'added'} successfully.');
  }
}


extension _CatalogTrackActions on CatalogDataScreenState {
Future<void> _addTrackFromTracksScreen() async {
    if (_releases.isEmpty) {
      _showMessage('Add a Release before adding a Track.');
      return;
    }
    final releaseId = await _chooseOne('Select Release', _releases, 'id', 'title');
    if (releaseId == null || releaseId.isEmpty || !mounted) return;
    final matching = _releases.where((row) => row['id']?.toString() == releaseId);
    if (matching.isEmpty) return;
    await _openTrackForm(matching.first);
  }

Future<void> _openTrackForm(
    Map<String, Object?> release, {
    Map<String, Object?>? existing,
  }) async {
    final editing = existing != null;
    final titleController = TextEditingController(
      text: existing?['title']?.toString() ?? '',
    );
    final isrcController = TextEditingController(
      text: existing?['isrc']?.toString() ?? '',
    );
    final notesController = TextEditingController(
      text: existing?['notes']?.toString() ?? '',
    );
    String? mediaFileId = existing?['media_file_id']?.toString();
    String? composerArtistId = existing?['composer_artist_id']?.toString();
    String? lyricistArtistId = existing?['lyricist_artist_id']?.toString();
    String? featureArtistId = existing?['feature_artist_id']?.toString();
    String? compilationArtistId = existing?['artist_id']?.toString();
    var artistSource = existing?['artist_source']?.toString() == 'other'
        ? 'other'
        : 'release';
    var aiGenerated = (existing?['ai_generated'] as num?)?.toInt() == 1;
    var saving = false;
    final formKey = GlobalKey<FormState>();

    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      maxHeightFactor: .98,
      manageKeyboardInsets: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheetState) => Column(
          children: [
            AppFormSheetHeader(
              title: editing ? 'Edit Track' : 'Add Track',
              onClose: () => Navigator.pop(sheet),
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
              titleStyle: Theme.of(sheet).textTheme.titleLarge,
            ),
            const Divider(height: 1),
            Expanded(
              child: Form(
                key: formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  children: [
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Release',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      child: Text(release['title']?.toString() ?? 'Release'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: titleController,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Track title',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) => (value?.trim().isEmpty ?? true)
                          ? 'Track title is required.'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: isrcController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: 'ISRC',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: 'Generate ISRC',
                          icon: const Icon(Icons.auto_awesome),
                          onPressed: () async {
                            try {
                              final code = await _service.nextReleaseTrackIsrc();
                              if (sheet.mounted) {
                                setSheetState(() => isrcController.text = code);
                              }
                            } catch (error) {
                              if (sheet.mounted) {
                                _showMessage('Could not generate ISRC: $error');
                              }
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: mediaFileId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Audio File',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('No audio linked'),
                        ),
                        ..._audioFiles.map((file) => DropdownMenuItem<String?>(
                          value: file['id']?.toString(),
                          child: Text(
                            file['original_name']?.toString() ?? 'Audio file',
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => mediaFileId = value),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('AI Content'),
                      value: aiGenerated,
                      onChanged: (value) => setSheetState(() => aiGenerated = value),
                    ),
                    if (release['release_type']?.toString() == 'compilation') ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: artistSource,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Track Artist',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'release', child: Text('Release Artist')),
                          DropdownMenuItem(value: 'other', child: Text('Other Artist')),
                        ],
                        onChanged: (value) => setSheetState(() {
                          artistSource = value ?? 'release';
                          if (artistSource == 'release') compilationArtistId = null;
                        }),
                      ),
                      if (artistSource == 'other') ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String?>(
                          initialValue: compilationArtistId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Other Artist',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Select artist'),
                            ),
                            ..._artists.map((artist) => DropdownMenuItem<String?>(
                              value: artist['id']?.toString(),
                              child: Text(artist['display_name']?.toString() ?? ''),
                            )),
                          ],
                          onChanged: (value) => setSheetState(() => compilationArtistId = value),
                        ),
                      ],
                    ],
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: composerArtistId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Composer',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Not selected')),
                        ..._artists.map((artist) => DropdownMenuItem<String?>(
                          value: artist['id']?.toString(),
                          child: Text(artist['display_name']?.toString() ?? ''),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => composerArtistId = value),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: lyricistArtistId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Lyricist',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Not selected')),
                        ..._artists.map((artist) => DropdownMenuItem<String?>(
                          value: artist['id']?.toString(),
                          child: Text(artist['display_name']?.toString() ?? ''),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => lyricistArtistId = value),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: featureArtistId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Feature Artist',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Not selected')),
                        ..._artists.map((artist) => DropdownMenuItem<String?>(
                          value: artist['id']?.toString(),
                          child: Text(artist['display_name']?.toString() ?? ''),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => featureArtistId = value),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: notesController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: saving ? null : () async {
                    if (!formKey.currentState!.validate()) return;
                    setSheetState(() => saving = true);
                    try {
                      if (editing) {
                        await _service.updateReleaseTrack(
                          id: existing!['id'].toString(),
                          title: titleController.text.trim(),
                          isrc: isrcController.text.trim(),
                          mediaFileId: mediaFileId,
                          notes: notesController.text.trim(),
                          aiGenerated: aiGenerated,
                          artistSource: artistSource,
                          artistId: compilationArtistId,
                          composerArtistId: composerArtistId,
                          lyricistArtistId: lyricistArtistId,
                          featureArtistId: featureArtistId,
                          updateCredits: true,
                        );
                      } else {
                        await _service.createReleaseTrack(
                          title: titleController.text.trim(),
                          releaseId: release['id'].toString(),
                          isrc: isrcController.text.trim(),
                          mediaFileId: mediaFileId,
                          aiGenerated: aiGenerated,
                          artistSource: artistSource,
                          artistId: compilationArtistId,
                          composerArtistId: composerArtistId,
                          lyricistArtistId: lyricistArtistId,
                          featureArtistId: featureArtistId,
                          notes: notesController.text.trim(),
                        );
                      }
                      if (sheet.mounted) Navigator.pop(sheet);
                      await _refreshRecords();
                      if (mounted) {
                        _showMessage(editing
                            ? 'Track updated successfully.'
                            : 'Track added successfully.');
                      }
                    } catch (error) {
                      if (sheet.mounted) {
                        setSheetState(() => saving = false);
                        _showMessage('Could not add Track: $error');
                      }
                    }
                  },
                  icon: saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  label: Text(saving
                      ? 'Saving…'
                      : editing ? 'Update Track' : 'Save Track'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();
    isrcController.dispose();
    notesController.dispose();
  }

Future<void> _editRoyalty(Map<String, Object?> row) =>
      _openForm('Royalty', existing: row);
}


extension _CatalogAddActions on CatalogDataScreenState {
Future<void> _openPlusSheet({int initialIndex = 2}) async {
    final actions = <String, IconData>{
      'Artist': Icons.person_outline,
      'Composition': Icons.library_music_outlined,
      'Release': Icons.album_outlined,
      'Rights': Icons.verified_user_outlined,
      'Royalty': Icons.payments_outlined,
    };
    await showCataloguePlusSheet(
      context: context,
      title: 'Add to Catalogue',
      initialIndex: initialIndex,
      actions: actions.entries.map((entry) => CataloguePlusAction(
        label: entry.key,
        title: 'Add ${entry.key}',
        icon: entry.value,
        formBuilder: (formContext) {
          final save = (Map<String, Object?> values) async {
            await _saveEntry(entry.key, values);
            if (formContext.mounted) Navigator.pop(formContext);
          };
          return switch (entry.key) {
            'Artist' => ArtistForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Release' => ReleaseForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases,
              platforms: _platforms,
              audioFiles: _audioFiles, onSave: save),
            'Composition' => CompositionForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Rights' => const CatalogueRightsForm(),
            'Royalty' => RoyaltyForms(artists: _artists, labels: _labels, publishers: _publishers,
              distributors: _distributors, releases: _releases, releaseTracks: _releaseTracks,
              wallets: _wallets, rightsHolders: _rightsHolders, ownerships: _ownerships,
              receivedRecords: _royalties.where((r) => r['record_type'] == 'received').toList(),
              onSave: save),
            _ => throw StateError('Unsupported catalogue form.'),
          };
        },
      )).toList(),
    );
  }

  Future<void> _openContributorProfileEditor({Map<String, Object?>? existing}) async {
      final name = TextEditingController(text: existing?['display_name']?.toString() ?? '');
      final legalName = TextEditingController(text: existing?['legal_name']?.toString() ?? '');
      final email = TextEditingController(text: existing?['email']?.toString() ?? '');
      final phone = TextEditingController(text: existing?['phone']?.toString() ?? '');
      final notes = TextEditingController(text: existing?['notes']?.toString() ?? '');
      final formKey = GlobalKey<FormState>();
      final selectedRoles = <String>{
        ...(existing?['contributor_roles']?.toString() ?? '')
            .split(',').map((value) => value.trim()).where(_contributorRoleOptions.contains),
      };
      try {
        await AppFormSheet.show<void>(
          context: context, useRootNavigator: true, isScrollControlled: true,
          useSafeArea: true, showDragHandle: true,
          backgroundColor: Colors.transparent, manageKeyboardInsets: true,
          builder: (sheet) => StatefulBuilder(
            builder: (sheetContext, setSheetState) => Column(children: [
              AppFormSheetHeader(
                title: existing == null ? 'Add Contributor' : 'Edit Contributor',
                onClose: () => Navigator.pop(sheet),
                padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                titleStyle: Theme.of(sheet).textTheme.titleLarge,
              ),
              const Divider(height: 1),
              Expanded(child: Form(key: formKey, child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                children: [
                  TextFormField(controller: name, autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Contributor Name', border: OutlineInputBorder()),
                    validator: (value) => value == null || value.trim().isEmpty ? 'Contributor name is required.' : null),
                  const SizedBox(height: 12),
                  TextFormField(controller: legalName, textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Legal Name', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: email, keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: phone, keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextFormField(controller: notes, minLines: 3, maxLines: 5,
                    decoration: const InputDecoration(labelText: 'Notes / Biography', alignLabelWithHint: true, border: OutlineInputBorder())),
                  const SizedBox(height: 18),
                  Text('Contributor Roles', style: Theme.of(sheetContext).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  for (final role in _contributorRoleOptions)
                    CheckboxListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      title: Text(role), value: selectedRoles.contains(role),
                      onChanged: (checked) => setSheetState(() {
                        if (checked == true) {
                          selectedRoles.add(role);
                        } else {
                          selectedRoles.remove(role);
                        }
                      }),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () async {
                      if (!formKey.currentState!.validate()) return;
                      try {
                        await _service.saveContributor(
                          id: existing?['id']?.toString(), displayName: name.text,
                          legalName: legalName.text, email: email.text,
                          phone: phone.text, notes: notes.text,
                        );
                        await _refreshRecords();
                        final contributorId = existing?['id']?.toString() ??
                            _contributors.firstWhere((row) =>
                              row['display_name']?.toString().trim() == name.text.trim()
                            )['id'].toString();
                        await _service.setContributorRoles(contributorId, selectedRoles.toList());
                        await _refreshRecords();
                        if (sheet.mounted) Navigator.pop(sheet);
                        if (mounted) _showMessage(existing == null
                            ? 'Contributor added.' : 'Contributor updated.');
                      } catch (error) {
                        if (mounted) _showMessage('Unable to save contributor: $error');
                      }
                    },
                    icon: const Icon(Icons.save_outlined),
                    label: Text(existing == null ? 'Add Contributor' : 'Save Changes'),
                  ),
                ],
              ))),
            ]),
          ),
        );
      } finally {
        name.dispose(); legalName.dispose(); email.dispose(); phone.dispose(); notes.dispose();
      }
    }
  
  Future<void> _deleteContributor(Map<String, Object?> row) async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Delete Contributor?'),
          content: Text('Delete ${row['display_name']} and all assigned roles?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
          ],
        ),
      );
      if (confirmed != true) return;
      await _service.deleteContributor(row['id'].toString());
      await _refreshRecords();
    }
}


const List<String> _contributorRoleOptions = CatalogueService.contributorRoleOptions;


