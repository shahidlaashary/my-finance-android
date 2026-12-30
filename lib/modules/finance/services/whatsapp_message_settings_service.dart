import 'package:shared_preferences/shared_preferences.dart';

/// Stores reminder templates and the account details included in payment reminders.
class WhatsAppMessageSettingsService {
  WhatsAppMessageSettingsService._();

  static const String _messageKey = 'whatsapp_payment_reminder_message';
  static const String _urduMessageKey = 'whatsapp_payment_reminder_message_urdu';
  static const String _languageKey = 'whatsapp_payment_reminder_language';
  static const String _accountTypeKey = 'whatsapp_payment_account_type';
  static const String _bankNameKey = 'whatsapp_payment_bank_name';
  static const String _accountNumberKey = 'whatsapp_payment_account_number';

  static const String bankAccount = 'bank_account';
  static const String easypaisa = 'easypaisa';
  static const String jazzCash = 'jazzcash';
  static const String defaultLanguage = 'en';

  static const String defaultMessage =
      'Hello\n\n'
      'I hope you are doing well. This is a friendly reminder regarding your pending loan payment of {currency} {amount}. Kindly make the payment to the following account as soon as possible.\n\n'
      'Account Type: {account_type}\n'
      'Account Details: {account_details}\n\n'
      'Thank you.';

  static const String defaultUrduMessage =
      'السلام علیکم،\n\n'
      'امید ہے آپ خیریت سے ہوں گے۔ یہ آپ کی {currency} {amount} کی بقایا قرض کی ادائیگی کے حوالے سے ایک یاد دہانی ہے۔ براہِ کرم جلد از جلد درج ذیل اکاؤنٹ میں ادائیگی کر دیں۔\n\n'
      'اکاؤنٹ کی قسم: {account_type}\n'
      'اکاؤنٹ کی تفصیلات: {account_details}\n\n'
      'شکریہ۔';

  static String _applyUrduBidiIsolation(String message) {
    var result = message;
    result = result.replaceAll(
      '{currency} {amount}',
      '\u2066{currency} {amount}\u2069',
    );
    result = result.replaceAll(
      '{account_type}',
      '\u2066{account_type}\u2069',
    );
    result = result.replaceAll(
      '{account_details}',
      '\u2066{account_details}\u2069',
    );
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

  static Future<String> getTemplate({String? language}) async {
    final preferences = await SharedPreferences.getInstance();
    final selectedLanguage = language ?? await getSelectedLanguage();
    final isUrdu = selectedLanguage == 'ur';
    final saved = preferences.getString(isUrdu ? _urduMessageKey : _messageKey);
    final fallback = isUrdu ? defaultUrduMessage : defaultMessage;
    final message = saved == null || saved.trim().isEmpty ? fallback : saved;
    return isUrdu ? _applyUrduBidiIsolation(message) : message;
  }

  /// Returns a ready-to-use message with account placeholders filled in.
  static Future<String> getMessage({String? language}) async {
    final template = await getTemplate(language: language);
    final account = await getAccountDetails();
    final isUrdu = (language ?? await getSelectedLanguage()) == 'ur';
    final accountTypeLabel = switch (account.type) {
      bankAccount => isUrdu ? 'بینک اکاؤنٹ' : 'Bank Account',
      easypaisa => 'Easypaisa',
      jazzCash => 'JazzCash',
      _ => isUrdu ? 'بینک اکاؤنٹ' : 'Bank Account',
    };
    final details = account.type == bankAccount
        ? (isUrdu
            ? 'بینک کا نام: ${account.bankName}\nاکاؤنٹ نمبر / آئی بین: ${account.accountNumber}'
            : 'Bank Name: ${account.bankName}\nAccount Number / IBAN: ${account.accountNumber}')
        : account.accountNumber;
    var message = template
        .replaceAll('{account_type}', accountTypeLabel)
        .replaceAll('{account_details}', details);
    // Older saved templates predate account placeholders; still include the saved
    // payment destination rather than silently sending an incomplete reminder.
    if (!template.contains('{account_details}')) {
      message = '${message.trim()}\n\n${isUrdu ? 'اکاؤنٹ کی قسم' : 'Account Type'}: $accountTypeLabel\n'
          '${isUrdu ? 'اکاؤنٹ کی تفصیلات' : 'Account Details'}: $details';
    }
    return message;
  }

  static Future<void> saveMessage(String message, {String? language}) async {
    final preferences = await SharedPreferences.getInstance();
    final selectedLanguage = language ?? await getSelectedLanguage();
    final key = selectedLanguage == 'ur' ? _urduMessageKey : _messageKey;
    await preferences.setString(key, message);
  }

  static Future<WhatsAppPaymentAccountDetails> getAccountDetails() async {
    final preferences = await SharedPreferences.getInstance();
    final storedType = preferences.getString(_accountTypeKey);
    final type = [bankAccount, easypaisa, jazzCash].contains(storedType)
        ? storedType!
        : bankAccount;
    return WhatsAppPaymentAccountDetails(
      type: type,
      bankName: preferences.getString(_bankNameKey) ?? '',
      accountNumber: preferences.getString(_accountNumberKey) ?? '',
    );
  }

  static Future<void> saveAccountDetails({
    required String type,
    required String bankName,
    required String accountNumber,
  }) async {
    if (![bankAccount, easypaisa, jazzCash].contains(type)) {
      throw ArgumentError.value(type, 'type', 'Unsupported account type');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_accountTypeKey, type);
    await preferences.setString(_bankNameKey, bankName.trim());
    await preferences.setString(_accountNumberKey, accountNumber.trim());
  }
}

class WhatsAppPaymentAccountDetails {
  const WhatsAppPaymentAccountDetails({
    required this.type,
    required this.bankName,
    required this.accountNumber,
  });

  final String type;
  final String bankName;
  final String accountNumber;
}
