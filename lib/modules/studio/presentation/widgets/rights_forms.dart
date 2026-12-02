import 'package:flutter/material.dart';
import '../../../space/services/agreement_territory_service.dart';

typedef RightsFormSave = Future<void> Function(Map<String, Object?> values);

class RightsForms extends StatefulWidget {
  const RightsForms({super.key, required this.kind, required this.holders, required this.onSave, this.initialValues = const {}, this.isEditing = false});
  final String kind;
  final List<Map<String, Object?>> holders;
  final RightsFormSave onSave;
  final Map<String, Object?> initialValues;
  final bool isEditing;

  @override
  State<RightsForms> createState() => _RightsFormsState();
}

class _RightsFormsState extends State<RightsForms> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _notes = TextEditingController();
  final _assetType = TextEditingController(text: 'release_track');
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
    final values = widget.initialValues;
    _name.text = values['name']?.toString() ?? '';
    _contact.text = values['contact']?.toString() ?? '';
    _notes.text = values['notes']?.toString() ?? '';
    _assetType.text = values['assetType']?.toString() ?? 'release_track';
    _assetId.text = values['assetId']?.toString() ?? '';
    _share.text = values['share']?.toString() ?? '';
    _territory.text = values['territory']?.toString() ?? 'Worldwide';
    _start.text = values['startDate'] == null ? '' : (_parseDateValue(values['startDate'].toString()) == null ? '' : _displayDate(_parseDateValue(values['startDate'].toString())!));
    _end.text = values['endDate'] == null ? '' : (_parseDateValue(values['endDate'].toString()) == null ? '' : _displayDate(_parseDateValue(values['endDate'].toString())!));
    _licensor.text = values['licensor']?.toString() ?? '';
    _licensee.text = values['licensee']?.toString() ?? '';
    _usage.text = values['usage']?.toString() ?? '';
    _claimant.text = values['claimant']?.toString() ?? '';
    _respondent.text = values['respondent']?.toString() ?? '';
    _title.text = values['title']?.toString() ?? '';
    _description.text = values['description']?.toString() ?? '';
    _holderType = values['holderType']?.toString() ?? 'individual';
    _holderId = values['holderId']?.toString() ??
        (widget.holders.isNotEmpty ? widget.holders.first['id'].toString() : null);
    _claimType = values['claimType']?.toString() ?? 'copyright';
    _priority = values['priority']?.toString() ?? 'normal';
    _licenseStatus = values['licenseStatus']?.toString() ?? 'active';
    _exclusive = values['exclusive'] == true || values['exclusive'] == 1;
  }

  @override
  void dispose() {
    for (final c in [_name,_contact,_notes,_assetType,_assetId,_share,_territory,
      _start,_end,_licensor,_licensee,_usage,_claimant,_respondent,_title,_description]) { c.dispose(); }
    super.dispose();
  }

  DateTime? _parseDateValue(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text) ??
        (() {
          final parts = text.split('/');
          if (parts.length != 3) return null;
          final day = int.tryParse(parts[0]);
          final month = int.tryParse(parts[1]);
          final year = int.tryParse(parts[2]);
          if (month == null || day == null || year == null) return null;
          return DateTime.tryParse('${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}');
        })();
  }

  String _displayDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year.toString().padLeft(4, '0')}';

  String _storedDate(String value) {
    final date = _parseDateValue(value);
    if (date == null) return '';
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final now = DateTime.now();
    final initial = _parseDateValue(controller.text) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => controller.text = _displayDate(picked));
    }
  }

  Widget _dateField(TextEditingController controller, String label,
      {bool required = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      readOnly: true,
      onTap: () => _pickDate(controller),
      decoration: InputDecoration(
        labelText: label,
        hintText: 'DD/MM/YYYY',
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: 'Choose date',
          onPressed: () => _pickDate(controller),
          icon: const Icon(Icons.calendar_today_outlined),
        ),
      ),
      validator: (value) =>
          required && (value == null || value.trim().isEmpty) ? 'Required' : null,
    ),
  );

  Widget _field(TextEditingController c, String label, {bool required = true, int lines = 1, TextInputType? keyboard}) =>
    Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(
      controller: c, maxLines: lines, keyboardType: keyboard,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
    ));

  Widget _dropdown<T>(String label, T? value, List<DropdownMenuItem<T>> items, ValueChanged<T?> change) =>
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
          _dropdown<String>('Holder type', _holderType, const [
            DropdownMenuItem(value: 'individual', child: Text('Individual')),
            DropdownMenuItem(value: 'business', child: Text('Business')),
          ], (v) => setState(() => _holderType = v ?? 'individual')),
          _field(_contact, 'Contact details', required: false),
          _field(_notes, 'Notes', required: false, lines: 3),
        ];
      case 'Ownership':
        return [
          if (widget.holders.isEmpty) const Text('Add a rights holder first.'),
          _dropdown<String>('Rights holder', _holderId, widget.holders.map((h) =>
            DropdownMenuItem<String>(value: h['id'].toString(), child: Text(h['name'].toString()))).toList(),
            (v) => setState(() => _holderId = v)),
          _assetTypeDropdown(const ['release_track', 'release', 'composition']),
          _field(_assetId, 'Catalogue asset ID'),
          _field(_share, 'Ownership share (%)', keyboard: const TextInputType.numberWithOptions(decimal: true)),
          _territoryField(),
          _dateField(_start, 'Start date'),
          _dateField(_end, 'End date'),
          _field(_notes, 'Notes', required: false, lines: 3),
        ];
      case 'License':
        return [
          _assetTypeDropdown(const ['release_track', 'release', 'composition']),
          _field(_assetId, 'Catalogue asset ID'),
          _field(_licensor, 'Licensor'),
          _field(_licensee, 'Licensee'),
          _field(_usage, 'Usage type'),
          _territoryField(),
          _dateField(_start, 'Start date'),
          _dateField(_end, 'End date'),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Exclusive license'),
            value: _exclusive, onChanged: (v) => setState(() => _exclusive = v)),
          _dropdown<String>('License status', _licenseStatus, const [
            DropdownMenuItem(value: 'active', child: Text('Active')),
            DropdownMenuItem(value: 'expired', child: Text('Expired')),
            DropdownMenuItem(value: 'terminated', child: Text('Terminated')),
          ], (v) => setState(() => _licenseStatus = v ?? 'active')),
          _field(_notes, 'Notes', required: false, lines: 3),
        ];
      default:
        return [
          _dropdown<String>('Claim type', _claimType, const [
            DropdownMenuItem(value: 'ownership', child: Text('Ownership')),
            DropdownMenuItem(value: 'copyright', child: Text('Copyright')),
            DropdownMenuItem(value: 'license', child: Text('License')),
            DropdownMenuItem(value: 'content_match', child: Text('Content match')),
            DropdownMenuItem(value: 'other', child: Text('Other')),
          ], (v) => setState(() => _claimType = v ?? 'copyright')),
          _assetTypeDropdown(const ['release_track', 'release', 'video', 'composition']),
          _field(_assetId, 'Catalogue asset ID'),
          _field(_claimant, 'Claimant name'),
          _field(_respondent, 'Respondent name', required: false),
          _field(_title, 'Claim title'),
          _field(_description, 'Claim description and basis', lines: 4),
          _dropdown<String>('Priority', _priority, const [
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
    'startDate': _storedDate(_start.text), 'endDate': _storedDate(_end.text),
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
    if (widget.kind == 'Ownership') {
      final share = double.tryParse(_share.text.trim());
      if (share == null || !share.isFinite || share <= 0 || share > 100) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ownership share must be greater than 0 and at most 100%.')));
        return;
      }
    }
    if (widget.kind == 'Ownership' || widget.kind == 'License') {
      final start = _parseDateValue(_start.text);
      final end = _parseDateValue(_end.text);
      if (start != null && end != null && end.isBefore(start)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('End date cannot be before start date.')));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(_values());
      if (!mounted || widget.isEditing) return;
      for (final c in [_name,_contact,_notes,_assetId,_share,_start,_end,_licensor,
        _licensee,_usage,_claimant,_respondent,_title,_description]) { c.clear(); }
      _assetType.text = 'release_track'; _territory.text = 'Worldwide';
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
          label: Text(_saving ? 'Saving…' : widget.isEditing ? 'Save changes' : 'Save record'),
        ))),
    ]),
  );
}

class HolderForm extends RightsForms {
  const HolderForm({Key? key, required List<Map<String,Object?>> holders, required RightsFormSave onSave})
      : super(key:key,kind:'Holder',holders:holders,onSave:onSave);
}
class OwnershipForm extends RightsForms {
  const OwnershipForm({Key? key, required List<Map<String,Object?>> holders, required RightsFormSave onSave})
      : super(key:key,kind:'Ownership',holders:holders,onSave:onSave);
}
class LicenseForm extends RightsForms {
  const LicenseForm({Key? key, required List<Map<String,Object?>> holders, required RightsFormSave onSave})
      : super(key:key,kind:'License',holders:holders,onSave:onSave);
}
class ClaimForm extends RightsForms {
  const ClaimForm({Key? key, required List<Map<String,Object?>> holders, required RightsFormSave onSave})
      : super(key:key,kind:'Claim',holders:holders,onSave:onSave);
}
