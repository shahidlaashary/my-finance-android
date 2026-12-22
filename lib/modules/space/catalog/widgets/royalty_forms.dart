import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';

typedef RoyaltyFormSave = Future<void> Function(Map<String, Object?> values);

// Shared layout controls for both royalty forms. Keep Notes content-driven.
const double _royaltyFieldHeight = 48;
const double _royaltyFieldVerticalGap = 8;
const double _royaltyFieldHorizontalGap = 10;
const double _royaltyFieldRadius = 4;
const EdgeInsets _royaltyFieldContentPadding = EdgeInsets.symmetric(
  horizontal: 12,
  vertical: 8,
);

class RoyaltyForms extends StatefulWidget {
  const RoyaltyForms({
    super.key,
    required this.artists,
    required this.labels,
    required this.publishers,
    required this.distributors,
    required this.wallets,
    required this.onSave,
    this.initialValues = const {},
    this.isEditing = false,
  });

  final List<Map<String, Object?>> artists;
  final List<Map<String, Object?>> labels;
  final List<Map<String, Object?>> publishers;
  final List<Map<String, Object?>> distributors;
  final List<Map<String, dynamic>> wallets;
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
  bool _rightsLoading = true;
  String? _selectedMonth;

  final _receivedDate = TextEditingController(text: _today());
  final _gross = TextEditingController();
  final _deductions = TextEditingController(text: '0');
  final _currency = TextEditingController(text: 'USD');
  final _reference = TextEditingController();
  final _referenceFocusNode = FocusNode();
  final _receivedNotes = TextEditingController();
  final _paymentDate = TextEditingController(text: _today());
  final _paymentAmount = TextEditingController();
  final _ourCommission = TextEditingController(text: '0');
  final _paidNotes = TextEditingController();

