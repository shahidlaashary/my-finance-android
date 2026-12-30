import 'package:shared_preferences/shared_preferences.dart';

/// Stores the editable default WhatsApp payment reminder template.
class WhatsAppMessageSettingsService {
  WhatsAppMessageSettingsService._();

  static const String _messageKey = 'whatsapp_payment_reminder_message';

  static const String defaultMessage =
      'Hello,\n'
      'Umeed hai aap khairiyat se honge.\n'
      'Aap ki payment {currency} {amount} abhi pending hai. Kindly Easypay/Jazzcash: 03XXXXXXXXX par send kar dein.\n\n'
      'Shukriya.';

  static Future<String> getMessage() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_messageKey);
    return saved == null || saved.trim().isEmpty
        ? defaultMessage
        : saved.replaceAll('Easypay/Jazzcash no:', 'Easypay/Jazzcash:');
  }

  static Future<void> saveMessage(String message) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_messageKey, message);
  }
}
