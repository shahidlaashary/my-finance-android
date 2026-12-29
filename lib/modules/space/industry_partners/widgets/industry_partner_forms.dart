import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

typedef IndustryPartnerCompaniesLoader = Future<List<Map<String, Object?>>> Function();

/// Reusable add/edit form for company, label, publisher and distributor records.
class IndustryPartnerForms extends StatefulWidget {
  const IndustryPartnerForms({super.key, required this.kind, required this.companies, required this.initialValues, required this.onSave, this.onRefreshCompanies});
  final String kind;
  final List<Map<String, Object?>> companies;
  final Map<String, Object?> initialValues;
  final Future<void> Function(Map<String, Object?> values) onSave;
  final IndustryPartnerCompaniesLoader? onRefreshCompanies;
  @override
  State<IndustryPartnerForms> createState() => _IndustryPartnerFormsState();
}
class _IndustryPartnerFormsState extends State<IndustryPartnerForms> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _fields;
  String? _companyId;
  late List<Map<String, Object?>> _availableCompanies;
  bool _saving = false;
  bool _refreshingCompanies = false;
  bool _refreshPending = false;
  @override
  void initState() {
    super.initState();
    _fields = {for (final key in const ['name','website','portalUrl','contactPerson','email','phone','address','country','notes']) key: TextEditingController(text: widget.initialValues[key]?.toString() ?? '')};
    _companyId = widget.initialValues['labelCompanyId']?.toString();
    _availableCompanies = List.of(widget.companies);
    if (!_availableCompanies.any((row) => row['id']?.toString() == _companyId)) _companyId = null;
    WorkspaceDataNotifier.revision.addListener(_onWorkspaceDataChanged);
  }
  void _onWorkspaceDataChanged() async {
    final loader = widget.onRefreshCompanies;
    if (!mounted || loader == null) return;
    if (_refreshingCompanies) { _refreshPending = true; return; }
    _refreshingCompanies = true;
    try {
      final rows = await loader();
      if (!mounted) return;
      setState(() {
        _availableCompanies = rows;
        if (!_availableCompanies.any((row) => row['id']?.toString() == _companyId)) _companyId = null;
      });
    } catch (_) {
      // Keep the current company options if a background refresh fails.
    } finally {
      _refreshingCompanies = false;
      if (_refreshPending && mounted) {
        _refreshPending = false;
        _onWorkspaceDataChanged();
      }
    }
  }
  @override
  void didUpdateWidget(covariant IndustryPartnerForms oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.companies, widget.companies)) {
      _availableCompanies = List.of(widget.companies);
      if (!_availableCompanies.any((row) => row['id']?.toString() == _companyId)) _companyId = null;
    }
  }
  @override
  void dispose() { WorkspaceDataNotifier.revision.removeListener(_onWorkspaceDataChanged); for (final controller in _fields.values) { controller.dispose(); } super.dispose(); }
  List<(String,String,TextInputType?)> get _specs => switch(widget.kind) {
    'Company' => [('name','Company name',null),('contactPerson','Contact Person',null),('email','Email',TextInputType.emailAddress),('phone','Phone',TextInputType.phone),('website','Website',TextInputType.url),('address','Address',null),('country','Country',null),('notes','Notes',null)],
    'Label' => [('name','Label name',null),('website','Website',TextInputType.url),('contactPerson','Contact Person',null),('email','Email',TextInputType.emailAddress),('phone','Phone',TextInputType.phone),('notes','Notes',null)],
    'Publisher' => [('name','Publisher name',null),('contactPerson','Contact Person',null),('email','Email',TextInputType.emailAddress),('phone','Phone',TextInputType.phone),('website','Website',TextInputType.url),('address','Address',null),('country','Country',null),('notes','Notes',null)],
    'Distributor' => [('name','Distributor name',null),('contactPerson','Contact Person',null),('email','Email',TextInputType.emailAddress),('phone','Phone',TextInputType.phone),('website','Website',TextInputType.url),('portalUrl','Distribution Portal / Account URL',TextInputType.url),('address','Address',null),('country','Country',null),('notes','Notes',null)],
    _ => throw StateError('Unsupported Industry Partner form: ${widget.kind}'),
  };
  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (widget.kind == 'Label' && (_companyId == null || _companyId!.isEmpty)) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Select a Company for this Label.', 'Select a Company for this Label.')))); return; }
    setState(() => _saving = true);
    try {
      await widget.onSave({...{for(final e in _fields.entries) e.key:e.value.text.trim()}, 'labelCompanyId':_companyId});
    } catch(error) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('${appText(context, 'Could not save', 'Could not save')} ${appText(context, widget.kind, widget.kind)}. $error')));
    } finally { if(mounted) setState(()=>_saving=false); }
  }
  @override
  Widget build(BuildContext context) => Form(
    key:_formKey,
    child:Column(children:[
      Expanded(child:ListView(padding:const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal,16,AppPagePadding.defaultHorizontal,20),children:[
        for(final spec in _specs) ...[
          BottomSheet.validatedTextFormField(context: context,
            controller:_fields[spec.$1]!,
            keyboardType:spec.$3,
            textCapitalization:spec.$3==TextInputType.emailAddress||spec.$3==TextInputType.url?TextCapitalization.none:TextCapitalization.sentences,
            maxLines:spec.$1=='notes'||spec.$1=='address'?2:1,
            decoration:BottomSheet.fieldDecoration(context, InputDecoration(labelText:spec.$2,), multiline: spec.$1=='notes'||spec.$1=='address'),
            validator:spec.$1=='name'?(v)=>v==null||v.trim().isEmpty?'Required':null:null,
          ),
          const SizedBox(height: BottomSheet.fieldVerticalGap),
          if(widget.kind=='Label' && spec.$1=='name') ...[
            BottomSheet.validatedDropdownFormField<String?>(context: context,
              initialValue:_companyId,
              isExpanded:true,
              decoration:BottomSheet.fieldDecoration(context, InputDecoration(labelText:appText(context, 'Company', 'Company'),)),
              items:[
                DropdownMenuItem<String?>(value:null,child:Text(appText(context, 'Select Company', 'Select Company'))),
                ..._availableCompanies.map((c)=>DropdownMenuItem<String?>(value:c['id'].toString(),child:Text(c['name'].toString()))),
              ],
              onChanged:(value)=>setState(()=>_companyId=value),
              validator:(value)=>value==null?'Required':null,
            ),
            const SizedBox(height: BottomSheet.fieldVerticalGap),
          ],
        ],
      ])),
      const Divider(height:1),
      Padding(padding:const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal,12,AppPagePadding.defaultHorizontal,16),child:SizedBox(width:double.infinity,child:FilledButton.icon(
        onPressed:_saving?null:_submit,
        icon:_saving?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.save_outlined),
        label:Text(_saving?appText(context, 'Saving…', 'Saving…'):'${appText(context, 'Save', 'Save')} ${appText(context, widget.kind, widget.kind)}'),
      ))),
    ]),
  );
}
