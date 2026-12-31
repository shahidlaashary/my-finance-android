import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/whatsapp_message_settings_service.dart';

class WhatsAppMessageTemplateSettingsScreen extends StatefulWidget {
  const WhatsAppMessageTemplateSettingsScreen({super.key});

  @override
  State<WhatsAppMessageTemplateSettingsScreen> createState() =>
      _WhatsAppMessageTemplateSettingsScreenState();
}

class _WhatsAppMessageTemplateSettingsScreenState
    extends State<WhatsAppMessageTemplateSettingsScreen> {
  final _controller = TextEditingController();
  String _language = WhatsAppMessageSettingsService.defaultLanguage;
  String _templateType = WhatsAppMessageSettingsService.reminder;
  bool _loading = true;
  bool _saving = false;

  String get _templateTitle => switch (_templateType) {
    WhatsAppMessageSettingsService.loan => appText(context, 'Loan Message', 'قرض کا پیغام'),
    WhatsAppMessageSettingsService.repayment => appText(context, 'Repayment Message', 'واپسی کا پیغام'),
    _ => appText(context, 'Reminder Message', 'یاددہانی کا پیغام'),
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final language = await WhatsAppMessageSettingsService.getSelectedLanguage();
    final message = await WhatsAppMessageSettingsService.getTemplate(
      language: language,
      type: _templateType,
    );
    if (!mounted) return;
    _language = language;
    _controller.text = message;
    setState(() => _loading = false);
  }

  Future<void> _selectTemplate(String type) async {
    if (_saving || _loading || type == _templateType) return;
    setState(() => _loading = true);
    final message = await WhatsAppMessageSettingsService.getTemplate(
      language: _language,
      type: type,
    );
    if (!mounted) return;
    _templateType = type;
    _controller.text = message;
    setState(() => _loading = false);
  }

  Future<void> _selectLanguage(String language) async {
    if (_saving || _loading || language == _language) return;
    setState(() => _loading = true);
    final message = await WhatsAppMessageSettingsService.getTemplate(
      language: language,
      type: _templateType,
    );
    if (!mounted) return;
    _language = language;
    _controller.text = message;
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    final message = _controller.text.trim();
    if (message.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, 'Please enter a message.', 'براہِ کرم پیغام درج کریں۔'))),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await WhatsAppMessageSettingsService.saveMessage(
        message,
        language: _language,
        type: _templateType,
      );
      await WhatsAppMessageSettingsService.setSelectedLanguage(_language);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, 'WhatsApp message saved successfully.', 'واٹس ایپ پیغام محفوظ ہو گیا۔'))),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unable to save message: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = _language == 'ur';
    final direction = isUrdu ? TextDirection.rtl : TextDirection.ltr;
    final alignment = isUrdu ? TextAlign.right : TextAlign.left;
    return Scaffold(
      appBar: AppBar(
        title: Text(appText(context, 'WhatsApp Message', 'واٹس ایپ پیغام'),
          style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppPagePadding.defaultHorizontal, 16,
                AppPagePadding.defaultHorizontal, 20,
              ),
              children: [
                Text(appText(context, 'Message Type', 'پیغام کی قسم'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _templateType,
                  isExpanded: true,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  items: [
                    DropdownMenuItem(
                      value: WhatsAppMessageSettingsService.reminder,
                      child: Text(appText(context, 'Reminder Message', 'یاددہانی کا پیغام')),
                    ),
                    DropdownMenuItem(
                      value: WhatsAppMessageSettingsService.loan,
                      child: Text(appText(context, 'Loan Message', 'قرض کا پیغام')),
                    ),
                    DropdownMenuItem(
                      value: WhatsAppMessageSettingsService.repayment,
                      child: Text(appText(context, 'Repayment Message', 'واپسی کا پیغام')),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) _selectTemplate(value);
                  },
                ),
                const SizedBox(height: 16),
                Text(appText(context, 'Default Language', 'ڈیفالٹ زبان'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: _languageButton('English', 'en')),
                  const SizedBox(width: 8),
                  Expanded(child: _languageButton('اردو', 'ur')),
                ]),
                const SizedBox(height: 16),
                Text(_templateTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                TextField(
                  controller: _controller,
                  minLines: 7,
                  maxLines: 12,
                  textDirection: direction,
                  textAlign: alignment,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: const [_ProtectedMessagePlaceholdersFormatter()],
                  decoration: const InputDecoration(border: OutlineInputBorder(), alignLabelWithHint: true),
                ),
                const SizedBox(height: 10),
                Text(
                  appText(context,
                    _templateType == WhatsAppMessageSettingsService.reminder
                      ? 'Currency, amount and account placeholders are filled automatically and cannot be edited.'
                      : 'Action, date, currency, amount and remaining balance placeholders are filled automatically and cannot be edited.',
                    _templateType == WhatsAppMessageSettingsService.reminder
                      ? 'کرنسی، رقم اور اکاؤنٹ کی جگہ خودکار طور پر پُر ہوگی اور ان میں ترمیم نہیں کی جا سکتی۔'
                      : 'ایکشن، تاریخ، کرنسی، رقم اور باقی بیلنس خودکار طور پر پُر ہوں گے اور ان میں ترمیم نہیں کی جا سکتی۔'),
                  textDirection: direction,
                  textAlign: alignment,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.save_outlined),
                    label: Text(appText(context, 'Save Message', 'پیغام محفوظ کریں')),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _languageButton(String label, String language) {
    final selected = _language == language;
    final colors = Theme.of(context).colorScheme;
    return OutlinedButton(
      onPressed: _loading || _saving ? null : () => _selectLanguage(language),
      style: OutlinedButton.styleFrom(
        backgroundColor: selected ? colors.primaryContainer : Colors.transparent,
        foregroundColor: selected ? colors.onPrimaryContainer : colors.onSurface,
        side: BorderSide(color: selected ? colors.primary : colors.outlineVariant),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
    );
  }
}

class _ProtectedMessagePlaceholdersFormatter extends TextInputFormatter {
  const _ProtectedMessagePlaceholdersFormatter();

  static const _placeholders = [
    '{currency}', '{amount}', '{account_type}', '{account_details}',
    '{action}', '{date}', '{remaining_balance}',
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
    final insertion = changedStart == changedEnd;
    for (final placeholder in _placeholders) {
      for (final match in placeholder.allMatches(oldText)) {
        final overlaps = insertion
            ? changedStart > match.start && changedStart < match.end
            : changedStart < match.end && changedEnd > match.start;
        if (overlaps) return oldValue;
      }
    }
    return newValue;
  }
}
