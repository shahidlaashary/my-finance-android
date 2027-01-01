import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/shared/widgets/local_attachment_preview_grid.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/core/currency/currency_catalog.dart';
import 'package:my_finance/modules/finance/models/assets_model.dart';
import 'package:my_finance/modules/finance/models/asset_type.dart';
import 'package:my_finance/modules/finance/services/assets_service.dart';
import 'package:my_finance/modules/finance/services/party_service.dart';

/// Naya asset create karne aur existing asset edit karne ka shared form.
class AssetPurchaseEntryForm extends StatefulWidget {
  const AssetPurchaseEntryForm({super.key, this.asset});

  final AssetsModel? asset;
  @override
  State<AssetPurchaseEntryForm> createState() => _AssetPurchaseEntryFormState();
}

class _AssetPurchaseEntryFormState extends State<AssetPurchaseEntryForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController(), _purchase = TextEditingController(), _current = TextEditingController(), _description = TextEditingController(), _notes = TextEditingController();
  final _picker = ImagePicker();
  final _service = AssetsService();
  final List<PlatformFile> _pdfs = [];
  List<Map<String, dynamic>> _wallets = [], _parties = [];
  int? _walletId, _partyId;
  String _assetType = 'Property', _payment = 'Wallet';
  bool _includeBalance = false, _loading = false, _saving = false;
  DateTime _purchaseDate = DateTime.now();
  final List<XFile> _images = [];

  @override
  void initState() {
    super.initState();
    final asset = widget.asset;
    if (asset != null) {
      _name.text = asset.name;
      _purchase.text = asset.purchasePrice.toString();
      _current.text = asset.currentValue.toString();
      _description.text = asset.description;
      _notes.text = asset.notes;
      _walletId = asset.walletId;
      _partyId = asset.partyId;
      _assetType = asset.AssetType;
      _payment = asset.paymentType.toLowerCase() == 'loan' ? 'Loan' : 'Wallet';
      _includeBalance = asset.includeInConsolidatedBalance;
      _purchaseDate = asset.purchaseDate;
    }
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _load();
  }
  void _onAppDataChanged() { if (mounted) _load(preserveSelections: true); }
  @override
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); _name.dispose(); _purchase.dispose(); _current.dispose(); _description.dispose(); _notes.dispose(); super.dispose(); }
  Future<void> _load({bool preserveSelections = false}) async {
    final previousWalletId = _walletId;
    final previousPartyId = _partyId;
    try {
      final results = await Future.wait<dynamic>([
        WalletService.getWallets(),
        PartyService.getParties(),
      ]);
      final wallets = results[0] as List<Map<String, dynamic>>;
      final parties = results[1] as List<Map<String, dynamic>>;
      if (!mounted) return;
      setState(() { _wallets = wallets; _parties = parties; if (wallets.isNotEmpty) { _walletId = wallets.any((w) => (w['id'] as num).toInt() == previousWalletId) ? previousWalletId : (wallets.first['id'] as num).toInt(); } _partyId = parties.any((p) => (p['id'] as num).toInt() == (preserveSelections ? previousPartyId : _partyId)) ? (preserveSelections ? previousPartyId : _partyId) : null; _loading = false; });
    } catch (e) { if (mounted && !preserveSelections) { setState(() => _loading = false); _msg(e); } }
  }
  void _msg(Object e) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
  InputDecoration _dec(
    String label, {
    IconData? icon,
    bool multiline = false,
    bool shiftTextLeft = false,
  }) {
    final base = InputDecoration(
      labelText: shiftTextLeft ? null : appText(context, label, label),
      label: shiftTextLeft
          ? Transform.translate(
              offset: const Offset(8, 0),
              child: Text(appText(context, label, label)),
            )
          : null,
      prefixIcon: icon == null ? null : Icon(icon),
    );
    final shared = BottomSheet.fieldDecoration(
      context,
      base,
      multiline: multiline,
    );
    if (!shiftTextLeft) return shared;
    final padding =
        shared.contentPadding as EdgeInsets? ?? BottomSheet.fieldContentPadding;
    return shared.copyWith(
      contentPadding: EdgeInsets.fromLTRB(
        (padding.left - 8).clamp(0.0, padding.left),
        padding.top,
        padding.right,
        padding.bottom,
      ),
    );
  }

  Widget _notesField() {
    return BottomSheet.validatedTextFormField(
      context: context,
      controller: _notes,
      maxLines: 2,
      decoration: _dec(
        'Notes',
        icon: Icons.notes_rounded,
        multiline: true,
        shiftTextLeft: true,
      ).copyWith(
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
    String currency = widget.asset?.currency ?? await CurrencyService.getBaseCurrency();
    if (!CurrencyCatalog.supported.contains(currency.toUpperCase())) currency = 'PKR';
    if (!mounted) { name.dispose(); phone.dispose(); return; }
    final key = GlobalKey<FormState>();
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text(appText(context, 'Create Party', 'پارٹی بنائیں')),
        content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          BottomSheet.validatedTextFormField(context: context,controller: name, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Party name *', 'پارٹی کا نام *'))), validator: (v) => v == null || v.trim().isEmpty ? appText(context, 'Enter party name.', 'پارٹی کا نام درج کریں۔') : null),
          const SizedBox(height: BottomSheet.fieldVerticalGap),
          BottomSheet.validatedTextFormField(context: context, controller: phone, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Phone', 'فون'))), keyboardType: TextInputType.phone),
          const SizedBox(height: BottomSheet.fieldVerticalGap),
          SizedBox(
            height: BottomSheet.fieldHeight,
            child: BottomSheet.validatedDropdownFormField<String>(context: context, value: currency, isExpanded: true, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Currency', 'کرنسی'))),
              items: CurrencyCatalog.supported.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
              onChanged: (v) { if (v != null) setDialogState(() => currency = v); }),
          ),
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
        if (mounted) setState(() { _parties = parties; _partyId = id; });
      } catch (e) { _msg(e); }
    }
    name.dispose(); phone.dispose();
  }
  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _purchaseDate, firstDate: DateTime(1950), lastDate: DateTime.now());
    if (d != null && mounted) setState(() => _purchaseDate = d);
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
    if (_saving || !_key.currentState!.validate()) return;

    final purchase = double.tryParse(_purchase.text.trim());
    final current = double.tryParse(_current.text.trim());
    if (purchase == null || current == null || (_payment == 'Wallet' && _walletId == null)) return;
    if (_payment == 'Loan' && _partyId == null) {
      _msg('Select a party for loan-funded asset.');
      return;
    }
    final party = _partyId == null
        ? null
        : _parties.firstWhere((p) => (p['id'] as num).toInt() == _partyId);
    final currency = widget.asset?.currency.toUpperCase() ?? (_payment == 'Loan'
        ? (party?['currency']?.toString() ?? 'PKR').toUpperCase()
        : (_wallet?['currency']?.toString() ?? 'PKR').toUpperCase());

    final attachments = <Map<String, String>>[];
    for (final image in _images) {
      attachments.add({'path': image.path, 'name': image.name});
    }
    for (final file in _pdfs) {
      if (file.path == null) {
        _msg('A selected PDF is unavailable. Please remove it and select it again.');
        return;
      }
      attachments.add({'path': file.path!, 'name': file.name});
    }

    setState(() => _saving = true);
    try {
      final model = AssetsModel(
          id: widget.asset?.id,
          name: _name.text.trim(),
          AssetType: _assetType,
          purchasePrice: purchase,
          currentValue: current,
          purchaseDate: _purchaseDate,
          walletId: _walletId ?? 0,
          paymentType: _payment,
          partyId: _payment == 'Loan' ? _partyId : null,
          currency: currency,
          description: _description.text.trim(),
          notes: _notes.text.trim(),
          includeInConsolidatedBalance: _includeBalance,
          linkedLoanId: widget.asset?.linkedLoanId,
          isSold: widget.asset?.isSold ?? false,
          saleDate: widget.asset?.saleDate,
          salePrice: widget.asset?.salePrice,
          saleWalletId: widget.asset?.saleWalletId,
          saleWalletAmount: widget.asset?.saleWalletAmount,
          saleWalletCurrency: widget.asset?.saleWalletCurrency ?? currency,
          saleExchangeRate: widget.asset?.saleExchangeRate ?? 1.0,
          saleIsManualRate: widget.asset?.saleIsManualRate ?? false,
          saleRateSource: widget.asset?.saleRateSource ?? 'Unknown',
          saleBaseCurrencyAtTime: widget.asset?.saleBaseCurrencyAtTime,
          saleBaseExchangeRate: widget.asset?.saleBaseExchangeRate,
          saleBaseConvertedAmount: widget.asset?.saleBaseConvertedAmount,
          saleBaseRateSource: widget.asset?.saleBaseRateSource,
          purchaseBaseCurrencyAtTime: widget.asset?.purchaseBaseCurrencyAtTime,
          purchaseBaseExchangeRate: widget.asset?.purchaseBaseExchangeRate,
          purchaseBaseConvertedAmount: widget.asset?.purchaseBaseConvertedAmount,
          purchaseBaseRateSource: widget.asset?.purchaseBaseRateSource,
          salePaymentType: widget.asset?.salePaymentType ?? 'Wallet',
          salePartyId: widget.asset?.salePartyId,
          saleLinkedLoanId: widget.asset?.saleLinkedLoanId,
          createdAt: widget.asset?.createdAt ?? DateTime.now(),
        );
      if (widget.asset == null) {
        await _service.addAssetWithAttachments(model, attachments);
      } else {
        await _service.updateAsset(model);
        for (final file in attachments) {
          await AttachmentService.addAttachment(
            ownerType: 'asset',
            ownerId: widget.asset!.id!,
            sourcePath: file['path']!,
            originalFileName: file['name'],
          );
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.asset == null ? appText(context, 'Asset and attachments saved successfully.', 'اثاثہ اور منسلک فائلیں کامیابی سے محفوظ ہو گئیں۔') : appText(context, 'Asset updated successfully.', 'اثاثہ کامیابی سے اپ ڈیٹ ہو گیا۔'))),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _msg(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Form(key: _key, child: AppBottomSheetScrollView(primary: false, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BottomSheet.validatedTextFormField(context: context,controller: _name, decoration: _dec('Asset name *', icon: Icons.inventory_2_outlined), validator: (v) => v == null || v.trim().isEmpty ? 'Enter asset name.' : null),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      Row(children: [
        Expanded(
          child: SizedBox(
            height: BottomSheet.fieldHeight,
            child: BottomSheet.validatedDropdownFormField<String>(
              context: context,
              value: _assetType,
              isExpanded: true,
              decoration: _dec('Asset Type', icon: Icons.category_outlined),
              items: AssetType.options
                  .map((type) => DropdownMenuItem(
                    value: type.value,
                    child: Text(appText(context, type.label, type.label), overflow: TextOverflow.ellipsis),
                  ))
                  .toList(),
              onChanged: (v) { if (v != null) setState(() => _assetType = v); },
            ),
          ),
        ),
        const SizedBox(width: BottomSheet.fieldHorizontalGap),
        Expanded(
          child: SizedBox(
            height: BottomSheet.fieldHeight,
            child: BottomSheet.validatedDropdownFormField<String>(
              context: context,
              value: _payment,
              isExpanded: true,
              decoration: _dec('Payment type', icon: Icons.payments_outlined),
              items: ['Wallet', 'Loan']
                  .map(
                    (value) => DropdownMenuItem<String>(
                      value: value,
                      child: Text(
                        appText(context, value, value),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                if (widget.asset != null &&
                    ((v == 'Loan') != (widget.asset!.paymentType.toLowerCase() == 'loan'))) {
                  return;
                }
                setState(() => _payment = v);
              },
            ),
          ),
        ),
      ]),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      if (_payment == 'Loan') ...[
        SizedBox(height: BottomSheet.fieldHeight, child: BottomSheet.validatedDropdownFormField<String>(context: context,
          value: _partyId?.toString(),
          isExpanded: true,
          decoration: _dec('Party *', icon: Icons.person_outline),
          hint: Text(
            _parties.isEmpty
                ? appText(context, 'Create Party', 'پارٹی بنائیں')
                : appText(context, 'Select Party', 'پارٹی منتخب کریں'),
            overflow: TextOverflow.ellipsis,
          ),
          items: [
            ..._parties.map((p) => DropdownMenuItem<String>(
              value: (p['id'] as num).toInt().toString(),
              child: Text(
                p['name'].toString(),
                overflow: TextOverflow.ellipsis,
              ),
            )),
            DropdownMenuItem<String>(
              value: '__create_party__',
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.person_add_alt_1, size: 18),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    appText(context, 'Create Party', 'پارٹی بنائیں'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ]),
            ),
          ],
          onChanged: (value) {
            if (value == '__create_party__') {
              setState(() => _partyId = null);
              _createParty();
              return;
            }
            setState(() => _partyId = int.tryParse(value ?? ''));
          },
          validator: (_) => _payment == 'Loan' && _partyId == null ? 'Select a party.' : null,
        )),
      ] else ...[
        if (_wallets.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: BottomSheet.fieldVerticalGap),
            child: Text(appText(context, 'No wallet available. Add a wallet or choose Loan payment type.', 'کوئی والٹ دستیاب نہیں۔ والٹ شامل کریں یا قرض کی ادائیگی کی قسم منتخب کریں۔')),
          ),
        SizedBox(height: BottomSheet.fieldHeight, child: BottomSheet.validatedDropdownFormField<int>(context: context,value: _walletId, isExpanded: true, decoration: _dec('Wallet', icon: Icons.account_balance_wallet_outlined), items: _wallets.map((w) => DropdownMenuItem<int>(value: w['id'] as int, child: Text('${w['name']} (${w['currency']})', overflow: TextOverflow.ellipsis))).toList(), onChanged: (v) => setState(() => _walletId = v), validator: (v) => v == null ? appText(context, 'Select a wallet.', 'والٹ منتخب کریں۔') : null)),
      ],
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      Row(children:[
        Expanded(
          child: SizedBox(
            height: BottomSheet.fieldHeight,
            child: BottomSheet.validatedTextFormField(
              context: context,
              controller: _purchase,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: _dec('Purchase price *'),
              validator: (v) {
                final n = double.tryParse(v ?? '');
                return n == null || !n.isFinite || n <= 0
                    ? 'Enter a valid purchase price.'
                    : null;
              },
            ),
          ),
        ),
        const SizedBox(width: BottomSheet.fieldHorizontalGap),
        Expanded(
          child: SizedBox(
            height: BottomSheet.fieldHeight,
            child: BottomSheet.validatedTextFormField(
              context: context,
              controller: _current,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: _dec('Current value *'),
              validator: (v) {
                final n = double.tryParse(v ?? '');
                return n == null || !n.isFinite || n < 0
                    ? 'Enter a valid current value.'
                    : null;
              },
            ),
          ),
        ),
      ]),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      BottomSheet.validatedTextFormField(
        context: context,
        controller: _description,
        maxLines: 1,
        decoration: _dec(
          'Description',
          icon: Icons.description_outlined,
          shiftTextLeft: true,
        ),
      ),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      Row(
        children: [
          Expanded(
            child: TextFormField(
              key: ValueKey(_purchaseDate),
              initialValue: DateFormat('dd MMM yyyy').format(_purchaseDate),
              readOnly: true,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              onTap: _pickDate,
              decoration: _dec('Purchase date', icon: Icons.calendar_today_outlined),
            ),
          ),
          const SizedBox(width: BottomSheet.fieldHorizontalGap),
          Expanded(
            child: Container(
              height: BottomSheet.fieldHeight,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          appText(context, 'Add Asset In', 'اثاثہ شامل کریں'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 0),
                        Text(
                          appText(context, 'Consolidated', 'مجموعی بیلنس میں'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Transform.scale(
                    scale: 0.8,
                    child: Switch.adaptive(
                      value: _includeBalance,
                      activeColor: Theme.of(context).colorScheme.primary,
                      activeTrackColor: Theme.of(context).colorScheme.primary,
                      activeThumbColor: Colors.white,
                      onChanged: (v) =>
                          setState(() => _includeBalance = v),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      _notesField(),
      LocalAttachmentPreviewGrid(
        images: _images,
        pdfs: _pdfs,
        onRemoveImage: (index) => setState(() => _images.removeAt(index)),
        onRemovePdf: (index) => setState(() => _pdfs.removeAt(index)),
      ),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      Row(children: [
        if (widget.asset != null) ...[
          Expanded(child: OutlinedButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں')))),
          const SizedBox(width: BottomSheet.fieldHorizontalGap),
        ],
        Expanded(child: FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(widget.asset == null ? appText(context, 'Save Asset', 'اثاثہ محفوظ کریں') : appText(context, 'Update Asset', 'اثاثہ اپ ڈیٹ کریں')))),
      ]),
    ])));
  }
}