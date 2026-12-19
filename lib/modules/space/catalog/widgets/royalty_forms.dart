import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';

typedef RoyaltyFormSave = Future<void> Function(Map<String, Object?> values);

class RoyaltyForms extends StatefulWidget {
  const RoyaltyForms({
    super.key,
    required this.artists,
    required this.labels,
    required this.publishers,
    required this.distributors,
    required this.releases,
    required this.releaseTracks,
    required this.wallets,
    required this.receivedRecords,
    required this.onSave,
    this.initialValues = const {},
    this.isEditing = false,
  });

  final List<Map<String, Object?>> artists;
  final List<Map<String, Object?>> labels;
  final List<Map<String, Object?>> publishers;
  final List<Map<String, Object?>> distributors;
  final List<Map<String, Object?>> releases;
  final List<Map<String, Object?>> releaseTracks;
  final List<Map<String, dynamic>> wallets;
  final List<Map<String, Object?>> receivedRecords;
  final RoyaltyFormSave onSave;
  final Map<String, Object?> initialValues;
  final bool isEditing;

  @override
  State<RoyaltyForms> createState() => _RoyaltyFormsState();
}

class _RoyaltyFormsState extends State<RoyaltyForms> {
  final _formKey = GlobalKey<FormState>();
  final _rightsService = RightsManagementService();
  List<Map<String, Object?>> _rightsHolders = [];
  List<Map<String, Object?>> _ownerships = [];
  bool _rightsLoading = true;
  final _periodStart = TextEditingController();
  final _periodEnd = TextEditingController();
  final _receivedDate = TextEditingController(text: _today());
  final _gross = TextEditingController();
  final _deductions = TextEditingController(text: '0');
  final _currency = TextEditingController(text: 'USD');
  final _reference = TextEditingController();
  final _receivedNotes = TextEditingController();
  final _share = TextEditingController();
  final _payableAmount = TextEditingController();
  final _payableNotes = TextEditingController();

  static String _today() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  String _type = 'received';
  String _partnerType = 'distributor';
  String? _partnerName;
  String? _partnerSelection;
  String? _labelName;
  int? _walletId;
  String? _statementPath;
  String? _receivedId;
  String _recipientType = 'rights_holder';
  String? _recipientId;
  String? _assetType;
  String? _assetId;
  String? _assetSelection;
  String? _assetName;
  bool _saving = false;
  bool _showValidationErrors = false;

  @override
  void initState() {
    super.initState();
    _loadRightsData();
    final v = widget.initialValues;
    _type = v['record_type']?.toString() ?? 'received';
    final savedPartnerType = v['type']?.toString();
    _partnerType = savedPartnerType == 'publisher' ? 'publisher' : 'distributor';
    _partnerName = (savedPartnerType == 'publisher' ? v['publisher'] : v['distributor'])?.toString();
    if (_partnerName != null && _partnerName!.isNotEmpty) {
      final available = _partnerType == 'publisher' ? widget.publishers : widget.distributors;
      if (available.any((row) => row['name']?.toString() == _partnerName)) {
        _partnerSelection = '$_partnerType|$_partnerName';
      } else {
        _partnerName = null;
      }
    }
    _labelName = v['label_name']?.toString();
    _periodStart.text = v['period_start']?.toString() ?? '';
    _periodEnd.text = v['period_end']?.toString() ?? '';
    _receivedDate.text = v['received_date']?.toString() ?? _today();
    _gross.text = v['gross_amount']?.toString() ?? '';
    _deductions.text = v['deductions']?.toString() ?? '0';
    _currency.text = v['currency_code']?.toString() ?? 'USD';
    _walletId = (v['wallet_id'] as num?)?.toInt();
    _statementPath = v['statement_path']?.toString();
    _reference.text = v['reference']?.toString() ?? '';
    _receivedNotes.text = v['notes']?.toString() ?? '';
    _receivedId = v['received_id']?.toString();
    _recipientType = v['recipient_type']?.toString() ?? 'rights_holder';
    _recipientId = v['recipient_id']?.toString();
    _assetType = v['asset_type']?.toString() ?? 'release';
    _assetId = v['asset_id']?.toString();
    if (_assetId != null) _assetSelection = '$_assetType|$_assetId';
    _assetName = v['asset_name']?.toString();
    _share.text = v['share_percent']?.toString() ?? '';
    _payableAmount.text = v['payable_amount']?.toString() ?? '';
    _payableNotes.text = v['notes']?.toString() ?? '';
    if (_walletId == null && widget.wallets.isNotEmpty) {
      _walletId = (widget.wallets.first['id'] as num).toInt();
      _currency.text = (widget.wallets.first['currency'] ?? 'PKR').toString().toUpperCase();
    }
    if (_type == 'payable' &&
        !_walletCurrencies.contains(_currency.text.toUpperCase()) &&
        _walletCurrencies.isNotEmpty) {
      _currency.text = _walletCurrencies.first;
    }
  }

