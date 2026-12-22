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
    required this.companies,
    required this.publishers,
    required this.distributors,
    required this.wallets,
    required this.onSave,
    this.initialValues = const {},
    this.isEditing = false,
  });

  final List<Map<String, Object?>> artists;
  final List<Map<String, Object?>> labels;
  final List<Map<String, Object?>> companies;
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

  final _receivedDate = TextEditingController(text: _today());
  final _gross = TextEditingController();
  final _deductions = TextEditingController(text: '0');
  final _netReceived = TextEditingController(text: '0.00');
  final _currency = TextEditingController(text: 'USD');
  final _reference = TextEditingController();
  final _referenceFocusNode = FocusNode();
  final _receivedNotes = TextEditingController();
  final _paymentDate = TextEditingController(text: _today());
  final _paymentAmount = TextEditingController();
  final _CommissionFee = TextEditingController(text: '0');
  final _paidNotes = TextEditingController();

  static String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}-${date.month.toString().padLeft(2, '0')}-${date.year.toString().padLeft(4, '0')}';

  static String _today() => _formatDate(DateTime.now());

  static String _displayDate(Object? value) {
    final raw = value?.toString().trim() ?? '';
    final date = DateTime.tryParse(raw);
    if (date != null) return _formatDate(date);
    final match = RegExp(r'^(\\d{2})-(\\d{2})-(\\d{4})$').firstMatch(raw);
    return match == null ? _today() : raw;
  }

  static String _storedDate(String value) {
    final match = RegExp(r'^(\\d{2})-(\\d{2})-(\\d{4})$').firstMatch(value.trim());
    if (match == null) return value.trim();
    return '${match.group(3)}-${match.group(2)}-${match.group(1)}';
  }

  String _type = 'received';
  String _partnerType = 'distributor';
  String? _partnerName;
  String? _partnerSelection;
  String? _companyLabelSelection;
  int? _walletId;
  String? _statementPath;
  String _recipientType = 'rights_holder';
  String? _recipientId;
  bool _saving = false;
  bool _showValidationErrors = false;
  bool _commissionWasEdited = false;
  bool _deductionWasEdited = false;
  double _defaultCommissionPercent = 0;
  double _defaultDeductionPercent = 0;
  int _roundingDecimals = 2;
  double _minimumPayout = 0;
  bool _autoCommissionEnabled = true;
  bool _autoDeductionEnabled = true;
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
    final savedCompanyLabel = v['label_name']?.toString();
    if (savedCompanyLabel != null && savedCompanyLabel.isNotEmpty) {
      final companyMatch = widget.companies.where((row) => row['name']?.toString() == savedCompanyLabel);
      final labelMatch = widget.labels.where((row) => row['name']?.toString() == savedCompanyLabel);
      if (companyMatch.isNotEmpty) {
        _companyLabelSelection = 'company|${companyMatch.first['id']}';
      } else if (labelMatch.isNotEmpty) {
        _companyLabelSelection = 'label|${labelMatch.first['id']}';
      }
    }
    if (_partnerName != null && _partnerName!.isNotEmpty) {
      final available = _partnerType == 'publisher' ? widget.publishers : widget.distributors;
      if (available.any((row) => row['name']?.toString() == _partnerName)) {
        _partnerSelection = '$_partnerType|$_partnerName';
      } else {
        _partnerName = null;
      }
    }
    _receivedDate.text = _displayDate(v['received_date']);
    _gross.text = v['gross_amount']?.toString() ?? '';
    _deductions.text = v['deductions']?.toString() ?? '0';
    _deductionWasEdited = widget.isEditing || v['deductions'] != null;
    _updateNetReceived();
    _currency.text = v['currency_code']?.toString() ?? 'USD';
    _walletId = (v['wallet_id'] as num?)?.toInt();
    _statementPath = v['statement_path']?.toString();
    _reference.text = v['reference']?.toString() ?? '';
    _receivedNotes.text = v['notes']?.toString() ?? '';
    _recipientType = v['recipient_type']?.toString() ?? 'rights_holder';
    _recipientId = v['recipient_id']?.toString();
    _paymentDate.text = _displayDate(v['payment_date']);
    _paymentAmount.text = v['gross_amount']?.toString() ?? v['amount']?.toString() ?? '';
    _CommissionFee.text = v['commission_amount']?.toString() ?? '0';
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
    _defaultDeductionPercent = preferences.getDouble('workspace_royalty_default_deduction_percent') ?? 0;
    _autoDeductionEnabled = preferences.getBool('workspace_royalty_auto_deduction') ?? true;
    _requirePaymentReference = preferences.getBool('workspace_royalty_require_payment_reference') ?? false;
    if (!widget.isEditing && _type == 'paid' && !_commissionWasEdited && _autoCommissionEnabled) {
      _applyDefaultCommission();
    }
    if (!widget.isEditing && _type == 'received' && !_deductionWasEdited && _autoDeductionEnabled) {
      _applyDefaultDeduction();
    }
    setState(() {});
  }

  void _applyDefaultCommission() {
    final gross = double.tryParse(_paymentAmount.text.trim());
    if (gross == null || !gross.isFinite || gross <= 0) {
      _CommissionFee.text = '0';
      return;
    }
    _CommissionFee.text = (gross * _defaultCommissionPercent / 100).toStringAsFixed(_roundingDecimals);
  }

  void _applyDefaultDeduction() {
    final gross = double.tryParse(_gross.text.trim());
    if (gross == null || !gross.isFinite || gross <= 0) {
      _deductions.text = '0';
    } else {
      _deductions.text = (gross * _defaultDeductionPercent / 100).toStringAsFixed(_roundingDecimals);
    }
    _updateNetReceived();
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
      _currency, _reference, _receivedNotes, _paymentDate, _paymentAmount, _CommissionFee, _paidNotes, _netReceived]) {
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

  void _updateNetReceived() {
    final gross = double.tryParse(_gross.text.trim()) ?? 0;
    final deductions = double.tryParse(_deductions.text.trim()) ?? 0;
    _netReceived.text = (gross - deductions).toStringAsFixed(2);
  }

  Widget _textField(TextEditingController controller, String label, {
    bool required = false, bool readOnly = false, TextInputType? keyboard, int lines = 1,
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
        readOnly: readOnly,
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
          if (controller == _CommissionFee) _commissionWasEdited = true;
          if (controller == _gross && !_deductionWasEdited && !widget.isEditing && _autoDeductionEnabled) {
            _applyDefaultDeduction();
          }
          if (controller == _deductions) _deductionWasEdited = true;
          if (controller == _gross || controller == _deductions) _updateNetReceived();
          if (_showValidationErrors || controller == _paymentAmount || controller == _CommissionFee || controller == _gross || controller == _deductions) setState(() {});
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

  String? get _selectedCompanyLabelName {
    final selection = _companyLabelSelection;
    if (selection == null) return null;
    final parts = selection.split('|');
    if (parts.length != 2) return null;
    final rows = parts[0] == 'company' ? widget.companies : widget.labels;
    return _lookupName(rows, parts[1], 'name');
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
            value: '${r['type']}|${r['name']}',
            child: Text("${r['name']} (${r['type'] == 'publisher' ? 'Publisher' : 'Distributor'})", maxLines: 1, overflow: TextOverflow.ellipsis),
          )).toList(),
          onChanged: (value) => setState(() {
            _partnerSelection = value;
            final parts = (value ?? '').split('|');
            if (parts.length == 2) { _partnerType = parts[0]; _partnerName = parts[1]; }
          }),
          validator: (v) => v == null || v.isEmpty ? 'Select a distributor or publisher' : null,
        ),
        DropdownButtonFormField<String>(
          value: _companyLabelSelection,
          isExpanded: true,
          decoration: _validationDropdownDecoration('Company / Label', hasError: false),
          items: [
            ...widget.companies.map((row) => DropdownMenuItem<String>(
              value: 'company|${row['id']}',
              child: Text('${row['name']} (Company)', maxLines: 1, overflow: TextOverflow.ellipsis),
            )),
            ...widget.labels.map((row) => DropdownMenuItem<String>(
              value: 'label|${row['id']}',
              child: Text('${row['name']} (Label)', maxLines: 1, overflow: TextOverflow.ellipsis),
            )),
          ],
          onChanged: (value) => setState(() => _companyLabelSelection = value),
        ),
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
      _fieldRow(
        _textField(_netReceived, 'Net Received', readOnly: true),
        _textField(_reference, 'Reference', lines: 1),
      ),

