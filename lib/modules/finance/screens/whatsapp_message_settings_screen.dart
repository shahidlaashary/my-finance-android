import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/whatsapp_message_settings_service.dart';

/// Settings screen for the English and Urdu WhatsApp payment reminder templates.
class WhatsAppMessageSettingsScreen extends StatefulWidget {
  const WhatsAppMessageSettingsScreen({super.key});

  @override
  State<WhatsAppMessageSettingsScreen> createState() =>
      _WhatsAppMessageSettingsScreenState();
}

class _WhatsAppMessageSettingsScreenState
    extends State<WhatsAppMessageSettingsScreen> {
  final TextEditingController _messageController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String _selectedLanguage = WhatsAppMessageSettingsService.defaultLanguage;

  @override
  void initState() {
    super.initState();
    _loadMessage();
  }

  Future<void> _loadMessage() async {
    final language =
        await WhatsAppMessageSettingsService.getSelectedLanguage();
    final message = await WhatsAppMessageSettingsService.getMessage(
      language: language,
    );
    if (!mounted) return;
    _selectedLanguage = language;
    _messageController.text = message;
    setState(() => _loading = false);
  }

  Future<void> _selectLanguage(String language) async {
    if (_selectedLanguage == language || _saving) return;
    setState(() => _loading = true);
    await WhatsAppMessageSettingsService.setSelectedLanguage(language);
    final message =
        await WhatsAppMessageSettingsService.getMessage(language: language);
    if (!mounted) return;
    _selectedLanguage = language;
    _messageController.text = message;
    setState(() => _loading = false);
  }

  Future<void> _saveMessage() async {
    final message = _messageController.text.trim();
    if (message.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(appText(
            context,
            'Message cannot be empty.',
            'پیغام خالی نہیں ہو سکتا۔',
          )),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await WhatsAppMessageSettingsService.saveMessage(
        message,
        language: _selectedLanguage,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(appText(
            context,
            'WhatsApp message saved.',
            'واٹس ایپ پیغام محفوظ ہو گیا۔',
          )),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to save message: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = _selectedLanguage == 'ur';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          appText(context, 'WhatsApp Message', 'واٹس ایپ پیغام'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppPagePadding.defaultHorizontal,
                16,
                AppPagePadding.defaultHorizontal,
                20,
              ),
              children: [
                Text(
                  appText(context, 'Default Language', 'ڈیفالٹ زبان'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _languageButton(
                        label: 'English',
                        language: 'en',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _languageButton(
                        label: 'اردو',
                        language: 'ur',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _messageController,
                  minLines: 7,
                  maxLines: 12,
                  textDirection:
                      isUrdu ? TextDirection.rtl : TextDirection.ltr,
                  textAlign: isUrdu ? TextAlign.right : TextAlign.left,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: const [
                    _ProtectedReminderPlaceholdersFormatter(),
                  ],
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    alignLabelWithHint: true,
                    labelText: appText(
                      context,
                      'WhatsApp message',
                      'واٹس ایپ پیغام',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  appText(
                    context,
                    '{currency} and {amount} are read-only placeholders. They are filled automatically from the selected loan record. You can edit the rest of the message.',
                    '{currency} اور {amount} میں ترمیم نہیں کی جا سکتی۔ یہ منتخب کردہ قرض کے ریکارڈ سے خود بخود پُر ہوں گے۔ باقی پیغام آپ اپنی مرضی سے تبدیل کر سکتے ہیں۔',
                  ),
                  textDirection:
                      isUrdu ? TextDirection.rtl : TextDirection.ltr,
                  textAlign: isUrdu ? TextAlign.right : TextAlign.left,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _saveMessage,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(appText(
                      context,
                      'Save Message',
                      'پیغام محفوظ کریں',
                    )),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _languageButton({
    required String label,
    required String language,
  }) {
    final selected = _selectedLanguage == language;
    final colorScheme = Theme.of(context).colorScheme;
    return OutlinedButton(
      onPressed: _loading || _saving ? null : () => _selectLanguage(language),
      style: OutlinedButton.styleFrom(
        backgroundColor:
            selected ? colorScheme.primaryContainer : Colors.transparent,
        foregroundColor: selected
            ? colorScheme.onPrimaryContainer
            : colorScheme.onSurface,
        side: BorderSide(
          color: selected
              ? colorScheme.primary
              : colorScheme.outlineVariant,
        ),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }
}

/// Prevents users from changing or removing the dynamic loan placeholders.
class _ProtectedReminderPlaceholdersFormatter extends TextInputFormatter {
  const _ProtectedReminderPlaceholdersFormatter();

  static const _placeholders = ['{currency}', '{amount}'];

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final oldText = oldValue.text;
    final newText = newValue.text;

    var prefix = 0;
    final shortestLength =
        oldText.length < newText.length ? oldText.length : newText.length;
    while (prefix < shortestLength &&
        oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
      prefix++;
    }

    var suffix = 0;
    while (suffix < oldText.length - prefix &&
        suffix < newText.length - prefix &&
        oldText.codeUnitAt(oldText.length - suffix - 1) ==
            newText.codeUnitAt(newText.length - suffix - 1)) {
      suffix++;
    }

    final changedStart = prefix;
    final changedEnd = oldText.length - suffix;
    final isInsertion = changedStart == changedEnd;

    for (final placeholder in _placeholders) {
      for (final match in placeholder.allMatches(oldText)) {
        final overlapsPlaceholder = isInsertion
            ? changedStart > match.start && changedStart < match.end
            : changedStart < match.end && changedEnd > match.start;
        if (overlapsPlaceholder) return oldValue;
      }
    }

    return newValue;
  }
}
