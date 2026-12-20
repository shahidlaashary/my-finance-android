import 'package:shared_preferences/shared_preferences.dart';

/// Preferences that tune existing Workspace workflows without changing records
/// or introducing another database schema.
class WorkspaceAdvancedSettingsService {
  static const _partnerDuplicateKey = 'workspace_partner_duplicate_check';
  static const _partnerEmailKey = 'workspace_partner_require_email';
  static const _rightsOwnershipCapKey = 'workspace_rights_ownership_cap';
  static const _rightsExclusiveConflictKey = 'workspace_rights_exclusive_conflicts';
  static const _royaltyCommissionKey = 'workspace_royalty_default_commission_percent';
  static const _royaltyAutoCommissionKey = 'workspace_royalty_auto_commission';
  static const _royaltyRoundingKey = 'workspace_royalty_rounding_decimals';
  static const _royaltyMinimumPayoutKey = 'workspace_royalty_minimum_payout';
  static const _royaltyRequireReferenceKey = 'workspace_royalty_require_payment_reference';
  static const _royaltyReportCurrencyKey = 'workspace_royalty_report_currency';
  static const _royaltyReportPeriodKey = 'workspace_royalty_report_period';

  Future<bool> get partnerDuplicateCheck async =>
      (await SharedPreferences.getInstance()).getBool(_partnerDuplicateKey) ?? true;

  Future<void> setPartnerDuplicateCheck(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_partnerDuplicateKey, value);
  }

  Future<bool> get partnerRequireEmail async =>
      (await SharedPreferences.getInstance()).getBool(_partnerEmailKey) ?? false;

  Future<void> setPartnerRequireEmail(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_partnerEmailKey, value);
  }

  Future<double> get rightsOwnershipCap async =>
      (await SharedPreferences.getInstance()).getDouble(_rightsOwnershipCapKey) ?? 100;

  Future<void> setRightsOwnershipCap(double value) async {
    if (!value.isFinite || value < 50 || value > 100) {
      throw ArgumentError('Ownership cap must be between 50% and 100%.');
    }
    await (await SharedPreferences.getInstance())
        .setDouble(_rightsOwnershipCapKey, value);
  }

  Future<bool> get rightsExclusiveConflictCheck async =>
      (await SharedPreferences.getInstance()).getBool(_rightsExclusiveConflictKey) ?? true;

  Future<void> setRightsExclusiveConflictCheck(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_rightsExclusiveConflictKey, value);
  }

  Future<double> get royaltyDefaultCommissionPercent async =>
      (await SharedPreferences.getInstance()).getDouble(_royaltyCommissionKey) ?? 0;


  Future<bool> get royaltyAutoCommission async =>
      (await SharedPreferences.getInstance()).getBool(_royaltyAutoCommissionKey) ?? true;

  Future<void> setRoyaltyAutoCommission(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_royaltyAutoCommissionKey, value);
  }

  Future<int> get royaltyRoundingDecimals async =>
      (await SharedPreferences.getInstance()).getInt(_royaltyRoundingKey) ?? 2;

  Future<void> setRoyaltyRoundingDecimals(int value) async {
    if (value < 0 || value > 4) throw ArgumentError('Rounding decimals must be between 0 and 4.');
    await (await SharedPreferences.getInstance()).setInt(_royaltyRoundingKey, value);
  }

  Future<double> get royaltyMinimumPayout async =>
      (await SharedPreferences.getInstance()).getDouble(_royaltyMinimumPayoutKey) ?? 0;

  Future<void> setRoyaltyMinimumPayout(double value) async {
    if (!value.isFinite || value < 0) throw ArgumentError('Minimum payout cannot be negative.');
    await (await SharedPreferences.getInstance()).setDouble(_royaltyMinimumPayoutKey, value);
  }

  Future<bool> get royaltyRequirePaymentReference async =>
      (await SharedPreferences.getInstance()).getBool(_royaltyRequireReferenceKey) ?? false;

  Future<void> setRoyaltyRequirePaymentReference(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_royaltyRequireReferenceKey, value);
  }

  Future<String> get royaltyReportCurrency async =>
      (await SharedPreferences.getInstance()).getString(_royaltyReportCurrencyKey) ?? 'All';

  Future<void> setRoyaltyReportCurrency(String value) async {
    final currency = value.trim().toUpperCase();
    if (currency != 'ALL' && !RegExp(r'^[A-Z]{3}
    if (!value.isFinite || value < 0 || value > 30) {
      throw ArgumentError('Default commission must be between 0% and 30%.');
    }
    await (await SharedPreferences.getInstance())
        .setDouble(_royaltyCommissionKey, value);
  }
}
).hasMatch(currency)) {
      throw ArgumentError('Enter All or a three-letter currency code.');
    }
    await (await SharedPreferences.getInstance()).setString(
      _royaltyReportCurrencyKey, currency == 'ALL' ? 'All' : currency);
  }

  Future<String> get royaltyReportPeriod async =>
      (await SharedPreferences.getInstance()).getString(_royaltyReportPeriodKey) ?? 'All time';

  Future<void> setRoyaltyReportPeriod(String value) async {
    const allowed = ['All time', '30 days', '90 days', '12 months'];
    if (!allowed.contains(value)) throw ArgumentError('Select a valid royalty report period.');
    await (await SharedPreferences.getInstance()).setString(_royaltyReportPeriodKey, value);
  }

  Future<void> setRoyaltyDefaultCommissionPercent(double value) async {
    if (!value.isFinite || value < 0 || value > 30) {
      throw ArgumentError('Default commission must be between 0% and 30%.');
    }
    await (await SharedPreferences.getInstance())
        .setDouble(_royaltyCommissionKey, value);
  }
}
