import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

typedef StudioPlusFormSave = Future<void> Function(Map<String, Object?> values);

class StudioCataloguePlusForm extends StatefulWidget {
  const StudioCataloguePlusForm({
    super.key,
    required this.kind,
    required this.artists,
    required this.labels,
    required this.companies,
    required this.distributors,
    required this.releases,
    required this.onSave,
  });

  final String kind;
  final List<Map<String, Object?>> artists;
  final List<Map<String, Object?>> labels;
  final List<Map<String, Object?>> companies;
  final List<Map<String, Object?>> distributors;
  final List<Map<String, Object?>> releases;
  final StudioPlusFormSave onSave;

  @override
  State<StudioCataloguePlusForm> createState() => _StudioCataloguePlusFormState();
}

class _StudioCataloguePlusFormState extends State<StudioCataloguePlusForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _legal = TextEditingController();
  final _notes = TextEditingController();
  final _website = TextEditingController();
  final _contact = TextEditingController();
  final _date = TextEditingController();
  final _upc = TextEditingController();
  final _isrc = TextEditingController();
  final _assetType = TextEditingController(text: 'track');
  final _assetId = TextEditingController();
  final _payee = TextEditingController();
  final _periodStart = TextEditingController();
  final _periodEnd = TextEditingController();
  final _gross = TextEditingController();
  final _deductions = TextEditingController(text: '0');
  final _currency = TextEditingController(text: 'USD');
  final _paidAt = TextEditingController();
  final _reference = TextEditingController();
  String _releaseType = 'single';
  String _partnerType = 'company';
  String _status = 'pending';
  String? _releaseId;
  String? _labelId;
  String? _companyId;
  String? _distributorId;
  String? _artworkPath;
  final Map<String, Set<String>> _credits = {
    'primary': {}, 'featured': {}, 'lyricist': {}, 'composer': {},
  };
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name,_legal,_notes,_website,_contact,_date,_upc,_isrc,
      _assetType,_assetId,_payee,_periodStart,_periodEnd,_gross,_deductions,
      _currency,_paidAt,_reference]) { c.dispose(); }
    super.dispose();
  }

  Widget _field(TextEditingController c, String label, {bool required = false,
    int lines = 1, TextInputType? keyboard}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c, maxLines: lines, keyboardType: keyboard,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );

  Widget _dropdown<T>(String label, T? value, List<DropdownMenuItem<T>> items,
      ValueChanged<T?> onChanged) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<T>(
      initialValue: value, isExpanded: true,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: items, onChanged: onChanged,
    ),
  );

  Future<void> _pickArtwork() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 92);
    if (file != null && mounted) setState(() => _artworkPath = file.path);
  }

  List<Widget> _creditFields() => [
    const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Artist credits',
      style: TextStyle(fontWeight: FontWeight.w600))),
    for (final role in _credits.keys)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(role[0].toUpperCase() + role.substring(1)),
        subtitle: Text('${_credits[role]!.length} selected'),
        children: widget.artists.map((artist) {
          final id = artist['id'].toString();
          return CheckboxListTile(
            dense: true, contentPadding: EdgeInsets.zero,
            title: Text(artist['display_name'].toString()),
            value: _credits[role]!.contains(id),
            onChanged: (checked) => setState(() {
              if (checked == true) { _credits[role]!.add(id); }
              else { _credits[role]!.remove(id); }
            }),
          );
        }).toList(),
      ),
  ];

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Artist':
        return [_field(_name, 'Artist name', required: true),
          _field(_legal, 'Legal name (optional)'), _field(_notes, 'Notes', lines: 3)];
      case 'Label':
        return [_field(_name, 'Label name', required: true), _field(_notes, 'Notes', lines: 3)];
      case 'Partner':
        return [
          _dropdown<String>('Partner type', _partnerType, const [
            DropdownMenuItem(value: 'company', child: Text('Company')),
            DropdownMenuItem(value: 'distributor', child: Text('Distributor')),
          ], (v) => setState(() => _partnerType = v ?? 'company')),
          _field(_name, 'Name', required: true),
          if (_partnerType == 'distributor') ...[
            _field(_website, 'Website', required: true, keyboard: TextInputType.url),
            _field(_contact, 'Contact details', required: true),
          ],
          _field(_notes, 'Notes', required: true, lines: 3),
        ];
      case 'Release':
        return [
          _field(_name, 'Release title', required: true),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Release artwork',
            style: TextStyle(fontWeight: FontWeight.w600))),
          if (_artworkPath != null)
            ClipRRect(borderRadius: BorderRadius.circular(12),
              child: Image.file(File(_artworkPath!), height: 170, fit: BoxFit.contain)),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _pickArtwork,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(_artworkPath == null ? 'Choose artwork' : 'Change artwork'))),
            if (_artworkPath != null) IconButton(onPressed: () => setState(() => _artworkPath = null),
              icon: const Icon(Icons.delete_outline)),
          ]),
          _dropdown<String>('Release type', _releaseType, const [
            DropdownMenuItem(value: 'single', child: Text('Single')),
            DropdownMenuItem(value: 'ep', child: Text('EP')),
            DropdownMenuItem(value: 'album', child: Text('Album')),
            DropdownMenuItem(value: 'compilation', child: Text('Compilation')),
            DropdownMenuItem(value: 'other', child: Text('Other')),
          ], (v) => setState(() => _releaseType = v ?? 'single')),
          _field(_date, 'Release date (YYYY-MM-DD)'),
          _field(_upc, 'UPC / EAN', keyboard: TextInputType.number),
          _dropdown<String?>('Label (optional)', _labelId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No label')),
            ...widget.labels.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _labelId = v)),
          _dropdown<String?>('Company (optional)', _companyId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No company')),
            ...widget.companies.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _companyId = v)),
          _dropdown<String?>('Distributor (optional)', _distributorId, [
            const DropdownMenuItem<String?>(value: null, child: Text('No distributor')),
            ...widget.distributors.map((r) => DropdownMenuItem<String?>(value: r['id'].toString(),
              child: Text(r['name'].toString()))),
          ], (v) => setState(() => _distributorId = v)),
          _field(_notes, 'Notes', lines: 3), ..._creditFields(),
        ];
      case 'Track':
        return [
          _field(_name, 'Track title', required: true),
          _dropdown<String?>('Release', _releaseId, widget.releases.map((r) =>
            DropdownMenuItem<String?>(value: r['id'].toString(), child: Text(r['title'].toString()))).toList(),
            (v) => setState(() => _releaseId = v)),
          _field(_isrc, 'ISRC (optional)'), _field(_notes, 'Notes', lines: 3),
          if (widget.releases.isEmpty)
            const Text('Create a release before adding a track.'),
          ..._creditFields(),
        ];
      case 'Royalty':
        return [
          _field(_assetType, 'Asset type (track / release / composition)', required: true),
          _field(_assetId, 'Catalogue asset ID', required: true),
          _field(_payee, 'Payee / rights holder', required: true),
          _field(_periodStart, 'Period start (YYYY-MM-DD)'),
          _field(_periodEnd, 'Period end (YYYY-MM-DD)'),
          _field(_gross, 'Gross amount', required: true,
            keyboard: const TextInputType.numberWithOptions(decimal: true)),
          _field(_deductions, 'Deductions', required: true,
            keyboard: const TextInputType.numberWithOptions(decimal: true)),
          _field(_currency, 'Currency code', required: true),
          _dropdown<String>('Status', _status, const [
            DropdownMenuItem(value: 'pending', child: Text('Pending')),
            DropdownMenuItem(value: 'approved', child: Text('Approved')),
            DropdownMenuItem(value: 'paid', child: Text('Paid')),
            DropdownMenuItem(value: 'disputed', child: Text('Disputed')),
          ], (v) => setState(() => _status = v ?? 'pending')),
          _field(_paidAt, 'Paid date (required when status is Paid)', required: _status == 'paid'),
          _field(_reference, 'Payment reference', required: true), _field(_notes, 'Notes', required: true, lines: 3),
        ];
      default:
        return const [];
    }
  }

  Map<String, Object?> _values() => {
    'name': _name.text.trim(), 'legal': _legal.text.trim(), 'notes': _notes.text.trim(),
    'website': _website.text.trim(), 'contact': _contact.text.trim(),
    'partnerType': _partnerType, 'releaseType': _releaseType,
    'date': _date.text.trim(), 'upc': _upc.text.trim(), 'labelId': _labelId,
    'companyId': _companyId, 'distributorId': _distributorId, 'artworkPath': _artworkPath,
    'credits': _credits.map((k,v) => MapEntry(k, v.toList())),
    'releaseId': _releaseId, 'isrc': _isrc.text.trim(),
    'assetType': _assetType.text.trim(), 'assetId': _assetId.text.trim(),
    'payee': _payee.text.trim(), 'periodStart': _periodStart.text.trim(),
    'periodEnd': _periodEnd.text.trim(), 'gross': _gross.text.trim(),
    'deductions': _deductions.text.trim(), 'currency': _currency.text.trim(),
    'status': _status, 'paidAt': _paidAt.text.trim(),
    'reference': _reference.text.trim(),
  };

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (widget.kind == 'Track' && _releaseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a release.')));
      return;
    }
    if (widget.kind == 'Release' && _date.text.trim().isNotEmpty &&
        DateTime.tryParse(_date.text.trim()) == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Use YYYY-MM-DD for release date.')));
      return;
    }
    if (widget.kind == 'Royalty') {
      if (double.tryParse(_gross.text.trim()) == null || double.tryParse(_deductions.text.trim()) == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid royalty amounts.')));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(_values());
      if (!mounted) return;
      _formKey.currentState!.reset();
      for (final c in [_name,_legal,_notes,_website,_contact,_date,_upc,_isrc,
        _assetId,_payee,_periodStart,_periodEnd,_gross,_paidAt,_reference]) { c.clear(); }
      _deductions.text = '0';
      _releaseId = null; _artworkPath = null;
      for (final ids in _credits.values) { ids.clear(); }
      setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _formKey,
    child: Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
        children: _fields())),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : 'Save ${widget.kind}'),
        ))),
    ]),
  );
}


