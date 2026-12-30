import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a manually composed WhatsApp message for a selected party.
class WhatsAppAutomationScreen extends StatefulWidget {
  const WhatsAppAutomationScreen({super.key});

  @override
  State<WhatsAppAutomationScreen> createState() =>
      _WhatsAppAutomationScreenState();
}

class _WhatsAppAutomationScreenState extends State<WhatsAppAutomationScreen> {
  Future<void> _showManualSendDialog() async {
    final phoneController = TextEditingController();
    final messageController = TextEditingController(
      text: 'Assalam-o-Alaikum, aap se rabta karne ke liye ye paigham bheja ja raha hai. Shukriya!',
    );

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(dialogContext, 'Send WhatsApp Message', 'واٹس ایپ پیغام بھیجیں')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: appText(dialogContext, 'Party WhatsApp number', 'پارٹی کا واٹس ایپ نمبر'),
                  hintText: '923001234567',
                  helperText: appText(dialogContext, 'Enter number with country code', 'ملکی کوڈ کے ساتھ نمبر درج کریں'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: messageController,
                minLines: 3,
                maxLines: 6,
                decoration: InputDecoration(
                  labelText: appText(dialogContext, 'Message', 'پیغام'),
                  alignLabelWithHint: true,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(dialogContext, 'Cancel', 'منسوخ کریں')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.open_in_new_rounded),
            label: Text(appText(dialogContext, 'Open WhatsApp', 'واٹس ایپ کھولیں')),
          ),
        ],
      ),
    );

    if (result == true) {
      final digits = phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
      final message = messageController.text.trim();
      if (digits.length < 10 || digits.length > 15 || message.isEmpty) {
        _showMessage(appText(context, 'Enter a valid party number and message.', 'درست پارٹی نمبر اور پیغام درج کریں۔'));
      } else {
        final uri = Uri.https('wa.me', '/$digits', {'text': message});
        final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!opened) {
          _showMessage(appText(context, 'WhatsApp could not be opened. Check that it is installed.', 'واٹس ایپ نہیں کھل سکا۔ چیک کریں کہ یہ انسٹال ہے۔'));
        }
      }
    }

    phoneController.dispose();
    messageController.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          appText(context, 'WhatsApp Messages', 'واٹس ایپ پیغامات'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppPagePadding.defaultHorizontal,
          16,
          AppPagePadding.defaultHorizontal,
          16,
        ),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.chat_rounded,
                          color: Theme.of(context).colorScheme.primary, size: 25),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          appText(context, 'Send a WhatsApp Message', 'واٹس ایپ پیغام بھیجیں'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    appText(
                      context,
                      'Enter the party number and message. WhatsApp will open so you can review and send it.',
                      'پارٹی کا نمبر اور پیغام درج کریں۔ واٹس ایپ کھلے گا جہاں آپ پیغام دیکھ کر خود بھیج سکتے ہیں۔',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _showManualSendDialog,
                      icon: const Icon(Icons.send_rounded),
                      label: Text(appText(context, 'Compose Message', 'پیغام تیار کریں')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
