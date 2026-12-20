import 'package:shared_preferences/shared_preferences.dart';

/// Preferences that tune existing Workspace workflows without changing records
/// or introducing another database schema.
class WorkspaceAdvancedSettingsService {
  static const _partnerDuplicateKey = 'workspace_partner_duplicate_check';
  static const _partnerEmailKey = 'workspace_partner_require_email';
  static const _rightsOwnershipCapKey = 'workspace_rights_ownership_cap';
  static const _rightsExclusiveConflictKey = 'workspace_rights_exclusive_conflicts';
  static const _royaltyCommissionKey = 'workspace_royalty_default_commission_percent';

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

  Future<void> setRoyaltyDefaultCommissionPercent(double value) async {
    if (!value.isFinite || value < 0 || value > 30) {
      throw ArgumentError('Default commission must be between 0% and 30%.');
    }
    await (await SharedPreferences.getInstance())
        .setDouble(_royaltyCommissionKey, value);
  }
}
