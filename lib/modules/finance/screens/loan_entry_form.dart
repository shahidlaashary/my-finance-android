import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/shared/widgets/local_attachment_preview_grid.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/core/currency/currency_catalog.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/modules/finance/services/party_service.dart';

/// Naya loan ya existing loan ki details add aur update karne ka form.
class LoanEntryForm extends StatefulWidget {
  const LoanEntryForm({super.key});
  @override
  State<LoanEntryForm> createState() => _LoanEntryFormState();
}

class _LoanEntryFormState extends State<LoanEntryForm> {
  final _key = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  final _notes = TextEditingController();
  final _picker = ImagePicker();
  final List<PlatformFile> _pdfs = [];
  final List<XFile> _images = [];
  List<Map<String, dynamic>> _wallets = [], _parties = [];
  int? _walletId, _partyId;
  String _type = 'given';
  DateTime _date = DateTime.now(), _due = DateTime.now().add(const Duration(days: 30));
  bool _loading = false, _saving = false, _walletEnabled = true;

  @override
  void initState() { super.initState(); AppRefreshController.revision.addListener(_onAppDataChanged); _load(); }
  void _onAppDataChanged() { if (mounted) _load(preserveSelections: true); }
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); _amount.dispose(); _description.dispose(); _notes.dispose(); super.dispose(); }

  Future<void> _load({bool preserveSelections = false}) async {
    final previousWalletId = _walletId;
    final previousPartyId = _partyId;
    try {
      final results = await Future.wait<Object>([
        WalletService.getWallets(),
        PartyService.getParties(),
      ]);
      final wallets = results[0] as List<Map<String, dynamic>>;
      final parties = results[1] as List<Map<String, dynamic>>;
      if (!mounted) return;
      setState(() { _wallets = wallets; _parties = parties; if (wallets.isNotEmpty) _walletId = wallets.any((w) => (w['id'] as num).toInt() == (preserveSelections ? previousWalletId : null)) ? previousWalletId : (wallets.first['id'] as num).toInt(); _partyId = parties.any((p) => (p['id'] as num).toInt() == (preserveSelections ? previousPartyId : _partyId)) ? (preserveSelections ? previousPartyId : _partyId) : null; _loading = false; });
    } catch (e) { if (mounted && !preserveSelections) { setState(() => _loading = false); _msg(e); } }
  }
  void _msg(Object e) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
  InputDecoration _dec(String label, {IconData? icon, bool multiline = false}) => BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, label, label), prefixIcon: icon == null ? null : Icon(icon),), multiline: multiline);

  Widget _notesField() {
    return TextFormField(
      controller: _notes,
      maxLines: 2,
      decoration: _dec('Notes', icon: Icons.notes_rounded, multiline: true).copyWith(
        suffixIcon: PopupMenuButton<String>(
          tooltip: appText(context, 'Add attachment', 'منسلک فائل شامل کریں'),
          icon: Icon(Icons.attach_file_rounded, color: Theme.of(context).colorScheme.primary),
          onSelected: _attachments,
          itemBuilder: (context) => [
            PopupMenuItem(value: 'camera', child: Text(appText(context, 'Camera', 'کیمرہ'))),
            PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'گیلری'))),
            PopupMenuItem(value: 'pdf', child: Text(appText(context, 'Add PDFs', 'PDF فائلیں شامل کریں'))),
          ],
        ),
      ),
    );
  }
  Map<String, dynamic>? get _wallet { for (final w in _wallets) { if (w['id'] == _walletId) return w; } return null; }

  Future<void> _createParty() async {
    final name = TextEditingController(), phone = TextEditingController();
    String currency = await CurrencyService.getBaseCurrency();
    if (!CurrencyCatalog.supported.contains(currency.toUpperCase())) currency = 'PKR';
    if (!mounted) { name.dispose(); phone.dispose(); return; }
    final key = GlobalKey<FormState>();
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text(appText(context, 'Create Party', 'پارٹی بنائیں')),
        content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          BottomSheet.validatedTextFormField(context: context,controller: name, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Party name *', 'پارٹی کا نام *'))), validator: (v) => v == null || v.trim().isEmpty ? appText(context, 'Enter party name.', 'پارٹی کا نام درج کریں۔') : null),
          BottomSheet.validatedTextFormField(context: context, controller: phone, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Phone', 'فون'))), keyboardType: TextInputType.phone),
          BottomSheet.validatedDropdownFormField<String>(context: context, value: currency, isExpanded: true, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Currency', 'کرنسی'))),
            items: CurrencyCatalog.supported.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) { if (v != null) setDialogState(() => currency = v); }),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(dialogContext, true); }, child: Text(appText(context, 'Save', 'محفوظ کریں'))),
        ],
      ),
    ));
    if (result == true) {
      try {
        final id = await PartyService.addParty(name: name.text.trim(), phone: phone.text.trim(), currency: currency);
        final parties = await PartyService.getParties();
        if (mounted) setState(() { _parties = parties; _partyId = id; final match = _wallets.where((w) => (w['currency']?.toString() ?? 'PKR').toUpperCase() == currency.toUpperCase()); if (match.isNotEmpty) _walletId = (match.first['id'] as num).toInt(); });
      } catch (e) { _msg(e); }
    }
    name.dispose(); phone.dispose();
  }
  Future<void> _pickDate(bool due) async {
    final initial = due ? _due : _date;
    final picked = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() { if (due) { _due = picked; } else { _date = picked; } });
  }
  Future<void> _attachments(String choice) async {
    if (choice == 'gallery') {
      final files = await _picker.pickMultiImage(imageQuality: 85);
      if (files.isNotEmpty && mounted) setState(() => _images.addAll(files));
      return;
    }
    if (choice == 'camera') {
      final file = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85);
      if (file != null && mounted) setState(() => _images.add(file));
      return;
    }
    if (choice == 'pdf') {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        allowMultiple: true,
      );
      if (result != null && mounted) {
        setState(() => _pdfs.addAll(result.files.where((file) => file.path != null)));
      }
    }
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0 || _partyId == null || (_walletEnabled && _walletId == null)) return;
    final party = _parties.firstWhere((p) => (p['id'] as num).toInt() == _partyId);
    final currency = (party['currency']?.toString() ?? 'PKR').toUpperCase();
    if (_walletEnabled && (_wallet?['currency']?.toString() ?? 'PKR').toUpperCase() != currency) { _msg('Select a $currency wallet.'); return; }
    setState(() => _saving = true);
    try {
      final id = await LoansService.addLoan(LoansModel(partyId: _partyId, loanType: _type, amount: amount, remainingAmount: amount, walletId: _walletEnabled ? _walletId! : 0, currency: currency, lendingDate: DateFormat('yyyy-MM-dd').format(_date), dueDate: DateFormat('yyyy-MM-dd').format(_due), description: _description.text.trim(), notes: _notes.text.trim(), createdAt: DateTime.now().toIso8601String()));
      for (final image in _images) {
         await AttachmentService.addAttachment(ownerType: AttachmentOwnerTypes.loan, ownerId: id, sourcePath: image.path, originalFileName: image.name);
       }
      for (final f in _pdfs) { if (f.path != null) await AttachmentService.addAttachment(ownerType: AttachmentOwnerTypes.loan, ownerId: id, sourcePath: f.path!, originalFileName: f.name); }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Loan saved successfully.', 'قرض کامیابی سے محفوظ ہو گیا۔'))));
      Navigator.pop(context, true);
    } catch (e) {  if (mounted) { _msg(e); setState(() => _saving = false); } }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Form(key: _key, child: AppBottomSheetScrollView(primary: false, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SegmentedButton<String>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        segments: [
          ButtonSegment(
            value: 'given',
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(appText(context, 'Given', 'دیا گیا'), maxLines: 1, softWrap: false),
            ),
          ),
          ButtonSegment(
            value: 'taken',
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(appText(context, 'Taken', 'لیا گیا'), maxLines: 1, softWrap: false),
            ),
          ),
        ],
        selected: {_type},
        onSelectionChanged: (v) => setState(() => _type = v.first),
      ),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      SizedBox(
        key: ValueKey('loan-party-${_partyId ?? 'none'}-${_parties.length}'),
        height: BottomSheet.fieldHeight,
        child: BottomSheet.validatedDropdownFormField<String>(context: context,
        value: _partyId?.toString(),
        isExpanded: true,
        decoration: _dec(appText(context, 'Party *', 'پارٹی *'), icon: Icons.person_outline),
        hint: Text(_parties.isEmpty ? appText(context, 'Create Party', 'پارٹی بنائیں') : appText(context, 'Select Party', 'پارٹی منتخب کریں')),
        items: [
          ..._parties.map((p) => DropdownMenuItem<String>(
            value: (p['id'] as num).toInt().toString(),
            child: Text(p['name'].toString()),
          )),
          DropdownMenuItem<String>(
            value: '__create_party__',
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.person_add_alt_1, size: 18),
              SizedBox(width: 8),
              Text(appText(context, 'Create Party', 'پارٹی بنائیں')),
            ]),
          ),
        ],
        onChanged: (value) {
          if (value == '__create_party__') {
            setState(() => _partyId = null);
            _createParty();
            return;
          }
          final id = int.tryParse(value ?? '');
          setState(() {
            _partyId = id;
            if (id != null) {
              final p = _parties.firstWhere((x) => (x['id'] as num).toInt() == id);
              final currency = (p['currency']?.toString() ?? 'PKR').toUpperCase();
              final match = _wallets.where((w) =>
                  (w['currency']?.toString() ?? 'PKR').toUpperCase() == currency);
              if (match.isNotEmpty) _walletId = (match.first['id'] as num).toInt();
            }
          });
        },
        validator: (_) => _partyId == null ? appText(context, 'Select a party.', 'پارٹی منتخب کریں۔') : null,
        ),
      ),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      BottomSheet.validatedTextFormField(context: context,
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: _dec(appText(context, 'Amount', 'رقم'), icon: Icons.payments_outlined),
        validator: (v) {
          final n = double.tryParse(v?.trim() ?? '');
          return n == null || !n.isFinite || n <= 0 ? appText(context, 'Enter a valid amount.', 'درست رقم درج کریں۔') : null;
        },
      ),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: BottomSheet.validatedTextFormField(
              context: context,
              controller: _description,
              maxLines: 1,
              decoration: _dec(appText(context, 'Description', 'تفصیل'), icon: Icons.description_outlined),
            ),
          ),
          const SizedBox(width: 7),
          SizedBox(
            width: 98,
            height: 48,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 26,
                    child: Transform.scale(
                      scale: 0.8,
                      child: Switch.adaptive(
                        value: _walletEnabled,
                        activeColor: Theme.of(context).colorScheme.primary,
                        activeTrackColor: Theme.of(context).colorScheme.primary,
                        activeThumbColor: Colors.white,
                        onChanged: (value) => setState(() => _walletEnabled = value),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    appText(
                      context,
                      _type == 'given' ? 'From Wallet' : 'To Wallet',
                      _type == 'given' ? 'والٹ سے' : 'والٹ میں',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      if (_walletEnabled)
        BottomSheet.validatedDropdownFormField<int>(context: context,
          value: _walletId,
          isExpanded: true,
          decoration: _dec(appText(context, 'Wallet *', 'والٹ *'), icon: Icons.account_balance_wallet_outlined),
          items: _wallets.map((w) => DropdownMenuItem<int>(
            value: (w['id'] as num).toInt(),
            child: Text('${w['name']} (${w['currency']})', overflow: TextOverflow.ellipsis),
          )).toList(),
          onChanged: (v) => setState(() => _walletId = v),
          validator: (_) => _walletEnabled && _walletId == null
              ? appText(context, 'Select a wallet.', 'والٹ منتخب کریں۔')
              : null,
        ),
      if (_walletEnabled)
        const SizedBox(height: BottomSheet.fieldVerticalGap),
      Row(children:[
        Expanded(child: TextFormField(
          key: ValueKey(_date),
          initialValue: DateFormat('dd MMM yyyy').format(_date),
          readOnly: true,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          onTap: () => _pickDate(false),
          decoration: _dec(appText(context, 'Lending date', 'قرض دینے کی تاریخ'), icon: Icons.calendar_today_outlined),
        )),
        const SizedBox(width: BottomSheet.fieldHorizontalGap),
        Expanded(child: TextFormField(
          key: ValueKey(_due),
          initialValue: DateFormat('dd MMM yyyy').format(_due),
          readOnly: true,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          onTap: () => _pickDate(true),
          decoration: _dec(appText(context, 'Due date', 'واپسی کی آخری تاریخ'), icon: Icons.event_outlined),
        )),
      ]),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      _notesField(),
      LocalAttachmentPreviewGrid(
        images: _images,
        pdfs: _pdfs,
        onRemoveImage: (index) => setState(() => _images.removeAt(index)),
        onRemovePdf: (index) => setState(() => _pdfs.removeAt(index)),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(appText(context, 'Save Loan', 'قرض محفوظ کریں'))),
    ])));
  }
}