  static String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}-${date.month.toString().padLeft(2, '0')}-${date.year.toString().padLeft(4, '0')}';

  static String _today() => _formatDate(DateTime.now());

  static String _displayDate(Object? value) {
    final raw = value?.toString().trim() ?? '';
    final date = DateTime.tryParse(raw);
    if (date != null) return _formatDate(date);
    final match = RegExp(r'^(\\d{2})-(\\d{2})-(\\d{4})

  String _type = 'received';
  String _partnerType = 'distributor';
  String? _partnerName;
  String? _partnerSelection;
  String? _labelName;
  int? _walletId;
  String? _statementPath;
  String _recipientType = 'rights_holder';
  String? _recipientId;
  bool _saving = false;
  bool _showValidationErrors = false;
  bool _commissionWasEdited = false;
  double _defaultCommissionPercent = 0;
  int _roundingDecimals = 2;
  double _minimumPayout = 0;
  bool _autoCommissionEnabled = true;
  bool _requirePaymentReference = false;

  @override
  void initState() {
    super.initState();
    _referenceFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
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
    final savedPeriodStart = DateTime.tryParse(v['period_start']?.toString() ?? '');
    if (savedPeriodStart != null) {
      _selectedMonth = '${savedPeriodStart.year.toString().padLeft(4, '0')}-${savedPeriodStart.month.toString().padLeft(2, '0')}';
    }
    _receivedDate.text = _displayDate(v['received_date']);
    _gross.text = v['gross_amount']?.toString() ?? '';
    _deductions.text = v['deductions']?.toString() ?? '0';
    _currency.text = v['currency_code']?.toString() ?? 'USD';
    _walletId = (v['wallet_id'] as num?)?.toInt();
    _statementPath = v['statement_path']?.toString();
    _reference.text = v['reference']?.toString() ?? '';
    _receivedNotes.text = v['notes']?.toString() ?? '';
    _recipientType = v['recipient_type']?.toString() ?? 'rights_holder';
    _recipientId = v['recipient_id']?.toString();
    _paymentDate.text = _displayDate(v['payment_date']);
    _paymentAmount.text = v['gross_amount']?.toString() ?? v['amount']?.toString() ?? '';
    _ourCommission.text = v['commission_amount']?.toString() ?? '0';
    _commissionWasEdited = widget.isEditing || v['commission_amount'] != null;
    _loadDefaultCommission();
    _paidNotes.text = v['notes']?.toString() ?? '';
    if (_walletId == null && widget.wallets.isNotEmpty) {
      _walletId = (widget.wallets.first['id'] as num).toInt();
      _currency.text = (widget.wallets.first['currency'] ?? 'PKR').toString().toUpperCase();
    }
    if (_type == 'paid' &&
        !_walletCurrencies.contains(_currency.text.toUpperCase()) &&
        _walletCurrencies.isNotEmpty) {
      _currency.text = _walletCurrencies.first;
    }
  }

  Future<void> _loadDefaultCommission() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    _defaultCommissionPercent = preferences.getDouble('workspace_royalty_default_commission_percent') ?? 0;
    _roundingDecimals = preferences.getInt('workspace_royalty_rounding_decimals') ?? 2;
    _minimumPayout = preferences.getDouble('workspace_royalty_minimum_payout') ?? 0;
    _autoCommissionEnabled = preferences.getBool('workspace_royalty_auto_commission') ?? true;
    _requirePaymentReference = preferences.getBool('workspace_royalty_require_payment_reference') ?? false;
    if (!widget.isEditing && _type == 'paid' && !_commissionWasEdited && _autoCommissionEnabled) {
      _applyDefaultCommission();
      setState(() {});
    }
  }

  void _applyDefaultCommission() {
    final gross = double.tryParse(_paymentAmount.text.trim());
    if (gross == null || !gross.isFinite || gross <= 0) {
      _ourCommission.text = '0';
      return;
    }
    _ourCommission.text = (gross * _defaultCommissionPercent / 100).toStringAsFixed(_roundingDecimals);
  }

  Future<void> _loadRightsData() async {
    try {
      final holders = await _rightsService.holders();
      if (!mounted) return;
      setState(() {
        _rightsHolders = holders;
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
    for (final c in [_receivedDate, _gross, _deductions,
      _currency, _reference, _receivedNotes, _paymentDate, _paymentAmount, _ourCommission, _paidNotes]) {
      c.dispose();
    }
    _referenceFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final initial = DateTime.tryParse(_storedDate(controller.text)) ?? DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: initial,
      firstDate: DateTime(1990), lastDate: DateTime(2100));
    if (picked != null && mounted) {
      controller.text = _formatDate(picked);
      setState(() {});
    }
  }

  List<DropdownMenuItem<String>> get _monthItems {
    final now = DateTime.now();
    final firstMonth = DateTime(now.year - 10, 1);
    final lastMonth = DateTime(now.year + 5, 12);
    final items = <DropdownMenuItem<String>>[];
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    for (var date = firstMonth; !date.isAfter(lastMonth); date = DateTime(date.year, date.month + 1)) {
      final key = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';
      items.add(DropdownMenuItem<String>(value: key, child: Text('${names[date.month - 1]} ${date.year}')));
    }
    return items;
  }

  String? get _periodStartValue {
    final value = _selectedMonth;
    if (value == null) return null;
    final date = DateTime.tryParse('$value-01');
    if (date == null) return null;
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-01';
  }

  String? get _periodEndValue {
    final value = _selectedMonth;
    if (value == null) return null;
    final date = DateTime.tryParse('$value-01');
    if (date == null) return null;
    final lastDay = DateTime(date.year, date.month + 1, 0).day;
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${lastDay.toString().padLeft(2, '0')}';
  }

  OutlineInputBorder _fieldBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(_royaltyFieldRadius),
    borderSide: BorderSide(color: color),
  );

  Widget _dateField(TextEditingController controller, String label, {bool required = true}) {
    final hasError = _showValidationErrors && required && controller.text.trim().isEmpty;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.outline);
    return SizedBox(
      height: _royaltyFieldHeight,
      child: Padding(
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
            focusedBorder: _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.primary),
            disabledBorder: outline,
            errorBorder: _fieldBorder(errorColor),
            focusedErrorBorder: _fieldBorder(errorColor),
            errorStyle: const TextStyle(height: 0, fontSize: 0),
            constraints: const BoxConstraints.tightFor(height: _royaltyFieldHeight),
        isDense: true,
        contentPadding: _royaltyFieldContentPadding,
            // Keep the calendar affordance compact so the floating label
            // does not force the date field taller than other 48px fields.
            suffixIconConstraints: const BoxConstraints.tightFor(width: 40, height: 24),
            suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20)),
          validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
        ),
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
    final outline = _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.outline);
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
          focusedBorder: _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.primary),
          disabledBorder: outline,
          errorBorder: _fieldBorder(errorColor),
          focusedErrorBorder: _fieldBorder(errorColor),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: lines == 1 ? const BoxConstraints.tightFor(height: _royaltyFieldHeight) : null,
          isDense: true,
          contentPadding: _royaltyFieldContentPadding,
          suffixIcon: suffixIcon,
          suffixIconConstraints: suffixIconConstraints ?? (suffixIcon == null ? null : const BoxConstraints.tightFor(width: 40)),
          helperText: helperText,
        ),
        onChanged: (_) {
          if (controller == _paymentAmount && !_commissionWasEdited && !widget.isEditing && _autoCommissionEnabled) {
            _applyDefaultCommission();
          }
          if (controller == _ourCommission) _commissionWasEdited = true;
          if (_showValidationErrors || controller == _paymentAmount || controller == _ourCommission) setState(() {});
        },
        validator: validator ?? (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );
  }

  InputDecoration _validationDropdownDecoration(String label, {required bool hasError}) {
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.outline);
    return InputDecoration(
      labelText: hasError ? 'Required' : label,
      labelStyle: hasError ? TextStyle(color: errorColor) : null,
      floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
      border: outline,
      enabledBorder: outline,
      focusedBorder: _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.primary),
      disabledBorder: outline,
      errorBorder: _fieldBorder(errorColor),
      focusedErrorBorder: _fieldBorder(errorColor),
      errorStyle: const TextStyle(height: 0, fontSize: 0),
      constraints: const BoxConstraints.tightFor(height: _royaltyFieldHeight),
      isDense: true,
      contentPadding: _royaltyFieldContentPadding,
    );
  }

  Widget _fieldRow(Widget first, Widget second) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: SizedBox(height: _royaltyFieldHeight, child: first)),
      const SizedBox(width: _royaltyFieldHorizontalGap),
      Expanded(child: SizedBox(height: _royaltyFieldHeight, child: second)),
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

  void _selectWallet(int? value) {
    setState(() {
      _walletId = value;
      final matches = widget.wallets.where((w) => (w['id'] as num).toInt() == value).toList();
      if (matches.isNotEmpty) _currency.text = (matches.first['currency'] ?? 'PKR').toString().toUpperCase();
    });
  }

  String _lookupName(List<Map<String, Object?>> rows, String? id, String key) {
    for (final row in rows) { if (row['id']?.toString() == id) return row[key]?.toString() ?? ''; }
    return '';
  }

  List<Widget> _receivedFields() {
    final sources = [
      ...widget.distributors.map((r) => {'name': r['name'].toString(), 'type': 'distributor'}),
      ...widget.publishers.map((r) => {'name': r['name'].toString(), 'type': 'publisher'}),
    ];
    return [
      _fieldRow(
      DropdownButtonFormField<String>(
        value: _partnerSelection,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Distributor / Publisher', hasError: _showValidationErrors && (_partnerSelection == null || _partnerSelection!.isEmpty)),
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
        decoration: _validationDropdownDecoration('Label (optional)', hasError: false),
        items: [const DropdownMenuItem<String>(value: null, child: Text('No label')),
          ...widget.labels.map((r) => DropdownMenuItem<String>(value: r['name'].toString(), child: Text(r['name'].toString())))],
        onChanged: (v) => setState(() => _labelName = v),
      ),
      ),
      DropdownButtonFormField<String>(
        value: _selectedMonth,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Month', hasError: _showValidationErrors && _selectedMonth == null),
        items: _monthItems,
        onChanged: (value) => setState(() => _selectedMonth = value),
        validator: (value) => value == null || value.isEmpty ? 'Select a month' : null,
      ),
      _fieldRow(
        _dateField(_receivedDate, 'Receiving date'),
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
      ),
      _fieldRow(
        _textField(_gross, 'Gross amount', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid gross amount' : null; }),
        _textField(_deductions, 'Deduction', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); final gross = double.tryParse(_gross.text.trim()); return n == null || !n.isFinite || n < 0 || (gross != null && n >= gross) ? 'Enter a valid deduction' : null; }),
      ),
      SizedBox(
        height: _royaltyFieldHeight,
        child: TextFormField(
          controller: _reference,
          focusNode: _referenceFocusNode,
          onChanged: (_) => setState(() {}),
          maxLines: 1,
          decoration: _validationDropdownDecoration('Reference', hasError: false).copyWith(
            suffixIconConstraints: const BoxConstraints(maxWidth: 156, minHeight: 24),
            suffixIcon: _statementPath == null
                ? TextButton.icon(
                    onPressed: _pickStatement,
                    icon: const Icon(Icons.attach_file, size: 16),
                    label: const Text('Attach PDF', maxLines: 1, softWrap: false),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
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
        ),
      ),
      _textField(_receivedNotes, 'Notes', lines: 2),
    ];
  }

  List<Widget> _paidFields() {
    final recipientRows = _recipientType == 'artist'
        ? widget.artists
        : _recipientType == 'label' ? widget.labels : _rightsHolders;
    final nameKey = _recipientType == 'artist' ? 'display_name' : 'name';
    return [
      _fieldRow(
      DropdownButtonFormField<String>(
        value: _recipientType,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Paid To', hasError: false),
        items: const [
          DropdownMenuItem(value: 'artist', child: Text('Artist')),
          DropdownMenuItem(value: 'label', child: Text('Label')),
          DropdownMenuItem(value: 'rights_holder', child: Text('Rights Holder')),
        ],
        onChanged: (v) => setState(() { _recipientType = v ?? 'rights_holder'; _recipientId = null; }),
      ),
      DropdownButtonFormField<String>(
        value: _recipientId,
        isExpanded: true,
        decoration: _validationDropdownDecoration(
          _recipientType == 'artist' ? 'Select Artist' : _recipientType == 'label' ? 'Select Label' : 'Select Rights Holder',
          hasError: _showValidationErrors && _recipientId == null),
        items: recipientRows.map((row) => DropdownMenuItem<String>(
          value: row['id'].toString(), child: Text((row[nameKey] ?? '').toString()))).toList(),
        onChanged: _recipientType == 'rights_holder' && _rightsLoading ? null : (v) => setState(() => _recipientId = v),
        validator: (v) => v == null ? 'Select a recipient' : null,
      ),
      ),
      _fieldRow(
        _dateField(_paymentDate, 'Payment date'),
        DropdownButtonFormField<int>(
          value: _walletId,
          isExpanded: true,
          decoration: _validationDropdownDecoration('Payment wallet', hasError: _showValidationErrors && _walletId == null),
          items: widget.wallets.map((wallet) => DropdownMenuItem<int>(
            value: (wallet['id'] as num).toInt(), child: Text('${wallet['name']} • ${wallet['currency'] ?? 'PKR'}'))).toList(),
          onChanged: _selectWallet,
          validator: (v) => v == null ? 'Select a payment wallet' : null,
        ),
      ),
      _fieldRow(
        _textField(_paymentAmount, 'Gross amount', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid gross amount' : null; }),
        _textField(_ourCommission, 'Commission / Fee', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); final gross = double.tryParse(_paymentAmount.text.trim()); return n == null || !n.isFinite || n < 0 || (gross != null && n >= gross) ? 'Enter a valid commission' : null; }),
      ),
      _fieldRow(
        Builder(builder: (context) {
          final gross = double.tryParse(_paymentAmount.text.trim()) ?? 0;
          final commission = double.tryParse(_ourCommission.text.trim()) ?? 0;
          return InputDecorator(
            decoration: InputDecoration(
              labelText: 'Net Paid',
              border: _fieldBorder(Theme.of(context).colorScheme.outline),
              enabledBorder: _fieldBorder(Theme.of(context).colorScheme.outline),
              focusedBorder: _fieldBorder(Theme.of(context).colorScheme.primary),
              disabledBorder: _fieldBorder(Theme.of(context).colorScheme.outline),
              errorBorder: _fieldBorder(Theme.of(context).colorScheme.error),
              focusedErrorBorder: _fieldBorder(Theme.of(context).colorScheme.error),
              isDense: true,
              contentPadding: _royaltyFieldContentPadding,
              constraints: const BoxConstraints.tightFor(height: _royaltyFieldHeight),
            ),
            child: Text(
              (gross - commission).toStringAsFixed(_roundingDecimals),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          );
        }),
        _textField(_reference, 'Payment reference', required: _requirePaymentReference, lines: 1),
      ),
      _textField(_paidNotes, 'Notes', lines: 2),
    ];
  }

  Future<void> _submit() async {
    setState(() => _showValidationErrors = true);
    if (!_formKey.currentState!.validate()) return;
    final gross = double.tryParse(_gross.text.trim());
    final deductions = double.tryParse(_deductions.text.trim());
    final amount = double.tryParse(_paymentAmount.text.trim());
    final commission = double.tryParse(_ourCommission.text.trim());
    if (_type == 'received') {
      if (gross == null || deductions == null || gross <= 0 || deductions < 0 || deductions >= gross || _walletId == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid gross, deduction and wallet details.')));
        return;
      }
    } else if (amount == null || !amount.isFinite || amount <= 0 || commission == null || !commission.isFinite || commission < 0 || commission >= amount || _walletId == null || _recipientId == null || (_requirePaymentReference && _reference.text.trim().isEmpty) || (_minimumPayout > 0 && amount - commission < _minimumPayout)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid payment details.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final values = _type == 'received'
          ? <String, Object?>{
              'record_type': 'received',
              'distributor': _partnerType == 'distributor' ? _partnerName : null,
              'publisher': _partnerType == 'publisher' ? _partnerName : null,
              'type': _partnerType, 'label_name': _labelName,
              'period_start': _periodStartValue, 'period_end': _periodEndValue,
              'received_date': _storedDate(_receivedDate.text), 'gross_amount': gross,
              'deductions': deductions, 'currency_code': _currency.text.trim().toUpperCase(),
              'wallet_id': _walletId, 'statement_path': _statementPath,
              'reference': _reference.text.trim(), 'notes': _receivedNotes.text.trim(),
            }
          : <String, Object?>{
              'record_type': 'paid', 'recipient_type': _recipientType,
              'recipient_id': _recipientId,
              'recipient_name': _lookupName(recipientRowsForType, _recipientId,
                  _recipientType == 'artist' ? 'display_name' : 'name'),
              'gross_amount': amount, 'commission_amount': commission, 'amount': amount! - commission!,
              'payment_date': _storedDate(_paymentDate.text),
              'currency_code': _currency.text.trim().toUpperCase(),
              'wallet_id': _walletId, 'reference': _reference.text.trim(),
              'notes': _paidNotes.text.trim(),
            };
      await widget.onSave(values);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save royalty: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<Map<String, Object?>> get recipientRowsForType => _recipientType == 'artist'
      ? widget.artists
      : _recipientType == 'label' ? widget.labels : _rightsHolders;

  @override
  Widget build(BuildContext context) {
    final appTheme = Theme.of(context);
    final colors = appTheme.colorScheme;
    final royaltyInputTheme = appTheme.inputDecorationTheme.copyWith(
      border: _fieldBorder(colors.outline),
      enabledBorder: _fieldBorder(colors.outline),
      focusedBorder: _fieldBorder(colors.primary),
      disabledBorder: _fieldBorder(colors.outline),
      errorBorder: _fieldBorder(colors.error),
      focusedErrorBorder: _fieldBorder(colors.error),
    );
    return Theme(
      data: appTheme.copyWith(inputDecorationTheme: royaltyInputTheme),
      child: Form(
    key: _formKey,
    child: Column(children: [
      Expanded(child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 5, 16, 10),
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
                      child: Text('Royalties Received', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'paid',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Royalties Paid', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: widget.isEditing ? null : (value) {
                  setState(() {
                    _type = value.first;
                    if (_type == 'paid' && _walletCurrencies.isNotEmpty &&
                        !_walletCurrencies.contains(_currency.text.toUpperCase())) {
                      _currency.text = _walletCurrencies.first;
                    }
                  });
                  if (value.first == 'paid' && !_commissionWasEdited) {
                    _loadDefaultCommission();
                  }
                },
              ),
            ),
          ...(_type == 'received' ? _receivedFields() : _paidFields()),
          ].asMap().entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: _royaltyFieldVerticalGap),
                child: entry.value,
              )),
        ],
      )),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : widget.isEditing ? 'Save changes' : 'Save royalty'),
        )),
      ),
    ]),
      ),
    );
  }
}
).firstMatch(raw);
    return match == null ? _today() : raw;
  }

  static String _storedDate(String value) {
    final match = RegExp(r'^(\\d{2})-(\\d{2})-(\\d{4})

  String _type = 'received';
  String _partnerType = 'distributor';
  String? _partnerName;
  String? _partnerSelection;
  String? _labelName;
  int? _walletId;
  String? _statementPath;
  String _recipientType = 'rights_holder';
  String? _recipientId;
  bool _saving = false;
  bool _showValidationErrors = false;
  bool _commissionWasEdited = false;
  double _defaultCommissionPercent = 0;
  int _roundingDecimals = 2;
  double _minimumPayout = 0;
  bool _autoCommissionEnabled = true;
  bool _requirePaymentReference = false;

  @override
  void initState() {
    super.initState();
    _referenceFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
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
    final savedPeriodStart = DateTime.tryParse(v['period_start']?.toString() ?? '');
    if (savedPeriodStart != null) {
      _selectedMonth = '${savedPeriodStart.year.toString().padLeft(4, '0')}-${savedPeriodStart.month.toString().padLeft(2, '0')}';
    }
    _receivedDate.text = v['received_date']?.toString() ?? _today();
    _gross.text = v['gross_amount']?.toString() ?? '';
    _deductions.text = v['deductions']?.toString() ?? '0';
    _currency.text = v['currency_code']?.toString() ?? 'USD';
    _walletId = (v['wallet_id'] as num?)?.toInt();
    _statementPath = v['statement_path']?.toString();
    _reference.text = v['reference']?.toString() ?? '';
    _receivedNotes.text = v['notes']?.toString() ?? '';
    _recipientType = v['recipient_type']?.toString() ?? 'rights_holder';
    _recipientId = v['recipient_id']?.toString();
    _paymentDate.text = v['payment_date']?.toString() ?? _today();
    _paymentAmount.text = v['gross_amount']?.toString() ?? v['amount']?.toString() ?? '';
    _ourCommission.text = v['commission_amount']?.toString() ?? '0';
    _commissionWasEdited = widget.isEditing || v['commission_amount'] != null;
    _loadDefaultCommission();
    _paidNotes.text = v['notes']?.toString() ?? '';
    if (_walletId == null && widget.wallets.isNotEmpty) {
      _walletId = (widget.wallets.first['id'] as num).toInt();
      _currency.text = (widget.wallets.first['currency'] ?? 'PKR').toString().toUpperCase();
    }
    if (_type == 'paid' &&
        !_walletCurrencies.contains(_currency.text.toUpperCase()) &&
        _walletCurrencies.isNotEmpty) {
      _currency.text = _walletCurrencies.first;
    }
  }

  Future<void> _loadDefaultCommission() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    _defaultCommissionPercent = preferences.getDouble('workspace_royalty_default_commission_percent') ?? 0;
    _roundingDecimals = preferences.getInt('workspace_royalty_rounding_decimals') ?? 2;
    _minimumPayout = preferences.getDouble('workspace_royalty_minimum_payout') ?? 0;
    _autoCommissionEnabled = preferences.getBool('workspace_royalty_auto_commission') ?? true;
    _requirePaymentReference = preferences.getBool('workspace_royalty_require_payment_reference') ?? false;
    if (!widget.isEditing && _type == 'paid' && !_commissionWasEdited && _autoCommissionEnabled) {
      _applyDefaultCommission();
      setState(() {});
    }
  }

  void _applyDefaultCommission() {
    final gross = double.tryParse(_paymentAmount.text.trim());
    if (gross == null || !gross.isFinite || gross <= 0) {
      _ourCommission.text = '0';
      return;
    }
    _ourCommission.text = (gross * _defaultCommissionPercent / 100).toStringAsFixed(_roundingDecimals);
  }

  Future<void> _loadRightsData() async {
    try {
      final holders = await _rightsService.holders();
      if (!mounted) return;
      setState(() {
        _rightsHolders = holders;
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
    for (final c in [_receivedDate, _gross, _deductions,
      _currency, _reference, _receivedNotes, _paymentDate, _paymentAmount, _ourCommission, _paidNotes]) {
      c.dispose();
    }
    _referenceFocusNode.dispose();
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

  List<DropdownMenuItem<String>> get _monthItems {
    final now = DateTime.now();
    final firstMonth = DateTime(now.year - 10, 1);
    final lastMonth = DateTime(now.year + 5, 12);
    final items = <DropdownMenuItem<String>>[];
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    for (var date = firstMonth; !date.isAfter(lastMonth); date = DateTime(date.year, date.month + 1)) {
      final key = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';
      items.add(DropdownMenuItem<String>(value: key, child: Text('${names[date.month - 1]} ${date.year}')));
    }
    return items;
  }

  String? get _periodStartValue {
    final value = _selectedMonth;
    if (value == null) return null;
    final date = DateTime.tryParse('$value-01');
    if (date == null) return null;
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-01';
  }

  String? get _periodEndValue {
    final value = _selectedMonth;
    if (value == null) return null;
    final date = DateTime.tryParse('$value-01');
    if (date == null) return null;
    final lastDay = DateTime(date.year, date.month + 1, 0).day;
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${lastDay.toString().padLeft(2, '0')}';
  }

  OutlineInputBorder _fieldBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(_royaltyFieldRadius),
    borderSide: BorderSide(color: color),
  );

  Widget _dateField(TextEditingController controller, String label, {bool required = true}) {
    final hasError = _showValidationErrors && required && controller.text.trim().isEmpty;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.outline);
    return SizedBox(
      height: _royaltyFieldHeight,
      child: Padding(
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
            focusedBorder: _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.primary),
            disabledBorder: outline,
            errorBorder: _fieldBorder(errorColor),
            focusedErrorBorder: _fieldBorder(errorColor),
            errorStyle: const TextStyle(height: 0, fontSize: 0),
            constraints: const BoxConstraints.tightFor(height: _royaltyFieldHeight),
        isDense: true,
        contentPadding: _royaltyFieldContentPadding,
            // Keep the calendar affordance compact so the floating label
            // does not force the date field taller than other 48px fields.
            suffixIconConstraints: const BoxConstraints.tightFor(width: 40, height: 24),
            suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20)),
          validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
        ),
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
    final outline = _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.outline);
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
          focusedBorder: _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.primary),
          disabledBorder: outline,
          errorBorder: _fieldBorder(errorColor),
          focusedErrorBorder: _fieldBorder(errorColor),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: lines == 1 ? const BoxConstraints.tightFor(height: _royaltyFieldHeight) : null,
          isDense: true,
          contentPadding: _royaltyFieldContentPadding,
          suffixIcon: suffixIcon,
          suffixIconConstraints: suffixIconConstraints ?? (suffixIcon == null ? null : const BoxConstraints.tightFor(width: 40)),
          helperText: helperText,
        ),
        onChanged: (_) {
          if (controller == _paymentAmount && !_commissionWasEdited && !widget.isEditing && _autoCommissionEnabled) {
            _applyDefaultCommission();
          }
          if (controller == _ourCommission) _commissionWasEdited = true;
          if (_showValidationErrors || controller == _paymentAmount || controller == _ourCommission) setState(() {});
        },
        validator: validator ?? (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );
  }

  InputDecoration _validationDropdownDecoration(String label, {required bool hasError}) {
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.outline);
    return InputDecoration(
      labelText: hasError ? 'Required' : label,
      labelStyle: hasError ? TextStyle(color: errorColor) : null,
      floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
      border: outline,
      enabledBorder: outline,
      focusedBorder: _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.primary),
      disabledBorder: outline,
      errorBorder: _fieldBorder(errorColor),
      focusedErrorBorder: _fieldBorder(errorColor),
      errorStyle: const TextStyle(height: 0, fontSize: 0),
      constraints: const BoxConstraints.tightFor(height: _royaltyFieldHeight),
      isDense: true,
      contentPadding: _royaltyFieldContentPadding,
    );
  }

  Widget _fieldRow(Widget first, Widget second) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: SizedBox(height: _royaltyFieldHeight, child: first)),
      const SizedBox(width: _royaltyFieldHorizontalGap),
      Expanded(child: SizedBox(height: _royaltyFieldHeight, child: second)),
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

  void _selectWallet(int? value) {
    setState(() {
      _walletId = value;
      final matches = widget.wallets.where((w) => (w['id'] as num).toInt() == value).toList();
      if (matches.isNotEmpty) _currency.text = (matches.first['currency'] ?? 'PKR').toString().toUpperCase();
    });
  }

  String _lookupName(List<Map<String, Object?>> rows, String? id, String key) {
    for (final row in rows) { if (row['id']?.toString() == id) return row[key]?.toString() ?? ''; }
    return '';
  }

  List<Widget> _receivedFields() {
    final sources = [
      ...widget.distributors.map((r) => {'name': r['name'].toString(), 'type': 'distributor'}),
      ...widget.publishers.map((r) => {'name': r['name'].toString(), 'type': 'publisher'}),
    ];
    return [
      _fieldRow(
      DropdownButtonFormField<String>(
        value: _partnerSelection,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Distributor / Publisher', hasError: _showValidationErrors && (_partnerSelection == null || _partnerSelection!.isEmpty)),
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
        decoration: _validationDropdownDecoration('Label (optional)', hasError: false),
        items: [const DropdownMenuItem<String>(value: null, child: Text('No label')),
          ...widget.labels.map((r) => DropdownMenuItem<String>(value: r['name'].toString(), child: Text(r['name'].toString())))],
        onChanged: (v) => setState(() => _labelName = v),
      ),
      ),
      DropdownButtonFormField<String>(
        value: _selectedMonth,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Month', hasError: _showValidationErrors && _selectedMonth == null),
        items: _monthItems,
        onChanged: (value) => setState(() => _selectedMonth = value),
        validator: (value) => value == null || value.isEmpty ? 'Select a month' : null,
      ),
      _fieldRow(
        _dateField(_receivedDate, 'Receiving date'),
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
      ),
      _fieldRow(
        _textField(_gross, 'Gross amount', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid gross amount' : null; }),
        _textField(_deductions, 'Deduction', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); final gross = double.tryParse(_gross.text.trim()); return n == null || !n.isFinite || n < 0 || (gross != null && n >= gross) ? 'Enter a valid deduction' : null; }),
      ),
      SizedBox(
        height: _royaltyFieldHeight,
        child: TextFormField(
          controller: _reference,
          focusNode: _referenceFocusNode,
          onChanged: (_) => setState(() {}),
          maxLines: 1,
          decoration: _validationDropdownDecoration('Reference', hasError: false).copyWith(
            suffixIconConstraints: const BoxConstraints(maxWidth: 156, minHeight: 24),
            suffixIcon: _statementPath == null
                ? TextButton.icon(
                    onPressed: _pickStatement,
                    icon: const Icon(Icons.attach_file, size: 16),
                    label: const Text('Attach PDF', maxLines: 1, softWrap: false),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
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
        ),
      ),
      _textField(_receivedNotes, 'Notes', lines: 2),
    ];
  }

  List<Widget> _paidFields() {
    final recipientRows = _recipientType == 'artist'
        ? widget.artists
        : _recipientType == 'label' ? widget.labels : _rightsHolders;
    final nameKey = _recipientType == 'artist' ? 'display_name' : 'name';
    return [
      _fieldRow(
      DropdownButtonFormField<String>(
        value: _recipientType,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Paid To', hasError: false),
        items: const [
          DropdownMenuItem(value: 'artist', child: Text('Artist')),
          DropdownMenuItem(value: 'label', child: Text('Label')),
          DropdownMenuItem(value: 'rights_holder', child: Text('Rights Holder')),
        ],
        onChanged: (v) => setState(() { _recipientType = v ?? 'rights_holder'; _recipientId = null; }),
      ),
      DropdownButtonFormField<String>(
        value: _recipientId,
        isExpanded: true,
        decoration: _validationDropdownDecoration(
          _recipientType == 'artist' ? 'Select Artist' : _recipientType == 'label' ? 'Select Label' : 'Select Rights Holder',
          hasError: _showValidationErrors && _recipientId == null),
        items: recipientRows.map((row) => DropdownMenuItem<String>(
          value: row['id'].toString(), child: Text((row[nameKey] ?? '').toString()))).toList(),
        onChanged: _recipientType == 'rights_holder' && _rightsLoading ? null : (v) => setState(() => _recipientId = v),
        validator: (v) => v == null ? 'Select a recipient' : null,
      ),
      ),
      _fieldRow(
        _dateField(_paymentDate, 'Payment date'),
        DropdownButtonFormField<int>(
          value: _walletId,
          isExpanded: true,
          decoration: _validationDropdownDecoration('Payment wallet', hasError: _showValidationErrors && _walletId == null),
          items: widget.wallets.map((wallet) => DropdownMenuItem<int>(
            value: (wallet['id'] as num).toInt(), child: Text('${wallet['name']} • ${wallet['currency'] ?? 'PKR'}'))).toList(),
          onChanged: _selectWallet,
          validator: (v) => v == null ? 'Select a payment wallet' : null,
        ),
      ),
      _fieldRow(
        _textField(_paymentAmount, 'Gross amount', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid gross amount' : null; }),
        _textField(_ourCommission, 'Commission / Fee', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); final gross = double.tryParse(_paymentAmount.text.trim()); return n == null || !n.isFinite || n < 0 || (gross != null && n >= gross) ? 'Enter a valid commission' : null; }),
      ),
      _fieldRow(
        Builder(builder: (context) {
          final gross = double.tryParse(_paymentAmount.text.trim()) ?? 0;
          final commission = double.tryParse(_ourCommission.text.trim()) ?? 0;
          return InputDecorator(
            decoration: InputDecoration(
              labelText: 'Net Paid',
              border: _fieldBorder(Theme.of(context).colorScheme.outline),
              enabledBorder: _fieldBorder(Theme.of(context).colorScheme.outline),
              focusedBorder: _fieldBorder(Theme.of(context).colorScheme.primary),
              disabledBorder: _fieldBorder(Theme.of(context).colorScheme.outline),
              errorBorder: _fieldBorder(Theme.of(context).colorScheme.error),
              focusedErrorBorder: _fieldBorder(Theme.of(context).colorScheme.error),
              isDense: true,
              contentPadding: _royaltyFieldContentPadding,
              constraints: const BoxConstraints.tightFor(height: _royaltyFieldHeight),
            ),
            child: Text(
              (gross - commission).toStringAsFixed(_roundingDecimals),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          );
        }),
        _textField(_reference, 'Payment reference', required: _requirePaymentReference, lines: 1),
      ),
      _textField(_paidNotes, 'Notes', lines: 2),
    ];
  }

  Future<void> _submit() async {
    setState(() => _showValidationErrors = true);
    if (!_formKey.currentState!.validate()) return;
    final gross = double.tryParse(_gross.text.trim());
    final deductions = double.tryParse(_deductions.text.trim());
    final amount = double.tryParse(_paymentAmount.text.trim());
    final commission = double.tryParse(_ourCommission.text.trim());
    if (_type == 'received') {
      if (gross == null || deductions == null || gross <= 0 || deductions < 0 || deductions >= gross || _walletId == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid gross, deduction and wallet details.')));
        return;
      }
    } else if (amount == null || !amount.isFinite || amount <= 0 || commission == null || !commission.isFinite || commission < 0 || commission >= amount || _walletId == null || _recipientId == null || (_requirePaymentReference && _reference.text.trim().isEmpty) || (_minimumPayout > 0 && amount - commission < _minimumPayout)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid payment details.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final values = _type == 'received'
          ? <String, Object?>{
              'record_type': 'received',
              'distributor': _partnerType == 'distributor' ? _partnerName : null,
              'publisher': _partnerType == 'publisher' ? _partnerName : null,
              'type': _partnerType, 'label_name': _labelName,
              'period_start': _periodStartValue, 'period_end': _periodEndValue,
              'received_date': _receivedDate.text.trim(), 'gross_amount': gross,
              'deductions': deductions, 'currency_code': _currency.text.trim().toUpperCase(),
              'wallet_id': _walletId, 'statement_path': _statementPath,
              'reference': _reference.text.trim(), 'notes': _receivedNotes.text.trim(),
            }
          : <String, Object?>{
              'record_type': 'paid', 'recipient_type': _recipientType,
              'recipient_id': _recipientId,
              'recipient_name': _lookupName(recipientRowsForType, _recipientId,
                  _recipientType == 'artist' ? 'display_name' : 'name'),
              'gross_amount': amount, 'commission_amount': commission, 'amount': amount! - commission!,
              'payment_date': _paymentDate.text.trim(),
              'currency_code': _currency.text.trim().toUpperCase(),
              'wallet_id': _walletId, 'reference': _reference.text.trim(),
              'notes': _paidNotes.text.trim(),
            };
      await widget.onSave(values);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save royalty: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<Map<String, Object?>> get recipientRowsForType => _recipientType == 'artist'
      ? widget.artists
      : _recipientType == 'label' ? widget.labels : _rightsHolders;

  @override
  Widget build(BuildContext context) {
    final appTheme = Theme.of(context);
    final colors = appTheme.colorScheme;
    final royaltyInputTheme = appTheme.inputDecorationTheme.copyWith(
      border: _fieldBorder(colors.outline),
      enabledBorder: _fieldBorder(colors.outline),
      focusedBorder: _fieldBorder(colors.primary),
      disabledBorder: _fieldBorder(colors.outline),
      errorBorder: _fieldBorder(colors.error),
      focusedErrorBorder: _fieldBorder(colors.error),
    );
    return Theme(
      data: appTheme.copyWith(inputDecorationTheme: royaltyInputTheme),
      child: Form(
    key: _formKey,
    child: Column(children: [
      Expanded(child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 5, 16, 10),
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
                      child: Text('Royalties Received', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'paid',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Royalties Paid', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: widget.isEditing ? null : (value) {
                  setState(() {
                    _type = value.first;
                    if (_type == 'paid' && _walletCurrencies.isNotEmpty &&
                        !_walletCurrencies.contains(_currency.text.toUpperCase())) {
                      _currency.text = _walletCurrencies.first;
                    }
                  });
                  if (value.first == 'paid' && !_commissionWasEdited) {
                    _loadDefaultCommission();
                  }
                },
              ),
            ),
          ...(_type == 'received' ? _receivedFields() : _paidFields()),
          ].asMap().entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: _royaltyFieldVerticalGap),
                child: entry.value,
              )),
        ],
      )),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : widget.isEditing ? 'Save changes' : 'Save royalty'),
        )),
      ),
    ]),
      ),
    );
  }
}
).firstMatch(value.trim());
    if (match == null) return value.trim();
    return '${match.group(3)}-${match.group(2)}-${match.group(1)}';
  }

  String _type = 'received';
  String _partnerType = 'distributor';
  String? _partnerName;
  String? _partnerSelection;
  String? _labelName;
  int? _walletId;
  String? _statementPath;
  String _recipientType = 'rights_holder';
  String? _recipientId;
  bool _saving = false;
  bool _showValidationErrors = false;
  bool _commissionWasEdited = false;
  double _defaultCommissionPercent = 0;
  int _roundingDecimals = 2;
  double _minimumPayout = 0;
  bool _autoCommissionEnabled = true;
  bool _requirePaymentReference = false;

  @override
  void initState() {
    super.initState();
    _referenceFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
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
    final savedPeriodStart = DateTime.tryParse(v['period_start']?.toString() ?? '');
    if (savedPeriodStart != null) {
      _selectedMonth = '${savedPeriodStart.year.toString().padLeft(4, '0')}-${savedPeriodStart.month.toString().padLeft(2, '0')}';
    }
    _receivedDate.text = v['received_date']?.toString() ?? _today();
    _gross.text = v['gross_amount']?.toString() ?? '';
    _deductions.text = v['deductions']?.toString() ?? '0';
    _currency.text = v['currency_code']?.toString() ?? 'USD';
    _walletId = (v['wallet_id'] as num?)?.toInt();
    _statementPath = v['statement_path']?.toString();
    _reference.text = v['reference']?.toString() ?? '';
    _receivedNotes.text = v['notes']?.toString() ?? '';
    _recipientType = v['recipient_type']?.toString() ?? 'rights_holder';
    _recipientId = v['recipient_id']?.toString();
    _paymentDate.text = v['payment_date']?.toString() ?? _today();
    _paymentAmount.text = v['gross_amount']?.toString() ?? v['amount']?.toString() ?? '';
    _ourCommission.text = v['commission_amount']?.toString() ?? '0';
    _commissionWasEdited = widget.isEditing || v['commission_amount'] != null;
    _loadDefaultCommission();
    _paidNotes.text = v['notes']?.toString() ?? '';
    if (_walletId == null && widget.wallets.isNotEmpty) {
      _walletId = (widget.wallets.first['id'] as num).toInt();
      _currency.text = (widget.wallets.first['currency'] ?? 'PKR').toString().toUpperCase();
    }
    if (_type == 'paid' &&
        !_walletCurrencies.contains(_currency.text.toUpperCase()) &&
        _walletCurrencies.isNotEmpty) {
      _currency.text = _walletCurrencies.first;
    }
  }

  Future<void> _loadDefaultCommission() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    _defaultCommissionPercent = preferences.getDouble('workspace_royalty_default_commission_percent') ?? 0;
    _roundingDecimals = preferences.getInt('workspace_royalty_rounding_decimals') ?? 2;
    _minimumPayout = preferences.getDouble('workspace_royalty_minimum_payout') ?? 0;
    _autoCommissionEnabled = preferences.getBool('workspace_royalty_auto_commission') ?? true;
    _requirePaymentReference = preferences.getBool('workspace_royalty_require_payment_reference') ?? false;
    if (!widget.isEditing && _type == 'paid' && !_commissionWasEdited && _autoCommissionEnabled) {
      _applyDefaultCommission();
      setState(() {});
    }
  }

  void _applyDefaultCommission() {
    final gross = double.tryParse(_paymentAmount.text.trim());
    if (gross == null || !gross.isFinite || gross <= 0) {
      _ourCommission.text = '0';
      return;
    }
    _ourCommission.text = (gross * _defaultCommissionPercent / 100).toStringAsFixed(_roundingDecimals);
  }

  Future<void> _loadRightsData() async {
    try {
      final holders = await _rightsService.holders();
      if (!mounted) return;
      setState(() {
        _rightsHolders = holders;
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
    for (final c in [_receivedDate, _gross, _deductions,
      _currency, _reference, _receivedNotes, _paymentDate, _paymentAmount, _ourCommission, _paidNotes]) {
      c.dispose();
    }
    _referenceFocusNode.dispose();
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

  List<DropdownMenuItem<String>> get _monthItems {
    final now = DateTime.now();
    final firstMonth = DateTime(now.year - 10, 1);
    final lastMonth = DateTime(now.year + 5, 12);
    final items = <DropdownMenuItem<String>>[];
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    for (var date = firstMonth; !date.isAfter(lastMonth); date = DateTime(date.year, date.month + 1)) {
      final key = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';
      items.add(DropdownMenuItem<String>(value: key, child: Text('${names[date.month - 1]} ${date.year}')));
    }
    return items;
  }

  String? get _periodStartValue {
    final value = _selectedMonth;
    if (value == null) return null;
    final date = DateTime.tryParse('$value-01');
    if (date == null) return null;
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-01';
  }

  String? get _periodEndValue {
    final value = _selectedMonth;
    if (value == null) return null;
    final date = DateTime.tryParse('$value-01');
    if (date == null) return null;
    final lastDay = DateTime(date.year, date.month + 1, 0).day;
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${lastDay.toString().padLeft(2, '0')}';
  }

  OutlineInputBorder _fieldBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(_royaltyFieldRadius),
    borderSide: BorderSide(color: color),
  );

  Widget _dateField(TextEditingController controller, String label, {bool required = true}) {
    final hasError = _showValidationErrors && required && controller.text.trim().isEmpty;
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.outline);
    return SizedBox(
      height: _royaltyFieldHeight,
      child: Padding(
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
            focusedBorder: _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.primary),
            disabledBorder: outline,
            errorBorder: _fieldBorder(errorColor),
            focusedErrorBorder: _fieldBorder(errorColor),
            errorStyle: const TextStyle(height: 0, fontSize: 0),
            constraints: const BoxConstraints.tightFor(height: _royaltyFieldHeight),
        isDense: true,
        contentPadding: _royaltyFieldContentPadding,
            // Keep the calendar affordance compact so the floating label
            // does not force the date field taller than other 48px fields.
            suffixIconConstraints: const BoxConstraints.tightFor(width: 40, height: 24),
            suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20)),
          validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
        ),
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
    final outline = _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.outline);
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
          focusedBorder: _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.primary),
          disabledBorder: outline,
          errorBorder: _fieldBorder(errorColor),
          focusedErrorBorder: _fieldBorder(errorColor),
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          constraints: lines == 1 ? const BoxConstraints.tightFor(height: _royaltyFieldHeight) : null,
          isDense: true,
          contentPadding: _royaltyFieldContentPadding,
          suffixIcon: suffixIcon,
          suffixIconConstraints: suffixIconConstraints ?? (suffixIcon == null ? null : const BoxConstraints.tightFor(width: 40)),
          helperText: helperText,
        ),
        onChanged: (_) {
          if (controller == _paymentAmount && !_commissionWasEdited && !widget.isEditing && _autoCommissionEnabled) {
            _applyDefaultCommission();
          }
          if (controller == _ourCommission) _commissionWasEdited = true;
          if (_showValidationErrors || controller == _paymentAmount || controller == _ourCommission) setState(() {});
        },
        validator: validator ?? (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );
  }

  InputDecoration _validationDropdownDecoration(String label, {required bool hasError}) {
    final errorColor = Theme.of(context).colorScheme.error;
    final outline = _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.outline);
    return InputDecoration(
      labelText: hasError ? 'Required' : label,
      labelStyle: hasError ? TextStyle(color: errorColor) : null,
      floatingLabelStyle: hasError ? TextStyle(color: errorColor) : null,
      border: outline,
      enabledBorder: outline,
      focusedBorder: _fieldBorder(hasError ? errorColor : Theme.of(context).colorScheme.primary),
      disabledBorder: outline,
      errorBorder: _fieldBorder(errorColor),
      focusedErrorBorder: _fieldBorder(errorColor),
      errorStyle: const TextStyle(height: 0, fontSize: 0),
      constraints: const BoxConstraints.tightFor(height: _royaltyFieldHeight),
      isDense: true,
      contentPadding: _royaltyFieldContentPadding,
    );
  }

  Widget _fieldRow(Widget first, Widget second) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: SizedBox(height: _royaltyFieldHeight, child: first)),
      const SizedBox(width: _royaltyFieldHorizontalGap),
      Expanded(child: SizedBox(height: _royaltyFieldHeight, child: second)),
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

  void _selectWallet(int? value) {
    setState(() {
      _walletId = value;
      final matches = widget.wallets.where((w) => (w['id'] as num).toInt() == value).toList();
      if (matches.isNotEmpty) _currency.text = (matches.first['currency'] ?? 'PKR').toString().toUpperCase();
    });
  }

  String _lookupName(List<Map<String, Object?>> rows, String? id, String key) {
    for (final row in rows) { if (row['id']?.toString() == id) return row[key]?.toString() ?? ''; }
    return '';
  }

  List<Widget> _receivedFields() {
    final sources = [
      ...widget.distributors.map((r) => {'name': r['name'].toString(), 'type': 'distributor'}),
      ...widget.publishers.map((r) => {'name': r['name'].toString(), 'type': 'publisher'}),
    ];
    return [
      _fieldRow(
      DropdownButtonFormField<String>(
        value: _partnerSelection,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Distributor / Publisher', hasError: _showValidationErrors && (_partnerSelection == null || _partnerSelection!.isEmpty)),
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
        decoration: _validationDropdownDecoration('Label (optional)', hasError: false),
        items: [const DropdownMenuItem<String>(value: null, child: Text('No label')),
          ...widget.labels.map((r) => DropdownMenuItem<String>(value: r['name'].toString(), child: Text(r['name'].toString())))],
        onChanged: (v) => setState(() => _labelName = v),
      ),
      ),
      DropdownButtonFormField<String>(
        value: _selectedMonth,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Month', hasError: _showValidationErrors && _selectedMonth == null),
        items: _monthItems,
        onChanged: (value) => setState(() => _selectedMonth = value),
        validator: (value) => value == null || value.isEmpty ? 'Select a month' : null,
      ),
      _fieldRow(
        _dateField(_receivedDate, 'Receiving date'),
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
      ),
      _fieldRow(
        _textField(_gross, 'Gross amount', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid gross amount' : null; }),
        _textField(_deductions, 'Deduction', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); final gross = double.tryParse(_gross.text.trim()); return n == null || !n.isFinite || n < 0 || (gross != null && n >= gross) ? 'Enter a valid deduction' : null; }),
      ),
      SizedBox(
        height: _royaltyFieldHeight,
        child: TextFormField(
          controller: _reference,
          focusNode: _referenceFocusNode,
          onChanged: (_) => setState(() {}),
          maxLines: 1,
          decoration: _validationDropdownDecoration('Reference', hasError: false).copyWith(
            suffixIconConstraints: const BoxConstraints(maxWidth: 156, minHeight: 24),
            suffixIcon: _statementPath == null
                ? TextButton.icon(
                    onPressed: _pickStatement,
                    icon: const Icon(Icons.attach_file, size: 16),
                    label: const Text('Attach PDF', maxLines: 1, softWrap: false),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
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
        ),
      ),
      _textField(_receivedNotes, 'Notes', lines: 2),
    ];
  }

  List<Widget> _paidFields() {
    final recipientRows = _recipientType == 'artist'
        ? widget.artists
        : _recipientType == 'label' ? widget.labels : _rightsHolders;
    final nameKey = _recipientType == 'artist' ? 'display_name' : 'name';
    return [
      _fieldRow(
      DropdownButtonFormField<String>(
        value: _recipientType,
        isExpanded: true,
        decoration: _validationDropdownDecoration('Paid To', hasError: false),
        items: const [
          DropdownMenuItem(value: 'artist', child: Text('Artist')),
          DropdownMenuItem(value: 'label', child: Text('Label')),
          DropdownMenuItem(value: 'rights_holder', child: Text('Rights Holder')),
        ],
        onChanged: (v) => setState(() { _recipientType = v ?? 'rights_holder'; _recipientId = null; }),
      ),
      DropdownButtonFormField<String>(
        value: _recipientId,
        isExpanded: true,
        decoration: _validationDropdownDecoration(
          _recipientType == 'artist' ? 'Select Artist' : _recipientType == 'label' ? 'Select Label' : 'Select Rights Holder',
          hasError: _showValidationErrors && _recipientId == null),
        items: recipientRows.map((row) => DropdownMenuItem<String>(
          value: row['id'].toString(), child: Text((row[nameKey] ?? '').toString()))).toList(),
        onChanged: _recipientType == 'rights_holder' && _rightsLoading ? null : (v) => setState(() => _recipientId = v),
        validator: (v) => v == null ? 'Select a recipient' : null,
      ),
      ),
      _fieldRow(
        _dateField(_paymentDate, 'Payment date'),
        DropdownButtonFormField<int>(
          value: _walletId,
          isExpanded: true,
          decoration: _validationDropdownDecoration('Payment wallet', hasError: _showValidationErrors && _walletId == null),
          items: widget.wallets.map((wallet) => DropdownMenuItem<int>(
            value: (wallet['id'] as num).toInt(), child: Text('${wallet['name']} • ${wallet['currency'] ?? 'PKR'}'))).toList(),
          onChanged: _selectWallet,
          validator: (v) => v == null ? 'Select a payment wallet' : null,
        ),
      ),
      _fieldRow(
        _textField(_paymentAmount, 'Gross amount', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid gross amount' : null; }),
        _textField(_ourCommission, 'Commission / Fee', required: true, keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); final gross = double.tryParse(_paymentAmount.text.trim()); return n == null || !n.isFinite || n < 0 || (gross != null && n >= gross) ? 'Enter a valid commission' : null; }),
      ),
      _fieldRow(
        Builder(builder: (context) {
          final gross = double.tryParse(_paymentAmount.text.trim()) ?? 0;
          final commission = double.tryParse(_ourCommission.text.trim()) ?? 0;
          return InputDecorator(
            decoration: InputDecoration(
              labelText: 'Net Paid',
              border: _fieldBorder(Theme.of(context).colorScheme.outline),
              enabledBorder: _fieldBorder(Theme.of(context).colorScheme.outline),
              focusedBorder: _fieldBorder(Theme.of(context).colorScheme.primary),
              disabledBorder: _fieldBorder(Theme.of(context).colorScheme.outline),
              errorBorder: _fieldBorder(Theme.of(context).colorScheme.error),
              focusedErrorBorder: _fieldBorder(Theme.of(context).colorScheme.error),
              isDense: true,
              contentPadding: _royaltyFieldContentPadding,
              constraints: const BoxConstraints.tightFor(height: _royaltyFieldHeight),
            ),
            child: Text(
              (gross - commission).toStringAsFixed(_roundingDecimals),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          );
        }),
        _textField(_reference, 'Payment reference', required: _requirePaymentReference, lines: 1),
      ),
      _textField(_paidNotes, 'Notes', lines: 2),
    ];
  }

  Future<void> _submit() async {
    setState(() => _showValidationErrors = true);
    if (!_formKey.currentState!.validate()) return;
    final gross = double.tryParse(_gross.text.trim());
    final deductions = double.tryParse(_deductions.text.trim());
    final amount = double.tryParse(_paymentAmount.text.trim());
    final commission = double.tryParse(_ourCommission.text.trim());
    if (_type == 'received') {
      if (gross == null || deductions == null || gross <= 0 || deductions < 0 || deductions >= gross || _walletId == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid gross, deduction and wallet details.')));
        return;
      }
    } else if (amount == null || !amount.isFinite || amount <= 0 || commission == null || !commission.isFinite || commission < 0 || commission >= amount || _walletId == null || _recipientId == null || (_requirePaymentReference && _reference.text.trim().isEmpty) || (_minimumPayout > 0 && amount - commission < _minimumPayout)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid payment details.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final values = _type == 'received'
          ? <String, Object?>{
              'record_type': 'received',
              'distributor': _partnerType == 'distributor' ? _partnerName : null,
              'publisher': _partnerType == 'publisher' ? _partnerName : null,
              'type': _partnerType, 'label_name': _labelName,
              'period_start': _periodStartValue, 'period_end': _periodEndValue,
              'received_date': _receivedDate.text.trim(), 'gross_amount': gross,
              'deductions': deductions, 'currency_code': _currency.text.trim().toUpperCase(),
              'wallet_id': _walletId, 'statement_path': _statementPath,
              'reference': _reference.text.trim(), 'notes': _receivedNotes.text.trim(),
            }
          : <String, Object?>{
              'record_type': 'paid', 'recipient_type': _recipientType,
              'recipient_id': _recipientId,
              'recipient_name': _lookupName(recipientRowsForType, _recipientId,
                  _recipientType == 'artist' ? 'display_name' : 'name'),
              'gross_amount': amount, 'commission_amount': commission, 'amount': amount! - commission!,
              'payment_date': _paymentDate.text.trim(),
              'currency_code': _currency.text.trim().toUpperCase(),
              'wallet_id': _walletId, 'reference': _reference.text.trim(),
              'notes': _paidNotes.text.trim(),
            };
      await widget.onSave(values);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save royalty: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<Map<String, Object?>> get recipientRowsForType => _recipientType == 'artist'
      ? widget.artists
      : _recipientType == 'label' ? widget.labels : _rightsHolders;

  @override
  Widget build(BuildContext context) {
    final appTheme = Theme.of(context);
    final colors = appTheme.colorScheme;
    final royaltyInputTheme = appTheme.inputDecorationTheme.copyWith(
      border: _fieldBorder(colors.outline),
      enabledBorder: _fieldBorder(colors.outline),
      focusedBorder: _fieldBorder(colors.primary),
      disabledBorder: _fieldBorder(colors.outline),
      errorBorder: _fieldBorder(colors.error),
      focusedErrorBorder: _fieldBorder(colors.error),
    );
    return Theme(
      data: appTheme.copyWith(inputDecorationTheme: royaltyInputTheme),
      child: Form(
    key: _formKey,
    child: Column(children: [
      Expanded(child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 5, 16, 10),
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
                      child: Text('Royalties Received', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'paid',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Royalties Paid', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: widget.isEditing ? null : (value) {
                  setState(() {
                    _type = value.first;
                    if (_type == 'paid' && _walletCurrencies.isNotEmpty &&
                        !_walletCurrencies.contains(_currency.text.toUpperCase())) {
                      _currency.text = _walletCurrencies.first;
                    }
                  });
                  if (value.first == 'paid' && !_commissionWasEdited) {
                    _loadDefaultCommission();
                  }
                },
              ),
            ),
          ...(_type == 'received' ? _receivedFields() : _paidFields()),
          ].asMap().entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: _royaltyFieldVerticalGap),
                child: entry.value,
              )),
        ],
      )),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : widget.isEditing ? 'Save changes' : 'Save royalty'),
        )),
      ),
    ]),
      ),
    );
  }
}
