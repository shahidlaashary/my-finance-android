import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/whatsapp_message_settings_service.dart';

/// Settings screen for editable WhatsApp payment reminders and payment account details.
class WhatsAppMessageSettingsScreen extends StatefulWidget {
  const WhatsAppMessageSettingsScreen({super.key});

  @override
  State<WhatsAppMessageSettingsScreen> createState() =>
      _WhatsAppMessageSettingsScreenState();
}

class _WhatsAppMessageSettingsScreenState
    extends State<WhatsAppMessageSettingsScreen> {
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _bankNameController = TextEditingController();
  final TextEditingController _accountNumberController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String _selectedLanguage = WhatsAppMessageSettingsService.defaultLanguage;
  String _accountType = WhatsAppMessageSettingsService.bankAccount;
  String _paymentQrType = WhatsAppMessageSettingsService.raastP2pQr;
  Uint8List? _paymentQrImage;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final language = await WhatsAppMessageSettingsService.getSelectedLanguage();
    final message = await WhatsAppMessageSettingsService.getTemplate(language: language);
    final account = await WhatsAppMessageSettingsService.getAccountDetails();
    final qrType = await WhatsAppMessageSettingsService.getPaymentQrType();
    final qrImage = await WhatsAppMessageSettingsService.getPaymentQrImage();
    if (!mounted) return;
    _selectedLanguage = language;
    _messageController.text = message;
    _accountType = account.type;
    _bankNameController.text = account.bankName;
    _accountNumberController.text = account.accountNumber;
    _paymentQrType = qrType;
    _paymentQrImage = qrImage;
    setState(() => _loading = false);
  }

  Future<void> _selectLanguage(String language) async {
    if (_selectedLanguage == language || _saving) return;
    setState(() => _loading = true);
    await WhatsAppMessageSettingsService.setSelectedLanguage(language);
    final message = await WhatsAppMessageSettingsService.getTemplate(language: language);
    if (!mounted) return;
    _selectedLanguage = language;
    _messageController.text = message;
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
    final message = _messageController.text.trim();
    final bankName = _bankNameController.text.trim();
    final accountNumber = _accountNumberController.text.trim();
    final isUrdu = _selectedLanguage == 'ur';
    if (message.isEmpty || accountNumber.isEmpty ||
        (_accountType == WhatsAppMessageSettingsService.bankAccount && bankName.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(
          context,
          'Please complete the message and account details.',
          'براہِ کرم پیغام اور اکاؤنٹ کی تفصیلات مکمل کریں۔',
        ))),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await WhatsAppMessageSettingsService.saveMessage(message, language: _selectedLanguage);
      await WhatsAppMessageSettingsService.saveAccountDetails(
        type: _accountType,
        bankName: bankName,
        accountNumber: accountNumber,
      );
      await WhatsAppMessageSettingsService.savePaymentQr(
        type: _paymentQrType,
        imageBytes: _paymentQrImage,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(
          context,
          'WhatsApp message and account details saved.',
          'واٹس ایپ پیغام اور اکاؤنٹ کی تفصیلات محفوظ ہو گئیں۔',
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
    _messageController.dispose();
    _bankNameController.dispose();
    _accountNumberController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = _selectedLanguage == 'ur';
    final direction = isUrdu ? TextDirection.rtl : TextDirection.ltr;
    final alignment = isUrdu ? TextAlign.right : TextAlign.left;
    final accountTypes = [
      DropdownMenuItem(
        value: WhatsAppMessageSettingsService.bankAccount,
        child: Text(appText(context, 'Bank Account', 'بینک اکاؤنٹ')),
      ),
      const DropdownMenuItem(
        value: WhatsAppMessageSettingsService.easypaisa,
        child: Text('Easypaisa'),
      ),
      const DropdownMenuItem(
        value: WhatsAppMessageSettingsService.jazzCash,
        child: Text('JazzCash'),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Align(
          alignment: isUrdu ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            appText(context, 'WhatsApp Message', 'واٹس ایپ پیغام'),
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
                Row(children: [
                  Expanded(child: _languageButton(label: 'English', language: 'en')),
                  const SizedBox(width: 8),
                  Expanded(child: _languageButton(label: 'اردو', language: 'ur')),
                ]),
                const SizedBox(height: 16),
                TextField(
                  controller: _messageController,
                  minLines: 7,
                  maxLines: 12,
                  textDirection: direction,
                  textAlign: alignment,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: const [_ProtectedReminderPlaceholdersFormatter()],
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  appText(
                    context,
                    'Currency, amount and account placeholders are filled automatically and cannot be edited. You can change the rest of the message.',
                    'کرنسی، رقم اور اکاؤنٹ کی جگہ خودکار طور پر پُر ہوگی اور ان میں ترمیم نہیں کی جا سکتی۔ باقی پیغام تبدیل کیا جا سکتا ہے۔',
                  ),
                  textDirection: direction,
                  textAlign: alignment,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  appText(context, 'Account Details', 'اکاؤنٹ کی تفصیلات'),
                  textDirection: direction,
                  textAlign: alignment,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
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
                if (_accountType == WhatsAppMessageSettingsService.bankAccount) ...[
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
                    labelText: _accountType == WhatsAppMessageSettingsService.bankAccount
                        ? appText(context, 'Account Number / IBAN', 'اکاؤنٹ نمبر / آئی بین')
                        : appText(context, 'Account Number', 'اکاؤنٹ نمبر'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  appText(context, 'Payment QR Code', 'ادائیگی کا کیو آر کوڈ'),
                  textDirection: direction,
                  textAlign: alignment,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _paymentQrType,
                  decoration: InputDecoration(
                    labelText: appText(context, 'QR Type', 'کیو آر کی قسم'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: WhatsAppMessageSettingsService.raastP2pQr,
                      child: const Text('Raast P2P'),
                    ),
                    DropdownMenuItem(
                      value: WhatsAppMessageSettingsService.bankSpecificQr,
                      child: Text(appText(context, 'Bank-specific QR', 'بینک کا مخصوص کیو آر')),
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
                const SizedBox(height: 8),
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
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _saveSettings,
                    icon: _saving
                        ? const SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.save_outlined),
                    label: Text(appText(context, 'Save Message', 'پیغام محفوظ کریں')),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _languageButton({required String label, required String language}) {
    final selected = _selectedLanguage == language;
    final colorScheme = Theme.of(context).colorScheme;
    return OutlinedButton(
      onPressed: _loading || _saving ? null : () => _selectLanguage(language),
      style: OutlinedButton.styleFrom(
        backgroundColor: selected ? colorScheme.primaryContainer : Colors.transparent,
        foregroundColor: selected ? colorScheme.onPrimaryContainer : colorScheme.onSurface,
        side: BorderSide(color: selected ? colorScheme.primary : colorScheme.outlineVariant),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
    );
  }
}

/// Prevents editing or removing the system-provided dynamic placeholders.
class _ProtectedReminderPlaceholdersFormatter extends TextInputFormatter {
  const _ProtectedReminderPlaceholdersFormatter();

  static const _placeholders = [
    '{currency}', '{amount}', '{account_type}', '{account_details}',
  ];

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final oldText = oldValue.text;
    final newText = newValue.text;
    var prefix = 0;
    final shortestLength = oldText.length < newText.length ? oldText.length : newText.length;
    while (prefix < shortestLength && oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < oldText.length - prefix && suffix < newText.length - prefix &&
        oldText.codeUnitAt(oldText.length - suffix - 1) == newText.codeUnitAt(newText.length - suffix - 1)) {
      suffix++;
    }
    final changedStart = prefix;
    final changedEnd = oldText.length - suffix;
    final isInsertion = changedStart == changedEnd;
    for (final placeholder in _placeholders) {
      for (final match in placeholder.allMatches(oldText)) {
        final overlaps = isInsertion
            ? changedStart > match.start && changedStart < match.end
            : changedStart < match.end && changedEnd > match.start;
        if (overlaps) return oldValue;
      }
    }
    return newValue;
  }
}
