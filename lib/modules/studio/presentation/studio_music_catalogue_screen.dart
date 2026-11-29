import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'widgets/studio_finance_style_navigation.dart';
import 'widgets/studio_plus_entry_forms.dart';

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
  List<Map<String, Object?>> _royalties = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 6, vsync: this);
    _tabs.addListener(_onTabChanged);
    _load();
  }

  void _onTabChanged() { if (mounted) setState(() {}); }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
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
        _service.royalties(),
      ]);
      if (!mounted) return;
      setState(() {
        _releases = values[0];
        _tracks = values[1];
        _artists = values[2];
        _labels = values[3];
        _companies = values[4];
        _distributors = values[5];
        _royalties = values[6];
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

  Future<void> _openCatalogueForm(String kind, {Map<String,Object?>? existing}) async {
    final editing = existing != null;
    final title = TextEditingController(text: existing?[kind == 'Artist' ? 'display_name' : 'title']?.toString() ?? existing?['name']?.toString() ?? '');
    final legal = TextEditingController(text: existing?['legal_name']?.toString() ?? '');
    final date = TextEditingController(text: existing?['release_date']?.toString() ?? '');
    final upc = TextEditingController(text: existing?['upc']?.toString() ?? '');
    final isrc = TextEditingController(text: existing?['isrc']?.toString() ?? '');
    final website = TextEditingController(text: existing?['website']?.toString() ?? '');
    final contact = TextEditingController(text: existing?['contact']?.toString() ?? '');
    final notes = TextEditingController(text: existing?['notes']?.toString() ?? '');
    final key = GlobalKey<FormState>();
    var type = existing?['release_type']?.toString() ?? 'single';
    String? artworkPath = existing?['artwork_path']?.toString();
    String? pendingArtworkPath;
    var removeArtwork = false;
    String? releaseId;
    String? labelId = existing?['label_id']?.toString();
    String? companyId = existing?['company_id']?.toString();
    String? distributorId = existing?['distributor_id']?.toString();
    final selectedCredits = <String, Set<String>>{
      'primary': {}, 'featured': {}, 'lyricist': {}, 'composer': {},
    };

    final data = await showModalBottomSheet<Map<String,Object?>>(
      context: context, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, backgroundColor: Colors.transparent,
      builder: (sheet) => StatefulBuilder(builder: (context, refresh) {
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        final height = MediaQuery.sizeOf(context).height;
        Widget field(TextEditingController controller, String label, {int lines = 1, TextInputType? input, String? Function(String?)? validate}) =>
          Padding(padding: const EdgeInsets.only(bottom: 14), child: TextFormField(
            controller: controller, maxLines: lines, keyboardType: input,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
            validator: validate,
          ));
        Future<void> pickArtwork() async {
          try {
            final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 92);
            if (picked != null) refresh(() { pendingArtworkPath = picked.path; artworkPath = picked.path; removeArtwork = false; });
          } catch (error) { _message('Artwork could not be selected: $error'); }
        }
        Widget dropdown<T>(String label, T? value, List<DropdownMenuItem<T>> items, ValueChanged<T?> onChanged) =>
          Padding(padding: const EdgeInsets.only(bottom: 14), child: DropdownButtonFormField<T>(
            initialValue: value, isExpanded: true,
            decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
            items: items, onChanged: onChanged,
          ));
        return AnimatedPadding(
          duration: const Duration(milliseconds: 180), padding: EdgeInsets.only(bottom: keyboard),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: keyboard > 0 ? (height-keyboard).clamp(220.0,height).toDouble() : height*.88),
            child: Container(
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
              child: Column(children: [
                Padding(padding: const EdgeInsets.fromLTRB(20,8,12,12), child: Row(children: [
                  Expanded(child: Text((editing ? 'Edit ' : 'Add ') + kind, style: Theme.of(context).textTheme.titleLarge)),
                  IconButton(onPressed: () => Navigator.pop(sheet), icon: const Icon(Icons.close)),
                ])),
                const Divider(height: 1),
                Expanded(child: Form(key: key, child: ListView(padding: const EdgeInsets.all(20), children: [
                  field(title, kind == 'Track' ? 'Track title' : kind == 'Release' ? 'Release title' : '$kind name',
                    validate: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
                  if (kind == 'Artist') ...[
                    field(legal, 'Legal name (optional)'), field(notes, 'Notes', lines: 3),
                  ],
                  if (kind == 'Release') ...[
                    const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Release artwork', style: TextStyle(fontWeight: FontWeight.w600))),
                    if (artworkPath != null && artworkPath!.isNotEmpty && !removeArtwork)
                      ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(artworkPath!), height: 180, width: double.infinity, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox(height: 80, child: Center(child: Text('Artwork preview unavailable'))))),
                    if (artworkPath == null || artworkPath!.isEmpty || removeArtwork)
                      Container(height: 140, alignment: Alignment.center, decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(12)), child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.image_outlined, size: 36), SizedBox(height: 8), Text('No artwork selected')])),
                    Row(children: [Expanded(child: OutlinedButton.icon(onPressed: pickArtwork, icon: const Icon(Icons.photo_library_outlined), label: Text(artworkPath != null && artworkPath!.isNotEmpty && !removeArtwork ? 'Change artwork' : 'Choose artwork'))), if (artworkPath != null && artworkPath!.isNotEmpty && !removeArtwork) IconButton(tooltip: 'Remove artwork', onPressed: () => refresh(() { removeArtwork = true; }), icon: const Icon(Icons.delete_outline))]),
                    const SizedBox(height: 8),
                    dropdown<String>('Release type', type, const [
                      DropdownMenuItem(value:'single',child:Text('Single')),
                      DropdownMenuItem(value:'ep',child:Text('EP')),
                      DropdownMenuItem(value:'album',child:Text('Album')),
                      DropdownMenuItem(value:'compilation',child:Text('Compilation')),
                      DropdownMenuItem(value:'other',child:Text('Other')),
                    ], (v)=>refresh(()=>type=v ?? 'single')),
                    field(date, 'Release date (YYYY-MM-DD)'),
                    field(upc, 'UPC / EAN', input: TextInputType.number),
                    dropdown<String?>('Label (optional)', labelId, [
                      const DropdownMenuItem<String?>(value:null,child:Text('No label')),
                      ..._labels.map((r)=>DropdownMenuItem<String?>(value:r['id'].toString(),child:Text(r['name'].toString()))),
                    ], (v)=>refresh(()=>labelId=v)),
                    dropdown<String?>('Company (optional)', companyId, [
                      const DropdownMenuItem<String?>(value:null,child:Text('No company')),
                      ..._companies.map((r)=>DropdownMenuItem<String?>(value:r['id'].toString(),child:Text(r['name'].toString()))),
                    ], (v)=>refresh(()=>companyId=v)),
                    dropdown<String?>('Distributor (optional)', distributorId, [
                      const DropdownMenuItem<String?>(value:null,child:Text('No distributor')),
                      ..._distributors.map((r)=>DropdownMenuItem<String?>(value:r['id'].toString(),child:Text(r['name'].toString()))),
                    ], (v)=>refresh(()=>distributorId=v)),
                    field(notes, 'Notes', lines: 3),
                  ],
                  if (kind == 'Track') ...[
                    if (!editing)
                      dropdown<String?>('Release', releaseId,
                        _releases.map((r)=>DropdownMenuItem<String?>(value:r['id'].toString(),child:Text(r['title'].toString()))).toList(),
                        (v)=>refresh(()=>releaseId=v)),
                    field(isrc, 'ISRC (optional)'), field(notes, 'Notes', lines: 3),
                    if (!editing && _releases.isEmpty) const Text('Create a release before adding a track.'),
                  ],
                  if (!editing && (kind == 'Release' || kind == 'Track')) ...[
                    const Padding(padding:EdgeInsets.only(bottom:8),child:Text('Artist credits',style:TextStyle(fontWeight:FontWeight.w600))),
                    ...selectedCredits.keys.map((role)=>ExpansionTile(
                      tilePadding:EdgeInsets.zero,
                      title:Text(role[0].toUpperCase()+role.substring(1)),
                      subtitle:Text(selectedCredits[role]!.length.toString()+' selected'),
                      children:_artists.map((artist){
                        final id=artist['id'].toString();
                        return CheckboxListTile(
                          dense:true,contentPadding:EdgeInsets.zero,
                          title:Text(artist['display_name'].toString()),
                          value:selectedCredits[role]!.contains(id),
                          onChanged:(checked)=>refresh((){
                            if(checked==true){selectedCredits[role]!.add(id);}
                            else{selectedCredits[role]!.remove(id);}
                          }),
                        );
                      }).toList(),
                    )),
                  ],
                  if (kind == 'Label' || kind == 'Company') field(notes, 'Notes', lines: 3),
                  if (kind == 'Distributor') ...[
                    field(website, 'Website', input: TextInputType.url),
                    field(contact, 'Contact details'), field(notes, 'Notes', lines: 3),
                  ],
                ]))),
                const Divider(height: 1),
                Padding(padding: const EdgeInsets.fromLTRB(20,12,20,16), child: SizedBox(width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      if (!key.currentState!.validate()) return;
                      if (!editing && kind == 'Track' && (releaseId == null || releaseId!.isEmpty)) { _message('Select a release.'); return; }
                      if (kind == 'Release' && date.text.trim().isNotEmpty && DateTime.tryParse(date.text.trim()) == null) { _message('Use YYYY-MM-DD for release date.'); return; }
                      Navigator.pop(sheet, <String,Object?>{
                        'title':title.text.trim(),'legal':legal.text.trim(),'type':type,'date':date.text.trim(),
                        'upc':upc.text.trim(),'isrc':isrc.text.trim(),'releaseId':releaseId,'labelId':labelId,
                        'companyId':companyId,'distributorId':distributorId,'artworkPath':pendingArtworkPath,'removeArtwork':removeArtwork,'website':website.text.trim(),
                        'contact':contact.text.trim(),'notes':notes.text.trim(),
                        'credits': selectedCredits.map((role,ids)=>MapEntry(role,ids.toList())),
                      });
                    },
                    icon: Icon(editing ? Icons.save_outlined : Icons.add),
                    label: Text(editing ? 'Save changes' : 'Save $kind'),
                  ))),
              ]),
            ),
          ),
        );
      }),
    );
    for (final controller in [title,legal,date,upc,isrc,website,contact,notes]) { controller.dispose(); }
    if (data == null) return;
    try {
      final name = data['title']! as String;
      final noteText = data['notes']! as String;
      final note = noteText.isEmpty ? null : noteText;
      final credits = data['credits'] as Map<String,List<String>>? ?? <String,List<String>>{};
      if (kind == 'Release') {
        String? savedArtworkPath = artworkPath;
        final selectedArtwork = data['artworkPath'] as String?;
        if (selectedArtwork != null) {
          final directory = await getApplicationDocumentsDirectory();
          final artworkDirectory = Directory(p.join(directory.path, 'studio', 'release_artwork'));
          await artworkDirectory.create(recursive: true);
          final extension = p.extension(selectedArtwork).toLowerCase();
          final target = p.join(artworkDirectory.path, 'release_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}');
          savedArtworkPath = (await File(selectedArtwork).copy(target)).path;
        }
        if (data['removeArtwork'] == true) savedArtworkPath = null;
        if (editing) {
          await _service.updateRelease(id:existing['id'].toString(),title:name,releaseType:data['type'] as String,
            releaseDate:(data['date'] as String).isEmpty ? null : data['date'] as String,
            upc:(data['upc'] as String).isEmpty ? null : data['upc'] as String,
            labelId:data['labelId'] as String?,companyId:data['companyId'] as String?,
            distributorId:data['distributorId'] as String?,notes:note,artworkPath:savedArtworkPath,clearArtwork:data['removeArtwork'] == true);
        } else {
          await _service.createRelease(title:name,releaseType:data['type'] as String,
            releaseDate:(data['date'] as String).isEmpty ? null : data['date'] as String,
            upc:(data['upc'] as String).isEmpty ? null : data['upc'] as String,
            labelId:data['labelId'] as String?,companyId:data['companyId'] as String?,
            distributorId:data['distributorId'] as String?,notes:note,credits:credits,artworkPath:savedArtworkPath);
        }
      } else if (kind == 'Track') {
        if (editing) {
          await _service.updateTrack(id:existing['id'].toString(),title:name,
            isrc:(data['isrc'] as String).isEmpty ? null : data['isrc'] as String,
            durationMs:existing['duration_ms'] as int?,notes:note);
        } else {
          await _service.createTrack(title:name,releaseId:data['releaseId'] as String,
            isrc:(data['isrc'] as String).isEmpty ? null : data['isrc'] as String,notes:note,credits:credits);
        }
      } else if (kind == 'Artist') {
        if (editing) await _service.updateArtist(existing['id'].toString(),name,legalName:(data['legal'] as String).isEmpty ? null : data['legal'] as String,notes:note);
        else await _service.addArtist(name,legalName:(data['legal'] as String).isEmpty ? null : data['legal'] as String,notes:note);
      } else if (kind == 'Label') {
        if (editing) await _service.updateLabel(existing['id'].toString(),name,notes:note);
        else await _service.addLabel(name,notes:note);
      } else if (kind == 'Company') {
        if (editing) await _service.updateCompany(existing['id'].toString(),name,notes:note);
        else await _service.addCompany(name,notes:note);
      } else {
        final web = (data['website'] as String).isEmpty ? null : data['website'] as String;
        final who = (data['contact'] as String).isEmpty ? null : data['contact'] as String;
        if (editing) await _service.updateDistributor(existing['id'].toString(),name,website:web,contact:who,notes:note);
        else await _service.addDistributor(name,website:web,contact:who,notes:note);
      }
      await _load();
      if (mounted) _message(kind + (editing ? ' updated successfully.' : ' added successfully.'));
    } catch (error) { _message(kind + ' could not be saved: ' + error.toString()); }
  }

  Future<void> _openPartnerForm() async {
    final name=TextEditingController();
    final website=TextEditingController();
    final contact=TextEditingController();
    final notes=TextEditingController();
    final key=GlobalKey<FormState>();
    var type='company';
    final values=await showModalBottomSheet<Map<String,String>>(
      context:context,isScrollControlled:true,useSafeArea:true,showDragHandle:true,backgroundColor:Colors.transparent,
      builder:(sheet)=>StatefulBuilder(builder:(context,refresh){
        final keyboard=MediaQuery.viewInsetsOf(context).bottom;
        final height=MediaQuery.sizeOf(context).height;
        Widget field(TextEditingController controller,String label,{TextInputType? input})=>
          Padding(padding:const EdgeInsets.only(bottom:12),child:TextFormField(controller:controller,keyboardType:input,
            decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),
            validator:(v)=>v==null||v.trim().isEmpty?'Required':null));
        return AnimatedPadding(duration:const Duration(milliseconds:180),padding:EdgeInsets.only(bottom:keyboard),
          child:ConstrainedBox(constraints:BoxConstraints(maxHeight:keyboard>0?(height-keyboard).clamp(220.0,height).toDouble():height*.88),
            child:Container(decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,borderRadius:const BorderRadius.vertical(top:Radius.circular(24))),
              child:Column(children:[
                Padding(padding:const EdgeInsets.fromLTRB(20,8,12,12),child:Row(children:[
                  Expanded(child:Text('Add Partner',style:Theme.of(context).textTheme.titleLarge)),
                  IconButton(onPressed:()=>Navigator.pop(sheet),icon:const Icon(Icons.close)),
                ])),
                const Divider(height:1),
                Expanded(child:Form(key:key,child:ListView(padding:const EdgeInsets.all(20),children:[
                  DropdownButtonFormField<String>(initialValue:type,
                    decoration:const InputDecoration(labelText:'Partner type',border:OutlineInputBorder()),
                    items:const [
                      DropdownMenuItem(value:'company',child:Text('Company')),
                      DropdownMenuItem(value:'distributor',child:Text('Distributor')),
                    ],onChanged:(v)=>refresh(()=>type=v??'company')),
                  const SizedBox(height:12),
                  field(name,'Name'),
                  if(type=='distributor')...[
                    field(website,'Website',input:TextInputType.url),
                    field(contact,'Contact details'),
                  ],
                  field(notes,'Notes'),
                ]))),
                const Divider(height:1),
                Padding(padding:const EdgeInsets.fromLTRB(20,12,20,16),child:SizedBox(width:double.infinity,
                  child:FilledButton.icon(onPressed:(){
                    if(!key.currentState!.validate())return;
                    Navigator.pop(sheet,<String,String>{'type':type,'name':name.text.trim(),'website':website.text.trim(),'contact':contact.text.trim(),'notes':notes.text.trim()});
                  },icon:const Icon(Icons.add),label:const Text('Save Partner')))),
              ]),
            ),
          ),
        );
      }),
    );
    for(final controller in [name,website,contact,notes]){controller.dispose();}
    if(values==null)return;
    try{
      final note=values['notes']!.isEmpty?null:values['notes'];
      if(values['type']=='distributor'){
        await _service.addDistributor(values['name']!,website:values['website']!.isEmpty?null:values['website'],
          contact:values['contact']!.isEmpty?null:values['contact'],notes:note);
      }else{
        await _service.addCompany(values['name']!,notes:note);
      }
      await _load();
      if(mounted)_message('Partner added successfully.');
    }catch(error){_message('Partner could not be saved: $error');}
  }

  Future<void> _openRoyaltyForm() async {
    final assetType = TextEditingController(text: 'track');
    final assetId = TextEditingController();
    final payee = TextEditingController();
    final start = TextEditingController();
    final end = TextEditingController();
    final gross = TextEditingController();
    final deductions = TextEditingController(text: '0');
    final currency = TextEditingController(text: 'USD');
    final paidAt = TextEditingController();
    final reference = TextEditingController();
    final notes = TextEditingController();
    final key = GlobalKey<FormState>();
    var status = 'pending';
    final values = await showModalBottomSheet<Map<String,String>>(
      context: context, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, backgroundColor: Colors.transparent,
      builder: (sheet) => StatefulBuilder(builder: (context, refresh) {
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        final height = MediaQuery.sizeOf(context).height;
        Widget field(TextEditingController controller,String label,{TextInputType? input,bool isRequired=true}) =>
          Padding(padding: const EdgeInsets.only(bottom:12),child:TextFormField(
            controller:controller,keyboardType:input,
            decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),
            validator:(v)=>isRequired&&(v==null||v.trim().isEmpty)?'Required':null,
          ));
        return AnimatedPadding(duration:const Duration(milliseconds:180),padding:EdgeInsets.only(bottom:keyboard),
          child:ConstrainedBox(constraints:BoxConstraints(maxHeight:keyboard>0?(height-keyboard).clamp(220.0,height).toDouble():height*.88),
            child:Container(decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,borderRadius:const BorderRadius.vertical(top:Radius.circular(24))),
              child:Column(children:[
                Padding(padding:const EdgeInsets.fromLTRB(20,8,12,12),child:Row(children:[
                  Expanded(child:Text('Add Royalty',style:Theme.of(context).textTheme.titleLarge)),
                  IconButton(onPressed:()=>Navigator.pop(sheet),icon:const Icon(Icons.close)),
                ])),
                const Divider(height:1),
                Expanded(child:Form(key:key,child:ListView(padding:const EdgeInsets.all(20),children:[
                  field(assetType,'Asset type (track / release / composition)'),
                  field(assetId,'Catalogue asset ID'),field(payee,'Payee / rights holder'),
                  field(start,'Period start (YYYY-MM-DD)',isRequired:false),field(end,'Period end (YYYY-MM-DD)',isRequired:false),
                  field(gross,'Gross amount',input:const TextInputType.numberWithOptions(decimal:true)),
                  field(deductions,'Deductions',input:const TextInputType.numberWithOptions(decimal:true)),
                  field(currency,'Currency code (e.g. USD)'),
                  DropdownButtonFormField<String>(initialValue:status,
                    decoration:const InputDecoration(labelText:'Status',border:OutlineInputBorder()),
                    items:const [
                      DropdownMenuItem(value:'pending',child:Text('Pending')),
                      DropdownMenuItem(value:'approved',child:Text('Approved')),
                      DropdownMenuItem(value:'paid',child:Text('Paid')),
                      DropdownMenuItem(value:'disputed',child:Text('Disputed')),
                    ],onChanged:(v)=>refresh(()=>status=v??'pending')),
                  const SizedBox(height:12),
                  field(paidAt,'Paid date (required when status is Paid)',isRequired:status=='paid'),
                  field(reference,'Payment reference'),field(notes,'Notes'),
                ]))),
                const Divider(height:1),
                Padding(padding:const EdgeInsets.fromLTRB(20,12,20,16),child:SizedBox(width:double.infinity,
                  child:FilledButton.icon(onPressed:(){
                    if(!key.currentState!.validate())return;
                    Navigator.pop(sheet,<String,String>{
                      'assetType':assetType.text.trim(),'assetId':assetId.text.trim(),'payee':payee.text.trim(),
                      'start':start.text.trim(),'end':end.text.trim(),'gross':gross.text.trim(),
                      'deductions':deductions.text.trim(),'currency':currency.text.trim(),'status':status,
                      'paidAt':paidAt.text.trim(),'reference':reference.text.trim(),'notes':notes.text.trim(),
                    });
                  },icon:const Icon(Icons.add),label:const Text('Save Royalty')))),
              ]),
            ),
          ),
        );
      }),
    );
    for(final controller in [assetType,assetId,payee,start,end,gross,deductions,currency,paidAt,reference,notes]){controller.dispose();}
    if(values==null)return;
    try{
      await _service.addRoyalty(
        assetType:values['assetType']!,assetId:values['assetId']!,payeeName:values['payee']!,
        grossAmount:double.parse(values['gross']!),deductions:double.parse(values['deductions']!),
        currencyCode:values['currency']!,periodStart:values['start']!.isEmpty?null:values['start'],
        periodEnd:values['end']!.isEmpty?null:values['end'],status:values['status']!,
        paidAt:values['paidAt']!.isEmpty?null:values['paidAt'],
        reference:values['reference']!.isEmpty?null:values['reference'],
        notes:values['notes']!.isEmpty?null:values['notes'],
      );
      await _load();
      if(mounted)_message('Royalty record added.');
    }catch(error){_message('Royalty could not be saved: $error');}
  }

  Future<void> _editRelease(Map<String,Object?> row) => _openCatalogueForm('Release',existing:row);
  Future<void> _editTrack(Map<String,Object?> row) => _openCatalogueForm('Track',existing:row);
  Future<void> _editNamedRecord(String kind,Map<String,Object?> row) => _openCatalogueForm(kind,existing:row);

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
              if ((release['artwork_path']?.toString() ?? '').isNotEmpty)
                ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(release['artwork_path'].toString()), height: 220, width: double.infinity, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
              const SizedBox(height: 10),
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
                onPressed: () { Navigator.pop(sheetContext); _tabs.animateTo(0); _openCatalogueForm('Track'); },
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

  // TabBarView order: Artists, Labels, Partners, Releases, Royalties, Tracks.
  // Keep the bottom navigation in A-Z order and map it directly to those pages.
  static const _catalogueTabIndexes = [0, 1, 2, 3, 4, 5];

  Future<void> _saveCataloguePlusForm(String kind, Map<String, Object?> data) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    if (kind == 'Artist') {
      await _service.addArtist(name, legalName: (data['legal'] as String).isEmpty ? null : data['legal'] as String, notes: notes);
    } else if (kind == 'Label') {
      await _service.addLabel(name, notes: notes);
    } else if (kind == 'Partner') {
      if (data['partnerType'] == 'distributor') {
        final website = (data['website'] as String).isEmpty ? null : data['website'] as String;
        final contact = (data['contact'] as String).isEmpty ? null : data['contact'] as String;
        await _service.addDistributor(name, website: website, contact: contact, notes: notes);
      } else {
        await _service.addCompany(name, notes: notes);
      }
    } else if (kind == 'Release') {
      String? artworkPath;
      final selectedArtwork = data['artworkPath'] as String?;
      if (selectedArtwork != null) {
        final directory = await getApplicationDocumentsDirectory();
        final artworkDirectory = Directory(p.join(directory.path, 'studio', 'release_artwork'));
        await artworkDirectory.create(recursive: true);
        final extension = p.extension(selectedArtwork).toLowerCase();
        final target = p.join(artworkDirectory.path, 'release_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}');
        artworkPath = (await File(selectedArtwork).copy(target)).path;
      }
      final date = data['date'] as String;
      final upc = data['upc'] as String;
      await _service.createRelease(
        title: name, releaseType: data['releaseType'] as String,
        releaseDate: date.isEmpty ? null : date, upc: upc.isEmpty ? null : upc,
        labelId: data['labelId'] as String?, companyId: data['companyId'] as String?,
        distributorId: data['distributorId'] as String?, notes: notes,
        credits: data['credits'] as Map<String, List<String>>? ?? <String, List<String>>{},
        artworkPath: artworkPath,
      );
    } else if (kind == 'Track') {
      final isrc = data['isrc'] as String;
      await _service.createTrack(
        title: name, releaseId: data['releaseId'] as String,
        isrc: isrc.isEmpty ? null : isrc, notes: notes,
        credits: data['credits'] as Map<String, List<String>>? ?? <String, List<String>>{},
      );
    } else if (kind == 'Royalty') {
      final start = data['periodStart'] as String;
      final end = data['periodEnd'] as String;
      final paidAt = data['paidAt'] as String;
      final reference = data['reference'] as String;
      await _service.addRoyalty(
        assetType: data['assetType'] as String, assetId: data['assetId'] as String,
        payeeName: data['payee'] as String,
        grossAmount: double.parse(data['gross'] as String),
        deductions: double.parse(data['deductions'] as String),
        currencyCode: data['currency'] as String,
        periodStart: start.isEmpty ? null : start, periodEnd: end.isEmpty ? null : end,
        status: data['status'] as String, paidAt: paidAt.isEmpty ? null : paidAt,
        reference: reference.isEmpty ? null : reference, notes: notes,
      );
    }
    await _load();
    if (mounted) _message('$kind added successfully.');
  }

  Future<void> _openPlusSheet() async {
    final actions = <String, IconData>{
      'Artist': Icons.person_outline, 'Label': Icons.label_outline,
      'Partner': Icons.business_outlined, 'Release': Icons.album_outlined,
      'Royalty': Icons.payments_outlined, 'Track': Icons.music_note_outlined,
    };
    await showStudioPlusSheet(
      context: context,
      title: 'Add to Catalogue',
      actions: actions.entries.map((entry) => StudioPlusAction(
        label: entry.key,
        icon: entry.value,
        formBuilder: (_) => StudioCataloguePlusForm(
          kind: entry.key, artists: _artists, labels: _labels,
          companies: _companies, distributors: _distributors,
          releases: _releases,
          onSave: (values) => _saveCataloguePlusForm(entry.key, values),
        ),
      )).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = !_loading && _error == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Catalogue')),
      bottomNavigationBar: StudioFinanceStyleNavigation(
        items: const [
          StudioNavItem(label: 'Artists', icon: Icons.person_outline),
          StudioNavItem(label: 'Labels', icon: Icons.label_outline),
          StudioNavItem(label: 'Partners', icon: Icons.business_outlined),
          StudioNavItem(label: 'Releases', icon: Icons.album_outlined),
          StudioNavItem(label: 'Royalties', icon: Icons.payments_outlined),
          StudioNavItem(label: 'Tracks', icon: Icons.music_note_outlined),
        ],
        selectedIndex: _catalogueTabIndexes.indexOf(_tabs.index),
        onSelected: (index) => _tabs.animateTo(_catalogueTabIndexes[index]),
        onPlus: canAdd ? _openPlusSheet : () {},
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
                    _catalogueList(_artists, (artist) => ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                      title: Text(artist['display_name'].toString()),
                      subtitle: Text(artist['legal_name']?.toString() ?? ''),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => _editNamedRecord('Artist', artist),
                    ), 'No artists yet', 'Add artists once and reuse them in release and track credits.', Icons.people_outline),
                    _catalogueList(_labels, (row) => ListTile(
                      title: Text(row['name'].toString()), leading: const Icon(Icons.label_outline),
                      trailing: const Icon(Icons.edit_outlined), onTap: () => _editNamedRecord('Label', row),
                    ), 'No labels yet', 'Add record labels for your releases.', Icons.label_outline),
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
                    _catalogueList(_releases, (release) => ListTile(
                      leading: CircleAvatar(child: Text(release['release_number'].toString())),
                      title: Text(release['title'].toString()),
                      subtitle: Text(release['release_type'].toString() + ' • ' + release['track_count'].toString() + ' tracks • UPC: ' + (release['upc']?.toString() ?? 'Not assigned')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showRelease(release),
                    ), 'No releases yet', 'Add a Single, EP or Album to start your music catalogue.', Icons.album_outlined),
                    _catalogueList(_royalties, (royalty) => ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.payments_outlined)),
                      title: Text(royalty['payee_name'].toString()),
                      subtitle: Text(royalty['asset_type'].toString() + ' • ' + royalty['asset_id'].toString() + ' • ' + royalty['currency_code'].toString() + ' ' + royalty['net_amount'].toString() + ' • ' + royalty['status'].toString()),
                    ), 'No royalty records yet', 'Record royalty periods, gross earnings, deductions and payments.', Icons.payments_outlined),
                    _catalogueList(_tracks, (track) => ListTile(
                      leading: CircleAvatar(child: Text(track['track_number'].toString())),
                      title: Text(track['title'].toString()),
                      subtitle: Text((track['release_titles']?.toString() ?? 'No release') + ' • ISRC: ' + (track['isrc']?.toString() ?? 'Not assigned')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showTrack(track),
                    ), 'No tracks yet', 'Tracks are created inside a release.', Icons.music_note_outlined)                  ],
                ),
    );
  }

}
