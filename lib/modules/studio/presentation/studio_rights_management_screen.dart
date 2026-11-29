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
    final name = TextEditingController();
    final contact = TextEditingController();
    final notes = TextEditingController();
    final assetType = TextEditingController(text: 'track');
    final assetId = TextEditingController();
    final share = TextEditingController();
    final territory = TextEditingController(text: 'Worldwide');
    final startDate = TextEditingController();
    final endDate = TextEditingController();
    final licensor = TextEditingController();
    final licensee = TextEditingController();
    final usage = TextEditingController();
    final claimant = TextEditingController();
    final respondent = TextEditingController();
    final title = TextEditingController();
    final description = TextEditingController();
    final key = GlobalKey<FormState>();
    if (editRecord != null) {
      name.text = editRecord['name']?.toString() ?? '';
      contact.text = editRecord['contact']?.toString() ?? '';
      notes.text = editRecord['notes']?.toString() ?? '';
      assetType.text = editRecord['asset_type']?.toString() ?? 'track';
      assetId.text = editRecord['asset_id']?.toString() ?? '';
      share.text = editRecord['share_percent']?.toString() ?? '';
      territory.text = editRecord['territory']?.toString() ?? 'Worldwide';
      startDate.text = editRecord['start_date']?.toString() ?? '';
      endDate.text = editRecord['end_date']?.toString() ?? '';
      licensor.text = editRecord['licensor']?.toString() ?? '';
      licensee.text = editRecord['licensee']?.toString() ?? '';
      usage.text = editRecord['usage_type']?.toString() ?? '';
    }
    var holderType = editRecord?['holder_type']?.toString() ?? 'individual';
    var holderId = editRecord?['holder_id']?.toString() ?? (_holders.isEmpty ? null : _holders.first['id'].toString());
    var claimType = 'copyright';
    var priority = 'normal';
    var exclusive = editRecord?['exclusive'] == 1;
    var licenseStatus = editRecord?['status']?.toString() ?? 'active';
    final tab = forceTab ?? _tabs.index;
    final formTitle = editRecord == null ? ['Add Rights Holder','Add Ownership','Add License','New Rights Claim'][tab] : ['Edit Rights Holder','Edit Ownership','Edit License','New Rights Claim'][tab];
    final values = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, backgroundColor: Colors.transparent,
      builder: (sheet) => StatefulBuilder(builder: (context, refresh) {
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        final height = MediaQuery.sizeOf(context).height;
        Widget field(TextEditingController controller,String label,{int lines=1,TextInputType? input,bool required=true}) =>
          Padding(padding:const EdgeInsets.only(bottom:12),child:TextFormField(
            controller:controller,maxLines:lines,keyboardType:input,
            textCapitalization:TextCapitalization.sentences,
            decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),
            validator:(v)=>required&&(v==null||v.trim().isEmpty)?'Required':null,
          ));
        Widget dropdown<T>(String label,T? value,List<DropdownMenuItem<T>> items,ValueChanged<T?> changed) =>
          Padding(padding:const EdgeInsets.only(bottom:12),child:DropdownButtonFormField<T>(
            initialValue:value,isExpanded:true,
            decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),
            items:items,onChanged:changed,
          ));
        List<Widget> fields;
        switch(tab) {
          case 0:
            fields=[
              field(name,'Rights holder name'),
              dropdown<String>('Holder type',holderType,const [
                DropdownMenuItem(value:'individual',child:Text('Individual')),
                DropdownMenuItem(value:'business',child:Text('Business')),
              ],(v)=>refresh(()=>holderType=v??'individual')),
              field(contact,'Contact details',required:false),
              field(notes,'Notes',lines:3,required:false),
            ];
            break;
          case 1:
            fields=[
              if(_holders.isEmpty) const Padding(padding:EdgeInsets.only(bottom:12),child:Text('Add a rights holder first.')),
              dropdown<String>('Rights holder',holderId,
                _holders.map((h)=>DropdownMenuItem<String>(value:h['id'].toString(),child:Text(h['name'].toString()))).toList(),
                (v)=>refresh(()=>holderId=v)),
              field(assetType,'Asset type (track / release / composition)'),
              field(assetId,'Catalogue asset ID'),
              field(share,'Ownership share (%)',input:const TextInputType.numberWithOptions(decimal:true)),
              field(territory,'Territory'),
              field(startDate,'Start date (YYYY-MM-DD)',required:false),
              field(endDate,'End date (YYYY-MM-DD)',required:false),
              field(notes,'Notes',lines:3,required:false),
            ];
            break;
          case 2:
            fields=[
              field(assetType,'Asset type (track / release / composition)'),
              field(assetId,'Catalogue asset ID'),
              field(licensor,'Licensor'),
              field(licensee,'Licensee'),
              field(usage,'Usage type'),
              field(territory,'Territory'),
              field(startDate,'Start date (YYYY-MM-DD)',required:false),
              field(endDate,'End date (YYYY-MM-DD)',required:false),
              SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Exclusive license'),
                value:exclusive,onChanged:(v)=>refresh(()=>exclusive=v)),
              dropdown<String>('License status',licenseStatus,const [
                DropdownMenuItem(value:'active',child:Text('Active')),
                DropdownMenuItem(value:'expired',child:Text('Expired')),
                DropdownMenuItem(value:'terminated',child:Text('Terminated')),
              ],(v)=>refresh(()=>licenseStatus=v??'active')),
              field(notes,'Notes',lines:3,required:false),
            ];
            break;
          default:
            fields=[
              dropdown<String>('Claim type',claimType,const [
                DropdownMenuItem(value:'ownership',child:Text('Ownership')),
                DropdownMenuItem(value:'copyright',child:Text('Copyright')),
                DropdownMenuItem(value:'license',child:Text('License')),
                DropdownMenuItem(value:'content_match',child:Text('Content match')),
                DropdownMenuItem(value:'other',child:Text('Other')),
              ],(v)=>refresh(()=>claimType=v??'copyright')),
              field(assetType,'Asset type (track / release / video / composition)'),
              field(assetId,'Catalogue asset ID'),
              field(claimant,'Claimant name'),
              field(respondent,'Respondent name',required:false),
              field(title,'Claim title'),
              field(description,'Claim description and basis',lines:4),
              dropdown<String>('Priority',priority,const [
                DropdownMenuItem(value:'low',child:Text('Low')),
                DropdownMenuItem(value:'normal',child:Text('Normal')),
                DropdownMenuItem(value:'high',child:Text('High')),
                DropdownMenuItem(value:'urgent',child:Text('Urgent')),
              ],(v)=>refresh(()=>priority=v??'normal')),
            ];
        }
        return AnimatedPadding(duration:const Duration(milliseconds:180),padding:EdgeInsets.only(bottom:keyboard),
          child:ConstrainedBox(
            constraints:BoxConstraints(maxHeight:keyboard>0?(height-keyboard).clamp(220.0,height).toDouble():height*.9),
            child:Container(
              decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,
                borderRadius:const BorderRadius.vertical(top:Radius.circular(24))),
              child:Column(children:[
                Padding(padding:const EdgeInsets.fromLTRB(20,8,12,12),child:Row(children:[
                  Expanded(child:Text(parentClaimId==null?formTitle:'File Counterclaim',
                    style:Theme.of(context).textTheme.titleLarge)),
                  IconButton(onPressed:()=>Navigator.pop(sheet,false),icon:const Icon(Icons.close)),
                ])),
                const Divider(height:1),
                Expanded(child:Form(key:key,child:ListView(padding:const EdgeInsets.all(20),children:fields))),
                const Divider(height:1),
                Padding(padding:const EdgeInsets.fromLTRB(20,12,20,16),child:SizedBox(width:double.infinity,
                  child:FilledButton.icon(onPressed:(){
                    if(!key.currentState!.validate())return;
                    if(tab==1&&holderId==null){_showMessage('Add a rights holder first.');return;}
                    Navigator.pop(sheet,true);
                  },icon:const Icon(Icons.save_outlined),label:const Text('Save record')))),
              ]),
            ),
          ),
        );
      }),
    );
    void disposeFormControllers() {
      for(final controller in [name,contact,notes,assetType,assetId,share,territory,startDate,endDate,licensor,licensee,usage,claimant,respondent,title,description]){controller.dispose();}
    }
    if(values!=true){disposeFormControllers();return;}
    try {
      if(tab==0) {
        if (editRecord == null) {
          await _service.createHolder(name:name.text.trim(),type:holderType,contact:contact.text.trim().isEmpty?null:contact.text.trim(),notes:notes.text.trim().isEmpty?null:notes.text.trim());
        } else {
          await _service.updateHolder(id:editRecord['id'].toString(),name:name.text,type:holderType,contact:contact.text,notes:notes.text);
        }
      } else if(tab==1) {
        if(holderId==null)throw ArgumentError('Select a rights holder.');
        final percent=double.tryParse(share.text.trim());
        if(percent==null)throw ArgumentError('Enter a valid ownership percentage.');
        if (editRecord == null) {
          await _service.createOwnership(holderId:holderId!,assetType:assetType.text,assetId:assetId.text,share:percent,territory:territory.text,
            startDate:startDate.text.trim().isEmpty?null:startDate.text.trim(),endDate:endDate.text.trim().isEmpty?null:endDate.text.trim(),notes:notes.text.trim().isEmpty?null:notes.text.trim());
        } else {
          await _service.updateOwnership(id:editRecord['id'].toString(),holderId:holderId!,assetType:assetType.text,assetId:assetId.text,share:percent,territory:territory.text,
            startDate:startDate.text.trim().isEmpty?null:startDate.text.trim(),endDate:endDate.text.trim().isEmpty?null:endDate.text.trim(),notes:notes.text.trim().isEmpty?null:notes.text.trim());
        }
      } else if(tab==2) {
        if (editRecord == null) {
          await _service.createLicense(assetType:assetType.text,assetId:assetId.text,licensor:licensor.text,licensee:licensee.text,usage:usage.text,territory:territory.text,
            startDate:startDate.text.trim().isEmpty?null:startDate.text.trim(),endDate:endDate.text.trim().isEmpty?null:endDate.text.trim(),exclusive:exclusive,notes:notes.text.trim().isEmpty?null:notes.text.trim());
        } else {
          await _service.updateLicense(id:editRecord['id'].toString(),assetType:assetType.text,assetId:assetId.text,licensor:licensor.text,licensee:licensee.text,usage:usage.text,territory:territory.text,
            startDate:startDate.text.trim().isEmpty?null:startDate.text.trim(),endDate:endDate.text.trim().isEmpty?null:endDate.text.trim(),exclusive:exclusive,notes:notes.text.trim(),status:licenseStatus);
        }
      } else {
        await _service.createClaim(claimType:claimType,assetType:assetType.text,assetId:assetId.text,
          claimantName:claimant.text,respondentName:respondent.text.trim().isEmpty?null:respondent.text.trim(),
          title:title.text,description:description.text,priority:priority,parentClaimId:parentClaimId);
      }
      await _loadRecords();
      _showMessage(tab==3?(parentClaimId==null?'Claim saved as draft.':'Counterclaim saved as draft.'):(editRecord == null ? 'Record added successfully.' : 'Record updated successfully.'));
    } catch(error) { _showMessage('Save failed: $error'); }
    finally { disposeFormControllers(); }
  }

  Future<void> _manageRightsRecord(int tab, Map<String,Object?> record, String action) async {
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
      return RefreshIndicator(onRefresh: _loadRecords, child: ListView(
        children: const [SizedBox(height: 150), Center(child: Icon(Icons.gavel_outlined, size: 42)),
          SizedBox(height: 12), Center(child: Text('No rights claims yet. Tap + to create a claim.'))],
      ));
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
                  if (value == 'evidence') _addEvidence(claim);
                  else if (value == 'counterclaim') _addClaim(parentClaimId: claim['id'].toString());
                  else _changeClaimStatus(claim, value);
                },
                itemBuilder: (_) => [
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

  Widget _list(List<Map<String,Object?>> rows,String Function(Map<String,Object?>) title,String Function(Map<String,Object?>) subtitle,{required int tab}){
    return RefreshIndicator(onRefresh:_loadRecords,child:rows.isEmpty?ListView(children:const [SizedBox(height:180),Center(child:Text('No records yet. Tap + to add.'))]):ListView.builder(itemCount:rows.length,itemBuilder:(ctx,i)=>ListTile(
      title:Text(title(rows[i])),subtitle:Text(subtitle(rows[i])),
      trailing:PopupMenuButton<String>(tooltip:'Manage record',onSelected:(value)=>_manageRightsRecord(tab,rows[i],value),
        itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:Text('Edit')),PopupMenuItem(value:'delete',child:Text('Delete'))]),
    )));
  }
  Future<void> _saveRightsEntryForm(String kind, Map<String, Object?> data) async {
    final notesText = (data['notes'] as String? ?? '').trim();
    final notes = notesText.isEmpty ? null : notesText;
    final start = (data['startDate'] as String? ?? '').trim();
    final end = (data['endDate'] as String? ?? '').trim();
    if (kind == 'Holder') {
      await _service.createHolder(
        name: data['name'] as String, type: data['holderType'] as String,
        contact: (data['contact'] as String).trim().isEmpty ? null : data['contact'] as String,
        notes: notes,
      );
    } else if (kind == 'Ownership') {
      final holderId = data['holderId'] as String?;
      if (holderId == null) throw ArgumentError('Select a rights holder.');
      final share = double.tryParse(data['share'] as String);
      if (share == null) throw ArgumentError('Enter a valid ownership percentage.');
      await _service.createOwnership(
        holderId: holderId, assetType: data['assetType'] as String,
        assetId: data['assetId'] as String, share: share,
        territory: data['territory'] as String,
        startDate: start.isEmpty ? null : start, endDate: end.isEmpty ? null : end,
        notes: notes,
      );
    } else if (kind == 'License') {
      await _service.createLicense(
        assetType: data['assetType'] as String, assetId: data['assetId'] as String,
        licensor: data['licensor'] as String, licensee: data['licensee'] as String,
        usage: data['usage'] as String, territory: data['territory'] as String,
        startDate: start.isEmpty ? null : start, endDate: end.isEmpty ? null : end,
        exclusive: data['exclusive'] as bool, notes: notes, status: data['licenseStatus'] as String,
      );
    } else {
      await _service.createClaim(
        claimType: data['claimType'] as String, assetType: data['assetType'] as String,
        assetId: data['assetId'] as String, claimantName: data['claimant'] as String,
        respondentName: (data['respondent'] as String).trim().isEmpty ? null : data['respondent'] as String,
        title: data['title'] as String, description: data['description'] as String,
        priority: data['priority'] as String,
      );
    }
    await _loadRecords();
    _showMessage('$kind record added successfully.');
  }

  Future<void> _openPlusSheet() async {
    const actions = <(String, IconData)>[
      ('Holder', Icons.people_outline),
      ('Ownership', Icons.pie_chart_outline),
      ('License', Icons.description_outlined),
      ('Claim', Icons.gavel_outlined),
    ];
    await showStudioRightsPlusSheet(
      context: context,
      title: 'Add Rights Record',
      actions: actions.map((action) => StudioRightsPlusAction(
        label: action.$1,
        title: 'Add ${action.$1}',
        icon: action.$2,
        formBuilder: (_) {
          final save = (Map<String, Object?> values) => _saveRightsEntryForm(action.$1, values);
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
