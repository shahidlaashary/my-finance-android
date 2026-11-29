import 'package:flutter/material.dart';

import '../application/services/studio_catalogue_rights_service.dart';

/// The new Studio music catalogue. Independent from Content ID and Media Library.
class StudioMusicCatalogueScreen extends StatefulWidget {
  const StudioMusicCatalogueScreen({super.key});

  @override
  State<StudioMusicCatalogueScreen> createState() => _StudioMusicCatalogueScreenState();
}

class _StudioMusicCatalogueScreenState extends State<StudioMusicCatalogueScreen>
    with SingleTickerProviderStateMixin {
  final _service = StudioCatalogueRightsService();
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  List<Map<String, Object?>> _releases = [];
  List<Map<String, Object?>> _tracks = [];
  List<Map<String, Object?>> _artists = [];
  List<Map<String, Object?>> _labels = [];
  List<Map<String, Object?>> _companies = [];
  List<Map<String, Object?>> _distributors = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final values = await Future.wait([
        _service.releaseCatalogue(),
        _service.tracks(),
        _service.artists(),
        _service.labels(),
        _service.companies(),
        _service.distributors(),
      ]);
      if (!mounted) return;
      setState(() {
        _releases = values[0];
        _tracks = values[1];
        _artists = values[2];
        _labels = values[3];
        _companies = values[4];
        _distributors = values[5];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<String?> _ask(String title, String label, {String initial = '', bool optional = false}) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, optional ? '' : controller.text.trim()), child: Text(optional ? 'Skip' : 'Save')),
          if (optional)
            FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<String?> _chooseOne(
    String title,
    List<Map<String, Object?>> rows,
    String idKey,
    String nameKey,
  ) async {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(title: const Text('None'), onTap: () => Navigator.pop(dialogContext, '')),
              if (rows.isEmpty)
                const ListTile(title: Text('No records added yet.'))
              else
                ...rows.map((row) => ListTile(
                  title: Text(row[nameKey]?.toString() ?? ''),
                  onTap: () => Navigator.pop(dialogContext, row[idKey].toString()),
                )),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel'))],
      ),
    );
  }

  Future<Map<String, List<String>>?> _chooseCredits() async {
    final selected = <String, Set<String>>{
      'primary': {}, 'featured': {}, 'lyricist': {}, 'composer': {},
    };
    return showDialog<Map<String, List<String>>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Credits'),
          content: SizedBox(
            width: 420,
            height: 420,
            child: ListView(
              children: selected.keys.map((role) => ExpansionTile(
                initiallyExpanded: role == 'primary',
                title: Text(role == 'primary' ? 'Artists' : role[0].toUpperCase() + role.substring(1)),
                subtitle: Text('${selected[role]!.length} selected'),
                children: _artists.map((artist) {
                  final id = artist['id'].toString();
                  return CheckboxListTile(
                    dense: true,
                    value: selected[role]!.contains(id),
                    title: Text(artist['display_name'].toString()),
                    onChanged: (checked) => setDialogState(() {
                      if (checked == true) {
                        selected[role]!.add(id);
                      } else {
                        selected[role]!.remove(id);
                      }
                    }),
                  );
                }).toList(),
              )).toList(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                selected.map((key, value) => MapEntry(key, value.toList())),
              ),
              child: const Text('Apply credits'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addRelease() async {
    final title = await _ask('New release', 'Release title');
    if (title == null || title.trim().isEmpty) return;
    final type = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Release type'),
        children: ['Single', 'EP', 'Album', 'Compilation', 'Other']
            .map((value) => SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, value.toLowerCase()),
              child: Text(value),
            )).toList(),
      ),
    );
    if (type == null) return;
    final releaseDate = await _ask('Release date', 'YYYY-MM-DD', optional: true);
    if (releaseDate == null) return;
    final upc = await _ask('Release UPC/EAN', 'Existing official UPC/EAN', optional: true);
    if (upc == null) return;
    final labelId = await _chooseOne('Select label', _labels, 'id', 'name');
    if (labelId == null) return;
    final companyId = await _chooseOne('Select company', _companies, 'id', 'name');
    if (companyId == null) return;
    final distributorId = await _chooseOne('Select distributor', _distributors, 'id', 'name');
    if (distributorId == null) return;
    final credits = await _chooseCredits();
    if (credits == null) return;
    try {
      await _service.createRelease(
        title: title,
        releaseType: type,
        releaseDate: releaseDate.trim().isEmpty ? null : releaseDate.trim(),
        upc: upc.trim().isEmpty ? null : upc.trim(),
        labelId: labelId.isEmpty ? null : labelId,
        companyId: companyId.isEmpty ? null : companyId,
        distributorId: distributorId.isEmpty ? null : distributorId,
        credits: credits,
      );
      await _load();
      _message('Release added to Studio Catalogue.');
    } catch (error) {
      _message('Release could not be saved: $error');
    }
  }

  Future<void> _addTrack() async {
    if (_releases.isEmpty) {
      _message('Create a release first.');
      return;
    }
    final releaseId = await _chooseOne('Add track to release', _releases, 'id', 'title');
    if (releaseId == null || releaseId.isEmpty) return;
    final title = await _ask('New track', 'Track title');
    if (title == null || title.trim().isEmpty) return;
    final isrc = await _ask('Track ISRC', 'Existing official ISRC', optional: true);
    if (isrc == null) return;
    final credits = await _chooseCredits();
    if (credits == null) return;
    try {
      await _service.createTrack(
        title: title,
        releaseId: releaseId,
        isrc: isrc.trim().isEmpty ? null : isrc.trim(),
        credits: credits,
      );
      await _load();
      _message('Track added to release.');
    } catch (error) {
      _message('Track could not be saved: $error');
    }
  }

  Future<void> _addNamedRecord(String kind) async {
    final name = await _ask('Add $kind', '$kind name');
    if (name == null || name.trim().isEmpty) return;
    try {
      if (kind == 'Artist') {
        await _service.addArtist(name);
      } else if (kind == 'Label') {
        await _service.addLabel(name);
      } else if (kind == 'Company') {
        await _service.addCompany(name);
      } else {
        await _service.addDistributor(name);
      }
      await _load();
    } catch (error) {
      _message('$kind could not be saved: $error');
    }
  }

  Future<void> _editRelease(Map<String, Object?> release) async {
    final title = await _ask('Edit release', 'Release title', initial: release['title']?.toString() ?? '');
    if (title == null || title.trim().isEmpty) return;
    final date = await _ask('Release date', 'YYYY-MM-DD', initial: release['release_date']?.toString() ?? '', optional: true);
    if (date == null) return;
    final upc = await _ask('UPC/EAN', 'Official UPC/EAN', initial: release['upc']?.toString() ?? '', optional: true);
    if (upc == null) return;
    try {
      await _service.updateRelease(
        id: release['id'].toString(), title: title, releaseType: release['release_type'].toString(),
        releaseDate: date.trim().isEmpty ? null : date.trim(), upc: upc.trim().isEmpty ? null : upc.trim(),
        labelId: release['label_id']?.toString(), companyId: release['company_id']?.toString(),
        distributorId: release['distributor_id']?.toString(), notes: release['notes']?.toString(),
      );
      if (mounted) { Navigator.of(context).maybePop(); await _load(); _message('Release updated.'); }
    } catch (error) { _message('Release update failed: $error'); }
  }

  Future<void> _editTrack(Map<String, Object?> track) async {
    final title = await _ask('Edit track', 'Track title', initial: track['title']?.toString() ?? '');
    if (title == null || title.trim().isEmpty) return;
    final isrc = await _ask('Track ISRC', 'Official ISRC', initial: track['isrc']?.toString() ?? '', optional: true);
    if (isrc == null) return;
    try {
      await _service.updateTrack(id: track['id'].toString(), title: title, isrc: isrc.trim().isEmpty ? null : isrc.trim(),
        durationMs: track['duration_ms'] as int?, notes: track['notes']?.toString());
      if (mounted) { Navigator.of(context).maybePop(); await _load(); _message('Track updated.'); }
    } catch (error) { _message('Track update failed: $error'); }
  }

  Future<void> _editNamedRecord(String kind, Map<String, Object?> row) async {
    final nameKey = kind == 'Artist' ? 'display_name' : 'name';
    final name = await _ask('Edit $kind', '$kind name', initial: row[nameKey]?.toString() ?? '');
    if (name == null || name.trim().isEmpty) return;
    try {
      if (kind == 'Artist') {
        await _service.updateArtist(row['id'].toString(), name, legalName: row['legal_name']?.toString(), notes: row['notes']?.toString());
      } else if (kind == 'Label') {
        await _service.updateLabel(row['id'].toString(), name, notes: row['notes']?.toString());
      } else if (kind == 'Company') {
        await _service.updateCompany(row['id'].toString(), name, notes: row['notes']?.toString());
      } else {
        await _service.updateDistributor(row['id'].toString(), name, website: row['website']?.toString(), contact: row['contact']?.toString(), notes: row['notes']?.toString());
      }
      await _load();
      _message('$kind updated.');
    } catch (error) { _message('$kind update failed: $error'); }
  }

  Future<void> _showRelease(Map<String, Object?> release) async {
    final id = release['id'].toString();
    final results = await Future.wait([
      _service.releaseTracks(id),
      _service.creditsForRelease(id),
    ]);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .78,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text(release['title'].toString(), style: Theme.of(sheetContext).textTheme.titleLarge),
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _editRelease(release), icon: const Icon(Icons.edit_outlined), label: const Text('Edit release'))),
              const SizedBox(height: 6),
              Text('${release['release_type']} • Release No. ${release['release_number']}'),
              if ((release['upc']?.toString() ?? '').isNotEmpty) Text('UPC/EAN: ${release['upc']}'),
              Text('Label: ${release['label_name'] ?? '—'}'),
              Text('Company: ${release['company_name'] ?? '—'}'),
              Text('Distributor: ${release['distributor_name'] ?? '—'}'),
              const SizedBox(height: 18),
              Text('Release credits', style: Theme.of(sheetContext).textTheme.titleMedium),
              ...results[1].map((credit) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(credit['display_name'].toString()),
                subtitle: Text(credit['credit_role'].toString()),
              )),
              const SizedBox(height: 12),
              Text('Tracks', style: Theme.of(sheetContext).textTheme.titleMedium),
              ...results[0].map((track) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Text('${track['disc_number']}.${track['release_track_number']}'),
                title: Text(track['title'].toString()),
                subtitle: Text('Track No. ${track['track_number']} • ISRC: ${track['isrc'] ?? 'Not assigned'}'),
              )),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () { Navigator.pop(sheetContext); _tabs.animateTo(0); _addTrack(); },
                icon: const Icon(Icons.add),
                label: const Text('Add track'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showTrack(Map<String, Object?> track) async {
    final credits = await _service.creditsForTrack(track['id'].toString());
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(track['title'].toString(), style: Theme.of(sheetContext).textTheme.titleLarge),
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _editTrack(track), icon: const Icon(Icons.edit_outlined), label: const Text('Edit track'))),
              const SizedBox(height: 8),
              Text('Internal Track No. ${track['track_number']}'),
              Text('Release: ${track['release_titles'] ?? 'Not assigned'}'),
              Text('Official ISRC: ${track['isrc'] ?? 'Not assigned'}'),
              const SizedBox(height: 14),
              Text('Track credits', style: Theme.of(sheetContext).textTheme.titleMedium),
              if (credits.isEmpty) const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No track-level credits have been assigned.'),
              ),
              ...credits.map((credit) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(credit['display_name'].toString()),
                subtitle: Text(credit['credit_role'].toString()),
              )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty(String title, String description, IconData icon) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      const SizedBox(height: 78),
      Icon(icon, size: 42, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 12),
      Center(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
      const SizedBox(height: 6),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Text(description, textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ),
    ],
  );

  Widget _catalogueList(List<Map<String, Object?>> rows, Widget Function(Map<String, Object?>) itemBuilder, String emptyTitle, String emptyText, IconData icon) {
    if (rows.isEmpty) return _empty(emptyTitle, emptyText, icon);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
        itemBuilder: (context, index) => itemBuilder(rows[index]),
      ),
    );
  }

  Widget _navItem(int index, IconData icon, String label) {
    final selected = _tabs.index == index;
    final color = selected ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurfaceVariant;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tabs.animateTo(index)),
        child: SizedBox(height: 64, child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 4),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: color, fontWeight: selected ? FontWeight.w600 : FontWeight.normal)),
          ],
        )),
      ),
    );
  }

  Future<void> _openAddSheet() async {
    final options = <String>[
      if (_tabs.index == 0) 'Add track',
      if (_tabs.index == 1) 'Add artist',
      if (_tabs.index == 2) 'Add release',
      if (_tabs.index == 3) 'Add label',
      if (_tabs.index == 4) 'Add company or distributor',
      'Quick add: Artist',
      'Quick add: Release',
      'Quick add: Track',
      'Quick add: Label',
      'Quick add: Company',
      'Quick add: Distributor',
    ];
    final selected = await showModalBottomSheet<String>(
      context: context, showDragHandle: true, isScrollControlled: true,
      builder: (sheetContext) => SafeArea(child: ListView(
        shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Text('Add to Catalogue', style: Theme.of(sheetContext).textTheme.titleLarge)),
          ...options.toSet().map((option) => ListTile(
            leading: Icon(option.toLowerCase().contains('track') ? Icons.music_note_outlined :
              option.toLowerCase().contains('artist') ? Icons.person_outline :
              option.toLowerCase().contains('release') ? Icons.album_outlined :
              option.toLowerCase().contains('label') ? Icons.label_outline : Icons.business_outlined),
            title: Text(option),
            onTap: () => Navigator.pop(sheetContext, option),
          )),
        ],
      )),
    );
    if (selected == null) return;
    switch (selected) {
      case 'Add track': case 'Quick add: Track': await _addTrack(); break;
      case 'Add artist': case 'Quick add: Artist': await _addNamedRecord('Artist'); break;
      case 'Add release': case 'Quick add: Release': await _addRelease(); break;
      case 'Add label': case 'Quick add: Label': await _addNamedRecord('Label'); break;
      case 'Add company': case 'Quick add: Company': await _addNamedRecord('Company'); break;
      case 'Add distributor': case 'Quick add: Distributor': await _addNamedRecord('Distributor'); break;
      case 'Add company or distributor': await _showPartnerActions(); break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = !_loading && _error == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Catalogue')),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: canAdd ? FloatingActionButton(
        onPressed: _openAddSheet, tooltip: 'Add to Catalogue',
        child: const Icon(Icons.add),
      ) : null,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: SizedBox(height: 64, child: Row(children: [
          _navItem(0, Icons.music_note_outlined, 'Tracks'),
          _navItem(1, Icons.person_outline, 'Artists'),
          const Spacer(),
          _navItem(2, Icons.album_outlined, 'Releases'),
          _navItem(3, Icons.label_outline, 'Labels'),
          _navItem(4, Icons.business_outlined, 'Partners'),
        ])),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Catalogue could not be loaded'),
                    const SizedBox(height: 8),
                    Text(_error!, textAlign: TextAlign.center),
                    TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                  ]),
                ))
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _catalogueList(_tracks, (track) => ListTile(
                      leading: CircleAvatar(child: Text(track['track_number'].toString())),
                      title: Text(track['title'].toString()),
                      subtitle: Text('${track['release_titles'] ?? 'No release'} • ISRC: ${track['isrc'] ?? 'Not assigned'}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showTrack(track),
                    ), 'No tracks yet', 'Tracks are created inside a release.', Icons.music_note_outlined),
                    _catalogueList(_artists, (artist) => ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                      title: Text(artist['display_name'].toString()),
                      subtitle: Text(artist['legal_name']?.toString() ?? ''),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => _editNamedRecord('Artist', artist),
                    ), 'No artists yet', 'Add artists once and reuse them in release and track credits.', Icons.people_outline),
                    _catalogueList(_releases, (release) => ListTile(
                      leading: CircleAvatar(child: Text(release['release_number'].toString())),
                      title: Text(release['title'].toString()),
                      subtitle: Text('${release['release_type']} • ${release['track_count']} tracks • UPC: ${release['upc'] ?? 'Not assigned'}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showRelease(release),
                    ), 'No releases yet', 'Add a Single, EP or Album to start your music catalogue.', Icons.album_outlined),
                    _catalogueList(_labels, (row) => ListTile(title: Text(row['name'].toString()), leading: const Icon(Icons.label_outline), trailing: const Icon(Icons.edit_outlined), onTap: () => _editNamedRecord('Label', row)), 'No labels yet', 'Add record labels for your releases.', Icons.label_outline),
                    _catalogueList([..._companies, ..._distributors], (row) {
                      final isDistributor = _distributors.any((item) => item['id'] == row['id']);
                      return ListTile(
                        leading: Icon(isDistributor ? Icons.local_shipping_outlined : Icons.business_outlined),
                        title: Text(row['name'].toString()),
                        subtitle: Text(isDistributor ? 'Distributor' : 'Company'),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: () => _editNamedRecord(isDistributor ? 'Distributor' : 'Company', row),
                      );
                    }, 'No partners yet', 'Add companies and distributors for release records.', Icons.business_outlined),
                  ],
                ),
    );
  }

  Future<void> _showPartnerActions() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(leading: const Icon(Icons.business_outlined), title: const Text('Add company'), onTap: () => Navigator.pop(context, 'Company')),
          ListTile(leading: const Icon(Icons.local_shipping_outlined), title: const Text('Add distributor'), onTap: () => Navigator.pop(context, 'Distributor')),
        ],
      )),
    );
    if (choice != null) await _addNamedRecord(choice);
  }
}
