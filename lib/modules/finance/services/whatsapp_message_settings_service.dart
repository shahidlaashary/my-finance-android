import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/modules/finance/services/bank_qr_setup_service.dart';

/// Stores the editable WhatsApp templates used by loan and repayment actions.
class WhatsAppMessageSettingsService {
  WhatsAppMessageSettingsService._();

  static const String reminder = 'reminder';
  static const String loan = 'loan';
  static const String repayment = 'repayment';

  static const String _messageKey = 'whatsapp_payment_reminder_message';
  static const String _urduMessageKey = 'whatsapp_payment_reminder_message_urdu';
  static const String _languageKey = 'whatsapp_payment_reminder_language';

  static const String _loanMessageKey = 'whatsapp_loan_message';
  static const String _loanUrduMessageKey = 'whatsapp_loan_message_urdu';
  static const String _repaymentMessageKey = 'whatsapp_repayment_message';
  static const String _repaymentUrduMessageKey = 'whatsapp_repayment_message_urdu';

  static const String defaultLanguage = 'en';

  static const String defaultMessage =
      'Hello\\n\\n'
      'I hope you are doing well. This is a friendly reminder regarding your pending loan payment of {currency} {amount}. Kindly make the payment to the following account as soon as possible.\\n\\n'
      'Account Type: {account_type}\\n'
      'Account Details: {account_details}\\n\\n'
      'Thank you.';

  static const String defaultUrduMessage =
      'السلام علیکم،\\n\\n'
      'امید ہے آپ خیریت سے ہوں گے۔ یہ آپ کی {currency} {amount} کی بقایا قرض کی ادائیگی کے حوالے سے ایک یاد دہانی ہے۔ براہِ کرم جلد از جلد درج ذیل اکاؤنٹ میں ادائیگی کر دیں۔\\n\\n'
      'اکاؤنٹ کی قسم: {account_type}\\n'
      'اکاؤنٹ کی تفصیلات: {account_details}\\n\\n'
      'شکریہ۔';

  static const String defaultLoanMessage =
      'Hello\\n\\n'
      'I hope you are doing well. Please find the details of the loan transaction below.\\n\\n'
      'Loan Details:\\n'
      'Action: {action}\\n'
      'Date: {date}\\n'
      'Amount: {currency} {amount}\\n'
      'Remaining Balance: {currency} {remaining_balance}\\n\\n'
      'Thank you.';

  static const String defaultLoanUrduMessage =
      'السلام علیکم،\\n\\n'
      'امید ہے آپ خیریت سے ہوں گے۔ قرض کی کارروائی کی تفصیلات درج ذیل ہیں۔\\n\\n'
      'قرض کی تفصیلات:\\n'
      'کارروائی: {action}\\n'
      'تاریخ: {date}\\n'
      'رقم: {currency} {amount}\\n'
      'باقی رقم: {currency} {remaining_balance}\\n\\n'
      'شکریہ۔';

  static const String defaultRepaymentMessage =
      'Hello\\n\\n'
      'I hope you are doing well. Please find the details of the repayment below.\\n\\n'
      'Repayment Details:\\n'
      'Action: {action}\\n'
      'Date: {date}\\n'
      'Repayment Amount: {currency} {amount}\\n'
      'Remaining Balance: {currency} {remaining_balance}\\n\\n'
      'Thank you.';

  static const String defaultRepaymentUrduMessage =
      'السلام علیکم،\\n\\n'
      'امید ہے آپ خیریت سے ہوں گے۔ قرض کی واپسی کی تفصیلات درج ذیل ہیں۔\\n\\n'
      'واپسی کی تفصیلات:\\n'
      'کارروائی: {action}\\n'
      'تاریخ: {date}\\n'
      'واپس کی گئی رقم: {currency} {amount}\\n'
      'باقی رقم: {currency} {remaining_balance}\\n\\n'
      'شکریہ۔';

  static String _applyUrduBidiIsolation(String message) {
    var result = message;
    for (final placeholder in [
      '{currency} {amount}',
      '{currency} {remaining_balance}',
      '{account_type}',
      '{account_details}',
      '{action}',
      '{date}',
    ]) {
      result = result.replaceAll(placeholder, '\\u2066$placeholder\\u2069');
    }
    return result;
  }

  static String _keyFor(String type, String language) {
    final urdu = language == 'ur';
    return switch (type) {
      loan => urdu ? _loanUrduMessageKey : _loanMessageKey,
      repayment => urdu ? _repaymentUrduMessageKey : _repaymentMessageKey,
      _ => urdu ? _urduMessageKey : _messageKey,
    };
  }

  static String _defaultFor(String type, String language) {
    final urdu = language == 'ur';
    return switch (type) {
      loan => urdu ? defaultLoanUrduMessage : defaultLoanMessage,
      repayment => urdu ? defaultRepaymentUrduMessage : defaultRepaymentMessage,
      _ => urdu ? defaultUrduMessage : defaultMessage,
    };
  }

  static Future<String> getSelectedLanguage() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(_languageKey) == 'ur' ? 'ur' : 'en';
  }

  static Future<void> setSelectedLanguage(String language) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_languageKey, language == 'ur' ? 'ur' : 'en');
  }

  static Future<String> getTemplate({
    String? language,
    String type = reminder,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final selectedLanguage = language ?? await getSelectedLanguage();
    final saved = preferences.getString(_keyFor(type, selectedLanguage));
    final message = saved == null || saved.trim().isEmpty
        ? _defaultFor(type, selectedLanguage)
        : saved;
    return selectedLanguage == 'ur' ? _applyUrduBidiIsolation(message) : message;
  }

  /// Existing payment reminder message, with the saved account details filled in.
  static Future<String> getMessage({String? language}) async {
    final template = await getTemplate(language: language, type: reminder);
    final account = await BankQrSetupService.getAccountDetails();
    final isUrdu = (language ?? await getSelectedLanguage()) == 'ur';
    final accountTypeLabel = switch (account.type) {
      BankQrSetupService.bankAccount => isUrdu ? 'بینک اکاؤنٹ' : 'Bank Account',
      BankQrSetupService.easypaisa => 'Easypaisa',
      BankQrSetupService.jazzCash => 'JazzCash',
      _ => isUrdu ? 'بینک اکاؤنٹ' : 'Bank Account',
    };
    final details = account.type == BankQrSetupService.bankAccount
        ? (isUrdu
            ? 'بینک کا نام: ${account.bankName}\\nاکاؤنٹ نمبر / آئی بین: ${account.accountNumber}'
            : 'Bank Name: ${account.bankName}\\nAccount Number / IBAN: ${account.accountNumber}')
        : account.accountNumber;
    var message = template
        .replaceAll('{account_type}', accountTypeLabel)
        .replaceAll('{account_details}', details);
    if (!template.contains('{account_details}')) {
      message = '${message.trim()}\\n\\n${isUrdu ? 'اکاؤنٹ کی قسم' : 'Account Type'}: $accountTypeLabel\\n'
          '${isUrdu ? 'اکاؤنٹ کی تفصیلات' : 'Account Details'}: $details';
    }
    return message;
  }

  static Future<void> saveMessage(
    String message, {
    String? language,
    String type = reminder,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final selectedLanguage = language ?? await getSelectedLanguage();
    await preferences.setString(_keyFor(type, selectedLanguage), message);
  }
}