class StudioArtistPlusForm extends StudioCataloguePlusForm {
  const StudioArtistPlusForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required StudioPlusFormSave onSave})
      : super(key:key,kind:'Artist',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class StudioLabelPlusForm extends StudioCataloguePlusForm {
  const StudioLabelPlusForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required StudioPlusFormSave onSave})
      : super(key:key,kind:'Label',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class StudioPartnerPlusForm extends StudioCataloguePlusForm {
  const StudioPartnerPlusForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required StudioPlusFormSave onSave})
      : super(key:key,kind:'Partner',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class StudioReleasePlusForm extends StudioCataloguePlusForm {
  const StudioReleasePlusForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required StudioPlusFormSave onSave})
      : super(key:key,kind:'Release',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class StudioRoyaltyPlusForm extends StudioCataloguePlusForm {
  const StudioRoyaltyPlusForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required StudioPlusFormSave onSave})
      : super(key:key,kind:'Royalty',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}
class StudioTrackPlusForm extends StudioCataloguePlusForm {
  const StudioTrackPlusForm({Key? key, required List<Map<String,Object?>> artists,
    required List<Map<String,Object?>> labels, required List<Map<String,Object?>> companies,
    required List<Map<String,Object?>> distributors, required List<Map<String,Object?>> releases,
    required StudioPlusFormSave onSave})
      : super(key:key,kind:'Track',artists:artists,labels:labels,companies:companies,
          distributors:distributors,releases:releases,onSave:onSave);
}

