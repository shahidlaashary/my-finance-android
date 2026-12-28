import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/work/services/agreement_territory_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';

typedef RightsFormSave = Future<void> Function(Map<String, Object?> values);

/// Shared add/edit forms for rights holders, ownership, licenses, claims and territories.
class RightsForms extends StatefulWidget {
  const RightsForms({super.key, required this.kind, required this.holders, required this.onSave, this.onKindChanged, this.initialValues = const {}, this.isEditing = false});
  final String kind;
  final List<Map<String, Object?>> holders;
  final RightsFormSave onSave;
  final ValueChanged<String>? onKindChanged;
  final Map<String, Object?> initialValues;
  final bool isEditing;

  @override
  State<RightsForms> createState() => _RightsFormsState();
}

class _RightsFormsState extends State<RightsForms> {
  String _t(String value) => appText(context, value, const {
    'Release Track': 'ریلیز ٹریک',
    'Release': 'ریلیز',
    'Video': 'ویڈیو',
    'Composition': 'کمپوزیشن',
    'Required': 'ضروری ہے',
    'Invalid': 'غلط',
    'DD/MM/YYYY': 'DD/MM/YYYY',
    'Choose date': 'تاریخ منتخب کریں',
    'Territory': 'علاقہ',
    'Worldwide': 'دنیا بھر میں',
    'Select Territories': 'علاقے منتخب کریں',
    'Search continents or countries': 'براعظم یا ممالک تلاش کریں',
    'selected': 'منتخب',
    'Cancel': 'منسوخ کریں',
    'Apply': 'لاگو کریں',
    'Asset type': 'اثاثے کی قسم',
    'Rights Holder type': 'حقوق کے مالک کی قسم',
    'Individual': 'انفرادی',
    'Business': 'کاروبار',
    'Rights Holder name': 'حقوق کے مالک کا نام',
    'Contact details': 'رابطے کی تفصیلات',
    'Notes': 'نوٹس',
    'Rights Holder': 'حقوق کا مالک',
    'Catalog asset ID': 'کیٹلاگ اثاثہ ID',
    'Ownership share (%)': 'ملکیتی حصہ (%)',
    'Ownership share must be greater than 0 and at most 100%.': 'ملکیتی حصہ 0 سے زیادہ اور 100 فیصد سے کم یا برابر ہونا چاہیے۔',
    'Start date': 'آغاز کی تاریخ',
    'End date': 'اختتامی تاریخ',
    'End date cannot be before start date.': 'اختتامی تاریخ، آغاز کی تاریخ سے پہلے نہیں ہو سکتی۔',
    'Licensor': 'لائسنس دینے والا',
    'Licensee': 'لائسنس لینے والا',
    'License status': 'لائسنس کی حیثیت',
    'Active': 'فعال',
    'Expired': 'میعاد ختم',
    'Terminated': 'ختم شدہ',
    'Exclusive\\nLicense': 'خصوصی لائسنس',
    'Usage type': 'استعمال کی قسم',
    'Claim type': 'دعویٰ کی قسم',
    'Ownership': 'ملکیت',
    'Copyright': 'کاپی رائٹ',
    'License': 'لائسنس',
    'Content match': 'مواد کی مماثلت',
    'Other': 'دیگر',
    'Priority': 'ترجیح',
    'Low': 'کم',
    'Normal': 'معمول',
    'High': 'زیادہ',
    'Urgent': 'فوری',
    'Claimant name': 'دعویٰ کنندہ کا نام',
    'Respondent name': 'جواب دہندہ کا نام',
    'Claim title': 'دعویٰ کا عنوان',
    'Claim description and basis': 'دعویٰ کی تفصیل اور بنیاد',
    'Add a rights holder first.': 'پہلے حقوق کا مالک شامل کریں۔',
    'Save failed': 'محفوظ نہیں ہو سکا',
    'Claim': 'دعویٰ',
    'Saving…': 'محفوظ کیا جا رہا ہے…',
    'Save changes': 'تبدیلیاں محفوظ کریں',
    'Save record': 'ریکارڈ محفوظ کریں',
  }[value] ?? value);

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
  bool _showValidationErrors = false;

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

