import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';
import '../application/services/studio_rights_management_service.dart';
import '../infrastructure/storage/studio_storage_manager.dart';
import 'widgets/studio_rights_navigation.dart';
import 'widgets/studio_rights_plus_sheet.dart';
import 'widgets/studio_rights_entry_forms.dart';

class StudioRightsManagementScreen extends StatefulWidget {
  const StudioRightsManagementScreen({super.key, required this.section});
  final String section;
  @override
  State<StudioRightsManagementScreen> createState() => _StudioRightsManagementScreenState();
}

class _StudioRightsManagementScreenState extends State<StudioRightsManagementScreen> with SingleTickerProviderStateMixin {
  final _service = StudioRightsManagementService();
  final _storage = StudioStorageManager();
  late final TabController _tabs;
  bool _loading = true;
  int _loadGeneration = 0;
  String? _error;
  List<Map<String,Object?>> _holders = [], _ownerships = [], _licenses = [], _claims = [];

  @override
  void initState(){super.initState();_tabs=TabController(length:4,vsync:this);_tabs.addListener(_onTabChanged);_loadRecords();}
  void _onTabChanged(){if(mounted)setState((){});}
  @override
  void dispose(){_loadGeneration++;_tabs.removeListener(_onTabChanged);_tabs.dispose();super.dispose();}
  Future<void> _loadRecords() async {
    final generation = ++_loadGeneration;
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final data = await Future.wait([
        _service.holders(), _service.ownerships(), _service.licenses(), _service.claims(),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _holders = data[0]; _ownerships = data[1]; _licenses = data[2];
        _claims = data[3]; _loading = false; _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }
  Future<String?> _ask(String title,String label,{String initial=''})async{
    final c=TextEditingController(text:initial);
    final result=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:Text(title),content:TextField(controller:c,autofocus:true,decoration:InputDecoration(labelText:label)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('Save'))]));
    final value=result?.trim();c.dispose();return value==null||value.isEmpty?null:value;
  }
  void _showMessage(String message){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));}
  Future<void> _openRightsForm({String? parentClaimId,int? forceTab, Map<String,Object?>? editRecord}) async {
    final tab = forceTab ?? _tabs.index;
    final kind = const ['Holder', 'Ownership', 'License', 'Claim'][tab];
    final initialValues = <String, Object?>{
      'name': editRecord?['name'], 'contact': editRecord?['contact'], 'notes': editRecord?['notes'],
      'holderType': editRecord?['holder_type'] ?? 'individual', 'holderId': editRecord?['holder_id'],
      'assetType': editRecord?['asset_type'] ?? 'track', 'assetId': editRecord?['asset_id'],
      'share': editRecord?['share_percent'], 'territory': editRecord?['territory'] ?? 'Worldwide',
      'startDate': editRecord?['start_date'], 'endDate': editRecord?['end_date'],
      'licensor': editRecord?['licensor'], 'licensee': editRecord?['licensee'],
      'usage': editRecord?['usage_type'], 'exclusive': editRecord?['exclusive'],
      'licenseStatus': editRecord?['status'] ?? 'active', 'claimType': editRecord?['claim_type'] ?? 'copyright',
      'claimant': editRecord?['claimant_name'], 'respondent': editRecord?['respondent_name'],
      'title': editRecord?['title'], 'description': editRecord?['description'],
      'priority': editRecord?['priority'] ?? 'normal',
    };
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, backgroundColor: Colors.transparent,
      builder: (sheet) {
        final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
        final height = MediaQuery.sizeOf(sheet).height;
        final formTitle = parentClaimId != null ? 'File Counterclaim'
            : '${editRecord == null ? 'Add' : 'Edit'} ${const ['Rights Holder', 'Ownership', 'License', 'Rights Claim'][tab]}';
        return AnimatedPadding(
          duration: const Duration(milliseconds: 180), padding: EdgeInsets.only(bottom: keyboard),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: keyboard > 0
                ? (height - keyboard).clamp(220.0, height).toDouble() : height * .9),
            child: Container(
              decoration: BoxDecoration(color: Theme.of(sheet).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
              child: Column(children: [
                Padding(padding: const EdgeInsets.fromLTRB(20, 8, 12, 12), child: Row(children: [
                  Expanded(child: Text(formTitle, style: Theme.of(sheet).textTheme.titleLarge)),
                  IconButton(onPressed: () => Navigator.pop(sheet), icon: const Icon(Icons.close)),
                ])),
                const Divider(height: 1),
                Expanded(child: StudioRightsEntryForms(
                  kind: kind, holders: _holders, initialValues: initialValues,
                  isEditing: editRecord != null,
                  onSave: (values) async {
                    await _saveRightsEntryForm(kind, values,
                      editRecord: editRecord, parentClaimId: parentClaimId);
                    if (mounted) Navigator.pop(sheet);
                  },
                )),
              ]),
            ),
          ),
        );
      },
    );
  }

  Future<void> _manageRightsRecord(int tab, Map<String,Object?> record, String action) async {
    if (tab == 3) {
      if (action == 'edit') {
        if (record['status'] != 'draft') {
          _showMessage('Only draft claims can be edited; submitted claims keep their audit history.');
          return;
        }
        await _openRightsForm(forceTab: 3, editRecord: record);
        return;
      }
      if (action == 'delete') {
        final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
          title: const Text('Delete draft claim?'),
          content: Text('Delete "${record['title']}" and its evidence records? This cannot be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
          ],
        ));
        if (confirmed != true) return;
        try {
          final paths = await _service.deleteClaim(record['id'].toString());
          var cleanupFailed = false;
          for (final path in paths) {
            try { await _storage.deleteManagedFile(path); } catch (_) { cleanupFailed = true; }
          }
          await _loadRecords();
          _showMessage(cleanupFailed
              ? 'Claim deleted, but one or more evidence attachments could not be cleaned up.'
              : 'Claim and its evidence deleted.');
        } catch (error) { _showMessage('Could not delete claim: $error'); }
      }
      return;
    }
    if (action == 'edit') {
      await _openRightsForm(forceTab:tab, editRecord:record);
      return;
    }
    final label = ['rights holder','ownership record','license'][tab];
    final confirmed = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('Delete $label?'),
      content:Text(tab == 0 ? 'This permanently deletes the rights holder. Holders linked to ownership records cannot be deleted.' : 'This permanently deletes this $label record.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete')),
      ],
    ));
    if (confirmed != true) return;
    try {
      if(tab==0) await _service.deleteHolder(record['id'].toString());
      else if(tab==1) await _service.deleteOwnership(record['id'].toString());
      else await _service.deleteLicense(record['id'].toString());
      await _loadRecords();
      _showMessage('Record deleted.');
    } catch(error) { _showMessage('Delete failed: $error'); }
  }

  Future<void> _addClaim({String? parentClaimId}) => _openRightsForm(parentClaimId:parentClaimId,forceTab:3);

  Future<void> _addEvidence(Map<String,Object?> claim) async {
    final evidenceType = await _ask('Add evidence', 'Evidence type (contract/registration/document/link/fingerprint/other)');
    if (evidenceType == null) return;
    final title = await _ask('Evidence title', 'Title or reference');
    if (title == null) return;
    final description = await _ask('Evidence details', 'Description (optional)');
    String? storedPath;
    String? checksumSha256;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.any, allowMultiple: false, withData: false,
      );
      if (picked != null && picked.files.isNotEmpty) {
        final sourcePath = picked.files.single.path;
        if (sourcePath == null || sourcePath.isEmpty) {
          _showMessage('The selected evidence file could not be accessed.');
          return;
        }
        final source = File(sourcePath);
        final extension = p.extension(sourcePath);
        final evidenceId = 'evidence${DateTime.now().microsecondsSinceEpoch}';
        final destination = await _storage.allocateEvidenceFile(
          evidenceId: evidenceId, extension: extension.isEmpty ? '.bin' : extension,
        );
        // Record the destination before copying so the catch block can clean
        // up a partially written file if the copy fails midway.
        storedPath = destination.path;
        await source.copy(destination.path);
        checksumSha256 = (await sha256.bind(File(destination.path).openRead()).first).toString();
      }
      await _service.createClaimEvidence(
        claimId: claim['id'].toString(), evidenceType: evidenceType,
        title: title, description: description, filePath: storedPath,
        checksumSha256: checksumSha256,
      );
      await _loadRecords();
      _showMessage(storedPath == null ? 'Evidence record added without an attachment.' : 'Evidence document securely stored in Studio.');
    } catch (e) {
      if (storedPath != null) {
        try { await _storage.deleteManagedFile(storedPath); } catch (_) {}
      }
      _showMessage('Evidence save failed: $e');
    }
  }

  Future<void> _showClaimDetails(Map<String,Object?> claim) async {
    final claimId = claim['id'].toString();
    final evidenceFuture = _service.claimEvidence(claimId);
    final eventsFuture = _service.claimEvents(claimId);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.78,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: ListView(
              children: [
                Text(claim['title'].toString(), style: Theme.of(sheetContext).textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(claim['description'].toString()),
                const SizedBox(height: 18),
                Text('Evidence', style: Theme.of(sheetContext).textTheme.titleMedium),
                FutureBuilder<List<Map<String,Object?>>>(
                  future: evidenceFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
                    if (snapshot.hasError) return Text('Could not load evidence: ${snapshot.error}');
                    final rows = snapshot.data ?? const [];
                    if (rows.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('No evidence attached yet.'));
                    return Column(children: rows.map((item) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.attach_file_rounded),
                      title: Text(item['title'].toString()),
                      subtitle: Text('${item['evidence_type']} • ${item['file_path'] == null ? 'Record only' : 'Private attachment'}'),
                      onTap: item['file_path'] == null ? null : () async {
                        final result = await OpenFilex.open(item['file_path'].toString());
                        if (result.type != ResultType.done && mounted) _showMessage('Could not open attachment: ${result.message}');
                      },
                      trailing: IconButton(
                        tooltip: 'Delete evidence',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () async {
                          final yes = await showDialog<bool>(
                            context: sheetContext,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('Delete evidence?'),
                              content: const Text('This removes the evidence record and its managed attachment, if present.'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Keep')),
                                FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
                              ],
                            ),
                          );
                          if (yes != true) return;
                          try {
                            final filePath = item['file_path']?.toString();
                            // Remove the database reference first. Attachment cleanup is
                            // best-effort so a storage failure cannot leave a stale DB row.
                            await _service.removeClaimEvidence(item['id'].toString());
                            var cleanupFailed = false;
                            if (filePath != null && filePath.isNotEmpty) {
                              try {
                                await _storage.deleteManagedFile(filePath);
                              } catch (_) {
                                cleanupFailed = true;
                              }
                            }
                            if (sheetContext.mounted) Navigator.pop(sheetContext);
                            await _loadRecords();
                            if (cleanupFailed) {
                              _showMessage('Evidence record removed, but its attachment could not be cleaned up.');
                            }
                            _showClaimDetails(claim);
                          } catch (error) { _showMessage('Could not delete evidence: $error'); }
                        },
                      ),
                    )).toList());
                  },
                ),
                const SizedBox(height: 18),
                Text('Claim history', style: Theme.of(sheetContext).textTheme.titleMedium),
                FutureBuilder<List<Map<String,Object?>>>(
                  future: eventsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
                    if (snapshot.hasError) return Text('Could not load history: ${snapshot.error}');
                    final rows = snapshot.data ?? const [];
                    if (rows.isEmpty) return const Text('No activity recorded.');
                    return Column(children: rows.map((event) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history_rounded),
                      title: Text(event['event_type'].toString().replaceAll('_', ' ')),
                      subtitle: Text(event['note']?.toString() ?? '${event['from_status'] ?? ''} → ${event['to_status'] ?? ''}'),
                      trailing: Text(event['created_at'].toString().split('T').first, style: Theme.of(sheetContext).textTheme.labelSmall),
                    )).toList());
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _changeClaimStatus(Map<String,Object?> claim, String status) async {
    String? resolution;
    if (status == 'resolved' || status == 'rejected') {
      resolution = await _ask('Resolution note', 'Record the decision/reason');
      if (resolution == null) return;
    }
    try {
      await _service.transitionClaim(
        claimId: claim['id'].toString(), status: status,
        note: 'Updated from Rights Management', resolution: resolution,
      );
      await _loadRecords();
    } catch (e) { _showMessage('Status update failed: $e'); }
  }

  Widget _claimsList() {
    if (_claims.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadRecords,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: constraints.maxHeight,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.gavel_outlined, size: 42,
                          color: Theme.of(context).colorScheme.primary),
                        const SizedBox(height: 12),
                        Text('No rights claims yet.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Text('Create a claim to record and track rights disputes.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: () => _openRightsEmptyEntry('Claim'),
                          icon: const Icon(Icons.add),
                          label: const Text('Add Claim'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(onRefresh: _loadRecords, child: ListView.separated(
      padding: const EdgeInsets.all(12), itemCount: _claims.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final claim = _claims[index];
        final status = claim['status'].toString();
        final closed = {'resolved','rejected','withdrawn'}.contains(status);
        return Card(child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ListTile(
              title: Text(claim['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${claim['claim_type']} • ${claim['asset_type']}: ${claim['asset_id']}\n${claim['claimant_name']} → ${claim['respondent_name'] ?? 'Unspecified'}'),
              isThreeLine: true,
              onTap: () => _showClaimDetails(claim),
              trailing: PopupMenuButton<String>(
                enabled: !closed,
                onSelected: (value) {
                  if (value == 'edit' || value == 'delete') {
                    _manageRightsRecord(3, claim, value);
                  } else if (value == 'evidence') _addEvidence(claim);
                  else if (value == 'counterclaim') _addClaim(parentClaimId: claim['id'].toString());
                  else _changeClaimStatus(claim, value);
                },
                itemBuilder: (_) => [
                  if (status == 'draft') ...[
                    const PopupMenuItem(value: 'edit', child: ListTile(
                      dense: true, leading: Icon(Icons.edit_outlined), title: Text('Edit')),
                    ),
                    const PopupMenuItem(value: 'delete', child: ListTile(
                      dense: true, leading: Icon(Icons.delete_outline), title: Text('Delete')),
                    ),
                  ],
                  const PopupMenuItem(value: 'evidence', child: Text('Add evidence')),
                  const PopupMenuItem(value: 'counterclaim', child: Text('Create counterclaim')),
                  if (status == 'draft') const PopupMenuItem(value: 'submitted', child: Text('Submit claim')),
                  if (status == 'submitted') const PopupMenuItem(value: 'under_review', child: Text('Mark under review')),
                  if (status == 'under_review') ...[
                    const PopupMenuItem(value: 'resolved', child: Text('Resolve claim')),
                    const PopupMenuItem(value: 'rejected', child: Text('Reject claim')),
                  ],
                  if (status == 'draft' || status == 'submitted' || status == 'under_review')
                    const PopupMenuItem(value: 'withdrawn', child: Text('Withdraw claim')),
                ],
              ),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Row(
              children: [
                Chip(label: Text(status.replaceAll('_', ' ')), visualDensity: VisualDensity.compact),
                const SizedBox(width: 8),
                Text('${claim['evidence_count']} evidence item(s)', style: Theme.of(context).textTheme.bodySmall),
                const Spacer(),
                Text(claim['priority'].toString().toUpperCase(), style: Theme.of(context).textTheme.labelSmall),
              ],
            )),
          ]),
        ));
      },
    ));
  }

  Widget _list(
    List<Map<String,Object?>> rows,
    String Function(Map<String,Object?>) title,
    String Function(Map<String,Object?>) subtitle, {
    required int tab,
  }) {
    if (rows.isEmpty) {
      final labels = ['Rights Holder', 'Ownership', 'License'];
      final descriptions = [
        'Add rights holders to manage people or organizations that own rights.',
        'Record ownership shares, assets and territories.',
        'Register licenses, usage permissions and territories.',
      ];
      final icons = [
        Icons.people_outline,
        Icons.pie_chart_outline,
        Icons.description_outlined,
      ];
      return RefreshIndicator(
        onRefresh: _loadRecords,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: constraints.maxHeight,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icons[tab], size: 42,
                          color: Theme.of(context).colorScheme.primary),
                        const SizedBox(height: 12),
                        Text('No ${labels[tab].toLowerCase()} records yet.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Text(descriptions[tab], textAlign: TextAlign.center,
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: () => _openRightsEmptyEntry(['Holder', 'Ownership', 'License'][tab]),
                          icon: const Icon(Icons.add),
                          label: Text('Add ${labels[tab]}'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(onRefresh:_loadRecords,child:ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder:(ctx,i) {
        final record = rows[i];
        final icon = tab == 0 ? Icons.person_outline
            : tab == 1 ? Icons.pie_chart_outline : Icons.description_outlined;
        return Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            leading: CircleAvatar(child: Icon(icon)),
            title: Text(title(record), style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(subtitle(record), maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: PopupMenuButton<String>(
              tooltip: 'Record actions',
              onSelected: (value) => _manageRightsRecord(tab, record, value),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: ListTile(
                  dense: true, leading: Icon(Icons.edit_outlined), title: Text('Edit'))),
                PopupMenuItem(value: 'delete', child: ListTile(
                  dense: true, leading: Icon(Icons.delete_outline), title: Text('Delete'))),
              ],
            ),
          ),
        );
      },
    ));
  }
  Future<void> _saveRightsEntryForm(
    String kind, Map<String, Object?> data, {
    Map<String, Object?>? editRecord, String? parentClaimId,
  }) async {
    final notesText = (data['notes'] as String? ?? '').trim();
    final notes = notesText.isEmpty ? null : notesText;
    final start = (data['startDate'] as String? ?? '').trim();
    final end = (data['endDate'] as String? ?? '').trim();
    if (kind == 'Holder') {
      final name = data['name'] as String;
      final type = data['holderType'] as String;
      final contactText = (data['contact'] as String? ?? '').trim();
      final contact = contactText.isEmpty ? null : contactText;
      if (editRecord == null) {
        await _service.createHolder(name: name, type: type, contact: contact, notes: notes);
      } else {
        await _service.updateHolder(id: editRecord['id'].toString(),
          name: name, type: type, contact: contact, notes: notes);
      }
    } else if (kind == 'Ownership') {
      final holderId = data['holderId'] as String?;
      if (holderId == null) throw ArgumentError('Select a rights holder.');
      final share = double.tryParse(data['share'] as String);
      if (share == null) throw ArgumentError('Enter a valid ownership percentage.');
      final assetType = data['assetType'] as String;
      final assetId = data['assetId'] as String;
      final territory = data['territory'] as String;
      if (editRecord == null) {
        await _service.createOwnership(holderId: holderId, assetType: assetType,
          assetId: assetId, share: share, territory: territory,
          startDate: start.isEmpty ? null : start, endDate: end.isEmpty ? null : end, notes: notes);
      } else {
        await _service.updateOwnership(id: editRecord['id'].toString(), holderId: holderId,
          assetType: assetType, assetId: assetId, share: share, territory: territory,
          startDate: start.isEmpty ? null : start, endDate: end.isEmpty ? null : end, notes: notes);
      }
    } else if (kind == 'License') {
      final assetType = data['assetType'] as String;
      final assetId = data['assetId'] as String;
      final licensor = data['licensor'] as String;
      final licensee = data['licensee'] as String;
      final usage = data['usage'] as String;
      final territory = data['territory'] as String;
      final exclusive = data['exclusive'] as bool;
      final status = data['licenseStatus'] as String;
      if (editRecord == null) {
        await _service.createLicense(assetType: assetType, assetId: assetId,
          licensor: licensor, licensee: licensee, usage: usage, territory: territory,
          startDate: start.isEmpty ? null : start, endDate: end.isEmpty ? null : end,
          exclusive: exclusive, notes: notes, status: status);
      } else {
        await _service.updateLicense(id: editRecord['id'].toString(), assetType: assetType,
          assetId: assetId, licensor: licensor, licensee: licensee, usage: usage,
          territory: territory, startDate: start.isEmpty ? null : start,
          endDate: end.isEmpty ? null : end, exclusive: exclusive, notes: notes, status: status);
      }
    } else {
      final claimValues = {
        'claimType': data['claimType'] as String,
        'assetType': data['assetType'] as String, 'assetId': data['assetId'] as String,
        'claimantName': data['claimant'] as String,
        'respondentName': (data['respondent'] as String).trim().isEmpty ? null : data['respondent'] as String,
        'title': data['title'] as String, 'description': data['description'] as String,
        'priority': data['priority'] as String,
      };
      if (editRecord != null) {
        await _service.updateClaim(claimId: editRecord['id'].toString(),
          claimType: claimValues['claimType'] as String,
          assetType: claimValues['assetType'] as String, assetId: claimValues['assetId'] as String,
          claimantName: claimValues['claimantName'] as String,
          respondentName: claimValues['respondentName'] as String?,
          title: claimValues['title'] as String, description: claimValues['description'] as String,
          priority: claimValues['priority'] as String);
      } else {
        await _service.createClaim(claimType: claimValues['claimType'] as String,
          assetType: claimValues['assetType'] as String, assetId: claimValues['assetId'] as String,
          claimantName: claimValues['claimantName'] as String,
          respondentName: claimValues['respondentName'] as String?,
          title: claimValues['title'] as String, description: claimValues['description'] as String,
          priority: claimValues['priority'] as String, parentClaimId: parentClaimId);
      }
    }
    await _loadRecords();
    _showMessage(kind == 'Claim'
        ? (parentClaimId == null ? 'Claim saved as draft.' : 'Counterclaim saved as draft.')
        : editRecord == null ? '$kind record added successfully.' : '$kind record updated successfully.');
  }

  Future<void> _openRightsEmptyEntry(String kind) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      builder: (sheet) {
        final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
        final height = MediaQuery.sizeOf(sheet).height;
        return AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.only(bottom: keyboard),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: keyboard > 0
                  ? (height - keyboard).clamp(220.0, height).toDouble()
                  : height * .9,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(sheet).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
                    child: Row(
                      children: [
                        Expanded(child: Text('Add $kind',
                          style: Theme.of(sheet).textTheme.titleLarge)),
                        IconButton(
                          onPressed: () => Navigator.pop(sheet),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: StudioRightsEntryForms(
                      kind: kind,
                      holders: _holders,
                      onSave: (values) async {
                        await _saveRightsEntryForm(kind, values);
                        if (mounted && sheet.mounted) Navigator.pop(sheet);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openPlusSheet({int initialIndex = 0}) async {
    const actions = <(String, IconData)>[
      ('Holder', Icons.people_outline),
      ('Ownership', Icons.pie_chart_outline),
      ('License', Icons.description_outlined),
      ('Claim', Icons.gavel_outlined),
    ];
    await showStudioRightsPlusSheet(
      context: context,
      title: 'Add Rights Record',
      initialIndex: initialIndex,
      actions: actions.map((action) => StudioRightsPlusAction(
        label: action.$1,
        title: 'Add ${action.$1}',
        icon: action.$2,
        formBuilder: (formContext) {
          final save = (Map<String, Object?> values) async {
            await _saveRightsEntryForm(action.$1, values);
            if (formContext.mounted) Navigator.pop(formContext);
          };
          return switch (action.$1) {
            'Holder' => StudioRightsHolderEntryForm(holders: _holders, onSave: save),
            'Ownership' => StudioRightsOwnershipEntryForm(holders: _holders, onSave: save),
            'License' => StudioRightsLicenseEntryForm(holders: _holders, onSave: save),
            _ => StudioRightsClaimEntryForm(holders: _holders, onSave: save),
          };
        },
      )).toList(),
    );
  }

  @override
  Widget build(BuildContext context){
    return Scaffold(
      appBar:AppBar(title:Text(widget.section)),
      bottomNavigationBar: StudioRightsNavigation(
        items: const [
          StudioRightsNavItem(label: 'Holders', icon: Icons.people_outline),
          StudioRightsNavItem(label: 'Ownership', icon: Icons.pie_chart_outline),
          StudioRightsNavItem(label: 'Licenses', icon: Icons.description_outlined),
          StudioRightsNavItem(label: 'Claims', icon: Icons.gavel_outlined),
        ],
        selectedIndex: _tabs.index,
        onSelected: (index) => _tabs.animateTo(index),
        onPlus: _loading || _error != null ? () {} : _openPlusSheet,
      ),
      body:_loading
        ? const Center(child:CircularProgressIndicator())
        : _error!=null
          ? Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
              const Icon(Icons.cloud_off_rounded,size:42),
              const SizedBox(height:12),
              const Text('Could not load Studio records',style:TextStyle(fontWeight:FontWeight.w600)),
              const SizedBox(height:6),Text(_error!,textAlign:TextAlign.center),
              const SizedBox(height:16),
              FilledButton.icon(onPressed:_loadRecords,icon:const Icon(Icons.refresh_rounded),label:const Text('Retry')),
            ])))
          : _rightsBody(),
    );
  }

  Widget _rightsBody()=>TabBarView(controller:_tabs,children:[
    _list(_holders,(r)=>r['name'].toString(),(r)=>r['holder_type'].toString(),tab:0),
    _list(_ownerships,(r)=>r['holder_name'].toString()+' — '+r['share_percent'].toString()+'%',(r)=>r['asset_type'].toString()+' / '+r['asset_id'].toString()+' • '+r['territory'].toString(),tab:1),
    _list(_licenses,(r)=>r['licensor'].toString()+' → '+r['licensee'].toString(),(r)=>r['usage_type'].toString()+' • '+r['asset_type'].toString()+' '+r['asset_id'].toString()+' • '+r['territory'].toString(),tab:2),
    _claimsList(),
  ]);
}