class StudioRightsPlusForm extends StatefulWidget {
  const StudioRightsPlusForm({super.key, required this.kind, required this.holders, required this.onSave});
  final String kind;
  final List<Map<String, Object?>> holders;
  final StudioPlusFormSave onSave;

  @override
  State<StudioRightsPlusForm> createState() => _StudioRightsPlusFormState();
}

class _StudioRightsPlusFormState extends State<StudioRightsPlusForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _notes = TextEditingController();
  final _assetType = TextEditingController(text: 'track');
  final _assetId = TextEditingController();
  final _share = TextEditingController();
  final _territory = TextEditingController(text: 'Worldwide');
  final _start = TextEditingController();
  final _end = TextEditingController();
  final _licensor = TextEditingController();
  final _licensee = TextEditingController();
  final _usage = TextEditingController();
  final _claimant = TextEditingController();
  final _respondent = TextEditingController();
  final _title = TextEditingController();
  final _description = TextEditingController();
  String _holderType = 'individual';
  String? _holderId;
  String _claimType = 'copyright';
  String _priority = 'normal';
  String _licenseStatus = 'active';
  bool _exclusive = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.holders.isNotEmpty) _holderId = widget.holders.first['id'].toString();
  }

  @override
  void dispose() {
    for (final c in [_name,_contact,_notes,_assetType,_assetId,_share,_territory,
      _start,_end,_licensor,_licensee,_usage,_claimant,_respondent,_title,_description]) { c.dispose(); }
    super.dispose();
  }

  Widget _field(TextEditingController c, String label, {bool required = true, int lines = 1, TextInputType? keyboard}) =>
    Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(
      controller: c, maxLines: lines, keyboardType: keyboard,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
    ));

  Widget _select<T>(String label, T? value, List<DropdownMenuItem<T>> items, ValueChanged<T?> change) =>
    Padding(padding: const EdgeInsets.only(bottom: 12), child: DropdownButtonFormField<T>(
      initialValue: value, isExpanded: true,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: items, onChanged: change,
    ));

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Holder':
        return [
          _field(_name, 'Rights holder name'),
          _select<String>('Holder type', _holderType, const [
            DropdownMenuItem(value: 'individual', child: Text('Individual')),
            DropdownMenuItem(value: 'business', child: Text('Business')),
          ], (v) => setState(() => _holderType = v ?? 'individual')),
          _field(_contact, 'Contact details', required: false),
          _field(_notes, 'Notes', required: false, lines: 3),
        ];
      case 'Ownership':
        return [
          if (widget.holders.isEmpty) const Text('Add a rights holder first.'),
          _select<String>('Rights holder', _holderId, widget.holders.map((h) =>
            DropdownMenuItem<String>(value: h['id'].toString(), child: Text(h['name'].toString()))).toList(),
            (v) => setState(() => _holderId = v)),
          _field(_assetType, 'Asset type (track / release / composition)'),
          _field(_assetId, 'Catalogue asset ID'),
          _field(_share, 'Ownership share (%)', keyboard: const TextInputType.numberWithOptions(decimal: true)),
          _field(_territory, 'Territory'),
          _field(_start, 'Start date (YYYY-MM-DD)', required: false),
          _field(_end, 'End date (YYYY-MM-DD)', required: false),
          _field(_notes, 'Notes', required: false, lines: 3),
        ];
      case 'License':
        return [
          _field(_assetType, 'Asset type (track / release / composition)'),
          _field(_assetId, 'Catalogue asset ID'),
          _field(_licensor, 'Licensor'),
          _field(_licensee, 'Licensee'),
          _field(_usage, 'Usage type'),
          _field(_territory, 'Territory'),
          _field(_start, 'Start date (YYYY-MM-DD)', required: false),
          _field(_end, 'End date (YYYY-MM-DD)', required: false),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Exclusive license'),
            value: _exclusive, onChanged: (v) => setState(() => _exclusive = v)),
          _select<String>('License status', _licenseStatus, const [
            DropdownMenuItem(value: 'active', child: Text('Active')),
            DropdownMenuItem(value: 'expired', child: Text('Expired')),
            DropdownMenuItem(value: 'terminated', child: Text('Terminated')),
          ], (v) => setState(() => _licenseStatus = v ?? 'active')),
          _field(_notes, 'Notes', required: false, lines: 3),
        ];
      default:
        return [
          _select<String>('Claim type', _claimType, const [
            DropdownMenuItem(value: 'ownership', child: Text('Ownership')),
            DropdownMenuItem(value: 'copyright', child: Text('Copyright')),
            DropdownMenuItem(value: 'license', child: Text('License')),
            DropdownMenuItem(value: 'content_match', child: Text('Content match')),
            DropdownMenuItem(value: 'other', child: Text('Other')),
          ], (v) => setState(() => _claimType = v ?? 'copyright')),
          _field(_assetType, 'Asset type (track / release / video / composition)'),
          _field(_assetId, 'Catalogue asset ID'),
          _field(_claimant, 'Claimant name'),
          _field(_respondent, 'Respondent name', required: false),
          _field(_title, 'Claim title'),
          _field(_description, 'Claim description and basis', lines: 4),
          _select<String>('Priority', _priority, const [
            DropdownMenuItem(value: 'low', child: Text('Low')),
            DropdownMenuItem(value: 'normal', child: Text('Normal')),
            DropdownMenuItem(value: 'high', child: Text('High')),
            DropdownMenuItem(value: 'urgent', child: Text('Urgent')),
          ], (v) => setState(() => _priority = v ?? 'normal')),
        ];
    }
  }

  Map<String, Object?> _values() => {
    'name': _name.text.trim(), 'contact': _contact.text.trim(), 'notes': _notes.text.trim(),
    'holderType': _holderType, 'holderId': _holderId,
    'assetType': _assetType.text.trim(), 'assetId': _assetId.text.trim(),
    'share': _share.text.trim(), 'territory': _territory.text.trim(),
    'startDate': _start.text.trim(), 'endDate': _end.text.trim(),
    'licensor': _licensor.text.trim(), 'licensee': _licensee.text.trim(),
    'usage': _usage.text.trim(), 'exclusive': _exclusive, 'licenseStatus': _licenseStatus,
    'claimType': _claimType, 'claimant': _claimant.text.trim(),
    'respondent': _respondent.text.trim(), 'title': _title.text.trim(),
    'description': _description.text.trim(), 'priority': _priority,
  };

  Future<void> _submit() async {
    if (!_key.currentState!.validate()) return;
    if (widget.kind == 'Ownership' && _holderId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add a rights holder first.')));
      return;
    }
    if (widget.kind == 'Ownership' && double.tryParse(_share.text.trim()) == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid ownership percentage.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(_values());
      if (!mounted) return;
      for (final c in [_name,_contact,_notes,_assetId,_share,_start,_end,_licensor,
        _licensee,_usage,_claimant,_respondent,_title,_description]) { c.clear(); }
      _assetType.text = 'track'; _territory.text = 'Worldwide';
      setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _key,
    child: Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 16), children: _fields())),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : 'Save record'),
        ))),
    ]),
  );
}

class StudioRightsHolderPlusForm extends StudioRightsPlusForm {
  const StudioRightsHolderPlusForm({Key? key, required List<Map<String,Object?>> holders, required StudioPlusFormSave onSave})
      : super(key:key,kind:'Holder',holders:holders,onSave:onSave);
}
class StudioRightsOwnershipPlusForm extends StudioRightsPlusForm {
  const StudioRightsOwnershipPlusForm({Key? key, required List<Map<String,Object?>> holders, required StudioPlusFormSave onSave})
      : super(key:key,kind:'Ownership',holders:holders,onSave:onSave);
}
class StudioRightsLicensePlusForm extends StudioRightsPlusForm {
  const StudioRightsLicensePlusForm({Key? key, required List<Map<String,Object?>> holders, required StudioPlusFormSave onSave})
      : super(key:key,kind:'License',holders:holders,onSave:onSave);
}
class StudioRightsClaimPlusForm extends StudioRightsPlusForm {
  const StudioRightsClaimPlusForm({Key? key, required List<Map<String,Object?>> holders, required StudioPlusFormSave onSave})
      : super(key:key,kind:'Claim',holders:holders,onSave:onSave);
}
