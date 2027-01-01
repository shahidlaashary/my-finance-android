import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/bank_qr_setup_service.dart';

/// Settings screen for payment account details and QR codes.
class WhatsAppMessageSettingsScreen extends StatefulWidget {
  const WhatsAppMessageSettingsScreen({super.key});

  @override
  State<WhatsAppMessageSettingsScreen> createState() =>
      _WhatsAppMessageSettingsScreenState();
}

class _WhatsAppMessageSettingsScreenState
    extends State<WhatsAppMessageSettingsScreen> {
  final TextEditingController _bankNameController = TextEditingController();
  final TextEditingController _accountNumberController = TextEditingController();
  bool _loading = false;
  bool _saving = false;
  String _accountType = BankQrSetupService.bankAccount;
  String _paymentQrType = BankQrSetupService.raastP2pQr;
  Uint8List? _paymentQrImage;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final values = await Future.wait<dynamic>([
      BankQrSetupService.getAccountDetails(),
      BankQrSetupService.getPaymentQrType(),
      BankQrSetupService.getPaymentQrImage(),
    ]);
    final account = values[0] as BankPaymentAccountDetails;
    final qrType = values[1] as String;
    final qrImage = values[2] as Uint8List?;
    if (!mounted) return;
    _accountType = account.type;
    _bankNameController.text = account.bankName;
    _accountNumberController.text = account.accountNumber;
    _paymentQrType = qrType;
    _paymentQrImage = qrImage;
    setState(() => _loading = false);
  }


  Future<void> _pickPaymentQr() async {
    try {
      final file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.lengthInBytes > 2 * 1024 * 1024) {
        throw StateError('Choose a valid QR image up to 2 MB.');
      }
      final scanner = MobileScannerController();
      try {
        final capture = await scanner.analyzeImage(
          file.path,
          formats: const [BarcodeFormat.qrCode],
        );
        final hasQr = capture?.barcodes.any((barcode) =>
              barcode.rawValue != null && barcode.rawValue!.trim().isNotEmpty) ?? false;
        if (!hasQr) {
          throw StateError('No readable QR code was found. Please choose a clear original QR image.');
        }
      } finally {
        await scanner.dispose();
      }
      if (!mounted) return;
      setState(() => _paymentQrImage = bytes);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
      );
    }
  }

  Future<void> _saveSettings() async {
    final bankName = _bankNameController.text.trim();
    final accountNumber = _accountNumberController.text.trim();
    final hasAnyAccountDetail = bankName.isNotEmpty || accountNumber.isNotEmpty;
    final hasCompleteAccountDetails = accountNumber.isNotEmpty &&
        (_accountType != BankQrSetupService.bankAccount || bankName.isNotEmpty);

    // A QR image can be saved independently; account details are optional.
    // If the user starts entering account details, require the complete set.
    if ((hasAnyAccountDetail && !hasCompleteAccountDetails) ||
        (!hasAnyAccountDetail && _paymentQrImage == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(
          context,
          hasAnyAccountDetail
              ? 'Please complete the account details.'
              : 'Add account details or upload a payment QR image.',
          hasAnyAccountDetail
              ? 'براہِ کرم اکاؤنٹ کی تفصیلات مکمل کریں۔'
              : 'اکاؤنٹ کی تفصیلات شامل کریں یا ادائیگی کا کیو آر اپ لوڈ کریں۔',
        ))),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await BankQrSetupService.saveAccountDetails(
        type: _accountType,
        bankName: bankName,
        accountNumber: accountNumber,
      );
      await BankQrSetupService.savePaymentQr(
        type: _paymentQrType,
        imageBytes: _paymentQrImage,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(
          context,
          'Bank and QR settings saved successfully.',
          'بینک اور کیو آر کی ترتیبات محفوظ ہو گئیں۔',
        ))),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to save settings: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _bankNameController.dispose();
    _accountNumberController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = Directionality.of(context) == TextDirection.rtl;
    final direction = isUrdu ? TextDirection.rtl : TextDirection.ltr;
    final alignment = isUrdu ? TextAlign.right : TextAlign.left;
    final accountTypes = [
      DropdownMenuItem(
        value: BankQrSetupService.bankAccount,
        child: Text(appText(context, 'Bank Account', 'بینک اکاؤنٹ')),
      ),
      const DropdownMenuItem(
        value: BankQrSetupService.easypaisa,
        child: Text('Easypaisa'),
      ),
      const DropdownMenuItem(
        value: BankQrSetupService.jazzCash,
        child: Text('JazzCash'),
      ),
      const DropdownMenuItem(
        value: BankQrSetupService.payPal,
        child: Text('PayPal'),
      ),
      const DropdownMenuItem(
        value: BankQrSetupService.payoneer,
        child: Text('Payoneer'),
      ),
      const DropdownMenuItem(
        value: BankQrSetupService.wise,
        child: Text('Wise'),
      ),
      const DropdownMenuItem(
        value: BankQrSetupService.worldFirst,
        child: Text('WorldFirst'),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Align(
          alignment: isUrdu ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            appText(context, 'Bank & QR Setup', 'بینک اور کیو آر سیٹ اپ'),
            textDirection: direction,
            textAlign: alignment,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppPagePadding.defaultHorizontal, 16,
                AppPagePadding.defaultHorizontal, 20,
              ),
              children: [
                DropdownButtonFormField<String>(
                  value: _accountType,
                  decoration: InputDecoration(
                    labelText: appText(context, 'Account Type', 'اکاؤنٹ کی قسم'),
                    border: const OutlineInputBorder(),
                  ),
                  items: accountTypes,
                  onChanged: _saving ? null : (value) {
                    if (value != null) setState(() => _accountType = value);
                  },
                ),
                if (_accountType == BankQrSetupService.bankAccount) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _bankNameController,
                    textDirection: direction,
                    textAlign: alignment,
                    decoration: InputDecoration(
                      labelText: appText(context, 'Bank Name', 'بینک کا نام'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _accountNumberController,
                  keyboardType: TextInputType.text,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  decoration: InputDecoration(
                    labelText: [
                      BankQrSetupService.payPal,
                      BankQrSetupService.wise,
                      BankQrSetupService.payoneer,
                      BankQrSetupService.worldFirst,
                    ].contains(_accountType)
                        ? appText(context, 'Account ID / Email', 'اکاؤنٹ آئی ڈی / ای میل')
                        : _accountType == BankQrSetupService.bankAccount
                            ? appText(context, 'Account Number / IBAN', 'اکاؤنٹ نمبر / آئی بین')
                            : appText(context, 'Account Number', 'اکاؤنٹ نمبر'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _paymentQrType,
                  decoration: InputDecoration(
                    labelText: appText(context, 'Payment QR Type', 'ادائیگی کے کیو آر کی قسم'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: BankQrSetupService.raastP2pQr,
                      child: const Text('Raast P2P QR'),
                    ),
                    DropdownMenuItem(
                      value: BankQrSetupService.bankSpecificQr,
                      child: Text(appText(context, 'Bank Specific QR', 'بینک کا مخصوص کیو آر')),
                    ),
                  ],
                  onChanged: _saving ? null : (value) {
                    if (value != null) setState(() => _paymentQrType = value);
                  },
                ),
                const SizedBox(height: 10),
                if (_paymentQrImage != null) ...[
                  Container(
                    height: 156,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Image.memory(_paymentQrImage!, fit: BoxFit.contain),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : _pickPaymentQr,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: Text(appText(
                          context,
                          _paymentQrImage == null ? 'Upload Image' : 'Replace Image',
                          _paymentQrImage == null ? 'تصویر اپ لوڈ کریں' : 'تصویر تبدیل کریں',
                        )),
                      ),
                    ),
                    if (_paymentQrImage != null) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: appText(context, 'Remove QR', 'کیو آر ہٹائیں'),
                        onPressed: _saving ? null : () => setState(() => _paymentQrImage = null),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  appText(
                    context,
                    'Upload the original QR image from your bank app. Only a readable QR image can be selected.',
                    'اپنی بینک ایپ سے اصل کیو آر تصویر اپ لوڈ کریں۔ صرف قابلِ مطالعہ کیو آر تصویر منتخب کی جا سکتی ہے۔',
                  ),
                  textDirection: direction,
                  textAlign: alignment,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _saveSettings,
                    icon: _saving
                        ? const SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.save_outlined),
                    label: Text(appText(context, 'Save Settings', 'ترتیبات محفوظ کریں')),
                  ),
                ),
              ],
            ),
    );
  }


}