  Future<void> _loadRightsData() async {
    try {
      final values = await Future.wait([
        _rightsService.holders(),
        _rightsService.ownerships(),
      ]);
      if (!mounted) return;
      setState(() {
        _rightsHolders = values[0];
        _ownerships = values[1];
        _rightsLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _rightsLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Rights holder data could not be loaded: $error')),
      );
    }
  }

  @override
  void dispose() {
    for (final c in [_periodStart, _periodEnd, _receivedDate, _gross, _deductions,
      _currency, _reference, _receivedNotes, _share, _payableAmount, _payableNotes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final initial = DateTime.tryParse(controller.text) ?? DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: initial,
      firstDate: DateTime(1990), lastDate: DateTime(2100));
    if (picked != null && mounted) {
      controller.text = '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() {});
    }
  }

  Widget _dateField(TextEditingController controller, String label, {bool required = true}) {
    final hasError = _showValidationErrors && required && controller.text.trim().isEmpty;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(color: hasError ? errorColor : Theme.of(context).colorScheme.outline));
    return Padding(
        padding: EdgeInsets.zero,
        child: TextFormField(
          controller: controller,
          readOnly: true,
          onTap: () => _pickDate(controller),
          decoration: InputDecoration(
            labelText: hasError ? 'Required' : label,
            labelStyle: hasError ? TextStyle(color: errorColor) : null,
            floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
            border: outline, enabledBorder: outline,
            focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: hasError ? errorColor : Theme.of(context).colorScheme.primary)),
            errorStyle: const TextStyle(height: 0, fontSize: 0),
            constraints: const BoxConstraints.tightFor(height: 52),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            suffixIcon: const Icon(Icons.calendar_today_outlined)),
          validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
        ),
      );
  }

  Widget _textField(TextEditingController controller, String label, {
    bool required = false, TextInputType? keyboard, int lines = 1,
    Widget? suffixIcon, BoxConstraints? suffixIconConstraints, String? helperText,
    String? Function(String?)? validator,
  }) {
    final currentError = _showValidationErrors
        ? (validator?.call(controller.text) ??
            (required && controller.text.trim().isEmpty ? 'Required' : null))
        : null;
    final hasError = currentError != null;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(
      color: hasError ? errorColor : Theme.of(context).colorScheme.outline,
    ));
    return Padding(
      padding: EdgeInsets.zero,
      child: TextFormField(
        controller: controller,
        keyboardType: keyboard,
        maxLines: lines,
        decoration: InputDecoration(
          labelText: hasError ? (controller.text.trim().isEmpty ? 'Required' : 'Invalid') : label,
          labelStyle: hasError ? TextStyle(color: errorColor) : null,
          floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
          border: outline,
          enabledBorder: outline,
          focusedBorder: OutlineInputBorder(borderSide: BorderSide(
            color: hasError ? errorColor : Theme.of(context).colorScheme.primary,
          )),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: lines == 1 ? const BoxConstraints.tightFor(height: 52) : null,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          suffixIcon: suffixIcon,
          suffixIconConstraints: suffixIconConstraints,
          helperText: helperText,
        ),
        onChanged: (_) { if (_showValidationErrors) setState(() {}); },
        validator: validator ?? (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );
  }

  InputDecoration _validationDropdownDecoration(String label, {required bool hasError}) {
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = OutlineInputBorder(borderSide: BorderSide(
      color: hasError ? errorColor : Theme.of(context).colorScheme.outline,
    ));
    return InputDecoration(
      labelText: hasError ? 'Required' : label,
      labelStyle: hasError ? TextStyle(color: errorColor) : null,
      floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
      border: outline,
      enabledBorder: outline,
      focusedBorder: OutlineInputBorder(borderSide: BorderSide(
        color: hasError ? errorColor : Theme.of(context).colorScheme.primary,
      )),
      errorStyle: const TextStyle(height: 0, fontSize: 0),
      constraints: const BoxConstraints.tightFor(height: 52),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    );
  }

  Widget _fieldRow(Widget first, Widget second) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: first),
      const SizedBox(width: 10),
      Expanded(child: second),
    ],
  );

  Future<void> _pickStatement() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: const ['pdf'], allowMultiple: false);
    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path == null) return;
    setState(() => _statementPath = path);
  }

  List<String> get _walletCurrencies => widget.wallets
      .map((wallet) => (wallet['currency'] ?? 'PKR').toString().toUpperCase())
      .where((currency) => currency.isNotEmpty)
      .toSet()
      .toList()
    ..sort();

  void _selectPayableCurrency(String? value) {
    setState(() => _currency.text = value ?? '');
  }

  void _selectWallet(int? value) {
    setState(() {
      _walletId = value;
      final matches = widget.wallets.where((w) => (w['id'] as num).toInt() == value).toList();
      if (matches.isNotEmpty) _currency.text = (matches.first['currency'] ?? 'PKR').toString().toUpperCase();
    });
  }

  void _refreshSuggestedShare() {
    if (_recipientType != 'rights_holder') return;
    final holderId = _recipientId;
    final assetId = _assetId;
    final assetType = _assetType;
    if (holderId == null || assetId == null || assetType == null) return;
    final matches = _ownerships.where((row) =>
      row['holder_id']?.toString() == holderId &&
      row['asset_id']?.toString() == assetId &&
      row['asset_type']?.toString().toLowerCase() == assetType.toLowerCase() &&
      (row['territory']?.toString().toLowerCase() == 'worldwide' ||
       row['territory']?.toString().toLowerCase() == 'global'));
    if (matches.isNotEmpty) {
      _share.text = (matches.first['share_percent'] as num).toString();
      _calculatePayable();
    }
  }

  String _lookupName(List<Map<String, Object?>> rows, String? id, String key) {
    for (final row in rows) { if (row['id']?.toString() == id) return row[key]?.toString() ?? ''; }
    return '';
  }

  void _calculatePayable() {
    final received = widget.receivedRecords.where((row) => row['id']?.toString() == _receivedId).toList();
    final share = double.tryParse(_share.text.trim());
    if (received.isEmpty || share == null || share <= 0 || share > 100) return;
    final base = (received.first['net_amount'] as num?)?.toDouble() ?? 0;
    _payableAmount.text = (base * share / 100).toStringAsFixed(2);
    _currency.text = received.first['currency_code']?.toString().toUpperCase() ?? _currency.text;
  }

  List<Widget> _receivedFields() {
    final sources = [
      ...widget.distributors.map((r) => {'name': r['name'].toString(), 'type': 'distributor'}),
      ...widget.publishers.map((r) => {'name': r['name'].toString(), 'type': 'publisher'}),
    ];
    return [
      DropdownButtonFormField<String>(
        value: _partnerSelection,
        isExpanded: true,
        decoration: _validationDropdownDecoration('From • Distributor / Publisher', hasError: _showValidationErrors && (_partnerSelection == null || _partnerSelection!.isEmpty)),
        items: sources.map((r) => DropdownMenuItem<String>(
          value: '${r['type']}|${r['name']}', child: Text("${r['name']} (${r['type'] == 'publisher' ? 'Publisher' : 'Distributor'})"))).toList(),
        onChanged: (value) => setState(() {
          _partnerSelection = value;
          final parts = (value ?? '').split('|');
          if (parts.length == 2) { _partnerType = parts[0]; _partnerName = parts[1]; }
        }),
        validator: (v) => v == null || v.isEmpty ? 'Select a distributor or publisher' : null,
      ),
      DropdownButtonFormField<String>(
        value: _labelName,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Label (optional)', border: OutlineInputBorder(), constraints: BoxConstraints.tightFor(height: 52), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
        items: [const DropdownMenuItem<String>(value: null, child: Text('No label')),
          ...widget.labels.map((r) => DropdownMenuItem<String>(value: r['name'].toString(), child: Text(r['name'].toString())))],
        onChanged: (v) => setState(() => _labelName = v),
      ),
      _fieldRow(
        _dateField(_periodStart, 'Period start'),
        _dateField(_periodEnd, 'Period end'),
      ),
      _fieldRow(
        _dateField(_receivedDate, 'Receiving date'),
        _textField(_currency, 'Currency code', required: true),
      ),
      _fieldRow(
        _textField(_gross, 'Gross amount', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid gross amount' : null; }),
        _textField(_deductions, 'Deduction', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); final gross = double.tryParse(_gross.text.trim()); return n == null || !n.isFinite || n < 0 || (gross != null && n >= gross) ? 'Enter a valid deduction' : null; }),
      ),
      DropdownButtonFormField<int>(
        value: _walletId,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Receiving wallet', hasError: _showValidationErrors && _walletId == null),
        items: widget.wallets.map((w) => DropdownMenuItem<int>(
          value: (w['id'] as num).toInt(),
          child: Text('${w['name']} • ${w['currency'] ?? 'PKR'}'),
        )).toList(),
        onChanged: _selectWallet,
        validator: (v) => v == null ? 'Select a receiving wallet' : null,
      ),
      InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Reference',
          border: OutlineInputBorder(),
          constraints: BoxConstraints.tightFor(height: 52),
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
        child: SizedBox(
          height: 24,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _reference,
                  decoration: const InputDecoration(
                    hintText: 'Enter reference',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              Expanded(
                child: _statementPath == null
                    ? Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: _pickStatement,
                          icon: const Icon(Icons.attach_file, size: 16),
                          label: const Text('Attach PDF', maxLines: 1, softWrap: false),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Text(
                              _statementPath!.split(RegExp(r'[/\\\\]')).last,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() => _statementPath = null),
                            icon: const Icon(Icons.close, size: 16),
                            tooltip: 'Remove attached PDF',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(width: 24, height: 24),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
      _textField(_receivedNotes, 'Notes', lines: 2),
    ];
  }

  List<Widget> _payableFields() {
    return [
      DropdownButtonFormField<String>(
        value: _receivedId,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Linked received royalty (optional)', border: OutlineInputBorder(), constraints: BoxConstraints.tightFor(height: 52), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
        items: [const DropdownMenuItem<String>(value: null, child: Text('Not linked')),
          ...widget.receivedRecords.map((r) => DropdownMenuItem<String>(
            value: r['id'].toString(),
            child: Text('${r['type'] == 'publisher' ? r['publisher'] : r['distributor']} • ${r['net_amount']} ${r['currency_code']}', overflow: TextOverflow.ellipsis),
          ))],
        onChanged: (v) {
          setState(() {
            _receivedId = v;
            final selected = widget.receivedRecords.where((r) => r['id']?.toString() == v).toList();
            if (selected.isNotEmpty) {
              final linkedCurrency = selected.first['currency_code'].toString().toUpperCase();
              _currency.text = _walletCurrencies.contains(linkedCurrency)
                  ? linkedCurrency
                  : (_walletCurrencies.isEmpty ? '' : _walletCurrencies.first);
            }
            _calculatePayable();
          });
        },
      ),
      DropdownButtonFormField<String>(
        value: _recipientType,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Payable To', border: OutlineInputBorder(), constraints: BoxConstraints.tightFor(height: 52), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
        items: const [
          DropdownMenuItem(value: 'artist', child: Text('Artist')),
          DropdownMenuItem(value: 'label', child: Text('Label')),
          DropdownMenuItem(value: 'rights_holder', child: Text('Rights Holder')),
        ],
        onChanged: (v) => setState(() {
          _recipientType = v ?? 'rights_holder';
          _recipientId = null;
          _share.clear();
        }),
      ),
      Builder(builder: (context) {
        final rows = _recipientType == 'artist'
            ? widget.artists
            : _recipientType == 'label' ? widget.labels : _rightsHolders;
        final nameKey = _recipientType == 'artist' ? 'display_name' : 'name';
        return DropdownButtonFormField<String>(
          value: _recipientId,
          isExpanded: true,
          decoration: _validationDropdownDecoration(
            _recipientType == 'artist' ? 'Select Artist' : _recipientType == 'label' ? 'Select Label' : 'Select Rights Holder',
            hasError: _showValidationErrors && _recipientId == null),
          items: rows.map((r) => DropdownMenuItem<String>(
            value: r['id'].toString(), child: Text((r[nameKey] ?? '').toString()))).toList(),
          onChanged: _recipientType == 'rights_holder' && _rightsLoading ? null : (v) => setState(() {
            _recipientId = v;
            _refreshSuggestedShare();
          }),
          validator: (v) => v == null ? 'Select a recipient' : null,
        );
      }),
      DropdownButtonFormField<String>(
        value: _assetSelection,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Release / Track', hasError: _showValidationErrors && _assetSelection == null),
        items: [
          ...widget.releases.map((r) => DropdownMenuItem<String>(
            value: 'release|${r['id']}',
            child: Text('Release • ${r['title']}', overflow: TextOverflow.ellipsis))),
          ...widget.releaseTracks.map((track) => DropdownMenuItem<String>(
            value: 'release_track|${track['id']}',
            child: Text('Track • ${track['title']} (${track['release_title'] ?? 'Release'})', overflow: TextOverflow.ellipsis))),
        ],
        onChanged: (value) => setState(() {
          _assetSelection = value;
          final parts = (value ?? '').split('|');
          if (parts.length == 2) {
            _assetType = parts[0];
            _assetId = parts[1];
            final selectedRelease = widget.releases.where((r) => r['id']?.toString() == _assetId).toList();
            final selectedTrack = widget.releaseTracks.where((r) => r['id']?.toString() == _assetId).toList();
            _assetName = selectedTrack.isNotEmpty
                ? '${selectedTrack.first['release_title']} • ${selectedTrack.first['title']}'
                : selectedRelease.isNotEmpty ? selectedRelease.first['title']?.toString() : null;
            _refreshSuggestedShare();
          }
        }),
        validator: (v) => v == null ? 'Select a release or track' : null,
      ),
      _textField(
        _share,
        _recipientType == 'artist'
            ? 'Artist share (%)'
            : _recipientType == 'label'
                ? 'Label share (%)'
                : 'Rights holder share (%)',
        required: true,
        keyboard: const TextInputType.numberWithOptions(decimal: true),
        validator: (v) {
          final n = double.tryParse(v?.trim() ?? '');
          return n == null || !n.isFinite || n <= 0 || n > 100
              ? 'Enter a share from 0 to 100%'
              : null;
        },
      ),
      Align(alignment: Alignment.centerRight, child: TextButton.icon(
        onPressed: _calculatePayable,
        icon: const Icon(Icons.calculate_outlined, size: 18),
        label: const Text('Calculate from linked received amount'),
      )),
      _textField(_payableAmount, 'Total payable amount', required: true,
        keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid payable amount' : null; }),
      DropdownButtonFormField<String>(
        value: _walletCurrencies.contains(_currency.text.toUpperCase())
            ? _currency.text.toUpperCase()
            : (_walletCurrencies.isEmpty ? null : _walletCurrencies.first),
        isExpanded: true,
        decoration: _validationDropdownDecoration(
          'Currency',
          hasError: _showValidationErrors &&
              !_walletCurrencies.contains(_currency.text.toUpperCase()),
        ),
        items: _walletCurrencies.map((code) => DropdownMenuItem<String>(
          value: code,
          child: Text(code),
        )).toList(),
        onChanged: _selectPayableCurrency,
        validator: (value) => value == null || value.isEmpty
            ? 'Select a currency from your wallets'
            : null,
      ),
      if (_walletCurrencies.isEmpty)
        const Text('Add a wallet before selecting a payable currency.',
          style: TextStyle(color: Colors.red)),
      _textField(_payableNotes, 'Notes', lines: 2),
      const Padding(
        padding: EdgeInsets.zero,
        child: Text('Payouts can be recorded in parts after this payable is saved.'),
      ),
    ];
  }

  Future<void> _submit() async {
    setState(() => _showValidationErrors = true);
    if (!_formKey.currentState!.validate()) return;
    final gross = double.tryParse(_gross.text.trim());
    final deductions = double.tryParse(_deductions.text.trim());
    final share = double.tryParse(_share.text.trim());
    final payable = double.tryParse(_payableAmount.text.trim());
    if (_type == 'received') {
      if (gross == null || deductions == null || gross <= 0 || deductions < 0 || deductions >= gross) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid gross and deduction amounts.')));
        return;
      }
      if (_walletId == null) return;
    } else if (share == null || share <= 0 || share > 100 || payable == null || payable <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid share percentage and payable amount.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.onSave({
        'record_type': _type,
        'distributor': _partnerType == 'distributor' ? _partnerName : null,
        'publisher': _partnerType == 'publisher' ? _partnerName : null,
        'type': _partnerType,
        'period_start': _periodStart.text.trim(), 'period_end': _periodEnd.text.trim(),
        'received_date': _receivedDate.text.trim(), 'gross_amount': gross,
        'deductions': deductions, 'currency_code': _currency.text.trim().toUpperCase(),
        'wallet_id': _walletId, 'statement_path': _statementPath,
        'reference': _reference.text.trim(), 'notes': _type == 'received' ? _receivedNotes.text.trim() : _payableNotes.text.trim(),
        'received_id': _receivedId,
        'recipient_type': _recipientType,
        'recipient_id': _recipientId,
        'recipient_name': _lookupName(
          _recipientType == 'artist' ? widget.artists : _recipientType == 'label' ? widget.labels : _rightsHolders,
          _recipientId,
          _recipientType == 'artist' ? 'display_name' : 'name',
        ),
        'asset_type': _assetType, 'asset_id': _assetId,
        'asset_name': _assetName ?? '',
        'share_percent': share, 'payable_amount': payable,
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save royalty: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _formKey,
    child: Column(children: [
      Expanded(child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 5, 18, 10),
        children: [
          ...<Widget>[
          SizedBox(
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
                segments: const [
                  ButtonSegment(
                    value: 'received',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Received', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'payable',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Payable', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: widget.isEditing ? null : (value) {
                  setState(() {
                    _type = value.first;
                    if (_type == 'payable' && _walletCurrencies.isNotEmpty &&
                        !_walletCurrencies.contains(_currency.text.toUpperCase())) {
                      _currency.text = _walletCurrencies.first;
                    }
                  });
                },
              ),
            ),
          ...(_type == 'received' ? _receivedFields() : _payableFields()),
          ].asMap().entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: entry.value,
              )),
        ],
      )),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : widget.isEditing ? 'Save changes' : 'Save royalty'),
        )),
      ),
    ]),
  );
}
