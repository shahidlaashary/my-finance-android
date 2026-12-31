import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores bank/payment account details and the uploaded payment QR image.
class BankQrSetupService {
  BankQrSetupService._();

  static const String _accountTypeKey = 'whatsapp_payment_account_type';
  static const String _bankNameKey = 'whatsapp_payment_bank_name';
  static const String _accountNumberKey = 'whatsapp_payment_account_number';
  static const String _paymentQrTypeKey = 'whatsapp_payment_qr_type';
  static const String _paymentQrImageKey = 'whatsapp_payment_qr_image';

  static const String raastP2pQr = 'raast_p2p';
  static const String bankSpecificQr = 'bank_specific';

  static const String bankAccount = 'bank_account';
  static const String easypaisa = 'easypaisa';
  static const String jazzCash = 'jazzcash';
  static const String payPal = 'paypal';
  static const String wise = 'wise';
  static const String payoneer = 'payoneer';
  static const String worldFirst = 'worldfirst';

  static const List<String> _supportedAccountTypes = [
    bankAccount,
    easypaisa,
    jazzCash,
    payPal,
    wise,
    payoneer,
    worldFirst,
  ];

  static Future<BankPaymentAccountDetails> getAccountDetails() async {
    final preferences = await SharedPreferences.getInstance();
    final storedType = preferences.getString(_accountTypeKey);
    final type = _supportedAccountTypes.contains(storedType)
        ? storedType!
        : bankAccount;
    return BankPaymentAccountDetails(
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
    if (!_supportedAccountTypes.contains(type)) {
      throw ArgumentError.value(type, 'type', 'Unsupported account type');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_accountTypeKey, type);
    await preferences.setString(_bankNameKey, bankName.trim());
    await preferences.setString(_accountNumberKey, accountNumber.trim());
  }

  static Future<String> getPaymentQrType() async {
    final preferences = await SharedPreferences.getInstance();
    final type = preferences.getString(_paymentQrTypeKey);
    return type == bankSpecificQr ? bankSpecificQr : raastP2pQr;
  }

  static Future<Uint8List?> getPaymentQrImage() async {
    final preferences = await SharedPreferences.getInstance();
    final savedPath = preferences.getString(_paymentQrImageKey);
    if (savedPath == null || savedPath.isEmpty) return null;
    final file = File(savedPath);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  static Future<void> savePaymentQr({
    required String type,
    required Uint8List? imageBytes,
  }) async {
    if (![raastP2pQr, bankSpecificQr].contains(type)) {
      throw ArgumentError.value(type, 'type', 'Unsupported payment QR type');
    }
    if (imageBytes != null && imageBytes.lengthInBytes > 2 * 1024 * 1024) {
      throw ArgumentError('QR image must be 2 MB or smaller.');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_paymentQrTypeKey, type);
    final oldPath = preferences.getString(_paymentQrImageKey);
    if (imageBytes == null) {
      await preferences.remove(_paymentQrImageKey);
      if (oldPath != null && oldPath.isNotEmpty) {
        final oldFile = File(oldPath);
        if (await oldFile.exists()) await oldFile.delete();
      }
    } else {
      final directory = await getApplicationSupportDirectory();
      final file = File('${directory.path}/payment_qr_image');
      await file.writeAsBytes(imageBytes, flush: true);
      await preferences.setString(_paymentQrImageKey, file.path);
    }
  }
}

class BankPaymentAccountDetails {
  const BankPaymentAccountDetails({
    required this.type,
    required this.bankName,
    required this.accountNumber,
  });

  final String type;
  final String bankName;
  final String accountNumber;
}
