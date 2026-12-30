import 'package:shared_preferences/shared_preferences.dart';

/// Stores the editable English and Urdu WhatsApp payment reminder templates.
class WhatsAppMessageSettingsService {
  WhatsAppMessageSettingsService._();

  static const String _messageKey = 'whatsapp_payment_reminder_message';
  static const String _urduMessageKey = 'whatsapp_payment_reminder_message_urdu';
  static const String _languageKey = 'whatsapp_payment_reminder_language';

  static const String defaultLanguage = 'en';

  static const String defaultMessage =
      'Hello,\\n'
      'Umeed hai aap khairiyat se honge.\\n'
      'Aap ki payment {currency} {amount} abhi pending hai. Kindly Easypay/Jazzcash: 03XXXXXXXXX par send kar dein.\\n\\n'
      'Shukriya.';

  static const String defaultUrduMessage =
      'السلام علیکم،\\n'
      'امید ہے آپ خیریت سے ہوں گے۔\\n'
      'آپ کی {currency} {amount} کی ادائیگی ابھی باقی ہے۔ براہِ کرم Easypay/Jazzcash: 03XXXXXXXXX پر بھیج دیں۔\\n\\n'
      'شکریہ۔';

  /// Keeps embedded English text and numeric placeholders in left-to-right
  /// order while the surrounding Urdu sentence remains right-to-left.
  static String _applyUrduBidiIsolation(String message) {
    var result = message;
    if (!result.contains('\\u2066{currency}')) {
      result = result.replaceAll(
        '{currency} {amount}',
        '\\u2066{currency} {amount}\\u2069',
      );
    }
    if (!result.contains('\\u2066Easypay/Jazzcash:')) {
      result = result.replaceAll(
        'Easypay/Jazzcash: 03XXXXXXXXX',
        '\\u2066Easypay/Jazzcash: 03XXXXXXXXX\\u2069',
      );
    }
    return result;
  }

  static Future<String> getSelectedLanguage() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(_languageKey) == 'ur' ? 'ur' : 'en';
  }

  static Future<void> setSelectedLanguage(String language) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_languageKey, language == 'ur' ? 'ur' : 'en');
  }

  static Future<String> getMessage({String? language}) async {
    final preferences = await SharedPreferences.getInstance();
    final selectedLanguage = language ?? await getSelectedLanguage();
    final isUrdu = selectedLanguage == 'ur';
    final key = isUrdu ? _urduMessageKey : _messageKey;
    final saved = preferences.getString(key);
    final fallback = isUrdu ? defaultUrduMessage : defaultMessage;
    final message = saved == null || saved.trim().isEmpty ? fallback : saved;
    final normalized =
        message.replaceAll('Easypay/Jazzcash no:', 'Easypay/Jazzcash:');
    return isUrdu ? _applyUrduBidiIsolation(normalized) : normalized;
  }

  static Future<void> saveMessage(String message, {String? language}) async {
    final preferences = await SharedPreferences.getInstance();
    final selectedLanguage = language ?? await getSelectedLanguage();
    final key = selectedLanguage == 'ur' ? _urduMessageKey : _messageKey;
    await preferences.setString(
      key,
      message.replaceAll('Easypay/Jazzcash no:', 'Easypay/Jazzcash:'),
    );
  }
}