  String _assetTypeLabel(String type) {
    switch (type) {
      case 'release_track': return _t('Release Track');
      case 'release': return _t('Release');
      case 'video': return _t('Video');
      case 'composition': return _t('Composition');
      default: return type.replaceAll('_', ' ').toUpperCase();
    }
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
      {bool required = false, String? Function(String?)? validator}) {
    final currentError = _showValidationErrors
        ? (validator?.call(controller.text) ??
            (required && controller.text.trim().isEmpty ? _t('Required') : null))
        : null;
    final hasError = currentError != null;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(color: hasError ? errorColor : Theme.of(context).colorScheme.outline));
    return Padding(
    padding: EdgeInsets.zero,
    child: TextFormField(
      controller: controller,
      readOnly: true,
      onTap: () => _pickDate(controller),
      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
        labelText: hasError ? (controller.text.trim().isEmpty ? _t('Required') : _t('Invalid')) : _t(label),
        labelStyle: hasError ? TextStyle(color: errorColor) : null,
        floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
        border: outline, enabledBorder: outline,
        focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: hasError ? errorColor : Theme.of(context).colorScheme.primary)),
        errorStyle: const TextStyle(height: 0, fontSize: 0),
        hintText: _t('DD/MM/YYYY'),
        constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        suffixIcon: IconButton(
          tooltip: _t('Choose date'),
          onPressed: () => _pickDate(controller),
          icon: const Icon(Icons.calendar_today_outlined),
        ),
      )),
      validator: validator ?? (value) =>
          required && (value == null || value.trim().isEmpty) ? _t('Required') : null,
    ),
  );
  }

  Widget _territoryField() => Padding(
    padding: EdgeInsets.zero,
    child: InkWell(
      onTap: _selectTerritories,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
          labelText: _t('Territory'),
          border: OutlineInputBorder(),
          constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          suffixIcon: Icon(Icons.arrow_drop_down),
        )),
        child: Text(
          _territory.text.trim().isEmpty ? _t('Worldwide') : _territory.text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ),
  );

  Future<void> _selectTerritories() async {
    final selected = _territory.text.trim().isEmpty || _territory.text.trim() == 'Worldwide'
        ? <String>{'Worldwide'}
        : _territory.text.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toSet();
    final searchController = TextEditingController();
    final territoryRows = await RightsManagementService().territories();
    final regionNames = territoryRows
        .where((row) => row['territory_type'] == 'region')
        .map((row) => row['name'].toString()).toList();
    final regions = regionNames.map((region) => MapEntry(
      region,
      territoryRows.where((row) => row['territory_type'] == 'country' &&
          row['parent_region']?.toString() == region)
          .map((row) => row['name'].toString()).toList(),
    )).toList();
    try {
      final result = await showDialog<Set<String>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final query = searchController.text.trim().toLowerCase();
            final worldwideMatches = 'worldwide'.contains(query);
            final visibleRegions = regions.where((entry) =>
                entry.key.toLowerCase().contains(query) ||
                entry.value.any((country) => country.toLowerCase().contains(query))).toList();

            void toggleCountry(String name, bool? value) {
              setDialogState(() {
                if (name == 'Worldwide' && value == true) {
                  selected..clear()..add('Worldwide');
                  return;
                }
                selected.remove('Worldwide');
                if (value == true) {
                  selected.add(name);
                } else {
                  selected.remove(name);
                }
                if (selected.isEmpty) selected.add('Worldwide');
              });
            }

            return AlertDialog(
              title: Text(_t('Select Territories')),
              content: SizedBox(
                width: 420,
                height: 460,
                child: Column(children: [
                  TextField(
                    controller: searchController,
                    decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                      hintText: _t('Search continents or countries'),
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          searchController.clear();
                          setDialogState(() {});
                        },
                      ),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    )),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 8),
                  Expanded(child: ListView(children: [
                    if (worldwideMatches)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(_t('Worldwide'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        value: selected.contains('Worldwide'),
                        onChanged: (value) => toggleCountry('Worldwide', value),
                      ),
                    ...visibleRegions.map((entry) {
                      final region = entry.key;
                      final countries = entry.value.where((country) =>
                          query.isEmpty ||
                          region.toLowerCase().contains(query) ||
                          country.toLowerCase().contains(query)).toList();
                      final allSelected = selected.contains(region) ||
                          (entry.value.isNotEmpty && entry.value.every(selected.contains));
                      final someSelected = selected.contains(region) ||
                          entry.value.any(selected.contains);
                      return ExpansionTile(
                        key: PageStorageKey<String>('rights-territory-$region'),
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(left: 12),
                        initiallyExpanded: query.isNotEmpty,
                        title: Text(region, style: const TextStyle(fontWeight: FontWeight.w600)),
                        leading: Checkbox(
                          value: allSelected ? true : (someSelected ? null : false),
                          tristate: true,
                          onChanged: (value) {
                            setDialogState(() {
                              selected.remove('Worldwide');
                              if (value == true) {
                                selected.removeWhere(entry.value.contains);
                                selected.add(region);
                              } else {
                                selected.remove(region);
                                selected.removeWhere(entry.value.contains);
                              }
                              if (selected.isEmpty) selected.add('Worldwide');
                            });
                          },
                        ),
                        children: countries.map((country) => CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(country),
                          value: selected.contains(region) || selected.contains(country),
                          onChanged: (value) {
                            if (selected.remove(region)) {
                              selected.addAll(entry.value.where((item) => item != country));
                            }
                            toggleCountry(country, value);
                          },
                        )).toList(),
                      );
                    }),
                  ])),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      selected.contains('Worldwide') ? _t('Worldwide') : selected.length.toString() + ' ' + _t('selected'),
                      style: Theme.of(dialogContext).textTheme.bodySmall,
                    ),
                  ),
                ]),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(_t('Cancel'))),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, selected),
                  child: Text(_t('Apply')),
                ),
              ],
            );
          },
        ),
      );
      if (result != null && mounted) {
        setState(() => _territory.text = AgreementTerritoryService.normalizeForPdf(result));
      }
    } finally {
      searchController.dispose();
    }
  }

  Widget _assetTypeDropdown(List<String> types) => Padding(
    padding: EdgeInsets.zero,
    child: DropdownButtonFormField<String>(
      initialValue: types.contains(_assetType.text) ? _assetType.text : types.first,
      isExpanded: true,
      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: _t('Asset type'), border: OutlineInputBorder(), constraints: BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),)),
      items: types.map((type) => DropdownMenuItem(
        value: type,
        child: Text(_assetTypeLabel(type)),
      )).toList(),
      onChanged: (value) {
        if (value != null) setState(() => _assetType.text = value);
      },
    ),
  );

  Widget _field(TextEditingController c, String label, {
    bool required = true, int lines = 1, TextInputType? keyboard,
    String? Function(String?)? validator,
  }) {
    final currentError = _showValidationErrors
        ? (validator?.call(c.text) ?? (required && c.text.trim().isEmpty ? _t('Required') : null))
        : null;
    final hasError = currentError != null;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(
      color: hasError ? errorColor : Theme.of(context).colorScheme.outline,
    ));
    return Padding(padding: EdgeInsets.zero, child: TextFormField(
      controller: c, maxLines: lines, keyboardType: keyboard,
      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
        labelText: hasError ? (c.text.trim().isEmpty ? _t('Required') : _t('Invalid')) : _t(label),
        labelStyle: hasError ? TextStyle(color: errorColor) : null,
        floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
        border: outline, enabledBorder: outline,
        focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: hasError ? errorColor : Theme.of(context).colorScheme.primary)),
        errorStyle: const TextStyle(height: 0, fontSize: 0),
        constraints: lines == 1 ? const BoxConstraints.tightFor(height: 52) : null,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ), multiline: true),
      onChanged: (_) { if (_showValidationErrors) setState(() {}); },
      validator: validator ?? (v) => required && (v == null || v.trim().isEmpty) ? _t('Required') : null,
    ));
  }

  Widget _dropdown<T>(String label, T? value, List<DropdownMenuItem<T>> items,
      ValueChanged<T?> change, {bool required = false}) {
    final hasError = _showValidationErrors && required && value == null;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(
      color: hasError ? errorColor : Theme.of(context).colorScheme.outline,
    ));
    return Padding(padding: EdgeInsets.zero, child: DropdownButtonFormField<T>(
      initialValue: value, isExpanded: true,
      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
        labelText: hasError ? _t('Required') : _t(label),
        labelStyle: hasError ? TextStyle(color: errorColor) : null,
        floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
        border: outline, enabledBorder: outline,
        focusedBorder: OutlineInputBorder(borderSide: BorderSide(
          color: hasError ? errorColor : Theme.of(context).colorScheme.primary,
        )),
        errorStyle: const TextStyle(height: 0, fontSize: 0),
        constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      )),
      items: items,
      onChanged: (next) { change(next); if (_showValidationErrors) setState(() {}); },
      validator: (v) => required && v == null ? _t('Required') : null,
    ));
  }

  List<Widget> _fields() {
    switch (widget.kind) {
      case 'Rights Holder':
        return [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 4, child: _dropdown<String>(_t('Rights Holder type'), _holderType, [
              DropdownMenuItem(value: 'individual', child: Text(_t('Individual'))),
              DropdownMenuItem(value: 'business', child: Text(_t('Business'))),
            ], (v) => setState(() => _holderType = v ?? 'individual'))),
            const SizedBox(width: 10),
            Expanded(flex: 6, child: _field(_name, _t('Rights Holder name'))),
          ]),
          _field(_contact, _t('Contact details'), required: false),
          _field(_notes, _t('Notes'), required: false, lines: 2),
        ];
      case 'Ownership':
        return [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _dropdown<String>(_t('Rights Holder'), _holderId, widget.holders.map((h) =>
              DropdownMenuItem<String>(value: h['id'].toString(), child: Text(h['name'].toString()))).toList(),
              (v) => setState(() => _holderId = v), required: true)),
            const SizedBox(width: 10),
            Expanded(child: _assetTypeDropdown(const ['release_track', 'release', 'composition'])),
          ]),
          _field(_assetId, _t('Catalog asset ID')),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _field(_share, _t('Ownership share (%)'), keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 || n > 100 ? _t('Ownership share must be greater than 0 and at most 100%.') : null; })),
            const SizedBox(width: 10),
            Expanded(child: _territoryField()),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _dateField(_start, _t('Start date'))),
            const SizedBox(width: 10),
            Expanded(child: _dateField(_end, _t('End date'), validator: (value) {
              final start = _parseDateValue(_start.text);
              final end = _parseDateValue(value ?? '');
              return start != null && end != null && end.isBefore(start)
                  ? _t('End date cannot be before start date.') : null;
            })),
          ]),
          _field(_notes, _t('Notes'), required: false, lines: 2),
        ];
      case 'License':
        return [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _assetTypeDropdown(const ['release_track', 'release', 'composition'])),
            const SizedBox(width: 10),
            Expanded(child: _field(_assetId, _t('Catalog asset ID'))),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _field(_licensor, _t('Licensor'))),
            const SizedBox(width: 10),
            Expanded(child: _field(_licensee, _t('Licensee'))),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _dropdown<String>(_t('License status'), _licenseStatus, [
              DropdownMenuItem(value: 'active', child: Text(_t('Active'))),
              DropdownMenuItem(value: 'expired', child: Text(_t('Expired'))),
              DropdownMenuItem(value: 'terminated', child: Text(_t('Terminated'))),
            ], (v) => setState(() => _licenseStatus = v ?? 'active'))),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 52,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _t('Exclusive\\nLicense'),
                        maxLines: 2,
                        softWrap: false,
                      ),
                    ),
                    Transform.scale(
                      scale: 0.8,
                      alignment: Alignment.centerRight,
                      child: Switch(
                        value: _exclusive,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) => setState(() => _exclusive = v),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _field(_usage, _t('Usage type'))),
            const SizedBox(width: 10),
            Expanded(child: _territoryField()),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _dateField(_start, _t('Start date'))),
            const SizedBox(width: 10),
            Expanded(child: _dateField(_end, _t('End date'), validator: (value) {
              final start = _parseDateValue(_start.text);
              final end = _parseDateValue(value ?? '');
              return start != null && end != null && end.isBefore(start)
                  ? _t('End date cannot be before start date.') : null;
            })),
          ]),
          _field(_notes, _t('Notes'), required: false, lines: 2),
        ];
      default:
        return [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _dropdown<String>(_t('Claim type'), _claimType, [
              DropdownMenuItem(value: 'ownership', child: Text(_t('Ownership'))),
              DropdownMenuItem(value: 'copyright', child: Text(_t('Copyright'))),
              DropdownMenuItem(value: 'license', child: Text(_t('License'))),
              DropdownMenuItem(value: 'content_match', child: Text(_t('Content match'))),
              DropdownMenuItem(value: 'other', child: Text(_t('Other'))),
            ], (v) => setState(() => _claimType = v ?? 'copyright'))),
            const SizedBox(width: 10),
            Expanded(child: _dropdown<String>(_t('Priority'), _priority, [
              DropdownMenuItem(value: 'low', child: Text(_t('Low'))),
              DropdownMenuItem(value: 'normal', child: Text(_t('Normal'))),
              DropdownMenuItem(value: 'high', child: Text(_t('High'))),
              DropdownMenuItem(value: 'urgent', child: Text(_t('Urgent'))),
            ], (v) => setState(() => _priority = v ?? 'normal'))),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _assetTypeDropdown(const ['release_track', 'release', 'video', 'composition'])),
            const SizedBox(width: 10),
            Expanded(child: _field(_assetId, _t('Catalog asset ID'))),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _field(_claimant, _t('Claimant name'))),
            const SizedBox(width: 10),
            Expanded(child: _field(_respondent, _t('Respondent name'), required: false)),
          ]),
          _field(_title, _t('Claim title')),
          _field(_description, _t('Claim description and basis'), lines: 4),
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
    setState(() => _showValidationErrors = true);
    if (!_key.currentState!.validate()) return;
    if (widget.kind == 'Ownership' && _holderId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('Add a rights holder first.'))));
      return;
    }
    if (widget.kind == 'Ownership') {
      final share = double.tryParse(_share.text.trim());
      if (share == null || !share.isFinite || share <= 0 || share > 100) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('Ownership share must be greater than 0 and at most 100%.'))));
        return;
      }
    }
    if (widget.kind == 'Ownership' || widget.kind == 'License') {
      final start = _parseDateValue(_start.text);
      final end = _parseDateValue(_end.text);
      if (start != null && end != null && end.isBefore(start)) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('End date cannot be before start date.'))));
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${_t('Save failed')}: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _kindSelector() => SizedBox(
    width: double.infinity,
    child: SegmentedButton<String>(
      showSelectedIcon: false,
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      segments: [
        ButtonSegment(value: 'Rights Holder', label: FittedBox(fit: BoxFit.scaleDown, child: Text(_t('Rights Holder'), maxLines: 1, softWrap: false))),
        ButtonSegment(value: 'Ownership', label: FittedBox(fit: BoxFit.scaleDown, child: Text(_t('Ownership'), maxLines: 1, softWrap: false))),
        ButtonSegment(value: 'License', label: FittedBox(fit: BoxFit.scaleDown, child: Text(_t('License'), maxLines: 1, softWrap: false))),
        ButtonSegment(value: 'Claim', label: FittedBox(fit: BoxFit.scaleDown, child: Text(_t('Claim'), maxLines: 1, softWrap: false))),
      ],
      selected: {widget.kind},
      onSelectionChanged: widget.onKindChanged == null ? null : (value) => widget.onKindChanged!(value.first),
    ),
  );

  @override
  Widget build(BuildContext context) => Form(
    key: _key,
    child: Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 5, AppPagePadding.defaultHorizontal, 10),
        children: [
          ...<Widget>[
            if (widget.onKindChanged != null) _kindSelector(),
            ..._fields(),
          ].asMap().entries.map((entry) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: entry.value,
          )),
        ])),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.save_outlined),
          label: Text(_saving ? _t('Saving…') : widget.isEditing ? _t('Save changes') : _t('Save record')),
        ))),
    ]),
  );
}

class RightsHolderForm extends RightsForms {
  const RightsHolderForm({Key? key, required List<Map<String,Object?>> holders, required RightsFormSave onSave})
      : super(key:key,kind:'Rights Holder',holders:holders,onSave:onSave);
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
